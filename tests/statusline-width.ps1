$ErrorActionPreference = 'Stop'
$scriptPath = Join-Path $PSScriptRoot '..\statusline.ps1'
$tokens = $null
$parseErrors = $null
$ast = [System.Management.Automation.Language.Parser]::ParseFile($scriptPath, [ref]$tokens, [ref]$parseErrors)
if ($parseErrors.Count) { throw "Script parse errors: $parseErrors" }

$functionNames = @(
    'Join-StatusSegments', 'Remove-StatusLineAnsiSgr', 'Test-StatusLineEmojiCodePoint',
    'Test-StatusLineWideCodePoint', 'Get-StatusLineTextElementWidth', 'Get-StatusLineCellWidth',
    'Get-SessionNameFallback', 'Fit-SessionNameToWidth', 'Fit-RepoNameToWidth', 'Build-StatusLine'
)
foreach ($name in $functionNames) {
    $definition = $ast.Find({ param($node) $node -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $node.Name -eq $name }, $true)
    if (-not $definition) { throw "Missing function: $name" }
    . ([scriptblock]::Create($definition.Extent.Text))
}

$segmentSeparator = " $([char]27)[2m|$([char]27)[0m "
$SessionNameMaxLength = 50
$WorkspaceEditor = 'insiders'
$script:values = @{}
$script:windowWidth = $null
$gitRemoteData = $null
function Resolve-Segment([string]$name) { return $script:values[$name] }
function Get-StatusLineWindowWidth { return $script:windowWidth }

function Assert-Line([string]$expected, [object[]]$layout, [object]$width) {
    $script:windowWidth = $width
    $actual = Remove-StatusLineAnsiSgr (Build-StatusLine $layout)
    $actual = [regex]::Replace($actual, "`e\]8;;.*?`e\\", '')
    if ($actual -cne $expected) { throw "Expected '$expected', got '$actual' (width $width)" }
    if ($null -ne $width -and (Get-StatusLineCellWidth $actual) -gt $width) {
        throw "Line exceeds width $width`: $actual"
    }
}

$script:values = @{ path = 'D:\work'; repo_name = 'avatorl/copilot-cli-statusline'; session_name = 'session' }
Assert-Line 'D:\work | avatorl/copilot-cli-statusline' @('path', 'repo_name') 40
Assert-Line 'D:\work | avatorl/copilot-cl...' @('path', 'repo_name') 31
Assert-Line 'D:\work | session | avatorl/co...' @('path', 'session_name', 'repo_name') 33
Assert-Line 'D:\work | session' @('path', 'repo_name', 'session_name') 19
Assert-Line 'D:\work | avatorl/copilot-cli-statusline' @('path', 'repo_name') $null
Assert-Line 'D:\work | session' @('path', 'session_name') 30

$script:values = @{ path = 'D:\work'; repo_name = 'long/repository'; session_name = 'abcdefghij' }
Assert-Line 'D:\work | abcd…' @('path', 'repo_name', 'session_name') 15
Assert-Line 'D:\work | abcd…' @('path', 'session_name', 'repo_name') 15

$script:values = @{ repo_name = "owner/界e$([char]0x0301)xyzABC" }
Assert-Line "owner/界e$([char]0x0301)..." @('repo_name') 12
Assert-Line '...' @('repo_name') 3

$script:values = @{ path = 'D:\work'; repo_name = 'avatorl/copilot-cli-statusline'; session_name = 'session' }
$gitRemoteData = [PSCustomObject]@{ Host = 'github.com'; OwnerRepo = $script:values.repo_name }
$script:windowWidth = 31
$line = Build-StatusLine @('path', 'repo_name')
$open = "`e]8;;https://github.com/avatorl/copilot-cli-statusline`e\"
$close = "`e]8;;`e\"
if (-not $line.Contains("${open}avatorl/copilot-cl...${close}")) { throw "Missing or incorrect hyperlink: $line" }
$script:windowWidth = 19
$line = Build-StatusLine @('path', 'repo_name', 'session_name')
if ($line.Contains($open)) { throw 'Removed repository must not leave a hyperlink.' }
$script:windowWidth = 15
$line = Build-StatusLine @('session_name', 'repo_name')
if (-not $line.Contains($open)) { throw 'Repository hyperlink was lost after fitting the session name.' }
$gitRemoteData.Host = 'example.com'
$line = Build-StatusLine @('repo_name')
if ($line.Contains(']8;;')) { throw 'Non-GitHub remotes must remain plain text.' }
$gitRemoteData.Host = 'github.com'
$gitRemoteData.OwnerRepo = "owner/repo`e]8;;https://example.com"
$line = Build-StatusLine @('repo_name')
if ($line.Contains(']8;;')) { throw 'Invalid repository names must not become hyperlinks.' }

$gitRemoteData = $null
$script:windowWidth = $null
$script:values = @{ path = 'D:\work space\#project' }
$line = Build-StatusLine @('path')
$expected = "`e]8;;vscode-insiders://file/D:/work%20space/%23project`e\D:\work space\#project`e]8;;`e\"
if ($line -cne $expected) { throw "Incorrect folder hyperlink: $line" }
$script:values.path = '\\server\share\my folder'
$line = Build-StatusLine @('path')
$expected = "`e]8;;vscode-insiders://file//server/share/my%20folder`e\\\server\share\my folder`e]8;;`e\"
if ($line -cne $expected) { throw "Incorrect UNC folder hyperlink: $line" }
$WorkspaceEditor = 'stable'
$script:values.path = 'D:\work space\#project'
$line = Build-StatusLine @('path')
$expected = "`e]8;;vscode://file/D:/work%20space/%23project`e\D:\work space\#project`e]8;;`e\"
if ($line -cne $expected) { throw "Incorrect VS Code folder hyperlink: $line" }
$script:values.path = 'relative\folder'
$line = Build-StatusLine @('path')
if ($line -cne 'relative\folder') { throw 'Relative paths must remain plain text.' }

Write-Output 'Status line width checks passed.'

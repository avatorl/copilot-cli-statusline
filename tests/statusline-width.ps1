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
$script:values = @{}
$script:windowWidth = $null
function Resolve-Segment([string]$name) { return $script:values[$name] }
function Get-StatusLineWindowWidth { return $script:windowWidth }

function Assert-Line([string]$expected, [object[]]$layout, [object]$width) {
    $script:windowWidth = $width
    $actual = Remove-StatusLineAnsiSgr (Build-StatusLine $layout)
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

Write-Output 'Status line width checks passed.'

$ErrorActionPreference = 'Stop'
$scriptPath = Join-Path $PSScriptRoot '..\statusline.ps1'
$tokens = $null
$parseErrors = $null
$ast = [System.Management.Automation.Language.Parser]::ParseFile($scriptPath, [ref]$tokens, [ref]$parseErrors)
if ($parseErrors.Count) { throw "Script parse errors: $parseErrors" }

$functionNames = @(
    'Get-StatusLineSeparator', 'Join-StatusSegments',
    'Remove-StatusLineAnsiSgr', 'Test-StatusLineEmojiCodePoint',
    'Test-StatusLineWideCodePoint', 'Get-StatusLineTextElementWidth', 'Get-StatusLineCellWidth',
    'Get-SessionNameFallback', 'Get-StatusLineMinimumFitWidth',
    'Fit-SessionNameToWidth', 'Fit-RepoNameToWidth',
    'ConvertTo-NullableInt', 'Format-CompactTokens', 'Get-TokenAnsiColor',
    'Format-ColoredToken', 'Get-ContextSummary', 'Get-PremiumRequestsSegment',
    'Get-GitDetailSegment', 'Get-GitSyncSegment', 'Build-StatusLine'
)
foreach ($name in $functionNames) {
    $definition = $ast.Find({ param($node) $node -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $node.Name -eq $name }, $true)
    if (-not $definition) { throw "Missing function: $name" }
    . ([scriptblock]::Create($definition.Extent.Text))
}

$segmentSeparator = " $([char]27)[2m|$([char]27)[0m "
$script:dim = "$([char]27)[90m"
$script:rst = "$([char]27)[0m"
$script:labelGrey = "$([char]27)[38;5;250m"
$script:lightGrey = $script:rst
$green = "$([char]27)[32m"
$red = "$([char]27)[31m"
$brightRed = "$([char]27)[91m"
$yellow = "$([char]27)[33m"
$brightYellow = "$([char]27)[93m"
$SessionNameMaxLength = 50
$StatusLineMinimumVisibleTextElements = 50
$script:values = @{}
$script:windowWidth = $null
$script:ShowSectionLabels = $true
$gitRemoteData = $null
function Resolve-Segment([string]$name) { return $script:values[$name] }
function Get-StatusLineWindowWidth { return $script:windowWidth }
function Get-SessionCreditsUsed($payload) { return 67 }

function Assert-Line([string]$expected, [object[]]$layout, [object]$width, [switch]$AllowOverflow) {
    $script:windowWidth = $width
    $actual = Remove-StatusLineAnsiSgr (Build-StatusLine $layout)
    if ($actual -cne $expected) { throw "Expected '$expected', got '$actual' (width $width)" }
    if ($null -ne $width -and -not $AllowOverflow -and (Get-StatusLineCellWidth $actual) -gt $width) {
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

$script:values = @{ model = 'gpt-6-luna'; context_bar = '[context bar]' }
Assert-Line 'gpt-6-luna [context bar]' @('model', 'context_bar') $null

$script:values = @{
    last_call_tokens = 'prompt i 1K o 2K'
    tokens = 'session i 3K o 4K'
    duration = 'API 1m session 2m'
}
Assert-Line 'Tokens: prompt i 1K o 2K | session i 3K o 4K | Time: API 1m session 2m' @('last_call_tokens', 'tokens', 'duration') $null
$script:ShowSectionLabels = $false
Assert-Line 'prompt i 1K o 2K | session i 3K o 4K | API 1m session 2m' @('last_call_tokens', 'tokens', 'duration') $null
$script:ShowSectionLabels = $true

$creditsWithLabel = Remove-StatusLineAnsiSgr (Get-PremiumRequestsSegment $null $null)
if ($creditsWithLabel -notmatch '^Credits: session 67 \| MTD \?/\?') {
    throw "Credits prefix should be enabled by default: $creditsWithLabel"
}
$script:ShowSectionLabels = $false
$creditsWithoutLabel = Remove-StatusLineAnsiSgr (Get-PremiumRequestsSegment $null $null)
if ($creditsWithoutLabel -notmatch '^session 67 \| MTD \?/\?') {
    throw "Credits prefix should be hidden when disabled: $creditsWithoutLabel"
}
$script:ShowSectionLabels = $true

$script:values = @{
    repo_name = 'owner/repo'
    git_sync = 'synced'
    git_detail = 'main +1 staged ~2 unstaged ?3 untracked'
}
Assert-Line 'owner/repo | synced | main +1 staged ~2 unstaged ?3 untracked' @('repo_name', 'git_sync', 'git_detail') 80
Assert-Line 'owner/... | synced | main +1 staged ~2 unstaged ?3 untracked' @('repo_name', 'git_sync', 'git_detail') 60

$script:values = @{ path = 'D:\very-long-workspace-path'; session_name = 'session'; lines_changed = '+1 -1' }
Assert-Line 'D:\very-long-workspace-path | session | +1 -1' @('path', 'session_name', 'lines_changed') 40 -AllowOverflow

$script:values = @{ path = 'D:\work'; session_name = ('s' * 60); lines_changed = '+1 -1' }
Assert-Line ('D:\work | ' + ('s' * 51) + '… | +1 -1') @('path', 'session_name', 'lines_changed') 70
Assert-Line ('D:\work | ' + ('s' * 49) + '… | +1 -1') @('path', 'session_name', 'lines_changed') $null

$script:values = @{ path = ('p' * 100); session_name = ('s' * 80); lines_changed = '+1 -1' }
Assert-Line (('p' * 56) + '... | ' + ('s' * 49) + '… | +1 -1') @('path', 'session_name', 'lines_changed') 120

$script:values = @{ path = ('p' * 100); session_name = ('s' * 80); lines_changed = '+1 -1' }
Assert-Line (('p' * 47) + '... | ' + ('s' * 49) + '… | +1 -1') @('path', 'session_name', 'lines_changed') 90 -AllowOverflow

$script:values = @{ path = 'D:\work'; repo_name = 'long/repository'; session_name = 'abcdefghij' }
Assert-Line 'D:\work | abcdefghij' @('path', 'repo_name', 'session_name') 15 -AllowOverflow
Assert-Line 'D:\work | abcdefghij' @('path', 'session_name', 'repo_name') 15 -AllowOverflow

$script:values = @{ repo_name = "owner/界e$([char]0x0301)xyzABC" }
Assert-Line "owner/界e$([char]0x0301)..." @('repo_name') 12
Assert-Line '...' @('repo_name') 3

$script:values = @{ path = 'D:\work'; repo_name = 'avatorl/copilot-cli-statusline'; session_name = 'session' }
$gitRemoteData = [PSCustomObject]@{ Host = 'github.com'; OwnerRepo = $script:values.repo_name }
$script:windowWidth = 31
$line = Build-StatusLine @('path', 'repo_name')
$open = "`e]8;;https://github.com/avatorl/copilot-cli-statusline`e\"
$close = "`e]8;;`e\"
if (-not $line.Contains("${open}$([char]27)[38;5;250mavatorl/copilot-cl...$([char]27)[0m${close}")) { throw "Missing or incorrect hyperlink: $line" }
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
if ((Remove-StatusLineAnsiSgr $line) -cne $script:values.path) { throw "Folder path must remain unchanged: $line" }

$gitSnapshot = [PSCustomObject]@{
    IsGitRepo = $true
    Branch = 'main'
    ConflictCount = 0
    StagedCount = 2
    UnstagedCount = 3
    UntrackedCount = 4
}
$gitDetail = Remove-StatusLineAnsiSgr (Get-GitDetailSegment $gitSnapshot)
if ($gitDetail -cne 'main +2 staged ~3 unstaged ?4 untracked') {
    throw "Git detail labels are incorrect: $gitDetail"
}
$rawGitDetail = Get-GitDetailSegment $gitSnapshot
if (-not $rawGitDetail.Contains($script:labelGrey + 'main' + $script:rst)) {
    throw "Git branch name should be light grey: $rawGitDetail"
}

$gitSnapshot | Add-Member -NotePropertyName Upstream -NotePropertyValue 'origin/main'
$gitSnapshot | Add-Member -NotePropertyName IsDirty -NotePropertyValue $false
$gitSnapshot | Add-Member -NotePropertyName Ahead -NotePropertyValue 0
$gitSnapshot | Add-Member -NotePropertyName Behind -NotePropertyValue 0
$expectedSync = "$([char]27)[32m🟢$($script:rst)$($script:labelGrey) synced$($script:rst)"
if ((Get-GitSyncSegment $gitSnapshot) -cne $expectedSync) {
    throw 'A clean synced status should keep its green indicator and use light-grey text.'
}
$gitSnapshot.Ahead = 2
$gitSnapshot.Behind = 1
$gitSnapshot.IsDirty = $true
$expectedSync = "$($script:dim)⚪$($script:rst)$($script:labelGrey) diverged 2/1 dirty$($script:rst)"
if ((Get-GitSyncSegment $gitSnapshot) -cne $expectedSync) {
    throw 'A diverged dirty status should use light-grey text.'
}

$summaryPayload = [PSCustomObject]@{
    context_window = [PSCustomObject]@{
        total_input_tokens = 14500000
        total_output_tokens = 76000
        total_cache_read_tokens = 14300000
        total_cache_write_tokens = 199000
        total_reasoning_tokens = 49000
    }
}
$rawSummary = Get-ContextSummary $summaryPayload
$summary = Remove-StatusLineAnsiSgr $rawSummary
if ($summary -notmatch 'session i 14\.5M \(200K\) o 76K cache w 199K r 14\.3M reason 49K') {
    throw "Input/cache-read summary is incorrect: $summary"
}
$expectedUncached = $script:dim + '(' + (Get-TokenAnsiColor 200000) + '200K' + $script:rst + $script:dim + ')' + $script:rst
if (-not $rawSummary.Contains($expectedUncached)) {
    throw "Uncached-input parentheses should be grey while the amount keeps its token color: $rawSummary"
}
$expectedColoredTokens = @(
    $script:dim + 'i' + $script:rst + ' ' + $red + '14.5M' + $script:rst
    $script:dim + 'o' + $script:rst + ' ' + $brightYellow + '76K' + $script:rst
    $script:dim + 'cache w' + $script:rst + ' ' + $yellow + '199K' + $script:rst
    $script:dim + 'r' + $script:rst + ' ' + $red + '14.3M' + $script:rst
    $script:dim + 'reason' + $script:rst + ' ' + $brightYellow + '49K' + $script:rst
)
foreach ($coloredToken in $expectedColoredTokens) {
    if (-not $rawSummary.Contains($coloredToken)) {
        throw "A token value is missing its threshold color: $rawSummary"
    }
}
$reasonToken = Format-ColoredToken 'reason' 49000
$expectedReasonToken = $script:dim + 'reason' + $script:rst + ' ' + $brightYellow + '49K' + $script:rst
if ($reasonToken -cne $expectedReasonToken) {
    throw "Reason token should use threshold coloring: $reasonToken"
}

Write-Output 'Status line width checks passed.'

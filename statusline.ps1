# ─── Configuration ────────────────────────────────────────────────────────────
# The status line is invoked by Copilot CLI on every refresh. Any stderr noise
# ends up in the terminal, so we silence non-terminating errors by default and
# wrap every risky call in try/catch further down.
$ErrorActionPreference = 'SilentlyContinue'
$ProgressPreference    = 'SilentlyContinue'
$WarningPreference     = 'SilentlyContinue'

# Set to $true to log raw stdin JSON to statusline.stdin.log (for debugging).
$DebugLog = $false

# ─── Status Line Layout ───────────────────────────────────────────────────────
# Define which segments appear on each output line and in what order.
# Remove or comment out any name to hide that segment.
#
# Git refresh config:
#   Git tracking refs are refreshed in the background when git_sync is enabled.
#   The status line never waits for fetch to finish.
$GitFetchRefreshSeconds = 300
$GitFetchLockTimeoutSeconds = 600
#
# Quota and billing API cache config:
#   GitHub API responses are cached on disk so the status line does not
#   block on a network call every refresh. Rendering always uses the cached
#   value when it exists; a stale cache is still used if the live call fails.
$QuotaCacheSeconds = 120
$QuotaApiTimeoutSeconds = 4
#
# Duration fallback config:
#   show-available = show "API X of Y" when both values exist, otherwise show whichever exists
#   require-both   = hide the duration segment unless both API and total durations exist
$DurationFallbackMode = 'show-available'
# Text-element cap used only when the terminal width is unavailable.
$SessionNameMaxLength = 50
#
# Line 1 segment names:
#   model              - Active model name
#   context_bar        - Context-window usage bar and percentage
#   last_call_tokens   - Token counts for the most recent call
#   tokens             - Cumulative input / output token counts
#   duration           - API duration plus total session duration
#   premium_requests   - Session/month-used of quota premium requests (credits)
#   premium_requests_month - Monthly premium requests used of total
#   quota              - Monthly quota pacing bar (fetches GitHub API)
#
# Line 2 segment names:
#   path               - Current workspace / working directory
#   session_name       - Human-readable Copilot session name
#   repo_name          - Git remote owner/repo from origin
#   git_sync           - Upstream sync / dirty status from git metadata
#   git_detail         - Branch plus staged/unstaged/untracked/conflict counts
#   lines_changed      - Lines added / removed this session (+N -N)
#
# Line 3 segment names:
#   premium_requests   - Session/month-used of quota premium requests (credits)
#   billing_usage      - Current-month personal Copilot AI-credit spend
#   quota              - Monthly quota pacing bar
#
$Line1Layout = @(
    'model'
    'context_bar'
    'last_call_tokens'
    'tokens'
    'duration'
)

$Line2Layout = @(
    'path'
    'lines_changed'
    'session_name'
    'repo_name'
    'git_sync'
    'git_detail'
)

$Line3Layout = @(
    'premium_requests'
    'billing_usage'
    'quota'
)
# ─────────────────────────────────────────────────────────────────────────────

# Copilot CLI Status Line Script (Windows PowerShell)
#
# Renders up to three configurable status lines from Copilot's JSON payload piped to stdin.
#
# LINE 1: model | context bar % size | last-call tokens | in/out/cached tokens | duration
#         (configurable — see $Line1Layout above)
# LINE 2: cwd path | +lines -lines | session name | repo name | git sync | git detail
#         (configurable — see $Line2Layout above)
# LINE 3: session/month-used of quota credits | personal AI-credit spend | quota pace
#         (configurable — see $Line3Layout above)
#
# The full stdin payload field reference lives in README.md.

# ─── UTF-8 Encoding ──────────────────────────────────────────────────────────
# Force UTF-8 so the status line runner preserves block characters and emoji.
$utf8NoBom = [System.Text.UTF8Encoding]::new($false)
[Console]::OutputEncoding = $utf8NoBom
$OutputEncoding = $utf8NoBom

# ─── ANSI Colors ─────────────────────────────────────────────────────────────
$esc = [char]27
$rst = "$esc[0m" # resets color back to default for the subsequent text

# Standard colors (30-37)
# $black = "$esc[30m"
$red = "$esc[31m"
$green = "$esc[32m"
$yellow = "$esc[33m"
# $blue = "$esc[34m"
# $magenta = "$esc[35m"
$cyan = "$esc[36m"
# $white = "$esc[37m"

# Bright/intense colors (90-97)
$dim = "$esc[90m"                          # Bright Black (dark grey)
$brightRed = "$esc[91m"
# $brightGreen = "$esc[92m"
$brightYellow = "$esc[93m"
# $brightBlue = "$esc[94m"
# $brightMagenta = "$esc[95m"
# $brightCyan = "$esc[96m"
$white = "$esc[97m"                        # Bright White

$segmentSeparator = " $dim|$rst "

# ─── Bar Characters ──────────────────────────────────────────────────────────
$filledChar = "█"
$hatchedChar = "░"
$darkShadeChar = "▓"

# ─── Pace Display Labels ─────────────────────────────────────────────────────
# "behind" = under quota pace (good), "ahead" = over quota pace (bad)
$behindText  = "behind"
$onPaceText  = "on pace"
$aheadText   = "ahead"

# ─── Debug Logging ───────────────────────────────────────────────────────────
$scriptDirectory = Split-Path -Parent $PSCommandPath
$stdinLogPath = Join-Path $scriptDirectory "statusline.stdin.log"

# ═════════════════════════════════════════════════════════════════════════════
# UTILITY FUNCTIONS
# ═════════════════════════════════════════════════════════════════════════════

# Reads all redirected stdin; returns $null when run directly (no pipe).
function Get-OptionalStdin {
    if ([Console]::IsInputRedirected) {
        try { return [Console]::In.ReadToEnd() } catch { return $null }
    }
    return $null
}

# Parses stdin as JSON object; returns $null for invalid/non-object input.
function ConvertFrom-JsonObjectOrNull([string]$raw) {
    if ([string]::IsNullOrWhiteSpace($raw)) { return $null }
    try {
        $parsed = $raw | ConvertFrom-Json -ErrorAction Stop
        if ($parsed -is [System.Management.Automation.PSCustomObject]) { return $parsed }
    } catch {}
    return $null
}

# Appends timestamped raw stdin to a log file when debug logging is enabled.
function Write-StdinLog([string]$raw) {
    if (-not $script:DebugLog) { return }
    if ([string]::IsNullOrWhiteSpace($raw)) { return }
    try {
        $timestamp = (Get-Date).ToString("s")
        Add-Content -Path $stdinLogPath -Value @("===== $timestamp =====", $raw, "") -Encoding utf8
    } catch {}
}

# Coerces any numeric type, string, or bool to [int]; returns $null on failure.
function ConvertTo-NullableInt($value) {
    if ($null -eq $value) { return $null }
    if ($value -is [bool]) { return [int]$value }
    if ($value -is [byte] -or $value -is [sbyte] -or
        $value -is [int16] -or $value -is [uint16] -or
        $value -is [int32] -or $value -is [uint32] -or
        $value -is [int64] -or $value -is [uint64]) { return [int]$value }
    if ($value -is [single] -or $value -is [double] -or $value -is [decimal]) { return [int]$value }
    $text = [string]$value
    if ([string]::IsNullOrWhiteSpace($text)) { return $null }
    $number = 0.0
    if ([double]::TryParse($text, [System.Globalization.NumberStyles]::Float,
        [System.Globalization.CultureInfo]::InvariantCulture, [ref]$number)) { return [int]$number }
    return $null
}

# ═════════════════════════════════════════════════════════════════════════════
# FORMATTING FUNCTIONS
# ═════════════════════════════════════════════════════════════════════════════

# Formats token counts compactly: ≥1M → "1.7M", ≥1K → "27K", <1K → "0.7K".
# Uses [math]::Round for correct midpoint rounding.
function Format-CompactTokens($value) {
    $number = ConvertTo-NullableInt $value
    if ($null -eq $number) { return "-" }

    $negative = $number -lt 0
    $absolute = [math]::Abs($number)

    if ($absolute -ge 1000000) {
        $formatted = "$([math]::Round($absolute / 1000000.0, 1))M"
    } elseif ($absolute -ge 1000) {
        $formatted = "$([math]::Round($absolute / 1000.0, 0))K"
    } else {
        $formatted = "$([math]::Round($absolute / 1000.0, 1))K"
    }

    if ($negative) { return "-$formatted" }
    return $formatted
}

# Formats a percentage as a whole number (e.g. 76.5 → "77%").
function Format-PercentDisplay($value) {
    if ($null -eq $value) { return "-" }
    return "$([math]::Round([double]$value))%"
}

# Formats milliseconds as "Xd Xh Xm", rounding to the nearest whole minute.
# Sessions under 30 seconds return empty (not displayed).
function Format-DurationFromMilliseconds($value) {
    $milliseconds = ConvertTo-NullableInt $value
    if ($null -eq $milliseconds) { return $null }

    $totalSeconds = [math]::Max(0, [int][math]::Floor($milliseconds / 1000))
    if ($totalSeconds -lt 30) { return $null }
    $totalMinutes = [int][math]::Floor($totalSeconds / 60)

    # Round up if remaining seconds ≥ 30
    if (($totalSeconds % 60) -ge 30) { $totalMinutes++ }

    $days = [int][math]::Floor($totalMinutes / 1440)
    $hours = [int][math]::Floor(($totalMinutes % 1440) / 60)
    $minutes = $totalMinutes % 60

    $parts = @()
    if ($days -gt 0) { $parts += "${days}d" }
    if ($hours -gt 0 -or $parts.Count -gt 0) { $parts += "${hours}h" }
    if ($minutes -gt 0 -or $parts.Count -gt 0) { $parts += "${minutes}m" }
    return [string]::Join(" ", $parts)
}

# ═════════════════════════════════════════════════════════════════════════════
# COLOR FUNCTIONS
# ═════════════════════════════════════════════════════════════════════════════

# Returns ANSI color based on token count thresholds: ≥10M red, ≥1M bright red, ≥100K yellow, ≥10K bright yellow.
function Get-TokenAnsiColor($value) {
    $number = ConvertTo-NullableInt $value
    if ($null -eq $number) { return $null }
    if ($number -ge 10000000) { return $red }
    if ($number -ge 1000000) { return $brightRed }
    if ($number -ge 100000) { return $yellow }
    if ($number -ge 10000) { return $brightYellow }
    return $null
}

# Returns ANSI color for percentage: ≥90% red, ≥75% yellow, otherwise green.
function Get-UsageAnsiColor($value) {
    $number = ConvertTo-NullableInt $value
    if ($null -eq $number) { return $green }
    if ($number -ge 90) { return $red }
    if ($number -ge 75) { return $yellow }
    return $green
}

# ═════════════════════════════════════════════════════════════════════════════
# DISPLAY COMPONENT FUNCTIONS
# ═════════════════════════════════════════════════════════════════════════════

# Formats a token value with prefix, coloring the prefix dim and the value based on thresholds (e.g. "in 2.3M" where "in" is dim).
# Special case: "cached" values use default color (no coloring).
function Format-ColoredToken([string]$prefix, $value) {
    $number = ConvertTo-NullableInt $value
    if ($null -eq $number) { return $null }
    $formattedValue = Format-CompactTokens $number
    $coloredPrefix = "$script:dim$prefix$rst"
    
    # "cached" values use default color (same as duration/credits)
    if ($prefix -eq "cached") { return "$coloredPrefix $formattedValue" }
    
    $color = Get-TokenAnsiColor $number
    if ($color) { return "$coloredPrefix $color$formattedValue$rst" }
    return "$coloredPrefix $formattedValue"
}

# Last-call token size segment — shows tokens for the most recent call (input/output)
function Get-LastCallTokensSegment($payload) {
    if ($null -eq $payload -or -not $payload.context_window) { return $null }
    $cw = $payload.context_window
    $in = ConvertTo-NullableInt $cw.last_call_input_tokens
    $out = ConvertTo-NullableInt $cw.last_call_output_tokens
    if ($null -eq $in -and $null -eq $out) { return $null }
    $parts = @()
    if ($in -ne $null) { $parts += Format-ColoredToken 'last in' $in }
    if ($out -ne $null) { $parts += Format-ColoredToken 'out' $out }
    return [string]::Join(' ', $parts)
}


# Renders a fixed-width 10-char bar chart from a percentage (0–100).
# Works in double precision to avoid int-coercion rounding before the fill calculation.
# Filled portion uses solid blocks; unfilled portion uses dim hatched blocks.
function Get-Bar($value, [string]$ansiColor, [int]$width = 10) {
    # Clamp to [0, 100] without int coercion so fractional percentages round correctly.
    $pct    = if ($null -ne $value) { [math]::Max(0.0, [math]::Min(100.0, [double]$value)) } else { 0.0 }
    # AwayFromZero: 2.5 → 3, 2.4 → 2 (round-half-up for bar charts)
    $filled = [math]::Min($width, [int][math]::Round($pct / 100.0 * $width, [System.MidpointRounding]::AwayFromZero))
    $empty  = $width - $filled

    $filledPart = if ($filled -gt 0) { $script:filledChar * $filled } else { "" }
    $emptyPart  = if ($empty  -gt 0) { $script:hatchedChar * $empty  } else { "" }
    return "$ansiColor$filledPart$rst$script:dim$emptyPart$rst"
}

# Joins non-empty segments with dim pipe separators.
function Join-StatusSegments([object[]]$segments) {
    $clean = New-Object System.Collections.Generic.List[string]
    foreach ($segment in $segments) {
        if ($null -eq $segment) { continue }
        $text = [string]$segment
        if (-not [string]::IsNullOrWhiteSpace($text)) { $clean.Add($text) }
    }
    return [string]::Join($segmentSeparator, $clean)
}

# ═════════════════════════════════════════════════════════════════════════════
# PAYLOAD EXTRACTION FUNCTIONS
# ═════════════════════════════════════════════════════════════════════════════

# Extracts cwd from payload, falling back to workspace.current_dir then Get-Location.
function Get-WorkspaceDisplayPath($payload) {
    $path = $null
    if ($payload -and $payload.cwd) { $path = [string]$payload.cwd }
    elseif ($payload -and $payload.workspace -and $payload.workspace.current_dir) {
        $path = [string]$payload.workspace.current_dir
    } else { $path = (Get-Location).Path }
    if ([string]::IsNullOrWhiteSpace($path)) { return $null }
    return ($path -replace '/', '\')
}

# Returns the preferred git command path for the workspace.
# Use workspace.current_dir when available so git caches stay stable across cwd changes inside a repo.
function Get-GitWorkspacePath($payload) {
    $path = $null
    if ($payload -and $payload.workspace -and $payload.workspace.current_dir) {
        $path = [string]$payload.workspace.current_dir
    } else {
        $path = Get-WorkspaceDisplayPath $payload
    }

    if ([string]::IsNullOrWhiteSpace($path)) { return $null }
    return ($path -replace '/', '\')
}

# Returns the local cache root used for small statusline state files.
function Get-StatuslineStateRoot() {
    $basePath = $env:LOCALAPPDATA
    if ([string]::IsNullOrWhiteSpace($basePath)) {
        $basePath = [System.IO.Path]::GetTempPath().TrimEnd('\')
    }
    return Join-Path $basePath 'copilot-cli-statusline'
}

# Returns a lowercase SHA-256 hex string for cache-key-safe filenames.
function Get-Sha256Hex([string]$text) {
    if ([string]::IsNullOrEmpty($text)) { return $null }
    $bytes = [System.Text.Encoding]::UTF8.GetBytes($text)
    $hashBytes = [System.Security.Cryptography.SHA256]::HashData($bytes)
    return ([System.BitConverter]::ToString($hashBytes)).Replace('-', '').ToLowerInvariant()
}

# Returns the repo-scoped marker base path used by background git refresh.
function Get-GitFetchMarkerBasePath([string]$workspacePath) {
    if ([string]::IsNullOrWhiteSpace($workspacePath)) { return $null }

    $cacheKey = Get-Sha256Hex $workspacePath.ToLowerInvariant()
    if ([string]::IsNullOrWhiteSpace($cacheKey)) { return $null }

    return Join-Path (Join-Path (Get-StatuslineStateRoot) 'git-fetch') $cacheKey
}

# Returns the age of a marker file in seconds, or $null when it does not exist.
function Get-FileAgeSeconds([string]$path) {
    if ([string]::IsNullOrWhiteSpace($path)) { return $null }
    if (-not (Test-Path -LiteralPath $path)) { return $null }

    try {
        $item = Get-Item -LiteralPath $path -ErrorAction Stop
        return [double]([DateTimeOffset]::UtcNow - [DateTimeOffset]$item.LastWriteTimeUtc).TotalSeconds
    } catch {
        return $null
    }
}

# Starts a repo-scoped background fetch when tracking refs are stale.
# Rendering always uses local git data immediately and never waits on the network.
function Start-GitFetchRefreshInBackground($gitSnapshot) {
    if ($null -eq $gitSnapshot -or -not $gitSnapshot.IsGitRepo) { return }
    if ([string]::IsNullOrWhiteSpace($gitSnapshot.Upstream)) { return }
    if ($script:GitFetchRefreshSeconds -le 0) { return }

    $workspacePath = $gitSnapshot.WorkspacePath
    $markerBasePath = Get-GitFetchMarkerBasePath $workspacePath
    if ([string]::IsNullOrWhiteSpace($workspacePath) -or [string]::IsNullOrWhiteSpace($markerBasePath)) { return }

    $markerDirectory = Split-Path -Parent $markerBasePath
    if ([string]::IsNullOrWhiteSpace($markerDirectory)) { return }

    try {
        if (-not (Test-Path -LiteralPath $markerDirectory)) {
            New-Item -ItemType Directory -Path $markerDirectory -Force | Out-Null
        }
    } catch {
        return
    }

    $attemptPath = "$markerBasePath.attempt"
    $successPath = "$markerBasePath.success"
    $lockPath = "$markerBasePath.lock"

    $lockAgeSeconds = Get-FileAgeSeconds $lockPath
    if ($null -ne $lockAgeSeconds -and $lockAgeSeconds -lt $script:GitFetchLockTimeoutSeconds) { return }
    if ($null -ne $lockAgeSeconds) {
        try { Remove-Item -LiteralPath $lockPath -Force -ErrorAction Stop } catch {}
    }

    $attemptAgeSeconds = Get-FileAgeSeconds $attemptPath
    $successAgeSeconds = Get-FileAgeSeconds $successPath
    $attemptIsFresh = ($null -ne $attemptAgeSeconds -and $attemptAgeSeconds -lt $script:GitFetchRefreshSeconds)
    $successIsFresh = ($null -ne $successAgeSeconds -and $successAgeSeconds -lt $script:GitFetchRefreshSeconds)
    if ($attemptIsFresh -or $successIsFresh) { return }

    $timestamp = [DateTimeOffset]::UtcNow.ToString('o')
    try {
        Set-Content -Path $attemptPath -Value $timestamp -Encoding ascii
        Set-Content -Path $lockPath -Value $timestamp -Encoding ascii
    } catch {
        return
    }

    $escapedWorkspacePath = $workspacePath.Replace('"', '""')
    $escapedSuccessPath = $successPath.Replace('"', '""')
    $escapedLockPath = $lockPath.Replace('"', '""')
    $cmdCommand = "git -C ""$escapedWorkspacePath"" fetch --quiet --no-tags --prune 1>nul 2>nul && (copy /y nul ""$escapedSuccessPath"" >nul) & del /q ""$escapedLockPath"" >nul 2>nul"

    try {
        Start-Process -FilePath 'cmd.exe' -ArgumentList @('/d', '/c', $cmdCommand) -WindowStyle Hidden | Out-Null
    } catch {
        try { Remove-Item -LiteralPath $lockPath -Force -ErrorAction Stop } catch {}
    }
}

# Parses a git remote URL into host/owner/repo parts.
# Supports SSH and URL forms such as:
#   git@github.com:owner/repo.git
#   https://github.com/owner/repo.git
#   ssh://git@github.com/owner/repo.git
function ConvertFrom-GitRemoteUrl([string]$remoteUrl) {
    if ([string]::IsNullOrWhiteSpace($remoteUrl)) { return $null }
    $trimmed = $remoteUrl.Trim()

    $sshMatch = [regex]::Match($trimmed, '^(?:[^@]+@)?([^:]+):(.+?)(?:\.git)?/?$')
    if (-not $trimmed.Contains('://') -and $sshMatch.Success) {
        $pathSegments = $sshMatch.Groups[2].Value.Split('/', [System.StringSplitOptions]::RemoveEmptyEntries)
        if ($pathSegments.Length -lt 2) { return $null }

        $repo = $pathSegments[$pathSegments.Length - 1]
        $owner = [string]::Join('/', $pathSegments[0..($pathSegments.Length - 2)])
        if ([string]::IsNullOrWhiteSpace($owner) -or [string]::IsNullOrWhiteSpace($repo)) { return $null }

        return [PSCustomObject]@{
            Host      = $sshMatch.Groups[1].Value
            Owner     = $owner
            Repo      = $repo
            OwnerRepo = "$owner/$repo"
        }
    }

    $uri = $null
    if (-not [System.Uri]::TryCreate($trimmed, [System.UriKind]::Absolute, [ref]$uri)) { return $null }
    if ($uri.Scheme -notin @('http', 'https', 'ssh', 'git')) { return $null }

    $cleanPath = $uri.AbsolutePath.Trim('/').TrimEnd('/')
    if ($cleanPath.EndsWith('.git')) {
        $cleanPath = $cleanPath.Substring(0, $cleanPath.Length - 4)
    }

    $segments = $cleanPath.Split('/', [System.StringSplitOptions]::RemoveEmptyEntries)
    if ($segments.Length -lt 2) { return $null }

    $repo = $segments[$segments.Length - 1]
    $owner = [string]::Join('/', $segments[0..($segments.Length - 2)])
    if ([string]::IsNullOrWhiteSpace($owner) -or [string]::IsNullOrWhiteSpace($repo)) { return $null }

    return [PSCustomObject]@{
        Host      = $uri.Host
        Owner     = $owner
        Repo      = $repo
        OwnerRepo = "$owner/$repo"
    }
}

# Returns git remote metadata for the current workspace by reading origin.
# The status line hides git-derived segments when the directory is not a repo or origin is missing.
function Get-GitOriginRemoteData($payload) {
    $workspacePath = Get-GitWorkspacePath $payload
    if ([string]::IsNullOrWhiteSpace($workspacePath)) { return $null }

    try {
        $remoteUrl = (& git -C $workspacePath remote get-url origin 2>$null | Out-String).Trim()
        if ([string]::IsNullOrWhiteSpace($remoteUrl)) { return $null }
        return ConvertFrom-GitRemoteUrl $remoteUrl
    } catch {}

    return $null
}

# Builds a shared local git snapshot from one cheap status command.
# This is the preferred source for fast git-backed segments such as sync state because it
# provides branch, upstream, ahead/behind, and dirty-state information from one local call.
function Get-GitStatusSnapshot($payload) {
    $workspacePath = Get-GitWorkspacePath $payload
    if ([string]::IsNullOrWhiteSpace($workspacePath)) { return $null }

    $output = $null
    try {
        $output = (& git -C $workspacePath status --porcelain=2 --branch 2>$null | Out-String)
    } catch {
        $output = $null
    }

    if ([string]::IsNullOrWhiteSpace($output)) {
        return [PSCustomObject]@{
            WorkspacePath = $workspacePath
            IsGitRepo     = $false
            Branch        = $null
            Upstream      = $null
            Ahead         = $null
            Behind        = $null
            HasStaged     = $false
            HasUnstaged   = $false
            HasUntracked  = $false
            StagedCount   = 0
            UnstagedCount = 0
            UntrackedCount = 0
            ConflictCount = 0
            IsDirty       = $false
        }
    }

    $snapshot = [PSCustomObject]@{
        WorkspacePath = $workspacePath
        IsGitRepo     = $true
        Branch        = $null
        Upstream      = $null
        Ahead         = $null
        Behind        = $null
        HasStaged     = $false
        HasUnstaged   = $false
        HasUntracked  = $false
        StagedCount   = 0
        UnstagedCount = 0
        UntrackedCount = 0
        ConflictCount = 0
        IsDirty       = $false
    }

    foreach ($rawLine in ($output -split "`r?`n")) {
        $line = $rawLine.TrimEnd()
        if ([string]::IsNullOrWhiteSpace($line)) { continue }

        $branchHeadMatch = [regex]::Match($line, '^# branch\.head (.+)$')
        if ($branchHeadMatch.Success) {
            $snapshot.Branch = $branchHeadMatch.Groups[1].Value
            continue
        }

        $upstreamMatch = [regex]::Match($line, '^# branch\.upstream (.+)$')
        if ($upstreamMatch.Success) {
            $snapshot.Upstream = $upstreamMatch.Groups[1].Value
            continue
        }

        $aheadBehindMatch = [regex]::Match($line, '^# branch\.ab \+(\d+) -(\d+)$')
        if ($aheadBehindMatch.Success) {
            $snapshot.Ahead = [int]$aheadBehindMatch.Groups[1].Value
            $snapshot.Behind = [int]$aheadBehindMatch.Groups[2].Value
            continue
        }

        if ($line.StartsWith('? ')) {
            $snapshot.HasUntracked = $true
            $snapshot.UntrackedCount++
            $snapshot.IsDirty = $true
            continue
        }

        if ($line.StartsWith('u ')) {
            $snapshot.HasStaged = $true
            $snapshot.HasUnstaged = $true
            $snapshot.ConflictCount++
            $snapshot.IsDirty = $true
            continue
        }

        if ($line.StartsWith('1 ') -or $line.StartsWith('2 ')) {
            if ($line.Length -ge 4) {
                $indexStatus = $line.Substring(2, 1)
                $workTreeStatus = $line.Substring(3, 1)

                if ($indexStatus -ne '.') {
                    $snapshot.HasStaged = $true
                    $snapshot.StagedCount++
                }
                if ($workTreeStatus -ne '.') {
                    $snapshot.HasUnstaged = $true
                    $snapshot.UnstagedCount++
                }
                if ($snapshot.HasStaged -or $snapshot.HasUnstaged) { $snapshot.IsDirty = $true }
            }
        }
    }

    return $snapshot
}

# Returns text safe for a single status-line segment.
function ConvertTo-SafeStatusText([string]$value) {
    if ([string]::IsNullOrWhiteSpace($value)) { return $null }

    $text = $value.Normalize([System.Text.NormalizationForm]::FormKC)
    $text = [regex]::Replace($text, '[\p{C}\p{Zs}\p{Zl}\p{Zp}]+', ' ')
    $text = [regex]::Replace($text, '\s+', ' ').Trim()

    if ([string]::IsNullOrWhiteSpace($text)) { return $null }
    return $text
}

# Returns the human-readable session name from session_name.
function Get-SessionDisplayName($payload) {
    if ($payload -and $payload.session_name) {
        return ConvertTo-SafeStatusText ([string]$payload.session_name)
    }
    return $null
}

# Removes ANSI CSI SGR sequences before terminal-cell measurement.
function Remove-StatusLineAnsiSgr([string]$value) {
    try {
        if ($null -eq $value) { return $null }
        return [regex]::Replace($value, "`e\[[0-?]*[ -/]*m", '')
    } catch {
        return $null
    }
}

# Returns whether a Unicode code point is rendered as emoji for status-line width.
function Test-StatusLineEmojiCodePoint([int]$codePoint) {
    return (
        ($codePoint -eq 0x20E3) -or
        ($codePoint -ge 0x2600 -and $codePoint -le 0x27BF) -or
        ($codePoint -ge 0x1F000 -and $codePoint -le 0x1FAFF) -or
        ($codePoint -ge 0x1FC00 -and $codePoint -le 0x1FFFD)
    )
}

# Returns whether a Unicode code point is East Asian wide or full-width.
function Test-StatusLineWideCodePoint([int]$codePoint) {
    return (
        ($codePoint -ge 0x1100 -and $codePoint -le 0x115F) -or
        ($codePoint -eq 0x2329) -or
        ($codePoint -eq 0x232A) -or
        ($codePoint -ge 0x2E80 -and $codePoint -le 0xA4CF -and $codePoint -ne 0x303F) -or
        ($codePoint -ge 0xAC00 -and $codePoint -le 0xD7A3) -or
        ($codePoint -ge 0xF900 -and $codePoint -le 0xFAFF) -or
        ($codePoint -ge 0xFE10 -and $codePoint -le 0xFE19) -or
        ($codePoint -ge 0xFE30 -and $codePoint -le 0xFE6F) -or
        ($codePoint -ge 0xFF00 -and $codePoint -le 0xFF60) -or
        ($codePoint -ge 0xFFE0 -and $codePoint -le 0xFFE6) -or
        ($codePoint -ge 0x20000 -and $codePoint -le 0x2FFFD) -or
        ($codePoint -ge 0x30000 -and $codePoint -le 0x3FFFD)
    )
}

# Measures one StringInfo text element using the status-line terminal-cell policy.
function Get-StatusLineTextElementWidth([string]$textElement) {
    try {
        if ([string]::IsNullOrEmpty($textElement)) { return 0 }

        $width = 0
        $hasEmoji = $false
        for ($index = 0; $index -lt $textElement.Length; $index++) {
            $codePoint = [char]$textElement[$index]
            if ([char]::IsHighSurrogate($textElement[$index]) -and
                ($index + 1) -lt $textElement.Length -and
                [char]::IsLowSurrogate($textElement[$index + 1])) {
                $codePoint = [char]::ConvertToUtf32($textElement[$index], $textElement[$index + 1])
                $index++
            }

            if (Test-StatusLineEmojiCodePoint $codePoint) {
                $hasEmoji = $true
                continue
            }

            $category = if ($codePoint -le 0xFFFF) {
                [Globalization.CharUnicodeInfo]::GetUnicodeCategory([char]$codePoint)
            } else {
                [Globalization.UnicodeCategory]::Surrogate
            }
            if ($category -in @(
                [Globalization.UnicodeCategory]::Control,
                [Globalization.UnicodeCategory]::Format,
                [Globalization.UnicodeCategory]::NonSpacingMark,
                [Globalization.UnicodeCategory]::EnclosingMark,
                [Globalization.UnicodeCategory]::SpacingCombiningMark
            )) {
                continue
            }

            if (Test-StatusLineWideCodePoint $codePoint) { $width += 2 } else { $width++ }
        }

        if ($hasEmoji) { return 2 }
        return $width
    } catch {
        return $null
    }
}

# Measures visible terminal cells after stripping ANSI CSI SGR sequences.
function Get-StatusLineCellWidth([string]$value) {
    try {
        $text = Remove-StatusLineAnsiSgr $value
        if ($null -eq $text) { return $null }

        $starts = [Globalization.StringInfo]::ParseCombiningCharacters($text)
        $width = 0
        for ($index = 0; $index -lt $starts.Length; $index++) {
            $length = if (($index + 1) -lt $starts.Length) {
                $starts[$index + 1] - $starts[$index]
            } else {
                $text.Length - $starts[$index]
            }
            $elementWidth = Get-StatusLineTextElementWidth $text.Substring($starts[$index], $length)
            if ($null -eq $elementWidth) { return $null }
            $width += $elementWidth
        }
        return $width
    } catch {
        return $null
    }
}

# Applies the text-element fallback cap without treating it as a cell budget.
function Get-SessionNameFallback([string]$value) {
    try {
        if ([string]::IsNullOrEmpty($value)) { return $null }
        $starts = [Globalization.StringInfo]::ParseCombiningCharacters($value)
        if ($starts.Length -le $SessionNameMaxLength) { return $value }
        return $value.Substring(0, $starts[$SessionNameMaxLength - 1]) + '…'
    } catch {
        return $null
    }
}

# Fits a session name to a supplied terminal-cell budget without splitting text elements.
function Fit-SessionNameToWidth([string]$value, [object]$columnBudget) {
    try {
        if ([string]::IsNullOrEmpty($value)) { return $null }
        if ($null -eq $columnBudget) { return Get-SessionNameFallback $value }

        $budget = [int]$columnBudget
        if ($budget -le 0) { return $null }

        $width = Get-StatusLineCellWidth $value
        if ($null -eq $width) { return $null }
        if ($width -le $budget) { return $value }
        if ($budget -eq 1) { return '…' }

        $starts = [Globalization.StringInfo]::ParseCombiningCharacters($value)
        $prefixWidth = 0
        $end = 0
        for ($index = 0; $index -lt $starts.Length; $index++) {
            $start = $starts[$index]
            $length = if (($index + 1) -lt $starts.Length) { $starts[$index + 1] - $start } else { $value.Length - $start }
            $elementWidth = Get-StatusLineTextElementWidth $value.Substring($start, $length)
            if ($null -eq $elementWidth -or ($prefixWidth + $elementWidth) -gt ($budget - 1)) { break }
            $prefixWidth += $elementWidth
            $end = $start + $length
        }
        return $value.Substring(0, $end) + '…'
    } catch {
        return $null
    }
}

# Returns the current console width when it is positive and available.
function Get-StatusLineWindowWidth {
    try {
        $width = [Console]::WindowWidth
        if ($width -gt 0) { return $width }
    } catch {}
    return $null
}

# Returns sanitized model.display_name, falling back to model.id.
function Get-ModelDisplayName($payload) {
    if ($payload -and $payload.model) {
        if ($payload.model.display_name) {
            $displayName = ConvertTo-SafeStatusText ([string]$payload.model.display_name)
            if ($displayName) {
                $displayName = $displayName.Replace([string][char]0x00B7, ' ')
                $displayName = [regex]::Replace($displayName, '\s+', ' ').Trim()
                if ($displayName) { return $displayName }
            }
        }
        if ($payload.model.id) {
            $modelId = ConvertTo-SafeStatusText ([string]$payload.model.id)
            if ($modelId) { return $modelId }
        }
    }
    return $null
}

# Returns premium request count from cost.total_premium_requests.
function Get-TotalPremiumRequests($payload) {
    if ($payload -and $payload.cost) {
        $requests = ConvertTo-NullableInt $payload.cost.total_premium_requests
        if ($null -ne $requests) { return $requests }
    }
    return $null
}

# Returns formatted duration string from cost.total_api_duration_ms and cost.total_duration_ms.
function Get-TotalDurationDisplay($payload) {
    if ($payload -and $payload.cost) {
        $apiMs = ConvertTo-NullableInt $payload.cost.total_api_duration_ms
        $totalMs = ConvertTo-NullableInt $payload.cost.total_duration_ms

        $apiStr = if ($null -ne $apiMs) { Format-DurationFromMilliseconds $apiMs } else { $null }
        $totalStr = if ($null -ne $totalMs) { Format-DurationFromMilliseconds $totalMs } else { $null }
        $mode = [string]$script:DurationFallbackMode

        if ($apiStr -and $totalStr) {
            return "$dim" + "API" + "$rst " + "$cyan$apiStr$rst $dim" + "of" + "$rst $totalStr"
        }

        if ($mode -eq 'require-both') { return $null }
        if ($totalStr) { return $totalStr }
        if ($apiStr) { return "$dim" + "API" + "$rst " + "$cyan$apiStr$rst" }
    }
    return $null
}

# Builds the upstream sync segment from the local git snapshot.
# A green circle and "synced" label mean the local branch matches the local tracking ref and the working tree is clean.
# A dim circle means the branch is not in the fully synced/clean state.
# Status labels render in the default value color unless the repo is fully synced and clean.
function Get-GitSyncSegment($gitSnapshot) {
    if ($null -eq $gitSnapshot -or -not $gitSnapshot.IsGitRepo) { return $null }

    $dirty = $gitSnapshot.IsDirty
    $dirtyTextSuffix = if ($dirty) { ' dirty' } else { '' }

    if ([string]::IsNullOrWhiteSpace($gitSnapshot.Upstream)) {
        return "$dim⚪$rst no upstream$dirtyTextSuffix"
    }

    $ahead = if ($null -ne $gitSnapshot.Ahead) { [int]$gitSnapshot.Ahead } else { 0 }
    $behind = if ($null -ne $gitSnapshot.Behind) { [int]$gitSnapshot.Behind } else { 0 }

    # Fully synced and clean: green
    if ($ahead -eq 0 -and $behind -eq 0) {
        if (-not $dirty) {
            return "$green🟢 synced$rst"
        } else {
            # Synced but working tree has local edits: dim circle with default-color label.
            return "$dim⚪$rst synced dirty"
        }
    }

    if ($ahead -gt 0 -and $behind -gt 0) {
        return "$dim⚪$rst diverged $ahead/$behind$dirtyTextSuffix"
    }
    if ($ahead -gt 0) {
        return "$dim⚪$rst ahead $ahead$dirtyTextSuffix"
    }
    if ($behind -gt 0) {
        return "$dim⚪$rst behind $behind$dirtyTextSuffix"
    }

    return "$dim⚪$rst no upstream$dirtyTextSuffix"
}

# Builds a compact git detail segment: branch name plus local change counts when present.
function Get-GitDetailSegment($gitSnapshot) {
    if ($null -eq $gitSnapshot -or -not $gitSnapshot.IsGitRepo) { return $null }

    $parts = New-Object System.Collections.Generic.List[string]
    if (-not [string]::IsNullOrWhiteSpace($gitSnapshot.Branch) -and $gitSnapshot.Branch -ne '(unknown)') {
        $parts.Add([string]$gitSnapshot.Branch)
    }
    if ($gitSnapshot.ConflictCount -gt 0) {
        $parts.Add("$brightRed!$($gitSnapshot.ConflictCount)$rst")
    }
    if ($gitSnapshot.StagedCount -gt 0) {
        $parts.Add("$green+$($gitSnapshot.StagedCount)$rst")
    }
    if ($gitSnapshot.UnstagedCount -gt 0) {
        $parts.Add("$yellow~$($gitSnapshot.UnstagedCount)$rst")
    }
    if ($gitSnapshot.UntrackedCount -gt 0) {
        $parts.Add("$dim?$($gitSnapshot.UntrackedCount)$rst")
    }

    if ($parts.Count -eq 0) { return $null }
    return [string]::Join(' ', $parts)
}

# Builds context usage segment for line 1: colored/grey bars + "23% 400K".
function Get-ContextUsageSegment($payload) {
    if ($null -eq $payload -or $null -eq $payload.context_window) { return $null }

    $usedPct = ConvertTo-NullableInt $payload.context_window.used_percentage
    $windowSize = ConvertTo-NullableInt $payload.context_window.context_window_size
    if ($null -eq $usedPct -and $null -eq $windowSize) { return $null }

    $segments = New-Object System.Collections.Generic.List[string]
    if ($null -ne $usedPct) {
        $segments.Add((Get-Bar $usedPct (Get-UsageAnsiColor $usedPct)))
        $segments.Add((Format-PercentDisplay $usedPct))
    }
    if ($null -ne $windowSize) {
        $segments.Add((Format-CompactTokens $windowSize))
    }
    return [string]::Join(" ", $segments)
}

# Builds cumulative token segment for line 1: "in 2.3M out 29K cached 5K".
function Get-ContextSummary($payload) {
    if ($null -eq $payload -or $null -eq $payload.context_window) { return $null }

    $inputTokens = ConvertTo-NullableInt $payload.context_window.total_input_tokens
    $outputTokens = ConvertTo-NullableInt $payload.context_window.total_output_tokens
    if ($null -eq $inputTokens -and $null -eq $outputTokens) { return $null }

    $cacheRead = ConvertTo-NullableInt $payload.context_window.total_cache_read_tokens
    $cacheWrite = ConvertTo-NullableInt $payload.context_window.total_cache_write_tokens
    $cachedTokens = if ($null -ne $cacheRead -or $null -ne $cacheWrite) {
        ($cacheRead ?? 0) + ($cacheWrite ?? 0)
    } else { $null }

    $reasoningTokens = ConvertTo-NullableInt $payload.context_window.total_reasoning_tokens

    $segments = New-Object System.Collections.Generic.List[string]
    $in = Format-ColoredToken "in" $inputTokens
    if ($in) { $segments.Add($in) }
    $out = Format-ColoredToken "out" $outputTokens
    if ($out) { $segments.Add($out) }
    $cached = Format-ColoredToken "cached" $cachedTokens
    if ($cached) { $segments.Add($cached) }
    if ($null -ne $reasoningTokens -and $reasoningTokens -gt 0) {
        $reason = Format-ColoredToken "reason" $reasoningTokens
        if ($reason) { $segments.Add($reason) }
    }
    return [string]::Join(" ", $segments)
}

# Returns green "+N" bright red "-N" from cost.total_lines_added/removed (standard terminal colors).
function Get-LinesChangedStats($payload) {
    if ($null -eq $payload -or $null -eq $payload.cost) { return $null }

    $added = ConvertTo-NullableInt $payload.cost.total_lines_added
    $removed = ConvertTo-NullableInt $payload.cost.total_lines_removed
    if (($null -eq $added -and $null -eq $removed) -or ($added -eq 0 -and $removed -eq 0)) {
        return $null
    }

    $addedStr = if ($null -ne $added) { "$green+$added$rst" } else { "$green+0$rst" }
    $removedStr = if ($null -ne $removed) { "$brightRed-$removed$rst" } else { "$brightRed-0$rst" }
    return "$addedStr $removedStr"
}

# Resolves a GitHub token from supported env vars, plaintext Copilot config, or gh CLI.
function Get-GitHubAccessToken {
    if ($env:COPILOT_GITHUB_TOKEN) { return $env:COPILOT_GITHUB_TOKEN }
    if ($env:GH_TOKEN) { return $env:GH_TOKEN }
    if ($env:GITHUB_TOKEN) { return $env:GITHUB_TOKEN }

    $copilotCfgPath = Join-Path $env:USERPROFILE ".copilot\config.json"
    if (Test-Path $copilotCfgPath) {
        try {
            $copilotCfg = Get-Content $copilotCfgPath -Raw | ConvertFrom-Json

            if ($copilotCfg.last_logged_in_user -and $copilotCfg.copilot_tokens) {
                $key = "$($copilotCfg.last_logged_in_user.host):$($copilotCfg.last_logged_in_user.login)"
                if ($copilotCfg.copilot_tokens.PSObject.Properties.Name -contains $key) {
                    $token = $copilotCfg.copilot_tokens.$key
                    if ($token) { return $token }
                }
            }

            if ($copilotCfg.copilot_tokens) {
                foreach ($property in $copilotCfg.copilot_tokens.PSObject.Properties) {
                    if ($property.Value) { return $property.Value }
                }
            }
        } catch {}
    }

    try {
        $gh = Get-Command gh -ErrorAction Stop
        $token = (& $gh.Source auth token 2>$null | Out-String).Trim()
        if (-not [string]::IsNullOrWhiteSpace($token)) { return $token }
    } catch {}

    return $null
}

# Path to the on-disk quota cache file. Kept alongside the other statusline state.
function Get-QuotaCachePath {
    return (Join-Path (Get-StatuslineStateRoot) 'quota\quota.json')
}

# Path to the on-disk Copilot billing usage cache.
function Get-BillingUsageCachePath {
    return (Join-Path (Get-StatuslineStateRoot) 'billing\usage.json')
}

# Converts a JSON number or numeric string to a decimal without locale-dependent parsing.
function ConvertTo-NullableDecimal($value) {
    if ($null -eq $value) { return $null }
    $text = [System.Convert]::ToString($value, [System.Globalization.CultureInfo]::InvariantCulture)
    $number = [decimal]0
    if ([decimal]::TryParse(
            $text,
            [System.Globalization.NumberStyles]::Float,
            [System.Globalization.CultureInfo]::InvariantCulture,
            [ref]$number)) {
        return $number
    }
    return $null
}

# Sums netAmount for the current period. Missing or malformed usage data is unavailable,
# while a successful response with an empty usageItems array is a valid zero.
function ConvertFrom-CopilotBillingUsageResponse($response, $year, $month) {
    if ($null -eq $response) { return $null }
    $itemsProperty = $response.PSObject.Properties['usageItems']
    if ($null -eq $itemsProperty) { return $null }

    $total = [decimal]0
    foreach ($item in @($itemsProperty.Value)) {
        if ($null -eq $item) { return $null }
        $amountProperty = $item.PSObject.Properties['netAmount']
        if ($null -eq $amountProperty) { return $null }
        $amount = ConvertTo-NullableDecimal $amountProperty.Value
        if ($null -eq $amount) { return $null }
        $total += $amount
    }

    return [PSCustomObject]@{
        NetAmount = $total
        Year      = [int]$year
        Month     = [int]$month
    }
}

# Reads cached usage for the requested month and returns its age with the aggregate amount.
function Read-BillingUsageCache($year, $month) {
    $path = Get-BillingUsageCachePath
    if (-not (Test-Path -LiteralPath $path)) { return $null }
    try {
        $item = Get-Item -LiteralPath $path -ErrorAction Stop
        $obj = Get-Content -LiteralPath $path -Raw -ErrorAction Stop | ConvertFrom-Json -ErrorAction Stop
        if ($null -eq $obj -or $obj.Year -ne $year -or $obj.Month -ne $month) { return $null }

        $usageItemsProperty = $obj.PSObject.Properties['UsageItems']
        if ($null -eq $usageItemsProperty) { return $null }
        $cachedResponse = [PSCustomObject]@{ usageItems = $usageItemsProperty.Value }
        $usageData = ConvertFrom-CopilotBillingUsageResponse $cachedResponse $year $month
        if ($null -eq $usageData) { return $null }

        $age = [double]([DateTimeOffset]::UtcNow - [DateTimeOffset]$item.LastWriteTimeUtc).TotalSeconds
        return [PSCustomObject]@{
            NetAmount  = $usageData.NetAmount
            Year       = $usageData.Year
            Month      = $usageData.Month
            AgeSeconds = $age
        }
    } catch {
        return $null
    }
}

# Writes only the response usage items and billing period; tokens are never cached.
function Write-BillingUsageCache($response, $year, $month) {
    if ($null -eq $response -or $null -eq $response.PSObject.Properties['usageItems']) { return }
    $path = Get-BillingUsageCachePath
    try {
        $directory = Split-Path -Parent $path
        if (-not (Test-Path -LiteralPath $directory)) {
            New-Item -ItemType Directory -Path $directory -Force | Out-Null
        }
        $payload = [PSCustomObject]@{
            Year       = [int]$year
            Month      = [int]$month
            UsageItems = @($response.usageItems)
        } | ConvertTo-Json -Depth 10 -Compress
        Set-Content -LiteralPath $path -Value $payload -Encoding ascii -ErrorAction Stop
    } catch {}
}

# Reads the cached quota data from disk. Returns a PSCustomObject with an extra
# AgeSeconds field, or $null when the cache is missing or unreadable.
function Read-QuotaCache {
    $path = Get-QuotaCachePath
    if (-not (Test-Path -LiteralPath $path)) { return $null }
    try {
        $item = Get-Item -LiteralPath $path -ErrorAction Stop
        $raw  = Get-Content -LiteralPath $path -Raw -ErrorAction Stop
        $obj  = $raw | ConvertFrom-Json -ErrorAction Stop
        if ($null -eq $obj) { return $null }
        $age = [double]([DateTimeOffset]::UtcNow - [DateTimeOffset]$item.LastWriteTimeUtc).TotalSeconds
        return [PSCustomObject]@{
            UsedPct      = $obj.UsedPct
            UsedRequests = $obj.UsedRequests
            Entitlement  = $obj.Entitlement
            AgeSeconds   = $age
        }
    } catch {
        return $null
    }
}

# Writes quota data to the on-disk cache. Failures are silent — caching is best effort.
function Write-QuotaCache($quotaData) {
    if ($null -eq $quotaData) { return }
    $path = Get-QuotaCachePath
    try {
        $directory = Split-Path -Parent $path
        if (-not (Test-Path -LiteralPath $directory)) {
            New-Item -ItemType Directory -Path $directory -Force | Out-Null
        }
        $payload = [PSCustomObject]@{
            UsedPct      = $quotaData.UsedPct
            UsedRequests = $quotaData.UsedRequests
            Entitlement  = $quotaData.Entitlement
        } | ConvertTo-Json -Compress
        Set-Content -LiteralPath $path -Value $payload -Encoding ascii -ErrorAction Stop
    } catch {}
}

# Hits the Copilot quota API once and returns a PSCustomObject with:
#   UsedPct      - monthly premium quota consumed as a percentage
#   UsedRequests - monthly premium requests used (derived from entitlement + remaining %)
#   Entitlement  - monthly premium request budget
# Returns $null when the token is unavailable or the API call fails.
function Invoke-CopilotQuotaApi {
    $token = Get-GitHubAccessToken
    if (-not $token) { return $null }

    try {
        $response = Invoke-RestMethod -Uri "https://api.github.com/copilot_internal/user" `
            -Headers @{ "Authorization" = "Bearer $token"; "Accept" = "application/json" } `
            -TimeoutSec $script:QuotaApiTimeoutSeconds -ErrorAction Stop

        $snap = $response.quota_snapshots.premium_interactions
        # Guard: missing or non-numeric percent_remaining must not silently produce UsedPct=100.
        if ($null -eq $snap -or $null -eq $snap.percent_remaining) { return $null }

        $percentRemaining = [double]$snap.percent_remaining
        $usedPct          = [math]::Round(100 - $percentRemaining, 1)
        $entitlement = if ($null -ne $snap.entitlement -and [double]$snap.entitlement -gt 0) {
            [int]$snap.entitlement
        } else { $null }
        $usedRequests = if ($null -ne $entitlement) {
            [int][math]::Round($entitlement * (100.0 - $percentRemaining) / 100.0, [System.MidpointRounding]::AwayFromZero)
        } else { $null }

        return [PSCustomObject]@{
            UsedPct      = $usedPct
            UsedRequests = $usedRequests
            Entitlement  = $entitlement
        }
    } catch {}

    return $null
}

# Returns quota data, preferring the on-disk cache when it is fresh.
# - Fresh cache (age < $QuotaCacheSeconds): returned immediately, no network call.
# - Stale or missing cache: fetches from the API; on failure, falls back to a stale cache.
# This keeps rendering fast and keeps working when the network or API is unreachable.
function Get-CopilotQuotaData {
    $cached = Read-QuotaCache
    if ($null -ne $cached -and $cached.AgeSeconds -lt $script:QuotaCacheSeconds) {
        return $cached
    }

    $fresh = Invoke-CopilotQuotaApi
    if ($null -ne $fresh) {
        Write-QuotaCache $fresh
        return $fresh
    }

    # API failed: fall back to stale cache if we have one.
    return $cached
}

# Fetches this account's personal Copilot AI-credit usage for the current month.
# Returns $null when credentials, authorization, or the API response is unavailable.
function Invoke-CopilotBillingUsageApi($year, $month) {
    $token = Get-GitHubAccessToken
    if (-not $token) { return $null }

    $headers = @{
        "Authorization"        = "Bearer $token"
        "Accept"               = "application/vnd.github+json"
        "X-GitHub-Api-Version" = "2026-03-10"
    }
    try {
        $user = Invoke-RestMethod -Uri "https://api.github.com/user" `
            -Headers $headers -TimeoutSec $script:QuotaApiTimeoutSeconds -ErrorAction Stop
        if ([string]::IsNullOrWhiteSpace([string]$user.login)) { return $null }
        $username = [uri]::EscapeDataString([string]$user.login)
        $uri = "https://api.github.com/users/$username/settings/billing/ai_credit/usage?year=$year&month=$month"
        $response = Invoke-RestMethod -Uri $uri `
            -Headers $headers -TimeoutSec $script:QuotaApiTimeoutSeconds -ErrorAction Stop
        $usageData = ConvertFrom-CopilotBillingUsageResponse $response $year $month
        if ($null -eq $usageData) { return $null }
        return [PSCustomObject]@{
            NetAmount  = $usageData.NetAmount
            Year       = $usageData.Year
            Month      = $usageData.Month
            UsageItems = @($response.usageItems)
        }
    } catch {
        return $null
    }
}

# Uses fresh cached usage when possible; on refresh failure, keeps a stale value for the month.
function Get-CopilotBillingUsageData {
    $now = [DateTimeOffset]::Now
    $cached = Read-BillingUsageCache $now.Year $now.Month
    if ($null -ne $cached -and $cached.AgeSeconds -lt $script:QuotaCacheSeconds) {
        return $cached
    }

    $fresh = Invoke-CopilotBillingUsageApi $now.Year $now.Month
    if ($null -ne $fresh) {
        Write-BillingUsageCache $fresh $now.Year $now.Month
        return $fresh
    }

    return $cached
}

# Builds the month-to-date personal AI-credit spend segment, without repeating credits.
function Get-BillingUsageSegment($billingUsageData) {
    if ($null -eq $billingUsageData -or $null -eq $billingUsageData.NetAmount) { return $null }

    $amount = [decimal]::Round(
        [decimal]$billingUsageData.NetAmount,
        2,
        [System.MidpointRounding]::AwayFromZero)
    if ($amount -eq [decimal]::Truncate($amount)) {
        $amountText = $amount.ToString('0', [System.Globalization.CultureInfo]::InvariantCulture)
    } else {
        $amountText = $amount.ToString('0.00', [System.Globalization.CultureInfo]::InvariantCulture)
    }
    return ('$' + $amountText + ' MTD')
}

# Builds the monthly premium requests segment: "123 of 1500".
# The value is account-level monthly usage from the live quota API, not the session payload.
# Falls back to "? of ?" when quota data is unavailable or incomplete.
function Get-MonthlyPremiumRequestsSegment($quotaData) {
    if ($null -eq $quotaData -or $null -eq $quotaData.UsedRequests -or $null -eq $quotaData.Entitlement) {
        return "? of ?"
    }
    return "$($quotaData.UsedRequests) of $($quotaData.Entitlement)"
}

# Builds the combined premium requests segment: "2/338 of 1500 credits".
# Left side = this session's premium requests from Copilot CLI payload.
# Middle = account-wide monthly used premium requests from the live quota API.
# "of" value = monthly premium request budget from the live quota API.
# Slash separators use the same dim color as token labels such as "in" and "out".
function Get-PremiumRequestsSegment($payload, $quotaData) {
    $sessionRequests = Get-TotalPremiumRequests $payload
    $monthUsed = if ($quotaData) { $quotaData.UsedRequests } else { $null }
    $entitlement = if ($quotaData) { $quotaData.Entitlement } else { $null }

    if ($null -eq $sessionRequests -and $null -eq $monthUsed -and $null -eq $entitlement) {
        return $null
    }

    $slash = "$dim/$rst"
    $sessionText = if ($null -ne $sessionRequests) { "$sessionRequests" } else { "?" }
    $monthUsedText = if ($null -ne $monthUsed) { "$monthUsed" } else { "?" }
    $entitlementText = if ($null -ne $entitlement) { "$entitlement" } else { "?" }
    return "$sessionText$slash$monthUsedText of $entitlementText credits"
}

# Builds the quota pace segment using a month-length calendar overlay.
#
# Bar layout (left→right, always exactly daysInMonth bars):
#   [grey-solid × todayIndex] [green-solid × pastGreenBars]
#   [pace-colored dark shade × 1 (today)] [red-hatched × futureRedBars] [grey-light × remaining]
#
# Pace is computed in fractional days, time-of-day aware. Rounding uses AwayFromZero
# so a deviation rounds to a visible bar only when it reaches 0.5 days of spillover.
# "Spillover" is the deviation that extends beyond today into past/future bar slots.
#
# Parameters:
#   $quotaData — [PSCustomObject]@{ UsedPct; UsedRequests; Entitlement } or $null (API unavailable)
function Get-QuotaPaceSegment($quotaData) {
    $now         = Get-Date
    $daysInMonth = [DateTime]::DaysInMonth($now.Year, $now.Month)
    $todayIndex  = $now.Day - 1                        # count of bar slots before today (0-based)
    $todayFrac   = $now.TimeOfDay.TotalHours / 24.0    # 0.0 at midnight → ~1.0 at day end
    $futureCount = $daysInMonth - $now.Day             # count of bar slots after today

    $usedPct     = if ($quotaData) { $quotaData.UsedPct }     else { $null }
    $entitlement = if ($quotaData) { $quotaData.Entitlement } else { $null }

    # ── No data: show a dim calendar with dark-shade today and light future ──
    if ($null -eq $usedPct) {
        $cal = "$dim$($filledChar * $todayIndex)$darkShadeChar$($hatchedChar * $futureCount)$rst"
        return "$cal $dim$($now.Day)/$daysInMonth$rst"
    }

    # Fractional elapsed days since month start (includes partial current day).
    $elapsedFraction = $todayIndex + $todayFrac
    $monthPct        = $elapsedFraction / $daysInMonth * 100.0
    $diff            = [double]$usedPct - $monthPct          # positive = ahead, negative = behind
    $daysDelta       = $daysInMonth * [math]::Abs($diff) / 100.0

    # ── Exceeded: 100%+ quota consumed ───────────────────────────────────────
    if ($usedPct -ge 100) {
        $cal = "$dim$($filledChar * $todayIndex)$rst$red$darkShadeChar$($hatchedChar * $futureCount)$rst"
        return "$cal ${red}🔴 quota exceeded$rst"
    }

    # Premium-request delta for this pace deviation (0 when entitlement is unknown).
    # The pace label color is driven by this number, not by daysDelta:
    #   pReq == 0  → neutral "on pace"
    #   pReq  > 0  → green (behind) or red (ahead), even when the deviation is
    #                too small to spill into past/future bar slots.
    $pReq = if ($null -ne $entitlement) {
        [int][math]::Round($daysDelta / $daysInMonth * $entitlement, [System.MidpointRounding]::AwayFromZero)
    } else { 0 }

    # ── On pace: zero credits delta (also the case when we have no entitlement
    #    and the deviation rounds to nothing meaningful).
    if ($pReq -eq 0) {
        $cal = "$dim$($filledChar * $todayIndex)$rst$white$darkShadeChar$rst$dim$($hatchedChar * $futureCount)$rst"
        return "$cal $white$onPaceText$rst"
    }

    $pReqHint = " ($pReq credits)"

    # ── Ahead (over pace, bad): today absorbs the remaining fraction of the day;
    #    any excess spills into future slots as red hatched bars.
    if ($diff -gt 0) {
        $spillover     = $daysDelta - (1.0 - $todayFrac)
        $barCount      = [int][math]::Round($spillover, [System.MidpointRounding]::AwayFromZero)
        $futureRedBars = if ($barCount -gt 0) { [math]::Min($barCount, $futureCount) } else { 0 }

        $cal = "$dim$($filledChar * $todayIndex)$rst$red$darkShadeChar$($hatchedChar * $futureRedBars)$rst$dim$($hatchedChar * ($futureCount - $futureRedBars))$rst"
        return "$cal $red$('{0:0.0}' -f $daysDelta)d $aheadText$pReqHint$rst"
    }

    # ── Behind (under pace, good): today absorbs the elapsed fraction;
    #    any excess spills back into past slots as green solid bars.
    if ($diff -lt 0) {
        $spillover     = $daysDelta - $todayFrac
        $barCount      = [int][math]::Round($spillover, [System.MidpointRounding]::AwayFromZero)
        $pastGreenBars = if ($barCount -gt 0) { [math]::Min($barCount, $todayIndex) } else { 0 }

        $cal = "$dim$($filledChar * ($todayIndex - $pastGreenBars))$rst$green$($filledChar * $pastGreenBars)$darkShadeChar$rst$dim$($hatchedChar * $futureCount)$rst"
        return "$cal $green$('{0:0.0}' -f $daysDelta)d $behindText$pReqHint$rst"
    }

    # Defensive fallback: pReq > 0 but diff is exactly 0 (rounding edge case).
    $cal = "$dim$($filledChar * $todayIndex)$rst$white$darkShadeChar$rst$dim$($hatchedChar * $futureCount)$rst"
    return "$cal $white$onPaceText$rst"
}

# ═════════════════════════════════════════════════════════════════════════════
# MAIN EXECUTION
# ═════════════════════════════════════════════════════════════════════════════

# Read and log the raw stdin payload. Every step here is wrapped defensively —
# a status line is only useful if it never crashes the host terminal.
$rawStdin = $null
try { $rawStdin = Get-OptionalStdin } catch { $rawStdin = $null }
try { Write-StdinLog $rawStdin } catch {}
$contextPayload = $null
try { $contextPayload = ConvertFrom-JsonObjectOrNull $rawStdin } catch { $contextPayload = $null }

# ─── Build a fast lookup of layout segments (O(1) membership tests) ──────────
# Using a HashSet avoids repeated O(n) -contains scans when deciding whether to
# run the quota API call or the git snapshot.
$layoutLookup = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
foreach ($name in $Line1Layout) { if ($name) { [void]$layoutLookup.Add([string]$name) } }
foreach ($name in $Line2Layout) { if ($name) { [void]$layoutLookup.Add([string]$name) } }
foreach ($name in $Line3Layout) { if ($name) { [void]$layoutLookup.Add([string]$name) } }

# ─── Fetch quota data once (skipped if quota-based segments are not in any layout) ─
# Quota-based segments can still render even when stdin is minimal or missing because they
# come from the live Copilot quota API rather than the session payload.
$quotaData = $null
if ($layoutLookup.Contains('quota') -or
    $layoutLookup.Contains('premium_requests') -or
    $layoutLookup.Contains('premium_requests_month')) {
    try { $quotaData = Get-CopilotQuotaData } catch { $quotaData = $null }
}

$billingUsageData = $null
if ($layoutLookup.Contains('billing_usage')) {
    try { $billingUsageData = Get-CopilotBillingUsageData } catch { $billingUsageData = $null }
}

# ─── Fetch local git data once (skipped if git-based segments are not in any layout) ──
$gitSnapshot = $null
if ($layoutLookup.Contains('git_sync') -or
    $layoutLookup.Contains('git_detail') -or
    $layoutLookup.Contains('repo_name')) {
    try { $gitSnapshot = Get-GitStatusSnapshot $contextPayload } catch { $gitSnapshot = $null }
}

if ($layoutLookup.Contains('git_sync') -and $gitSnapshot) {
    try { Start-GitFetchRefreshInBackground $gitSnapshot } catch {}
}

$gitRemoteData = $null
if ($layoutLookup.Contains('repo_name') -and $gitSnapshot -and $gitSnapshot.IsGitRepo) {
    try { $gitRemoteData = Get-GitOriginRemoteData $contextPayload } catch { $gitRemoteData = $null }
}

# ─── Segment resolver ────────────────────────────────────────────────────────
# Returns the rendered string for a named segment, or $null if unavailable.
# Any exception inside a segment builder is swallowed and reported as $null so
# that a single bad segment can never break the whole status line.
function Resolve-Segment([string]$name) {
    try {
        switch ($name) {
            'model' {
                $d = Get-ModelDisplayName $contextPayload
                if ($d) { return "$cyan$d$rst" } else { return $null }
            }
            'context_bar'            { return Get-ContextUsageSegment $contextPayload }
            'last_call_tokens'       { return Get-LastCallTokensSegment $contextPayload }
            'tokens'                 { return Get-ContextSummary $contextPayload }
            'duration'               { return Get-TotalDurationDisplay $contextPayload }
            'premium_requests'       { return Get-PremiumRequestsSegment $contextPayload $quotaData }
            'premium_requests_month' { return Get-MonthlyPremiumRequestsSegment $quotaData }
            'billing_usage'          { return Get-BillingUsageSegment $billingUsageData }
            'quota'                  { return Get-QuotaPaceSegment $quotaData }
            'path'                   { return Get-WorkspaceDisplayPath $contextPayload }
            'session_name'           { return Get-SessionDisplayName $contextPayload }
            'repo_name' {
                if ($gitRemoteData) { return $gitRemoteData.OwnerRepo }
                return $null
            }
            'git_sync'               { return Get-GitSyncSegment $gitSnapshot }
            'git_detail'             { return Get-GitDetailSegment $gitSnapshot }
            'lines_changed'          { return Get-LinesChangedStats $contextPayload }
            default                  { return $null }
        }
    } catch {
        # Never let a failing segment bring down the status line.
        return $null
    }
}

# ─── Build and output each line ──────────────────────────────────────────────
# Use plain foreach loops (faster than ForEach-Object pipeline) and guard every
# per-segment call so one broken segment cannot take out an entire line.
function Build-StatusLine([object[]]$layout) {
    $segments = New-Object System.Collections.Generic.List[string]
    $sessionNameIndex = -1
    foreach ($name in $layout) {
        if ([string]::IsNullOrWhiteSpace($name)) { continue }
        $value = $null
        try { $value = Resolve-Segment ([string]$name) } catch { $value = $null }
        if ($null -ne $value -and -not [string]::IsNullOrWhiteSpace([string]$value)) {
            if ($name -eq 'session_name') { $sessionNameIndex = $segments.Count }
            $segments.Add([string]$value)
        }
    }

    if ($sessionNameIndex -ge 0) {
        try {
            $fixedWidth = 0
            for ($index = 0; $index -lt $segments.Count; $index++) {
                if ($index -eq $sessionNameIndex) { continue }
                $segmentWidth = Get-StatusLineCellWidth $segments[$index]
                if ($null -eq $segmentWidth) { return Join-StatusSegments $segments.ToArray() }
                $fixedWidth += $segmentWidth
            }

            if ($segments.Count -gt 1) {
                $separatorWidth = Get-StatusLineCellWidth $segmentSeparator
                if ($null -eq $separatorWidth) { return Join-StatusSegments $segments.ToArray() }
                $fixedWidth += $separatorWidth * ($segments.Count - 1)
            }

            $windowWidth = Get-StatusLineWindowWidth
            $budget = if ($null -ne $windowWidth) { $windowWidth - $fixedWidth } else { $null }
            $fittedName = Fit-SessionNameToWidth $segments[$sessionNameIndex] $budget
            if ($fittedName) {
                $segments[$sessionNameIndex] = $fittedName
            } else {
                $segments.RemoveAt($sessionNameIndex)
            }
        } catch {}
    }

    try { return Join-StatusSegments $segments.ToArray() } catch { return $null }
}

$line1 = Build-StatusLine $Line1Layout
$line2 = Build-StatusLine $Line2Layout
$line3 = Build-StatusLine $Line3Layout

if (-not [string]::IsNullOrWhiteSpace($line1)) { try { Write-Output $line1 } catch {} }
if (-not [string]::IsNullOrWhiteSpace($line2)) { try { Write-Output $line2 } catch {} }
if (-not [string]::IsNullOrWhiteSpace($line3)) { try { Write-Output $line3 } catch {} }

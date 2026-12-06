# Copilot CLI Status Line

A Windows PowerShell status line for [GitHub Copilot CLI](https://docs.github.com/en/copilot/github-copilot-in-the-cli). It keeps the most useful session details visible in your terminal — all the things you'd otherwise have to guess at or calculate yourself:

- which **model** is active
- how full the **context window** is right now
- how many **tokens** the last call used, and the running totals
- how long your Copilot **API time** and session have been
- how many **AI credits** you've used this session and this month
- whether you are **ahead of or behind** your monthly quota pace
- your current **folder**, Copilot **session name**, **git repo**, **sync state**, and **branch details**
- how many **lines** Copilot has added and removed this session

The script reads a small JSON payload that Copilot CLI pipes in on every refresh, optionally calls the Copilot quota API for monthly numbers, and prints up to three colored lines. No third-party PowerShell modules are required.

![Windows](https://img.shields.io/badge/platform-Windows-blue)
![PowerShell 7+](https://img.shields.io/badge/PowerShell-7%2B-5391FE)
![License: MIT](https://img.shields.io/badge/License-MIT-yellow.svg)

<img width="1915" height="120" alt="Status line screenshot" src="./assets/readme-statusline.png" />

## Reliability

This is a status-line script — it must never break your terminal. The script is built so that:

- Every risky step (stdin read, JSON parse, quota API, git commands, individual segment builders) is wrapped in its own error handler.
- If one segment fails for any reason, only that segment is hidden; all the other segments still render.
- Non-terminating errors and warnings are silenced, so nothing leaks to stderr.
- If the whole payload is missing, invalid, or not JSON at all, the script still produces what it can from the quota API and local git state.
- Quota API responses are cached on disk, so a slow or unreachable API does not slow down rendering. If the API is down, the script falls back to the last known value and retries at most once per cache interval.

## Quick Start

### Requirements

- **Windows**
- **[PowerShell 7+](https://github.com/PowerShell/PowerShell/releases)** (`pwsh.exe`)
- **GitHub Copilot CLI** with the `STATUS_LINE` experimental flag enabled
- A terminal that supports ANSI color and Unicode block characters

### 1. Clone or copy the files

```bash
git clone https://github.com/avatorl/copilot-cli-statusline.git
```

You only need these two files at runtime:

```text
C:\Users\alex\.copilot\statusline\
├── statusline.ps1
└── statusline.cmd
```

### 2. Check `statusline.cmd`

The wrapper starts PowerShell and loads `statusline.ps1` from the same folder:

```cmd
@echo off
REM Adjust the path below if PowerShell 7 is installed elsewhere.
"C:\Program Files\PowerShell\7\pwsh.exe" -NoProfile -File "%~dp0statusline.ps1"
```

### 3. Configure Copilot CLI

Edit `~/.copilot/config.json`:

```jsonc
{
  "experimental": true,
  "experimental_flags": ["STATUS_LINE"],
  "statusLine": {
    "type": "command",
    "command": "C:\\Users\\alex\\.copilot\\statusline\\statusline.cmd"
  }
}
```

Use an absolute path and escape backslashes in JSON.

### 4. Restart Copilot CLI

Start a new Copilot CLI session. The status line should appear automatically.

## What the Default Status Line Shows

The script can render up to **three configurable lines**. By default it uses all three.

Typical layout using segment names:

```text
Line 1: model | context_bar | last_call_tokens | tokens | duration
Line 2: path | lines_changed | session_name | repo_name | git_sync | git_detail
Line 3: premium_requests | quota | overage
```

Rendered example with quota data available:

```text
gpt-5.4 (high) | [context bar] 22% 400K | last in 42K out 3K | in 1.7M out 27K cached 97K | API 12m of 54m
D:\GITHUB\my-project | +100 -50 | Fix quota bar math | avatorl/copilot-cli-statusline | 🟢 synced | main +1 ~2 ?3
Credits: session 67 | MTD 1667/7000 (24%) left 5333 | [quota calendar] 3.2d behind (160 credits) | overage ▉▉▉▉▉▉▉▉▉▉ 0/500 (0%)
```

Rendered example when quota lookup is unavailable:

```text
gpt-5.4 (high) | [context bar] 22% 400K | last in 42K out 3K | in 1.7M out 27K cached 97K | API 12m of 54m
D:\GITHUB\my-project | +100 -50 | Fix quota bar math | avatorl/copilot-cli-statusline | 🟢 synced | main
Credits: session 67 | MTD ?/? | [quota calendar] 15/30
```

**Note:** bracketed labels such as `[context bar]` and `[quota calendar]` are readable stand-ins for the real Unicode/ANSI chart output used by the script.

### Line 1: session overview

| Segment | Meaning | Notes |
|---------|---------|-------|
| **Model** | The active model | Rendered in cyan; hidden/control separators in the display name are normalized to plain spaces |
| **Context usage** | How full the current context window is | Shows a 10-cell bar, rounded percent, and window size |
| **Last-call tokens** | Input/output tokens for the most recent request | Hidden until the payload includes last-call counts |
| **Tokens** | Total input, output, and cached tokens so far | `cached` = cache reads + cache writes |
| **Duration** | API time and total session duration (e.g. `API 12m of 54m`) | Fallback behavior for API-only or total-only values is configurable |

### Line 2: workspace overview

| Segment | Meaning | Notes |
|---------|---------|-------|
| **Path** | Current working folder | Uses `cwd`, then `workspace.current_dir`, then `Get-Location` |
| **Lines changed** | Added and removed lines in this session | Green `+N`, bright red `-N` |
| **Session name** | Copilot's human-readable session title | Normalized as safe single-line status text, then fitted to the terminal columns left after the other line-two segments and their separators. When needed, it ends with `…` without splitting Unicode text elements. CJK/emoji elements use two cells and combining marks use zero. `$SessionNameMaxLength` (50 text elements) is used only when terminal width is unavailable. |
| **Repo name** | Git remote path from `origin` | Shows `owner/repo`; hidden when the folder is not a git repo or `origin` is missing |
| **Git sync** | Whether the current branch matches its local tracking ref and whether the working tree is dirty | Rendered as its own segment using the same `|` separator as the rest of the line; a green `🟢 synced` means fully synced and clean, while a dim `⚪` plus `synced dirty`, `ahead N`, `behind N`, `diverged A/B`, or `no upstream` means the repo is not in the fully synced/clean state. Status labels use the normal value text color so they match adjacent values such as `repo_name`, except for the fully synced/clean state where `synced` is also green. Hidden outside git repos. Tracking refs refresh in the background when stale, so the status line does not pause on network calls |
| **Git detail** | Current branch plus local change counts | Shows branch name and any conflict/staged/unstaged/untracked counts, for example `main !1 +1 ~2 ?3` where `!` = conflicts, `+` = staged, `~` = unstaged, and `?` = untracked |

### Line 3: quota overview

| Segment | Meaning | Notes |
|---------|---------|-------|
| **Credits** | `Credits: session N \| MTD used/limit (N%) left N` | Session AI credits (`ai_used`, rounded), monthly `credits_used`, `entitlement`, and remaining quota |
| **Quota pace** | Whether you are under, on, or over monthly quota pace | Uses a compact month-shaped calendar |
| **Overage** | `overage [bar] used/limit (N%)` | Ten solid `▉` cells, colored by percentage used, with unused cells in dark grey; shown when overage is permitted |

## Understanding Credit Numbers

- `Credits: session 67 | MTD 1667/7000 (24%)` means **67 credits in this session**, **1667 used this month**, and **7000 available for the month (24%)**
- The **session** number comes from Copilot CLI's `ai_used` payload field (rounded to an integer)
- The **MTD** numbers come from the live GitHub Copilot quota API (`credits_used` and `entitlement`)

Examples:

- `Credits: session 67 | MTD 1667/7000 (24%)` — all values are available
- `Credits: session 67 | MTD ?/?` — session count is available, monthly quota lookup failed
- `Credits: session ? | MTD 1667/7000 (24%)` — session payload does not include the session count yet, but quota lookup succeeded

## Understanding the Quota Pace Bar

The quota segment compares **how much of the month has passed** with **how much of your credit quota you have used**.

- **behind** = under quota pace (**good**)
- **on pace** = close to target
- **ahead** = over quota pace (**bad**)

Legend:

| Symbol | Meaning |
|--------|---------|
| Light grey `▉` | Past day outside the pace deviation |
| Green `◆` / `▉` | Today (`◆`) and earlier days (`▉`) behind pace |
| Red `◆` / `▉` | Today (`◆`) and future days (`▉`) ahead of pace |
| Light grey `◆` | Today when on pace (dark grey `◆` when quota data is unavailable) |
| Dark grey `▉` | Future day outside the pace deviation |
| `🔴 quota exceeded` | Monthly quota is at or above 100% |

If the quota API returns a monthly entitlement, the pace label also includes an estimated credit hint such as `(381 credits)`.

- For **behind**, that hint is how many credits you are still under pace by
- For **ahead**, that hint is how many credits you are over pace by
- The label color is driven by the **credits delta**, not by how many calendar days you are off:
  - **green** `behind` whenever the delta is at least 1 credit under pace, even if it is only a fraction of a day
  - **red** `ahead` whenever the delta is at least 1 credit over pace, even if it is only a fraction of a day
  - **white** `on pace` is reserved for the exact case where the delta rounds to **0 credits** — no number is shown then

If quota lookup is unavailable, the script falls back to a dim `day/month` indicator after the calendar.

## Customizing the Layout

At the top of `statusline.ps1`, edit these arrays:

```powershell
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
    'quota'
    'overage'
)
```

You can also tune background git refresh, quota caching, and overage colors near the top of the script:

```powershell
$GitFetchRefreshSeconds = 300
$GitFetchLockTimeoutSeconds = 600
$QuotaCacheSeconds = 120
$QuotaApiTimeoutSeconds = 4
$DurationFallbackMode = 'show-available'
$SessionNameMaxLength = 50
$OverageWarningPercent = 75
$OverageCriticalPercent = 90
```

- `GitFetchRefreshSeconds` = how often `git_sync` may refresh tracking refs for a repo
- `GitFetchLockTimeoutSeconds` = when to treat an old background-fetch lock as stale
- `QuotaCacheSeconds` = how long the on-disk quota cache stays fresh; within this window the script does not call the quota API at all. Live calls, including failed ones, are also attempted at most once per this interval
- `QuotaApiTimeoutSeconds` = request timeout for the live quota API call; on failure the script falls back to the cached value when available
- `DurationFallbackMode` = `show-available` to show API-only or total-only values, or `require-both` to hide `duration` unless both exist
- `SessionNameMaxLength` = text-element cap for `session_name`, used only when the terminal width is unavailable
- `OverageWarningPercent` and `OverageCriticalPercent` = thresholds for yellow and red overage bars

You can:

- remove a segment to hide it
- reorder entries to change display order
- move a segment between lines
- keep `$Line3Layout` empty to suppress the third line

### Available segment names

`premium_requests` and `premium_requests_month` are legacy segment names retained for configuration compatibility; they display credit quota values on credit-based plans.

| Segment name | Default line | What it shows |
|--------------|--------------|---------------|
| `model` | 1 | Active model name |
| `context_bar` | 1 | Context usage bar, percent, and size |
| `last_call_tokens` | 1 | Input and output token totals for the most recent call |
| `tokens` | 1 | Input, output, cached, and reasoning token totals (reasoning hidden when 0) |
| `duration` | 1 | `API X of Y` duration display, with configurable fallback behavior |
| `premium_requests` | 3 | `Credits: session N \| MTD used/limit (N%) left N` |
| `premium_requests_month` | Optional | Monthly credits used out of the total quota |
| `quota` | 3 | Monthly quota pacing indicator |
| `quota_remaining` | Optional | Remaining monthly credits (`N left`); already included in `premium_requests` by default |
| `overage` | 3 | Ten-cell overage budget bar, `used/limit` count, and percentage |
| `path` | 2 | Current working directory |
| `session_name` | 2 | Copilot session name |
| `repo_name` | 2 | Git remote owner/repo from `origin` |
| `git_sync` | 2 | Local tracking-ref sync state (`🟢 synced`, `⚪ synced dirty`, `⚪ ahead N`, `⚪ behind N`, `⚪ diverged A/B`, `⚪ no upstream`; non-green states can also end in `dirty`) |
| `git_detail` | 2 | Branch plus compact conflict/staged/unstaged/untracked counts such as `main +1 ~2 ?3` |
| `lines_changed` | 2 | Added and removed lines |

If `premium_requests`, `premium_requests_month`, `quota`, `quota_remaining`, and `overage` are all removed from every layout, the script skips the quota API call entirely.

## Color Rules

| Area | Rule |
|------|------|
| Context bar | Green under 75%, yellow at 75%+, red at 90%+ |
| Unused context and overage cells | Dark grey, matching future calendar days |
| Overage bar | Green under 75%, yellow at 75%+, red at 90%+ by default; thresholds configurable independently |
| Token values | Bright yellow at 10K+, yellow at 100K+, bright red at 1M+, red at 10M+ |
| `cached` token value | Uses the default text color |
| Quota pace | Light grey past, dark grey future, green behind, red ahead |
| Lines changed | Added lines are green; removed lines are bright red |
| Git sync | Green circle for fully synced + clean; dim circle for all other git-sync states; status text uses the default value color |

## Local Testing

There is no automated test suite. Test by piping sample payloads into `statusline.ps1`.

```powershell
# Full payload
'{"cwd":"D:\\TEST","session_name":"Fix quota bar math","model":{"id":"gpt-5.4","display_name":"gpt-5.4 (high)"},"workspace":{"current_dir":"D:\\TEST"},"ai_used":{"total_nano_aiu":66660000000,"formatted":"66.66"},"cost":{"total_duration_ms":3241747,"total_lines_added":100,"total_lines_removed":50,"total_premium_requests":5},"context_window":{"total_input_tokens":1744196,"total_output_tokens":26870,"total_cache_read_tokens":85000,"total_cache_write_tokens":12000,"total_reasoning_tokens":4200,"context_window_size":400000,"used_percentage":22}}' | pwsh -NoProfile -File .\statusline.ps1

# Long session name (dynamically fits the remaining columns and truncates with … when needed)
'{"session_name":"123456789012345678901234567890123456789012345678901","context_window":{"context_window_size":400000,"used_percentage":0}}' | pwsh -NoProfile -File .\statusline.ps1

# Minimal payload
'{"context_window":{"context_window_size":400000,"used_percentage":0}}' | pwsh -NoProfile -File .\statusline.ps1

# Model names normalize the middle-dot mode separator to a plain space
'{"model":{"id":"gpt-6-luna","display_name":"gpt-6-luna \u00b7 medium"}}' | pwsh -NoProfile -File .\statusline.ps1
# Expected model text: gpt-6-luna medium

# Empty stdin
echo $null | pwsh -NoProfile -File .\statusline.ps1
```

For session-name fitting, run the long-name sample in a narrow terminal and then in a wide terminal. Confirm that the name is shorter in the narrow terminal, grows in the wide terminal, and does not split combined characters, CJK text, or emoji. Piped/noninteractive runs use the 50-text-element fallback when terminal width is unavailable.

**Important:** those sample JSON payloads only control the session-side values. If the script can reach the quota API, the monthly credit count and quota pace still reflect your real account.

## How Quota Lookup Works

Quota-based segments use `https://api.github.com/copilot_internal/user`.

The script looks for a token in this order:

1. `COPILOT_GITHUB_TOKEN`
2. `GH_TOKEN`
3. `GITHUB_TOKEN`
4. `~/.copilot/config.json` → `copilot_tokens`
5. `gh auth token`

Notes:

- Quota lookup is optional. The rest of the status line still works without it.
- Quota-based segments can still render even when the session payload is minimal or empty, because they come from the live quota API.
- Quota responses are cached on disk at `%LOCALAPPDATA%\copilot-cli-statusline\quota\quota.json` for `QuotaCacheSeconds` seconds (default 120). Fresh cache hits skip the network call entirely, so the status line stays fast. If a live call fails, the script falls back to the last cached value.
- Live quota calls are throttled with a `quota.attempt` marker in the same folder, so when the network, token, or API is unavailable the script waits `QuotaCacheSeconds` before trying again instead of paying the API timeout on every refresh.
- `repo_name` is resolved locally with `git remote get-url origin`, using `workspace.current_dir` when available.
- `git_sync` is resolved with `git status --porcelain=2 --branch`, using `workspace.current_dir` when available.
- When `git_sync` is enabled and the repo has an upstream, the script may start a detached `git fetch --quiet --no-tags --prune` when cached tracking refs are stale. The current render still uses local data immediately.
- The script does **not** read Windows Credential Manager directly.
- `gh auth token` is used as a fallback when available.

## Git Features Implemented

The script currently implements these git-backed features:

| Feature | How it works |
|---------|--------------|
| `repo_name` | Uses `git remote get-url origin` and displays `owner/repo` when `origin` is available |
| `git_sync` | Uses `git status --porcelain=2 --branch` to detect upstream sync state and working-tree dirtiness |
| Background tracking-ref refresh | Starts a detached `git fetch --quiet --no-tags --prune` only when cached tracking refs are stale, so rendering stays immediate |

### What `git_sync` means

- `🟢 synced` means the current branch matches its **local tracking ref** and the working tree is clean (green circle, normal label text)
- `⚪ synced dirty` means the branch matches its local tracking ref, but the working tree has local edits, staged changes, or untracked files (dim circle, normal label text)
- `⚪ ahead 2` means the branch is ahead of the local tracking ref by 2 commits
- `⚪ behind 3` means the branch is behind the local tracking ref by 3 commits
- `⚪ diverged 2/3` means the branch is both ahead and behind
- `⚪ no upstream` means no tracking branch is configured
- Any non-green state can also end in `dirty` when the working tree is not clean

**Important:** `🟢 synced` still does **not** mean "guaranteed current on GitHub right now." The script refreshes tracking refs in the background on a repo-based timer, not on every status-line refresh, and it does not call `git ls-remote` or the GitHub API.

## Debug Logging

`statusline.ps1` includes a top-level switch:

```powershell
$DebugLog = $false
```

When enabled, raw stdin payloads are appended to `statusline.stdin.log` next to the script.

## Payload Fields Used by the Script

Copilot CLI sends a JSON payload to stdin on each refresh. Two payload shapes are common:

- **Minimal payload**: usually just `context_window` when a session starts
- **Full payload**: includes model, workspace, cost, and context fields

`Used now` shows whether the current script reads that field:

- **✅** = currently used
- **○** = available in the payload but not currently used

### Top-level fields

| Field | Type | Used now | Meaning |
|-------|------|----------|---------|
| `cwd` | `string` | ✅ | Current working directory |
| `session_id` | `string` | ○ | Unique session identifier |
| `session_name` | `string` | ✅ | Human-readable session name |
| `transcript_path` | `string` | ○ | Path to the session transcript folder |
| `version` | `string` | ○ | Copilot CLI version |

### `model`

| Field | Type | Used now | Meaning |
|-------|------|----------|---------|
| `model.id` | `string` | ✅ | Model identifier such as `gpt-5.4` |
| `model.display_name` | `string` | ✅ | Friendly display name, sanitized before rendering; hidden/control separators and the middle dot between model and mode are omitted |

### `workspace`

| Field | Type | Used now | Meaning |
|-------|------|----------|---------|
| `workspace.current_dir` | `string` | ✅ | Workspace root directory |

### `cost`

| Field | Type | Used now | Meaning |
|-------|------|----------|---------|
| `cost.total_api_duration_ms` | `int` | ✅ | Cumulative API call time in milliseconds |
| `cost.total_lines_added` | `int` | ✅ | Total lines added in this session |
| `cost.total_lines_removed` | `int` | ✅ | Total lines removed in this session |
| `cost.total_duration_ms` | `int` | ✅ | Total session wall-clock time in milliseconds |
| `cost.total_premium_requests` | `int` | ○ | Legacy premium request count for this session; not used for credits |

### `ai_used`

| Field | Type | Used now | Meaning |
|-------|------|----------|---------|
| `ai_used.total_nano_aiu` | `number` | ✅ | Session AI credits in nano-AIU (`10^9` = `1` credit), rounded to an integer |
| `ai_used.formatted` | `string` | ✅ | Formatted session AI credits fallback when `total_nano_aiu` is absent |

### `context_window`

| Field | Type | Used now | Meaning |
|-------|------|----------|---------|
| `context_window.total_input_tokens` | `int` | ✅ | Cumulative input tokens |
| `context_window.total_output_tokens` | `int` | ✅ | Cumulative output tokens |
| `context_window.total_cache_read_tokens` | `int` | ✅ | Tokens served from cache |
| `context_window.total_cache_write_tokens` | `int` | ✅ | Tokens written to cache |
| `context_window.total_reasoning_tokens` | `int` | ✅ | Cumulative reasoning ("thinking") tokens (rendered as `reason N`, hidden when 0) |
| `context_window.total_tokens` | `int` | ○ | Sum of input and output tokens |
| `context_window.context_window_size` | `int` | ✅ | Max context window size |
| `context_window.used_percentage` | `int` | ✅ | Percent of context window used |
| `context_window.remaining_percentage` | `int` | ○ | Percent of context window free |
| `context_window.remaining_tokens` | `int` | ○ | Tokens still available |
| `context_window.last_call_input_tokens` | `int` | ✅ | Input tokens in the last call |
| `context_window.last_call_output_tokens` | `int` | ✅ | Output tokens in the last call |

### `context_window.current_usage`

| Field | Type | Used now | Meaning |
|-------|------|----------|---------|
| `context_window.current_usage.input_tokens` | `int` | ○ | Raw input tokens used |
| `context_window.current_usage.output_tokens` | `int` | ○ | Raw output tokens used |
| `context_window.current_usage.cache_creation_input_tokens` | `int` | ○ | Cache creation tokens |
| `context_window.current_usage.cache_read_input_tokens` | `int` | ○ | Cache read tokens |

### External API used by the script

| Source | Used now | Meaning |
|--------|----------|---------|
| `quota_snapshots.premium_interactions.percent_remaining` | ✅ | Remaining quota percentage |
| `quota_snapshots.premium_interactions.entitlement` | ✅ | Monthly credit budget used for monthly totals and pace hints |
| `quota_snapshots.premium_interactions.credits_used` | ✅ | Exact monthly credits used |
| `quota_snapshots.premium_interactions.quota_remaining` | ✅ | Remaining monthly credits |
| `quota_snapshots.premium_interactions.overage_count` | ✅ | Overage credits used |
| `quota_snapshots.premium_interactions.overage_entitlement` | ✅ | Overage credit budget |
| `quota_snapshots.premium_interactions.overage_permitted` | ✅ | Whether overage is enabled |

## License

[MIT](LICENSE)

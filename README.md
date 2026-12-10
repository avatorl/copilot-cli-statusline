# Copilot CLI Status Line

A colorful, at-a-glance status line for [GitHub Copilot CLI](https://docs.github.com/en/copilot/github-copilot-in-the-cli) on Windows. Track your model, context window, tokens, AI credits, monthly quota pace, and git state right in the terminal—without interrupting your workflow.

![Windows](https://img.shields.io/badge/platform-Windows-blue)
![PowerShell 7+](https://img.shields.io/badge/PowerShell-7%2B-5391FE)
![License: MIT](https://img.shields.io/badge/License-MIT-yellow.svg)

<img width="1918" height="133" alt="Status line screenshot" src="./assets/readme-statusline.png" />

## What you see

```text
gpt-5.4 (high) [context usage bar] 22% 400K | Tokens: prompt i 42K o 3K | session i 1.7M (1.6M) o 27K cache w 12K r 85K | Time: API 12m session 54m
D:\GITHUB\my-project | Fix quota bar math | +100 -50
avatorl/copilot-cli-statusline | 🟢 synced | main +1 staged ~2 unstaged ?3 untracked
Credits: session 67 | MTD 1667/7000 (24%) left 5333 | Dec [quota calendar bar] 3.2d behind (160 credits) | [overage usage bar] 0/500 (0%)
```

- **Line 1 – session:** active model, context window fill, prompt and session tokens, and API and total session time
- **Line 2 – workspace:** working folder, session name, and lines added/removed this session
- **Line 3 – Git:** repository, upstream sync state, and branch changes
- **Line 4 – credits:** credits used this session and month-to-date, a calendar showing your monthly quota pace, and overage budget

### Why use it

- **Pace your monthly quota:** see whether your credit burn is ahead of or behind the calendar month before you hit overage.
- **Watch context pressure early:** spot when a session is approaching the context window limit or high token counts.
- **Stay in flow:** check git branch, local edits, and upstream sync state without running extra commands.
- **Fast and non-blocking:** zero external PowerShell modules, disk-cached quota lookups, and background git fetches.
- **Safe by design:** if any data source is slow or unavailable, only that segment is hidden—the prompt never breaks.

## Reading it

**Credits** – `Credits: session 67 | MTD 1667/7000 (24%) left 5333` means 67 credits used in this session, 1667 of 7000 used this month, and 5333 left. A `?` means that number is not available yet.

**Quota calendar** – a small month-shaped bar comparing time passed with credits used:

| Looks like | Meaning |
|------------|---------|
| Green `◆` / `▉` + `behind` | You have used fewer credits than the pace target; you have some extra credits to spend |
| Red `◆` / `▉` + `ahead` | You are over pace – slow down, or you may need to use overage budget this month |
| `on pace` | Right on target |
| `◆` | Today |
| `🔴 quota exceeded` | Monthly quota used up. Overage budget is required to continue. |

**Git** – `🟢 synced` means the branch matches its tracking ref and nothing is changed locally. `⚪` marks anything else: `synced dirty`, `ahead N`, `behind N`, `diverged A/B`, or `no upstream`. The repository name is light grey; sync-state text and the branch name use the terminal's default foreground. The status indicator remains green when synced and clean and dim for other states. In `main !1 +1 staged ~2 unstaged ?3 untracked`, the counts are files: `!` conflicts, `+` staged changes, `~` unstaged changes, and `?` untracked files. The `staged`, `unstaged`, and `untracked` labels are dark grey.

**Colors** – green is fine, yellow is getting high, red needs attention.

## Install

You need **Windows**, **[PowerShell 7+](https://github.com/PowerShell/PowerShell/releases)**, **Copilot CLI**, and a terminal with ANSI color and Unicode support. For live monthly quota and overage data, **[GitHub CLI (`gh`)](https://cli.github.com/)** authenticated to GitHub.com is also used (optional—without it, session and git segments still work).

1. Clone the repo (only `statusline.ps1` and `statusline.cmd` are needed at runtime):

   ```bash
   git clone https://github.com/avatorl/copilot-cli-statusline.git
   ```

2. Point Copilot CLI at the wrapper in `~/.copilot/config.json` (absolute path, backslashes escaped):

   ```jsonc
   {
     "experimental": true,
     "experimental_flags": ["STATUS_LINE"],
     "statusLine": {
       "type": "command",
       "command": "C:\\path\\to\\copilot-cli-statusline\\statusline.cmd"
     }
   }
   ```

3. Restart Copilot CLI.

`statusline.cmd` launches `pwsh.exe` with `statusline.ps1` because Copilot CLI's `statusLine.command` expects a `.cmd` or `.exe` on Windows. If PowerShell 7 is not in `C:\Program Files\PowerShell\7\`, edit the path in `statusline.cmd`.

## Customize

Edit the layout arrays at the top of `statusline.ps1`. Remove, reorder, or move segments between lines. Leave `$Line4Layout` empty to hide the credits line.

```powershell
$Line1Layout = @('model', 'context_bar', 'last_call_tokens', 'tokens', 'duration')
$Line2Layout = @('path', 'session_name', 'lines_changed')
$Line3Layout = @('repo_name', 'git_sync', 'git_detail')
$Line4Layout = @('premium_requests', 'quota', 'overage')
```

See [Segments](#segments) and [Settings](#settings) below for all options.

---

# Technical reference

## How it works

The status line is a single, dependency-free PowerShell script (`statusline.ps1`) invoked via `statusline.cmd` on every Copilot CLI refresh:

1. **Read stdin:** Reads the UTF-8 JSON payload piped by Copilot CLI (`Get-OptionalStdin` → `ConvertFrom-JsonObjectOrNull`). At session start this may be minimal (`context_window` only); later refreshes include model, workspace, cost, and token fields.
2. **Gather local & remote state:**
   - Resolves the workspace directory (`cwd` → `workspace.current_dir` → `Get-Location`) and queries local git state (`git remote`, `git status --porcelain=2 --branch`). Stale tracking refs trigger a detached background `git fetch` without blocking the current render.
   - If any quota segment is enabled in the layout, reads the on-disk quota cache (`%LOCALAPPDATA%\copilot-cli-statusline\quota\quota.json`) and refreshes it from `https://api.github.com/copilot_internal/user` via `gh auth token` at most once per `QuotaCacheSeconds`.
3. **Render lines:** Evaluates each configured segment in `$Line1Layout`, `$Line2Layout`, `$Line3Layout`, and `$Line4Layout`, drops any `null` or empty results, joins remaining segments with dim `|` separators, and writes non-empty lines to stdout as UTF-8 with ANSI escape sequences.

## Segments

`premium_requests` and `premium_requests_month` are legacy segment names. They are kept for configuration compatibility and show credit values on credit-based plans.

| Segment name | Default line | What it shows |
|--------------|--------------|---------------|
| `model` | 1 | Active model name in cyan. Hidden or control separators in the display name are replaced with plain spaces. |
| `context_bar` | 1 | A 10-cell context usage bar, rounded percent, and window size. |
| `last_call_tokens` | 1 | `prompt` input and output tokens for the most recent model prompt. Hidden until the payload includes prompt counts. |
| `tokens` | 1 | Optional `Tokens:` label and `session` totals for input (`i`), output (`o`), cache writes (`cache w`), cache reads (`r`), and reasoning (`reason`, hidden when 0). All token values use threshold-based colors. When cache-read tokens are available, `i` also shows the uncached input amount in grey parentheses, with the amount using the same compact format and color rules, for example `i 14.5M (200K)`. |
| `duration` | 1 | Optional `Time:` label, API duration, and session duration, such as `API 12m session 54m`. The fallback is set by `DurationFallbackMode`. |
| `path` | 2 | Working folder. Taken from `cwd`, then `workspace.current_dir`, then `Get-Location`. |
| `lines_changed` | 2 | Lines added this session in green (`+N`) and removed in bright red (`-N`). |
| `session_name` | 2 | Copilot session title, normalized to safe single-line text. See [Session name fitting](#session-name-fitting). |
| `repo_name` | 3 | `owner/repo` from the `origin` remote, right-trimmed with `...` when needed to fit the line. GitHub.com repositories have a clickable terminal hyperlink when supported. Hidden outside git repos or when there is no `origin`. |
| `git_sync` | 3 | Sync state against the local tracking ref, plus working-tree dirtiness. See [Git](#git). |
| `git_detail` | 3 | Branch name and counts for conflicts (`!`), staged files (`+N staged`), unstaged files (`~N unstaged`), and untracked files (`?N untracked`). |
| `premium_requests` | 4 | `session N \| MTD used/limit (N%) left N`, with an optional `Credits:` prefix. |
| `premium_requests_month` | Optional | Monthly credits used out of the total quota. |
| `quota` | 4 | Monthly quota pace calendar. |
| `quota_remaining` | Optional | Remaining monthly credits (`N left`). `premium_requests` already includes this. |
| `overage` | 4 | `overage [overage usage bar] used/limit (N%)`. Ten `▉` cells colored by percentage used, with unused cells dark grey. Shown when overage is permitted. |

If every quota segment (`premium_requests`, `premium_requests_month`, `quota`, `quota_remaining`, `overage`) is removed from all layouts, the script never calls the quota API.

When quota lookup is unavailable, line 4 degrades gracefully:

```text
Credits: session 67 | MTD ?/? | Dec [quota calendar bar] 15/30
```

In the examples, `[context usage bar]`, `[quota calendar bar]`, and `[overage usage bar]` stand in for the real Unicode/ANSI charts.

### Credits

- The **session** number comes from the `ai_used` payload field, rounded to an integer.
- The **MTD** numbers come from the live GitHub Copilot quota API fields `credits_used` and `entitlement`.
- `MTD ?/?` means the quota lookup failed. `session ?` means the payload does not include the session count yet.

### Quota pace

The pace target is linear across the calendar month. The script compares the percentage of quota used with the fraction of the month elapsed, including the current time of day. When entitlement data is available, the credit hint is the absolute difference from that target, rounded to the nearest credit with midpoint values rounded away from zero. A rounded difference of zero displays `on pace`; otherwise the sign of the difference determines the pace label and color. The displayed difference can be visible even when it is too small to add a colored calendar cell. This pace difference is not additional quota: `left` in the credits segment is the actual unused monthly quota.

The calendar always has one cell per day. Today uses `◆`; deviation colors spill into past cells when usage is below pace and future cells when usage is above pace. Cells outside the deviation remain grey. When usage data is unavailable, the calendar shows a dim `day/month` indicator. Quota is considered exceeded at 100% usage.

### Session name fitting

The workspace path uses light grey text; the session name uses dark grey text. On line 3, the repository name uses light grey, while sync-state text and the branch name use the terminal's default foreground. When terminal width is available, the full workspace path is preserved while the session name is shortened first to fit line 2. If the line still does not fit once the session name reaches 50 text elements, the path is shortened with `...` as needed, but neither value is shortened below 50 text elements. If those minimums cannot fit with the local-edit segment, line 2 may wrap. On line 3, the repository name remains unchanged when the full Git line fits; otherwise it is shortened with `...` to keep the line on one row. Unicode text elements are never split: CJK and emoji take two cells, and combining marks take zero. When terminal width is unavailable, `$SessionNameMaxLength` (50 text elements) caps the session name and the workspace path remains full.

## Settings

These settings are near the top of `statusline.ps1`:

```powershell
$GitFetchRefreshSeconds = 300
$GitFetchLockTimeoutSeconds = 600
$QuotaCacheSeconds = 120
$QuotaApiTimeoutSeconds = 4
$DurationFallbackMode = 'show-available'
$ShowSectionLabels = $true
$SessionNameMaxLength = 50
$OverageWarningPercent = 75
$OverageCriticalPercent = 90
$DebugLog = $false
```

| Setting | Meaning |
|---------|---------|
| `GitFetchRefreshSeconds` | How often `git_sync` may refresh tracking refs for a repo. |
| `GitFetchLockTimeoutSeconds` | How old a background-fetch lock must be before it counts as stale. |
| `QuotaCacheSeconds` | How long the on-disk quota cache stays fresh. The API is not called within this window, and live calls (including failed ones) happen at most once per interval. |
| `QuotaApiTimeoutSeconds` | Timeout for the live quota call. On failure, the cached value is used if one exists. |
| `DurationFallbackMode` | `show-available` shows API-only or session-only values. `require-both` hides `duration` unless both values exist. |
| `ShowSectionLabels` | When `$true`, prepends `Tokens:`, `Time:`, and `Credits:` labels to their segments. Defaults to `$true`. |
| `SessionNameMaxLength` | Fallback cap for `session_name`, in Unicode text elements, used only when terminal width is unavailable. |
| `OverageWarningPercent` / `OverageCriticalPercent` | Thresholds for the yellow and red overage bar. |
| `DebugLog` | When `$true`, appends raw stdin payloads to `statusline.stdin.log` next to the script. |

## Color rules

| Area | Rule |
|------|------|
| Context bar and used percentage | The percentage uses the same color as the filled bar: green below 75%, yellow at 75% and above, red at 90% and above. |
| Unused context and overage cells | Dark grey, matching future calendar days. |
| Overage bar | Green below 75%, yellow at 75% and above, red at 90% and above by default. The thresholds are configurable. |
| Token values | Bright yellow at 10K+, yellow at 100K+, bright red at 1M+, red at 10M+. |
| `cache w` and `r` token values | Default text color. |
| `Tokens:`, `Time:`, and `Credits:` labels; workspace path | Light grey. |
| Primary values | Terminal default foreground. |
| Session name | Dark grey. |
| Lines changed | Added lines green, removed lines bright red. |
| Git line | Repository name is light grey. Sync-state text and branch name use the terminal's default foreground. The sync indicator is a green circle when fully synced and clean, and a dim circle for every other state. |

## Reliability

A status line must never break your terminal:

- Every risky step is wrapped in its own error handler: stdin read, JSON parse, the quota API, git commands, and each segment builder.
- A failing segment is hidden, and the rest still render.
- Non-terminating errors and warnings are silenced, so nothing leaks to stderr.
- If the payload is missing or invalid, the script still renders what it can from the quota API and local git state.
- Quota responses are cached on disk. If the API is slow or down, the last known value is used, and the API is retried at most once per cache interval.

## Data sources

The status line combines data from Copilot CLI, the local workspace, Git, and the Copilot quota API:

- **Copilot session:** Copilot CLI pipes a JSON payload to the script on each refresh. It supplies the active model, context-window usage, token counts, session credits, API and session durations, lines changed, session name, and workspace path.
- **Workspace and Git:** The workspace path comes from the payload (`cwd` or `workspace.current_dir`), with the current directory as a fallback. Git status, branch and upstream information come from the local repository; the displayed repository name comes from its `origin` remote. See [Git](#git) for details.
- **Monthly quota and overage:** The script fetches usage, entitlement, remaining quota, and overage data from `https://api.github.com/copilot_internal/user`. It gets the authentication token by running `gh auth token`, which uses the active GitHub CLI account. The GitHub CLI must be installed and authenticated to GitHub.com for live quota data.

Quota lookup is optional. Responses are cached at `%LOCALAPPDATA%\copilot-cli-statusline\quota\quota.json` for `QuotaCacheSeconds` (default 120); a failed API call uses the last cached response when available. Live calls are throttled with a `quota.attempt` marker in the same folder, so an unavailable network, token, or API does not cause a request on every refresh.

| API field (`quota_snapshots.premium_interactions.*`) | Purpose |
|------------------------------------------------------|---------|
| `percent_remaining` | Remaining quota percentage |
| `entitlement` | Monthly credit budget, used for totals and pace hints |
| `credits_used` | Exact monthly credits used |
| `quota_remaining` | Remaining monthly credits |
| `overage_count` | Overage credits used |
| `overage_entitlement` | Overage credit budget |
| `overage_permitted` | Whether overage is enabled |

## Git

The git segments use the working folder, preferring `workspace.current_dir` when it is available.

| Feature | How it works |
|---------|--------------|
| `repo_name` | `git remote get-url origin`, displayed as `owner/repo` |
| `git_sync` / `git_detail` | `git status --porcelain=2 --branch` gives upstream sync state, dirtiness, and change counts. |
| Background refresh | When the repo has an upstream and the cached tracking refs are stale, a detached `git fetch --quiet --no-tags --prune` starts in the background. The current render uses local data immediately. |

`git_sync` states:

- `🟢 synced` means the branch matches its local tracking ref and the working tree is clean.
- `⚪ synced dirty` means the branch matches, but there are local edits, staged changes, or untracked files.
- `⚪ ahead N` and `⚪ behind N` mean the branch is N commits ahead of or behind the local tracking ref.
- `⚪ diverged A/B` means the branch is both ahead and behind.
- `⚪ no upstream` means no tracking branch is configured.
- Any non-green state can also end in `dirty`.

**Note:** `🟢 synced` does not guarantee the branch is current on GitHub right now. Tracking refs are refreshed on a per-repo timer, not on every render, and the script does not call `git ls-remote` or the GitHub API for this.

## Local testing

Run the width-fitting checks with `pwsh -NoProfile -File .\tests\statusline-width.ps1`. To test the full script, pipe sample payloads into it:

```powershell
# Full payload
'{"cwd":"D:\\TEST","session_name":"Fix quota bar math","model":{"id":"gpt-5.4","display_name":"gpt-5.4 (high)"},"workspace":{"current_dir":"D:\\TEST"},"ai_used":{"total_nano_aiu":66660000000,"formatted":"66.66"},"cost":{"total_duration_ms":3241747,"total_lines_added":100,"total_lines_removed":50,"total_premium_requests":5},"context_window":{"total_input_tokens":1744196,"total_output_tokens":26870,"total_cache_read_tokens":85000,"total_cache_write_tokens":12000,"total_reasoning_tokens":4200,"context_window_size":400000,"used_percentage":22}}' | pwsh -NoProfile -File .\statusline.ps1

# Long session name (fits the remaining columns, truncates with … when needed)
'{"session_name":"123456789012345678901234567890123456789012345678901","context_window":{"context_window_size":400000,"used_percentage":0}}' | pwsh -NoProfile -File .\statusline.ps1

# Minimal payload
'{"context_window":{"context_window_size":400000,"used_percentage":0}}' | pwsh -NoProfile -File .\statusline.ps1

# Middle-dot mode separator becomes a plain space (expected: gpt-6-luna medium)
'{"model":{"id":"gpt-6-luna","display_name":"gpt-6-luna \u00b7 medium"}}' | pwsh -NoProfile -File .\statusline.ps1

# Empty stdin
echo $null | pwsh -NoProfile -File .\statusline.ps1
```

To check session-name fitting, run the long-name sample in a narrow terminal and then a wide one. The name should be shorter in the narrow terminal and longer in the wide one, and it should never split combined characters, CJK text, or emoji. Piped and non-interactive runs use the 50-element fallback.

**Note:** sample payloads only control the session values. If the quota API is reachable, monthly credits and quota pace still reflect your real account.

## Payload fields

Copilot CLI pipes a JSON payload to stdin on every refresh. At session start it is often minimal, with just `context_window`. Later payloads are full and include the model, workspace, cost, and context fields.

In the tables, ✅ means the script uses the field and ○ means the field is available but unused.

| Field | Type | Used | Meaning |
|-------|------|------|---------|
| `cwd` | `string` | ✅ | Current working directory |
| `session_id` | `string` | ○ | Unique session identifier |
| `session_name` | `string` | ✅ | Human-readable session name |
| `transcript_path` | `string` | ○ | Session transcript folder |
| `version` | `string` | ○ | Copilot CLI version |
| `model.id` | `string` | ✅ | Model identifier, such as `gpt-5.4` |
| `model.display_name` | `string` | ✅ | Display name, sanitized before rendering. Hidden or control separators and the middle dot between model and mode are removed. |
| `workspace.current_dir` | `string` | ✅ | Workspace root directory |
| `cost.total_api_duration_ms` | `int` | ✅ | Cumulative API time, in milliseconds |
| `cost.total_duration_ms` | `int` | ✅ | Total session wall-clock time, in milliseconds |
| `cost.total_lines_added` | `int` | ✅ | Lines added this session |
| `cost.total_lines_removed` | `int` | ✅ | Lines removed this session |
| `cost.total_premium_requests` | `int` | ○ | Legacy premium request count, not used for credits |
| `ai_used.total_nano_aiu` | `number` | ✅ | Session AI credits in nano-AIU (`10^9` = 1 credit), rounded |
| `ai_used.formatted` | `string` | ✅ | Formatted session credits, used as a fallback when `total_nano_aiu` is missing |
| `context_window.total_input_tokens` | `int` | ✅ | Cumulative input tokens |
| `context_window.total_output_tokens` | `int` | ✅ | Cumulative output tokens |
| `context_window.total_cache_read_tokens` | `int` | ✅ | Tokens read from cache |
| `context_window.total_cache_write_tokens` | `int` | ✅ | Tokens written to cache |
| `context_window.total_reasoning_tokens` | `int` | ✅ | Reasoning tokens, shown as `reason N` and hidden when 0 |
| `context_window.total_tokens` | `int` | ○ | Input plus output tokens |
| `context_window.context_window_size` | `int` | ✅ | Maximum context window size |
| `context_window.used_percentage` | `int` | ✅ | Percent of the context window used |
| `context_window.remaining_percentage` | `int` | ○ | Percent of the context window free |
| `context_window.remaining_tokens` | `int` | ○ | Tokens still available |
| `context_window.last_call_input_tokens` | `int` | ✅ | Input tokens in the last call |
| `context_window.last_call_output_tokens` | `int` | ✅ | Output tokens in the last call |
| `context_window.current_usage.input_tokens` | `int` | ○ | Raw input tokens |
| `context_window.current_usage.output_tokens` | `int` | ○ | Raw output tokens |
| `context_window.current_usage.cache_creation_input_tokens` | `int` | ○ | Cache creation tokens |
| `context_window.current_usage.cache_read_input_tokens` | `int` | ○ | Cache read tokens |

## License

[MIT](LICENSE)

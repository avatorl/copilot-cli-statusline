# Personal Billing Usage Display Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Remove the broken model-name middle dot and append personal Copilot month-to-date AI-credit spend to line 3 without repeating the credit count.

**Architecture:** Keep the existing quota display and add a separate `billing_usage` segment that reads the authenticated user's current-month AI-credit billing report. Cache its aggregated `netAmount` independently, show stale cached data on refresh failure, and omit the segment when neither current nor cached data is available. Update the README alongside the script.

**Tech Stack:** PowerShell 7+, .NET BCL, GitHub REST API (`2026-03-10`).

---

## File Structure

- Modify `statusline.ps1`: normalize the model display separator; add the opt-in-by-layout/current-month billing lookup, cache, amount formatting, and `billing_usage` segment; place it between `premium_requests` and `quota` by default.
- Modify `README.md`: document the segment, output, personal-billing-only scope, and distinction between reported spend and a live balance; extend manual examples.
- No test framework or runtime dependency is introduced. Validate using the repository's existing manual PowerShell workflow and a temporary cache fixture.

## Task 1: Remove the Broken Model Separator

**Files:**
- Modify: `statusline.ps1` (`Get-ModelDisplayName`)

- [ ] **Step 1: Run a baseline model-name payload**

Run from the repository root:

```powershell
'{"model":{"id":"gpt-6-luna","display_name":"gpt-6-luna \u00b7 medium"}}' | pwsh -NoProfile -File .\statusline.ps1
```

Expected before the fix: the model name contains the middle-dot separator (which may display as mojibake in the terminal).

- [ ] **Step 2: Remove only the middle dot from model display text**

In `Get-ModelDisplayName`, normalize U+00B7 to a space after the existing safe-text normalization. Preserve the model name and mode text; do not change sanitization of session names or other text.

- [ ] **Step 3: Verify the model output**

Run the same command.

Expected: output contains `gpt-6-luna medium`, with neither U+00B7 nor `┬╖`.

- [ ] **Step 4: Commit the focused fix**

```powershell
git add statusline.ps1
git commit -m "fix: remove broken model display separator" -m "Co-authored-by: Copilot <223556219+Copilot@users.noreply.github.com>"
```

## Task 2: Add Personal Month-to-Date Billing Usage

**Files:**
- Modify: `statusline.ps1` (quota configuration/cache helpers, API functions, line-three layout, segment resolver)

- [ ] **Step 1: Add a separate billing cache path and data shape**

Use the existing state root, with a billing-specific file (for example, `%LOCALAPPDATA%\copilot-cli-statusline\billing\usage.json`). Cache the API response's `usageItems` and cache age so the same aggregation/validation path handles live responses and cached fixtures. Never persist the token. Reuse `$QuotaCacheSeconds` and the established fresh-cache / stale-cache fallback behavior.

- [ ] **Step 2: Implement current-month usage retrieval**

With `Get-GitHubAccessToken`, get the authenticated login from `GET https://api.github.com/user`, then call:

```text
GET https://api.github.com/users/{username}/settings/billing/ai_credit/usage?year={currentYear}&month={currentMonth}
```

Send `Accept: application/vnd.github+json`, `X-GitHub-Api-Version: 2026-03-10`, and the bearer token. Respect `$QuotaApiTimeoutSeconds`. Sum `netAmount` across returned usage items; reject missing or non-numeric amounts instead of treating them as zero. A successful response with no usage items is `$0 MTD`. Do not change credentials or create tokens automatically.

- [ ] **Step 3: Format the amount and add the segment**

Format whole-dollar values without decimals (for example, `$1 MTD`) and fractional values to two decimal places (for example, `$1.25 MTD`) using invariant culture. Do not display `netQuantity` or repeat the premium-request count. Add `billing_usage` to `$Line3Layout` immediately after `premium_requests` and before `quota`, and add it to `Resolve-Segment`.

- [ ] **Step 4: Gate retrieval on the active layout**

Only read/fetch billing data when `billing_usage` is present in `$layoutLookup`. On refresh failure, use stale cached data if available; otherwise return `$null` so `Join-StatusSegments` omits the segment. Leave quota fetch and rendering unchanged.

- [ ] **Step 5: Validate output and fallback behavior**

Use a temporary `$env:LOCALAPPDATA` folder and write API-shaped response fixtures to the billing cache file, so these checks do not require live billing authorization. Include multiple items where `grossAmount` differs from `netAmount`; expected output must sum only `netAmount`. Also check a successful empty `usageItems` array (`$0 MTD`) and malformed/missing `netAmount` (segment omitted when no valid cache exists). Run the existing script with a full payload.

Expected line 3 for the fixture totaling one whole dollar:

```text
1610 of 700 credits | $1 MTD | [quota calendar]
```

Confirm that no credits are repeated. Then make the fixture stale and use an invalid token to force refresh failure: the stale amount should remain visible. With no valid cache, an API failure should omit only the billing segment. Finally, if available, verify the live personal endpoint; if it is not authorized, record that as an environment limitation and do not substitute organization billing data.

- [ ] **Step 6: Commit the billing segment**

```powershell
git add statusline.ps1
git commit -m "feat: show personal Copilot billing usage" -m "Co-authored-by: Copilot <223556219+Copilot@users.noreply.github.com>"
```

## Task 3: Update User Documentation

**Files:**
- Modify: `README.md` (default layout example, segment table, quota/billing explanation, local testing)

- [ ] **Step 1: Document the third-line output**

Show `premium_requests | billing_usage | quota`, with an example such as `1610 of 700 credits | $1 MTD | [quota calendar]`. Explain that `$1 MTD` is the current month's reported net AI-credit spend and does not repeat the credits already shown.

- [ ] **Step 2: Document billing scope and unavailable data**

State that the user billing endpoint applies only to Copilot usage billed directly to the personal account, needs billing-read authorization, and does not provide a live dollar balance or include organization/enterprise-billed usage. Explain that unavailable data is omitted unless a stale cached value exists.

- [ ] **Step 3: Extend manual validation examples**

Add a model payload using `\u00b7` and document the expected normalized model name. Keep the existing no-framework PowerShell testing guidance and note that billing results require an authorized personal endpoint.

- [ ] **Step 4: Run final manual checks**

Run the README's full, minimal, and empty-payload examples, plus the model-name sample. Verify existing quota behavior is unchanged and the README output order matches `$Line3Layout`.

- [ ] **Step 5: Commit documentation**

```powershell
git add README.md
git commit -m "docs: describe personal billing status segment" -m "Co-authored-by: Copilot <223556219+Copilot@users.noreply.github.com>"
```

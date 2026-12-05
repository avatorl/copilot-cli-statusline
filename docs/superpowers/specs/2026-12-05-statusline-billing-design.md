# Status Line Personal Billing Display Design

## Goal

Remove the broken middle-dot separator from the model display and add the
authenticated user's current-month Copilot AI-credit spend to line 3 without
repeating the credits already shown there.

## Design

Normalize the model display name so a middle dot (`U+00B7`) is removed while
the adjacent model name and mode remain readable, for example
`gpt-6-luna · medium` becomes `gpt-6-luna medium`.

Add a `billing_usage` status-line segment after `premium_requests` and before
`quota` in the default third-line layout. It displays the current month's
reported net AI-credit amount in dollars, using compact currency formatting
such as `$1 MTD` (with cents when needed). The existing premium-request
segment remains the only segment that displays request/credit counts. A line
with all segments available would look like:

```text
1610 of 700 credits | $1 MTD | [quota calendar]
```

Fetch usage from GitHub's documented
`GET /users/{username}/settings/billing/ai_credit/usage` REST endpoint with API
version `2026-03-10`, querying the current year and month. Resolve the
authenticated username with the same token used by the status line. Sum
`netAmount` across returned AI-credit usage items; do not infer a balance or
budget remaining from the result. Compact currency formatting omits `.00` for
whole-dollar amounts and otherwise shows two decimal places. This endpoint
reports usage billed directly to the user's personal account; it does not
include Copilot usage billed through an organization or enterprise. A
successful response with no usage items
represents `$0 MTD`; missing credentials, insufficient authorization,
unsupported billing scope, API errors, or malformed data make the segment
unavailable rather than displaying zero when no cached value exists. If a
stale cached value exists, display that value after a refresh failure.

Cache billing usage separately from quota data using the existing status-line
state directory and cache duration. Use stale cached data if refresh fails,
matching the current quota-cache behavior, and avoid additional network calls
when the segment is not in the active layout. Keep the existing premium quota
request and pacing behavior unchanged.

## Documentation and Validation

Update the README to document the new segment, that the data source only covers usage
billed directly to the personal account, the distinction between reported
month-to-date spend and a live balance, and its position on line 3. Add a representative sample output
and a manual payload example for the middle-dot normalization.

Validate the new display with a synthetic current-month usage response,
including multiple usage items, discounts, an empty successful result, and an
unavailable API/cache case. Confirm that amounts are aggregated from
`netAmount`, credits are not repeated, the segment appears between
`premium_requests` and `quota`, and model mode text remains readable without
the middle dot. Run the existing manual PowerShell payload checks.

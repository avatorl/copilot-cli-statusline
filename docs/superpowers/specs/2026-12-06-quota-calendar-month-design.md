# Quota Calendar Month Label

## Goal

Show the current month immediately before the quota calendar bar, so the calendar's time period is clear at a glance.

## Design

Prefix every quota-pace calendar bar with the current month in the machine's local date, formatted as an English three-letter abbreviation in dim text, for example `Dec [bar]`. Use invariant-culture month formatting so the abbreviation remains three-letter English text regardless of the machine's locale.

Apply the prefix consistently to every calendar state: unavailable quota data, exceeded quota, on pace, ahead of pace, and behind pace. The unavailable-data state already renders a neutral calendar bar; keep that bar and its existing day-count suffix, adding the month before the bar. Do not change bar colors, quota calculations, or the accompanying pace/status text.

## Documentation

Update the README output examples to include the month immediately before the quota calendar bar.

## Validation

Render the quota segment in each state and confirm the month prefix appears before the bar, existing status and bar output remains intact, and no-data output is covered. No additional dependencies or test framework are required.

## Summary

The dashboard **Calendar** button opened a separate reports screen (Weekly / Monthly / Sam-Warrant / Yearly / Custom). It now shows the **pending Time Wise breakdown** from the Pending hub, redesigned as compact cards, plus a **Custom** date-range card.

### Calendar tab
- One row of compact cards: Under 1 month · 1 to 3 months · 3 to 6 months · 6 to 12 months · More than 1 year · **Custom**
  - Counts come from the same backend call as Pending → Time Wise (`fetchPendingTimeWise`)
  - The `Under 3 months (Total)` row is hidden here (it repeats the first two)
  - Cards share the width on tablet/desktop; on phones the row scrolls sideways (min card width 112 px) instead of squashing text
- Tapping a card opens the filtered pending list; the page title is just the period (e.g. `Under 1 month`), without the `Time Wise - ` prefix
- **Custom** opens a new date-range panel (`widgets/date_range_sheet.dart`):
  - presets: Today, Yesterday, Last 7 / 30 days, This / Last month, Last 3 months, This year
  - From / To boxes (no future dates, keeps From ≤ To), "N days selected" summary, Cancel / Show cases
  - bottom sheet on phones, centred dialog on wider screens
  - lists pending cases with `start_date` / `end_date` (inclusive, matched on registration date by the backend); title shows the dates

### Shared card
- The Time Wise row moved from `pending_hub_screen.dart` into `widgets/pending_time_wise_card.dart` and is used by both screens. **The Pending hub looks and behaves exactly as before** (full-width rows, `Time Wise - …` titles).

### Removed
- The old Calendar reports screen code in `dashboard_screen.dart` (~600 lines). `MonthlyCrimeComparativeTable` and `SummonsWarrantReportTable` are **kept** — the module hubs still use them; Sam/Warrant reports stay reachable from the Sam/Warrant hub.

## Reviewer notes
- Frontend only; no backend or API changes.
- The Custom card has no count (the backend only returns counts for fixed buckets), so it shows "Pick dates".

## Testing
- `flutter analyze` on changed files: no issues; `dart format --set-exit-if-changed` (CI check): clean
- `test/widget_test.dart`, `test/dashboard_tiles_routing_test.dart`: pass
- Throwaway widget tests (not committed): card row at 320 / 375 / 768 / 1024 / 1440 px — no overflow, equal card heights, single row; date-range panel at 320 / 375 (bottom sheet) and 1440 (dialog) — presets update the day count, Show cases returns the range, Cancel returns nothing
- Release web build compiles; not clicked through after sign-in (shared DB connection pool was full during testing)

🤖 Generated with [Claude Code](https://claude.com/claude-code)

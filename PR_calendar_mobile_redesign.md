## Summary

Redesigns the dashboard **Calendar** tab (pending Time Wise view) so it fits the app's navy/gold theme, works well on phones without scrolling, and makes every card obviously clickable.

### Summary card (new)
- Navy gradient card: total pending cases ("123 cases open"), a bar split by how long cases have been pending, and a note when anything is pending for more than a year.
- **Clickable** — shows "View all ›" and opens the list of **all pending cases** (`FilteredPendingScreen` with no date filter).

### Period cards
- All five period cards (Under 1 month … More than 1 year) now use the app's **navy theme** (previously mixed green/blue/orange/red).
- Each card shows its **share of pending cases** as a small bar with a percentage.
- The Custom card now has the **same width and height** as the others ("Any date range" note in place of the share bar).

### Phone layout (< 600 px)
- Compact header and compact cards in a **3 × 2 grid** (Custom is the 6th card) so the whole tab fits on one screen — no scrolling, no sideways scrolling.
- Tablets / desktop keep **one row of six equal cards**.

### Hover
- New reusable `widgets/hover_lift.dart`: on mouse hover a card lifts 3 px, gains a navy shadow and outline (gold on the dark summary card), and the cursor becomes a pointer. No effect on touch devices (they keep the tap ripple).
- Applied to the period cards, the Custom card and the summary card. The Pending hub's Time Wise rows share the same card widget, so they get the hover too.

## Reviewer notes
- Frontend only; no backend/API changes.
- `pending_time_wise_card.dart` gains `share`, `compact` options; the Pending hub uses the defaults and is otherwise unchanged.
- The unused per-period light palette and the separate phone "Custom range" button were removed; `pendingPeriodColorOnDark` is kept for the summary bar.

## Testing
- `flutter analyze` on changed files: no issues; `dart format --set-exit-if-changed` (CI check): clean
- `test/widget_test.dart`, `test/dashboard_tiles_routing_test.dart`: pass
- Throwaway widget tests (not committed):
  - all six cards identical size — wide 768 / 1024 / 1440 px (114×151, 157×151, 226×151) and phone 360 px (159×93); compact grid equal heights at 320 / 360 / 412 px, no overflow
  - hover: card lifts 3 px, pointer cursor, returns to rest when the mouse leaves
- Checked in the running app (release web build, signed in): phone 360×740 and 390×844 — whole tab visible without scrolling; desktop row; Custom opens the date-range sheet

🤖 Generated with [Claude Code](https://claude.com/claude-code)

**Title:** feat(crime-forms): stolen property by type, person cards, panchanama ticks

## What changed

**Stolen / recovered property**
- One line per property type with its own pickers: precious metal, animal / cattle, electronic items, diamond & stone, cash notes (total worked out automatically), ATM like cash, vehicle type, metal wire, building material, religious and agricultural items
- Recovered property is entered on the stolen rows (extent, note, "returned / other"), shown in its own section; "handed over to" removed
- House-breaking theft stolen property now works like Theft

**Person cards**
- Robbery / Dacoity: deceased and injured person cards with ticks and their own dates (post-mortem tick, no Aadhaar / PAN for the deceased, no PAN for the injured, one-column address)
- Murder: deceased persons split into known / unknown
- AD: deceased person cards, investigation sub-tabs
- Attempt to Murder: injured persons list, panchanama ticks; post-mortem / FSL removed

**Common form engine**
- A Yes / No radio is drawn as a single checkbox tile
- A dense layout for compact person cards (field, dropdown and label sizes)
- `part_of` / `recovery_of` field layouts, so a list's fields can appear in their own tab or section
- **Fix:** "setState() called during build" red box on Inquest & Exhumation Panchanama. A tick that loaded already ticked but with no date filled in "now" while the card was being drawn and told the form right away. The fill is now reported after the frame.

**Backend**
- crimetab migrations `0203`–`0255` (field and label changes for the above)
- New and updated tests for each change

## Why
Brings the crime-type forms closer to the official formats: property is recorded by type, and each deceased / injured person gets their own card instead of one shared block.

## Notes for reviewers
- 53 new migrations, numbered after `dev`'s latest (`0202`). If another branch adds a crimetab migration first, these will need renumbering or a merge migration.
- The migrations have **not** been applied to the shared Supabase database yet.
- `flutter analyze` is clean on `dynamic_control_factory.dart`. The full backend and Flutter test suites were not run before this PR.

🤖 Generated with [Claude Code](https://claude.com/claude-code)

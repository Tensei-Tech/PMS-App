## Summary

Restores the combined **DAR/IRAD** and **NAFIS/Fingerprint** dashboard tiles, which had reverted to separate DAR / IRAD / NAFIS tiles.

## Why

- `725b933` (29 Oct) merged the DAR and IRAD tiles into one **DAR/IRAD** tile (opens DAR and IRAD tabs) and renamed NAFIS to **NAFIS/Fingerprint**.
- `998567a` (30 Oct, PR #133) made dashboard tools database-driven: migration `0136_dashboard_tools_configuration` seeds `module_settings (dashboard, tools)` with the **older** separate names (NAFIS, DAR, IRAD).
- The dashboard now replaces its built-in tile list with that database list (`dashboard_screen.dart`, `ServiceData.dashboardTools = dynamicTools`), so the database's old names won.

## What changed

New migration `backend/apps/crimetab/migrations/0160_restore_dar_irad_nafis_tiles.py` (depends on `0159_merge_20261030_1604`). It edits only three entries in the `dashboard` / `tools` setting:

| module_key | change |
|---|---|
| `dar` | label → `DAR/IRAD` |
| `irad` | `is_active` → `false` (hidden, not deleted) |
| `nafis` | label → `NAFIS/Fingerprint` |

- Other tiles untouched; reversible (`backwards` restores DAR / IRAD / NAFIS); idempotent; no-op if the setting row is missing.
- No frontend change needed: the app already opens the combined screens for these labels (`DarIradScreen.title`, `NafisFingerprintScreen.title`).

## Reviewer notes

- ⚠️ **Already applied to the shared Supabase database** (`migrate crimetab 0160_…` — it was the only pending migration). Please merge soon so no other branch creates a conflicting `crimetab` `0160`.
- `GET /api/categories/dashboard-tools/` now returns: Licence, Tadipar, Repeat Offender, ITSSO, NAFIS/Fingerprint, DAR/IRAD, E-Learning.
- Anyone editing the `dashboard`/`tools` seed in future: please keep the combined tiles.

## Testing

- Ran `forwards` / `backwards` against an in-memory SQLite DB (`config.settings_test`) seeded from migration 0136: correct labels, IRAD hidden, all other tiles unchanged, rerun is a no-op, reverse restores the original list exactly, missing row is skipped.
- After applying to the shared DB: API response checked; dashboard in the running app shows DAR/IRAD and NAFIS/Fingerprint with no separate IRAD tile.

🤖 Generated with [Claude Code](https://claude.com/claude-code)

## Summary

Two user-facing rename fixes:

1. **CiCL labels in the CiCL (Juvenile) tab drill-downs** — the tab was renamed via `TranslationHelper`, which only matches the exact label `Juvenile`, so composite labels kept the old name. Now:
   - `Juvenile — Summary` → `CiCL — Summary` (frontend fallback **and** backend `ui-config` in `public_master/views.py`)
   - `Juvenile - Under 1 month` etc. → `CiCL - …`
   - `Name of juvenile` column → `Name of CiCL` (table + PDF exports)
   - Empty states, error messages, `Add CiCL`, PDF file names
2. **App name `Khakhi Diary` → `PMS`** everywhere users see it:
   - l10n app name in all 11 languages (`खाकी डायरी`, `ખાખી ડાયરી`, … → `PMS`) and the translated "Integrated via … Enterprise Portal" banner line
   - Dashboard banner, About page (title, name, ©), PDF headers/footers (common form, module PDFs, Preventive, Missing Persons)
   - Android `android:label`, iOS `CFBundleDisplayName`/`CFBundleName`, web `manifest.json` (was the default `police_management_app`)
   - Update-installer prompt, `pubspec.yaml` description, comments, spec HTML

## Intentionally unchanged

Changing these would break things, so they still say khakhi:
- Dart package `khakhi_diary` (imports) and the `khakhiDiary` l10n key
- Firebase project `khakhi-diary`, Android `applicationId` / iOS bundle id `com.tenseitech.khakhidiary` (login, push, storage, in-app updates)
- Keystore / `KHAKHI_*` signing secrets and APK file names in CI
- Data keys `form_sub_category` / `form_module_label` = `Juvenile` (DB values)

## Reviewer notes

- Text-only swaps: 93 lines changed across 44 files, no logic changes.
- The "CiCL — Summary" title is served by the backend, so the deployed backend needs a redeploy for it to show; the app falls back to the same text otherwise only when the config is missing.
- Installed APKs show `PMS` after the next CI build.

## Testing

- `flutter test test/widget_test.dart test/dashboard_tiles_routing_test.dart test/category_display_names_test.dart` — all pass
- Release web build: no `Khakhi Diary` / `Name of juvenile` left in the compiled bundle; app loads to Sign In
- Backend `GET /api/master/ui-config/` returns `"title": "CiCL — Summary"`

🤖 Generated with [Claude Code](https://claude.com/claude-code)

# Changelog

## Unreleased

- Select published copy by language, script and region in the gate, all four builders and the direct API. Existing callers can still read the original from `decision.content`.
- Add `AppControlText` for translated text, keyboard dismissal for optional dialogs, guarded focus restoration and an accessible banner above the host.
- Read single-language and localized data. Publishing translations requires the database migration `20261217213411` and the matching console.

## 1.0.1

- Restrict HTTP access to the emulator alias `10.0.2.2` to Android debug builds. Use HTTPS for hosted projects.

## 1.0.0

- Adds build-based update policies, timed maintenance, announcements and release notes for Flutter apps on iOS and Android.
- Exposes a shared Dart evaluator and controller, a root gate with English and French defaults, and four independent custom builders.
- Includes a standalone example, isolated Supabase reads and expiring on-device caching.

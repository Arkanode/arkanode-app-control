# Verification record

Local checks on 17 December 2026 used fictional data, local Supabase CLI 3.6.0 with PostgreSQL 17, Flutter 3.50.2, Dart 3.14.2, macOS 27.3 on Apple silicon and Xcode 27.3. No customer project, private signing identity or live policy was involved.

## 1.1.0 candidate checks on 22 December 2026

The candidate uses SDK 1.1.0 and console 1.1.0+3. The [qualification checklist](qualification.md) tracks the remaining release work.

### GitHub Actions

[Run 51002898908](https://github.com/Arkanode/arkanode-app-control/actions/runs/51002898908) passed all five jobs on [96f7544](https://github.com/Arkanode/arkanode-app-control/commit/96f75443c1216aa4a306784cb2107a243999ba972d274ba899b19cf6ba7a3843). The first attempt on the previous commit failed before any jobs started. The Apple job now installs the verified Flutter revision directly.

| Job | Verified result |
| --- | --- |
| Flutter 3.50.2 | Application lockfiles, formatting, analysis and standard Flutter tests passed for all three modules. The SDK publication dry run reported zero warnings. Both debug and release example APKs built. |
| Supabase SQL | Fresh local stack using CLI 3.6.0, three migrations, client settings check and SQL contract passed. |
| Supabase upgrade | The two-migration 1.0.1 fixture, localized migration, identity and history checks, restore and full SQL contract passed on a separate local stack. |
| Release files and history | The link and version checks, source and SDK archives and checksums passed. Gitleaks reported no matches in the scanned Git history and extracted source and SDK directories. |
| iOS Simulator and macOS archives | The example compiled for iOS Simulator. The macOS release package passed both architecture checks, local signature verification, version, license and notice checks. All three archive checksums passed. |

These jobs build and verify locally on the runners. They do not publish artifacts, sign with Developer ID, notarize or install from a store.

### Release workflow regression checks

On 22 December 2026, two disposable repositories exercised the corrected [workflow](../.github/workflows/ci.yml) and [scanner](../tool/scan-secrets.sh).

- **Upgrade** — In the candidate checkout, a deliberately edited historical migration would fail if executed. A fourth migration required the original announcement and the new translation column. The starting migration directory matched the `v1.0.1` tag exactly. Supabase CLI 3.6.0 applied the localization migration followed by the fourth migration on a local native stack. The upgrade assertions and SQL contract passed.
- **History** — A synthetic token appeared only in a merge resolution and was removed in the next commit. Gitleaks 8.30.1 reported zero findings with `--all` alone and one with `--all --diff-merges=first-parent`.

### Additional local checks

| Check | Result and boundary |
| --- | --- |
| Flutter 3.50.3 and Dart 3.14.3 on Apple silicon | Both application lockfiles resolved offline with enforcement. Formatting and analysis passed for all three modules. The x86_64 3.50.2 toolchain could not initialize in the restricted environment. CI retains 3.50.2. |
| Flutter tests | All 77 tests passed across ten test files, with 48 SDK, 8 example and 21 console tests. Each file was compiled with the Flutter frontend and run directly by `flutter_tester` with assertions and test fonts. The standard `flutter test` runner could not bind a local socket. Repeat it in CI. |
| PostgreSQL | The SQL contract passed on a new schema and an upgrade from the two 1.0.1 migrations using PostgreSQL 17.5 in PGlite 0.3.16 with simulated roles, Auth table and identity function. The [original announcement](../supabase/tests/before_upgrade.sql) survived the migration, translation and [restore checks](../supabase/tests/after_upgrade.sql). This does not test Supabase services or hosted Auth. |
| Source archives | Both source archives passed checksum, license, third-party notice and SDK file comparison checks. An independent Flutter project resolved the extracted SDK offline. Its quick start compiled and three smoke tests passed for widget construction, update-only defaults and store destinations with injected iOS and Android platforms. No device or store connection was used. |
| Native builds and services | Gradle socket creation, Xcode package resolution and the native Supabase runtime were blocked by the local environment. See the runner results above for build coverage. Hosted workflows and physical phones remain unverified. |
| External checks | The SDK dry run listed the package, license, third-party notices and wrapper, then failed to reach pub.dev. Gitleaks could not be downloaded. Both checks subsequently passed on GitHub Actions. |

## Multilingual source before 1.1.0

The [accessibility audit](accessibility.md) records the findings, fixes, native checks and remaining manual work. The Flutter and database versions above also apply to this pass.

| Area | Verified on the current source |
| --- | --- |
| [SDK](../packages/arkanode_app_control/test/) | 48 tests, including endpoint validation, language fallback, malformed data, offline selection, keyboard focus, semantics, light and dark themes, large text and right-to-left copy. |
| [Example](../packages/arkanode_app_control/example/test/workflow_test.dart) | 8 tests, including translated content in default, custom and direct modes. |
| [Console](../apps/admin/test/) | 21 tests, including sign-in URL checks, project labels, keyboard order, invalid fields, enlarged text, preview, comparison by language, recovery after a failed save and restore. |
| [Database](../supabase/tests/contract.sql) | The three migrations and SQL contract passed on a new local database and a database upgraded from the first two migrations. Existing text, IDs and history survived. A pre-translation revision could be restored. |
| [Live workflow](../apps/admin/tool/local_workflow_test.dart) | Four tests passed across the two projects and both platform targets. The console preview and SDK selected the same French text for `fr-CA`. A translation-only edit kept the announcement ID and dismissal. A restore brought back the earlier language map. |
| Native builds | Compiled the Android debug APK, iOS Simulator example and macOS release console. The macOS application passed local signature verification. |

The archive checks and versioned release record below describe the **1.0.0 baseline**. Those archives predate the language migration and subsequent accessibility fixes.

### Project URL checks

On 18 December 2026, Flutter 3.50.2 analysis and all 77 tests passed across the three modules. The macOS release build succeeded. The [sign-in test](../apps/admin/test/console_test.dart) checks that the console rejects `http://10.0.2.2:25001` before creating an API client. The [SDK test](../packages/arkanode_app_control/test/controller_test.dart) covers loopback, alternative address forms and HTTPS on the desktop.

On an Android API 36 emulator, a separate Flutter 3.50.3 debug check accepted `http://10.0.2.2:25001` and rejected `http://10.0.2.3:25001`. These checks used no live credentials or physical devices.

## Automated checks for 1.0.0

| Area | Result |
| --- | --- |
| [SDK](../packages/arkanode_app_control/test/) | 29 tests passed. Integer thresholds, priority, offset-aware deadlines, unavailable and invalid responses, retries, caching, display state and lifecycle. |
| [Example](../packages/arkanode_app_control/example/test/workflow_test.dart) | 8 tests passed. Three modes on two platforms plus the English and French simulations. |
| [Console](../apps/admin/test/) | 13 tests passed. Sign-in, expiry, authorization, review, publishing, conflict recovery, history, rollback, keyboard focus and the 520 × 500 minimum window. |
| [Live workflow](../apps/admin/tool/local_workflow_test.dart) | Two platform tests on each of two local projects. The real Auth and REST endpoints connected the console API to SDK checks using an injected build number. The preview and mobile decisions agreed for equivalent local state. |
| [Database](../supabase/tests/contract.sql) | SQL contract passed on a new local project and an upgraded one. Unauthorized users could neither change content nor read history. Stale and cross-target restores, expired maintenance and a forced audit failure did not change live settings. |
| Concurrent publishers | Two real HTTP requests for the first publication returned one successful revision and one revision conflict. Both a signed-in non-administrator and an unsigned client could read published content. Neither could write it. |

To repeat the suite from the repository root, follow the [contribution guide](../CONTRIBUTING.md). The [live workflow instructions](../apps/admin/README.md) require a separate disposable project.

All three modules passed formatting and static analysis. Tests exercise deep links, restored routes, large text, labeled controls, preserved drafts, and failure to open a store. Additional regression cases cover out-of-order network responses, skipped releases, downgrade, release notes waiting behind maintenance, withdrawal of a queued message, and multiple deferrals across a rollback.

## Setup rehearsal

The [manual path](supabase-setup.md) used a newly provisioned local database. The [assistant path](assistant-setup.md) used an independent local database upgraded from the schema-only migration. Tests created confirmed fictional identities using the local administrative Auth API. The Dashboard click path was reviewed separately. Both projects passed the guide’s SQL permission query, first-grant and repeated-grant checks, plus the same API and client workflows. Repeating migration and grant checks left the account and grant counts, previous settings and history digest unchanged. Test builds also accepted the public environment file format used in the guide.

During development, tests revealed a system-back routing issue, a console layout overflow and a hidden sign-out action, inconsistent date parsing, lost local dismissals across modules and lost deferrals after rollback. The corrected implementations passed the affected tests before packaging.

## Native checks

- **macOS** — Built the universal console and ran a separate debug copy on Apple silicon against local Supabase. Signed in, changed an Android rule, inspected the required-update warning, confirmed availability, published, verified readback, discarded a maintenance draft, opened private history and signed out. Inspected the rendered login, policy, review, preview and history screens.
- **Android 16 emulator and iPhone 16 simulator on iOS 27.2** — Installed the example at build 145 and then installed build 150 over it. Both devices showed the release notes after the upgrade and kept them hidden on restart. Tested the console-independent public path with an anonymous client.
- **Default views, custom builders and direct API** — An isolated integration runner drove all six combinations on these virtual devices against a local Supabase project. Each mode used 13 checkpoints, including a recommendation, deferral, mandatory override, simulated store return, recovery, upgrade, banner, dialog, maintenance, higher minimum and a restore. The test runner controlled the reported build and store result during this matrix. It checked the other platform’s revision history and a second app after every checkpoint. No administrator credential was embedded in a mobile app.
- **Offline behavior** — Removed the example’s local API port mapping on Android. A cold start retained valid maintenance. Its actual deadline elapsed, revealing a cached required update. The requirement remained through a failed retry and cleared after the connection returned and the withdrawn policy could be read.
- **Accessibility** — Verified TalkBack focus on the version label, update and deferral buttons with text scaled to 180% on the Android emulator. Keyboard activation of **Later** worked. Raising the minimum suppressed that action, and system back kept the blocker visible. Automated checks also cover French controls and large text. The focus check did not assess the quality of synthesized speech.

## Archive checks

The [1.0.0 packaging script](../tool/package.sh) built the console from an extraction of the committed source. Each source and SDK file matched the checkout, including executable permissions. SHA-256 checks passed for all three archives. All copies of the Apache license matched. The SDK included the example and the Flutter template license. The console ZIP included dependency notices. Scans found no developer checkout paths, test credentials, private signing keys, team identifiers or project keys in the extracted files.

The three modules passed analysis and all 50 Flutter tests from the extracted archives. The SDK passed `dart pub publish --dry-run` with zero warnings. A new Flutter app resolved its only App Control dependency from `vendor/arkanode_app_control` inside the host, using the extracted SDK. The app used the quick start with only updates enabled. On both virtual devices, build 145 showed the required screen, offered **Later** after the minimum dropped to 140, then showed the host content after withdrawal. The test restarted the host between changes.

The macOS executable and embedded frameworks contained both arm64 and x86_64 code. A separate copy installed from the ZIP passed strict code signature verification with sandbox and outbound client entitlements. It opened a window from a fresh Applications directory with no Flutter environment after the build directory had been removed. This test used the same Apple silicon Mac, without a second OS installation.

## Limits before public distribution

No physical phones, live App Store or Google Play installation, phased rollout, hosted Supabase deployment, VoiceOver session or Intel Mac runtime were verified. A simulated store return cannot establish real listing availability. The local macOS app has an ad hoc signature. Developer ID signing, notarization, publication to pub.dev and external hosting remain separate release operations.

Test real store availability with a non-production policy before requiring a release. Include supported OS versions, regions, device families and rollout cohorts. Verify that opening a store and returning without installing still blocks access. Then install the eligible build and verify that the notes appear once.

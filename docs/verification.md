# V1 verification record

Local checks on 17 December 2026 used fictional data, local Supabase CLI 3.6.0 with PostgreSQL 17, Flutter 3.50.2, Dart 3.14.2, macOS 27.3 on Apple silicon and Xcode 27.3. No customer project, private signing identity or live policy was involved.

## Automated checks

| Area | Result |
| --- | --- |
| [SDK](../packages/arkanode_app_control/test/) | 29 tests passed. Integer thresholds, priority, offset-aware deadlines, unavailable and invalid responses, retries, caching, display state and lifecycle. |
| [Example](../packages/arkanode_app_control/example/test/workflow_test.dart) | 8 tests passed. Three modes on two platforms plus the English and French simulations. |
| [Console](../apps/admin/test/) | 13 tests passed. Sign-in, expiry, authorization, review, publishing, conflict recovery, history, rollback, keyboard focus and the 520 × 500 minimum window. |
| [Live workflow](../apps/admin/tool/local_workflow_test.dart) | Two platform tests on each of two local projects. The real Auth and REST endpoints connected the console API to SDK checks using an injected build number. The preview and mobile decisions agreed for equivalent local state. |
| [Database](../supabase/tests/contract.sql) | SQL contract passed on a new local project and an upgraded one. Unauthorized users could neither change content nor read history. Stale and cross-target restores, expired maintenance and a forced audit failure did not change live settings. |
| Concurrent publishers | Two real HTTP requests for the first publication returned one successful revision and one revision conflict. Both a signed-in non-administrator and an unsigned client could read published content. Neither could write it. |

To repeat the offline suite from the repository root, run these commands. The [live workflow instructions](../apps/admin/README.md) require a separate disposable project.

```sh
set -e
for module in packages/arkanode_app_control packages/arkanode_app_control/example apps/admin
do
  (
    cd "$module"
    flutter pub get
    dart format --output=none --set-exit-if-changed lib test
    flutter analyze
    flutter test
  )
done
dart format --output=none --set-exit-if-changed apps/admin/tool
```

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

## Limits before public distribution

No physical phones, live App Store or Google Play installation, phased rollout, hosted Supabase deployment, VoiceOver session or Intel Mac runtime were verified. A simulated store return cannot establish real listing availability. The local macOS app has an ad hoc signature. Developer ID signing, notarization, publication to pub.dev and external hosting remain separate release operations.

Test real store availability with a non-production policy before requiring a release. Include supported OS versions, regions, device families and rollout cohorts. Verify that opening a store and returning without installing still blocks access. Then install the eligible build and verify that the notes appear once.

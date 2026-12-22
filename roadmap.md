# Arkanode App Control — Roadmap

**V1 goal** — Give teams a Flutter console for macOS and one modular Flutter SDK for iOS and Android. A team can manage one app and platform independently, see the effect of a change, and restore an earlier setting.

The [product vision](vision.md) defines the expected behavior. The [development guidelines](agents.md) describe the checks to run. The project and SDK use the [Apache License 2.0](LICENSE).

## V1 scope

| Feature | First working demonstration |
| --- | --- |
| Update management | Recommend a release, make a minimum build mandatory, and lift the requirement. |
| Maintenance mode | Temporarily block access, explain the interruption, and reopen early or at the deadline. |
| In-app messages | Publish a dismissible banner or dialog and withdraw it. |
| What’s New | Show release notes once after a real upgrade to the target build. |
| Change history and rollback | Inspect an authorized change, preview its reversal, and restore it without erasing history. |

The final section records additional ideas. None of those ideas is required to complete V1.

## Development sequence

| Steps | Prerequisites | Verifiable outcome |
| --- | --- | --- |
| 1 and 2 · Supabase | Development environment | Apps can read published content. Authorized changes create private history entries. |
| 3 · Decision logic in Dart | Data contract from step 2 | The SDK and console preview agree on eligibility and display order. |
| 4 and 5 · Flutter SDK | Steps 2 and 3 | The example app demonstrates all four user-facing features before the console is available. |
| 6 and 7 · macOS console | Steps 2 and 3 | An administrator can publish, inspect, and restore settings without editing the database directly. |
| 8 · End-to-end testing | Working SDK and console | A team can reproduce all five scenarios on test targets and verify isolation. |
| 9 and 10 · Documentation and distribution | Step 8 verified | Another team can install and use the release with its own Supabase project. |

Steps 4 and 6 can proceed in parallel once step 3 is complete. Check off each task after verifying it. Record the results of each step and any testing limitations.

## 1. Set up Supabase for development

- [x] Initialize the [local Supabase environment](https://supabase.com/docs/guides/local-development/cli-workflows) and prepare an isolated test project for device testing.
- [x] Document each environment setting, where it comes from, and where to use it. Provide sample values for the project URL and publishable key. Keep administrative secrets out of the repository and client apps.
- [x] Prepare versioned migrations in `supabase/migrations/`. Keep demo data separate from deployable migrations. Plan for two fictional apps, each on iOS and Android.
- [x] Record any manual configuration steps as you go, especially authentication settings.

**Acceptance check** — A clean local installation starts with the project configuration. The public settings connect to the test project. No development operation targets production.

**Verified on 2026-12-17** — The [local setup](supabase/README.md) started from a clean checkout with separate development and device databases. The migration worked with and without demo data. Neither client role could access the private schema. iOS Simulator and Android Emulator reached Auth and the Data API with the publishable key. See step 8 for Flutter verification and external testing limits.

## 2. Define public content, administrator access, and private history

- [x] Create `app_update_policies` with one row per `(app_id, platform)` pair. Support `ios` and `android`, a `latest_version` label, a positive integer `latest_build`, an optional `min_build`, and an optional public `message`.
- [x] Enforce `0 < min_build <= latest_build` in the database whenever a minimum is set. Accept `NULL` to remove the requirement. Derive the requirement from the threshold without storing a separate boolean.
- [x] Store maintenance status, a public explanation, and an end time for each target. Validate the deadline at activation. Allow an early stop without editing the update policy.
- [x] Store one active message per target with a stable publication ID, title, body, and banner or dialog presentation. Support withdrawal. Store release notes separately by app, platform, and build.
- [x] Configure Supabase Auth and app-level permissions. Define a way to create the first administrator that prevents ordinary users from granting themselves that role.
- [x] Define SQL grants and [row-level security policies](https://supabase.com/docs/guides/database/postgres/row-level-security). Let apps read only published content, including before sign-in. Restrict writes and history reads to administrators authorized for the target app.
- [x] Record the actor, server time, target, feature, revision, and previous and new values in a private history entry in the same transaction as each change. Support restoring a single revision as a new authorized change. Reject stale or invalid restores.
- [x] Test migrations on an empty database and an existing test database. Exercise both public and private data as an anonymous visitor, a signed-in user, and an administrator authorized for only one app.

**Acceptance check** — An anonymous visitor receives only published content or an empty result. Unauthorized writes and history reads fail. A failed history write leaves the live data untouched. Existing data survives a schema upgrade.

**Verification** — The [V1 migration](supabase/migrations/20261217193700_app_control_v1.sql) passed the [SQL contract tests](supabase/tests/contract.sql) on a fresh instance and an upgrade. Two simultaneous first publications over HTTP produced one revision and one conflict. A forced audit failure preserved both live data and history. Both local development stacks have been upgraded.

## 3. Implement and test the decision logic in Dart

- [x] Create the package in `packages/arkanode_app_control/` and copy the project license to `packages/arkanode_app_control/LICENSE`. Put the decision logic in a Dart library that the SDK and macOS console can use without networking, storage, or native mobile APIs.
- [x] Compare strictly increasing integer build numbers within each app and platform. Use the version label only for display.
- [x] Test the thresholds below, installed builds newer than the policy, missing policies, and invalid data. Distinguish invalid responses from valid responses with no policy.
- [x] Evaluate maintenance against the current time, release notes against the upgrade and display history, and messages against their publication IDs. Ignore disabled features.
- [x] Test the proposed priority order **active maintenance → required update → What’s New → recommended update → in-app message**. Show one view at a time. Leave lower-priority items pending while they remain eligible.

| Minimum build | Latest build | Installed build | Expected decision |
| --- | --- | --- | --- |
| 140 | 150 | 139 | Update required |
| 140 | 150 | 140 or 149 | Update recommended |
| 140 | 150 | 150 or 151 | Normal access |
| 150 | 150 | 149 | Update required |
| `NULL` | 150 | 139 | Update recommended |

**Acceptance check** — Unit tests cover the table and overlapping features. With no update policy, only active maintenance can still block access. Expired maintenance reveals any remaining update requirement. Invalid responses remain distinguishable from removal.

**Verification** — [Shared Dart logic](packages/arkanode_app_control/lib/control_core.dart) and its [tests](packages/arkanode_app_control/test/arkanode_app_control_test.dart) cover every threshold above, invalid content, feature priority and display history. The SDK license matches the root license.

## 4. Connect the Flutter plugin to Supabase

- [x] Add iOS and Android plugin support to the package. Create the host app in `packages/arkanode_app_control/example/` to test the SDK independently of the console.
- [x] Configure the public connection, app ID, enabled features, and relevant store listings. Detect the platform and installed build. Fetch published data without changing the host app’s Supabase session or reading administrator history.
- [x] Check at launch and on resume when needed. Define and test the network timeout, refresh interval, and offline cache lifetime. Ignore late responses if a newer response has already taken effect.
- [x] Isolate cached content by source, app, platform, and feature. Clear the affected item after a valid empty response. On failure, use the last valid value until expiration. Respect maintenance deadlines offline. Allow access if no valid blocker remains.
- [x] Track the first observed build, pending upgrade, displayed release notes, and dismissed messages locally. Separate these records from the network cache. Keep update deferral specific to the session and target build.

**Acceptance check** — The example app can run with updates alone or all four features. Test offline startup, expiry, restored connectivity, and an upgrade while data is cached. An invalid announcement cannot clear an active update requirement.

**Verification** — The [SDK](packages/arkanode_app_control/README.md) and [host example](packages/arkanode_app_control/example/README.md) run on iOS Simulator and Android Emulator with a local project. Automated tests cover update-only mode, invalid responses, independent expiry, timing, storage and stale results. Network and display state use separate keys.

## 5. Deliver default views, custom widgets, and a Dart API

- [x] Place `AppControlGate` at the root of the app. Preserve navigation and form input during checks. Cover deep links, state restoration, and system back navigation.
- [x] Deliver an accessible, localizable update screen showing the version, message, and actions to open the store or check again. Offer **Later** only for recommendations. For required updates, `defer` is `null`.
- [x] Build a maintenance screen with the explanation, local return time, and **Check again**. Reevaluate at the deadline, even without a network response.
- [x] Add a dismissible banner and dialog for announcements. Provide a What’s New view that appears once after an upgrade to the matching build. Do not mark hidden content as displayed.
- [x] Expose `updateBuilder`, `maintenanceBuilder`, `messageBuilder`, and `whatsNewBuilder`. Let the app replace each view independently. Keep access control in the gate and expose the same actions as the default views.
- [x] Demonstrate the Dart API without built-in UI. Show how the host enforces blocking decisions and reports display and dismissal. Make the three integration modes easy to compare in the example app.
- [x] Use the App Store and Google Play listings configured by the host app. Handle failures to open the store. On return from the store or when the user selects **Check again**, immediately recheck the installed build and policy.

**Acceptance check** — Run the same [Flutter plugin scenarios](https://docs.flutter.dev/testing/testing-plugins) across all three integration modes. Verify equivalent decisions, accessible controls, and no stacked screens. A deferral or a store visit without installation cannot bypass an active requirement.

**Verification** — The [gate tests](packages/arkanode_app_control/test/gate_test.dart) and [six platform and mode combinations](packages/arkanode_app_control/example/test/workflow_test.dart) pass, including navigation restoration, custom widgets, form state, large text and semantic actions. The Android emulator also confirmed system back and a failed store launch cannot bypass a required update. Real store installs remain a separate check.

## 6. Build the Flutter admin console for macOS

- [x] Initialize `apps/admin/`, connect it to the team’s Supabase project, and clearly identify the active environment.
- [x] Handle sign-in, sign-out, session expiration, and access denial. Distinguish an empty list from a network error or insufficient permissions.
- [x] Reject non-loopback HTTP before macOS sign-in. Verify the [console and SDK regressions](docs/verification.md#project-url-checks) and retain Android debug access to the emulator host.
- [x] List the apps the administrator can manage and show iOS and Android settings separately. Allow a first publication on an authorized target with no existing data. Keep the selected app and platform visible across all five sections.
- [x] Verify keyboard navigation, readability, and layout as the window resizes.

**Acceptance check** — Administrators see their apps and the actual policy values for each platform. Accounts without permission cannot publish changes, even through a direct API call.

**Verification** — The [macOS console](apps/admin/README.md) compiled for Apple silicon and Intel. The native app signed in against an isolated Supabase project, published Android settings, verified the resulting revision, loaded history and signed out. Widget checks covered the 520 × 500 minimum window, resizing, keyboard focus, English and French, access denial and session expiry.

## 7. Publish changes and restore prior settings

- [x] Accept the display version, latest available build, minimum supported build, and optional message. Flag invalid values before saving.
- [x] Connect the **Require this version** checkbox to the minimum build. Preserve the previous minimum when an administrator publishes a later optional release. Allow administrators to lower or clear the minimum explicitly.
- [x] Start maintenance with a message and end time. Show the remaining window and allow an early stop. Warn before interrupting access.
- [x] Preview, publish, replace, and withdraw a banner or dialog. Edit and publish release notes for a specific build without changing its minimum supported build.
- [x] Show current and proposed values and use step 3 to preview what a user would see for the selected target, build, and time. Distinguish a fresh install from an upgrade.
- [x] Before requiring an update, prompt the administrator to verify that the build is available to the target devices, including during staged rollouts. Confirm the target and impact, save the policy, and read it back. Preserve the form input if the write fails.
- [x] Show private change history for the authorized target. Compare revisions, preview a restore, and confirm its impact before submitting it. Apply the same permissions and safety checks as a new publication. Detect conflicting edits before overwriting changes.

**Acceptance check** — Raise the minimum from 140 to 150, then publish build 151 as optional. Build 149 must stay blocked. Lower the minimum to 140 and verify access. Separately, restore a previous announcement from history. Verify that the update settings and unrelated targets are untouched and the restore appears as a new entry.

**Verification** — [Console tests](apps/admin/test/console_test.dart) cover review, withdrawal, restore, draft preservation and conflicts. The [live workflow test](apps/admin/tool/local_workflow_test.dart) exercised both platforms on a fresh and an upgraded project, including builds 140, 149, 150 and 151, a stale restore, stable announcement identity and independent settings. The SDK and preview agreed with the same local display assumptions.

## 8. Test the full workflow on iOS, Android, and macOS

Use two fictional apps, A and B. Start with no published content for either app. Open app A at build 145 on both platforms. In the console, change only app A’s Android settings.

| Action | Expected result in app A on Android |
| --- | --- |
| Publish build 150 with a minimum of 140 | The user can select **Later** and continue. |
| Raise the minimum to 150 during the same session | At the next check, the deferral no longer applies and the update is required. |
| Leave the store without installing the update | The app remains blocked after the check. |
| Lower the minimum to 140 and select **Check again** | The user regains access without reinstalling the app. |
| Publish notes for build 150, require it again, and install it | The build satisfies the policy. The user sees the notes once. A restart does not repeat them. |
| Publish a banner, dismiss it, restart, and publish a new message as a dialog | The dismissed banner stays hidden. The new dialog appears and can be dismissed. |
| Start maintenance, require build 151 while maintenance is active, then end maintenance | Maintenance appears first. Once it ends, the user on build 150 must upgrade to 151. |
| Restore the previous update policy from history | The app regains access on refresh. The administrator sees a new history entry and earlier revisions remain available. |

- [x] Repeat the scenario with platforms reversed and with each integration mode. Verify at every step that the other platform and app B remain unaffected.
- [x] Test a fresh installation, skipped releases, downgrade, release notes waiting behind maintenance, and an announcement withdrawn before display. Check that offline maintenance expires at its deadline.
- [x] Attempt unauthorized history reads and restores, a stale restore, and a publication with a failed history write. Verify that none changes live settings.
- [x] Also test with the console closed, the network disconnected, a policy removed, concurrent responses, large text, and a screen reader.
- [x] Run formatting, analysis, and tests for each Flutter module. Record separate results for automated tests, simulators, physical devices, and flows verified through the actual stores.

**Acceptance check** — The console and SDK agree at every step. Before preparing the release, record successful checks, defects, and any tests that could not be completed.

**Verification** — The [verification record](docs/verification.md) separates 50 automated Flutter tests, the live Supabase suite, native console and simulator checks, TalkBack and offline recovery. All six native mode and platform paths passed. Actual store installations, physical devices, VoiceOver and hosted deployment are unverified.

## 9. Document manual and AI-assisted setup

Once the behavior is stable, turn the development notes into two setup paths that use the same migrations.

- [x] Write the Supabase setup guide from an empty project through creation of the first administrator. Cover public and secret settings, permissions, connecting the console, publishing test content, and restoring an earlier setting from private history.
- [x] Write the SDK integration guide covering feature selection, default views, custom builders, the Dart API, store references, build numbering, local display state, priority, offline limitations, and recovery from blocking states.
- [x] Prepare instructions for the AI assistant helping the end user. Start with a read-only inspection, ask only for missing information, explain planned changes, and use authorized local access without asking for secrets in the conversation.
- [x] Explain manual steps, required confirmations before destructive operations or changes that could block real users, how to resume after an interruption, and final checks.

**Acceptance check** — Follow each setup path on a separate test project. Verify all five V1 features, including all three update decisions. Confirm that unauthorized changes and history reads fail. Run setup again without duplicates or loss of data or history.

**Verification** — The [manual guide](docs/supabase-setup.md), [assistant instructions](docs/assistant-setup.md) and [integration guide](packages/arkanode_app_control/INTEGRATION.md) use the same schema and test plan. On separate disposable local projects, migration checks and scoped grants ran twice without duplicates or changes to prior history. The live client test covered all five features. The hosted commands were reviewed against CLI 3.6.0 help and were not applied to a cloud project.

## 10. Prepare the first open source release

- [x] Assign SDK and console versions. Document compatibility with database migrations and the Flutter versions actually tested. Write release notes and identify known limitations.
- [x] Prepare the macOS distribution and plugin archive. Check their contents, licenses, attribution notices, and example app. Verify that they contain no secrets and do not depend on private Arkanode accounts.
- [x] Install the console in a clean environment and integrate the SDK from its archive into an independent test app. Verify that neither depends on local paths from the developer’s machine.

**Acceptance check** — The tested artifacts are identified and ready for distribution. Track publication of the SDK and availability of the console separately.

**Verification** — The [1.0.0 release notes](docs/release-1.0.0.md) identify all three archives and their build procedure. The [archive checks](docs/verification.md) passed for the SDK in a new iOS and Android host and for the console in an isolated installation directory on Apple silicon. The SDK remains unpublished. The console is available locally with an ad hoc signature.

## 1.0.1 security update

- [x] Backport the macOS sign-in guard and cover URL rejection, loopback and project labels.
- [x] Verify the Android wrapper and Gradle distribution, and keep vulnerable bundled mail capture disabled. Test optional Mailpit 1.35.1 on loopback.
- [x] Add [Flutter and database checks](.github/workflows/ci.yml), [dependency monitoring](.github/dependabot.yml) and [private reporting instructions](SECURITY.md). See the [release checks](docs/release-1.0.1.md) for the scope of local testing.

## 1.1.0 candidate — Translated publications and accessibility

- [x] Apply an [additive migration](supabase/migrations/20261217213411_localized_content.sql) to store public text by language. Preserve untagged items, publication identity, private history and restores.
- [x] Use the same locale fallback in the SDK gate, custom builders, direct API, offline cache and console preview. Keep eligibility independent of language.
- [x] Edit complete language variants and review per-language differences before publishing or restoring.
- [x] Audit the SDK and macOS console. Add regression tests for keyboard focus, named controls, zoom, contrast, language, reading direction and iOS scrolling.
- [ ] Complete physical-device and spoken screen-reader checks with VoiceOver and TalkBack before making broader accessibility claims.

The [verification record](docs/verification.md) separates these results from the 1.0.1 patch. See the [audit](docs/accessibility.md) for reproduction steps and limits.

## 1.1.0 distribution

- [x] Align the SDK, console, application locks, changelogs and [release notes](docs/release-1.1.0.md). Add [contributor instructions](CONTRIBUTING.md) and [architecture](docs/architecture.md).
- [x] Exercise the SQL upgrade fixture with a pre-translation announcement, restore and preserved dismissal identity in embedded PostgreSQL. See [verification](docs/verification.md).
- [x] Verify the local source and SDK archives, including a clean Flutter host with simulated platforms.
- [x] Run the expanded [CI](.github/workflows/ci.yml) with the pinned Flutter and Supabase versions, native builds, full-history Gitleaks scan and SDK dry run. All five jobs passed on 22 December 2026. See the [CI results](docs/verification.md#github-actions).
- [x] Prepare the GitHub release draft for `v1.1.0` from [tested commit `1f48a95`](https://github.com/Arkanode/arkanode-app-control/actions/runs/51004368667). On 22 December 2026, both source archives and `SHA256SUMS` downloaded from the draft matched a fresh local build byte for byte. Repeat these checks if the release commit changes.
- [x] Verify that the upgrade starts from the released `v1.0.1` migrations and the history scan covers merge resolutions. See the [regression checks](docs/verification.md#release-workflow-regression-checks).
- [ ] Complete [hosted setup, device, store and accessibility qualification](docs/qualification.md) and a second permissions review.
- [ ] Publish approved source and SDK archives with checksums. Track pub.dev and Developer ID signed, notarized Mac distribution independently.

## 💡 Ideas beyond V1

These are candidates for discussion. Version labels indicate a possible sequence, with no release commitment.

### V1.1 candidates

| Idea | Example | Boundary to preserve |
| --- | --- | --- |
| Scheduling | Announce a future minimum build and enforce it on a chosen date. Schedule maintenance windows and message start and end times. | V1 starts maintenance immediately and lets it expire. General scheduling must account for time zones, cancellations, and store availability. |
| Feature flags | Disable a faulty bank sync feature while keeping export and the rest of the app available. | Toggle capabilities already shipped in the app. Keep authorization checks on the server. |
| Remote configuration | Change a supported setting such as a page size or a display limit. | Define typed values, validation, local defaults, and recovery for incompatible configurations. Never distribute executable code or secrets. |

### V2 candidates

| Idea | Example | Decision before implementation |
| --- | --- | --- |
| Version adoption statistics | See installed build distribution by app and platform before raising the minimum. | Define what is measured, the denominator, data minimization, consent where needed, retention, and aggregation. V1 collects no usage telemetry. |
| Progressive rollout | Enable an existing capability for a stable 5% group, then 25%, then everyone. | Decide how to keep groups stable, roll back safely, and protect privacy. Feature exposure is independent of whether the store has delivered a build. |

### Other ideas to explore

- **Maintenance options.** Add a countdown, advance warnings, and a read-only mode for apps and backends that can keep selected screens safe during an outage.
- **Communication controls.** Target build ranges and languages in addition to app and platform. Let teams set display frequency for service incidents, feature announcements, promotions, and end-of-support warnings.
- **Console dashboard.** Summarize active maintenance, minimum builds, published messages, and recent changes across apps. Keep global settings and per-app controls easy to distinguish.
- **Additional clients.** Explore a local web edition of the admin console and a Godot SDK for games. Treat integration into existing apps as separate work.
- **Native store flows.** Evaluate Google Play’s immediate in-app update flow on eligible Android devices while preserving the standard store link and the post-installation check.
- **Optional services.** Consider managed hosting, maintenance, or support while preserving the ability to run the open source project independently.

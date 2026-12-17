# Arkanode App Control — Development guidelines

Read [vision.md](vision.md) and [roadmap.md](roadmap.md) before making changes. Check which files exist before running commands or describing a feature as available.

## Git Flow

Use the classic Git Flow preset with `main` for stable releases, `develop` for integration, `feature/` and `bugfix/` for changes, `release/` for stabilization and `hotfix/` for urgent release fixes. Version tags start with `v`. Keep local credentials, generated builds and IDE state out of commits. Check the current branch and uncommitted changes before switching. Publishing a branch, tag or artifact requires an explicit request.

## Project navigation

- Use Graphify for cross-file questions. If `graphify-out/graph.json` exists, start with `graphify query "your question"`. Use `graphify path "A" "B"` for relationships and `graphify explain "A"` for a specific concept. Check the source before acting on a result.
- Build the local graph with `/graphify .` when needed. After code changes, run `graphify update .` for structural updates. Use `/graphify . --update` to refresh document relationships after changes to the specification or setup guide. Check coverage before relying on SQL or configuration links.
- Use Serena for symbol references, callers, and scoped edits when a language server supports the files in question. For Supabase setup, consult [the local setup guide](supabase/README.md), migrations, and actual test results.
- Keep tool caches, local credentials, CLI state, and generated graphs out of version control. Do not send secrets to an indexing service.

## Scope

- V1 covers **update management, maintenance mode, in-app messages, What’s New, and change history with rollback**. Keep the four user-facing features in one modular Flutter SDK. Keep history and rollback in the administration workflow.
- Treat the roadmap’s ideas section as a backlog. A listed idea does not extend V1. Update the roadmap when a task has been verified, with any remaining limitations.
- Work within this project. Integrating the SDK into an existing app requires a separate request.
- Apply the [Apache License 2.0](LICENSE) (`Apache-2.0`) to the entire project, including the Flutter SDK, server components, migrations, and documentation. Respect third-party licenses.
- Keep setup independent of private Arkanode paths, accounts, and infrastructure.
- Preserve work in progress. Limit each change to the requested behavior and its tests.
- Write documentation, reports, Dart identifiers, and default UI text in English. Localize user-facing strings.
- Before using a Flutter or Supabase API, check the documentation for the selected version. Use the tested toolchain and application lockfiles. The [verification record](docs/verification.md) lists versions and remaining checks.

## Directory layout

| Path | Contents |
| --- | --- |
| `apps/admin/` | Flutter console for macOS, including authentication, previews, publishing, private history, and rollback. |
| `packages/arkanode_app_control/` | Flutter plugin for iOS and Android apps, shared Dart logic, public API, default views, and custom builders. |
| `packages/arkanode_app_control/example/` | Example host app demonstrating default views, custom widgets, and direct Dart API usage. |
| `supabase/migrations/` | Schema, constraints, permissions, row-level security (RLS) policies, and server-side change tracking. |

Apps must be able to use the SDK without installing the console or importing its code. Reuse existing Flutter plugins for native operations when they meet the requirements.

## Plugin contract

1. Keep feature evaluation and display priority in Dart, independent of networking, widgets, and native mobile APIs. Use the same logic for the SDK and the macOS preview. Supply build, time, and local display state explicitly for deterministic tests.
2. Keep data retrieval and installed build detection separate from presentation. Preserve the host app’s Supabase session. Work before sign-in. An app that enables only update management must not need content or configuration for the other features.
3. Offer one `AppControlGate` with built-in, accessible views. Support `updateBuilder`, `maintenanceBuilder`, `messageBuilder`, and `whatsNewBuilder` independently. Give each custom widget the same data and actions as its default view.
4. Keep access decisions in the gate for both built-in and custom widgets. For required updates, `defer` is `null`. Back navigation, deep links, restored routes, store visits, and widget rebuilds must respect both blocking states.
5. Also expose decisions and actions through Dart without rendering UI. Document that the host then enforces access and reports presentation and dismissal. Use the same evaluation and local state in each integration mode.
6. Preserve navigation and form input during refresh. Show at most one view at a time. Use the order **active maintenance → required update → What’s New → recommended update → in-app message**. A blocker preempts an optional view. A pending item is neither seen nor dismissed.
7. Select translated text with `AppDecision.contentFor` in the SDK, host examples and console preview. Match the exact locale, then script, region, language and original. Preserve untagged publications. Only text varies. Store the complete map in one revision and cache entry. Retain the original decision for actions and keep dismissal and seen state independent of locale.
8. Keep Supabase types and credentials out of the public decision model. Document public API changes, update the example, and flag breaking changes.

## Feature behavior

| Feature | Implementation rules |
| --- | --- |
| Update management | Compare integer builds within one app and platform. Remember **Later** for the suggested build during the current session. A new requirement overrides a deferral. Open only host-configured store destinations. Recheck the build and policy after a store visit and on **Check again**. |
| Maintenance mode | Validate an end time for immediate activation. Store the deadline in UTC and display it in local time. Reevaluate at expiry, on resume, and on manual retry. A cached maintenance rule cannot keep access blocked past its deadline. Recheck the update requirement before granting access. |
| In-app messages | Preserve the publication ID for translation-only edits. Support one active banner or dialog per target. Record dismissal locally by publication ID. Preserve that ID across refreshes and restores of the same publication. Assign a fresh ID to a new announcement. |
| What’s New | Establish a baseline on first use. Keep only the upgraded build pending. Resolve it when its notes appear or a successful lookup confirms there are none. A failed lookup can be retried. Never replay notes after a downgrade, an edit, or a restore. |
| Change history and rollback | Show authorized administrators the target, actor, timestamp, feature, and before/after values. Preview the selected revision against current state. Restore only that item as a new change. Never delete prior history or reset local display records. |

## Data, security, and failures

- Scope each feature to the selected `(app_id, platform)`. Enforce one update policy per target, positive build numbers, and `min_build <= latest_build` whenever the minimum is set. The console checkbox sets the threshold. Avoid storing a separate boolean that could contradict it.
- Enforce permissions in Supabase with explicit grants and RLS. Expose only published content intended for clients. Keep history and administrator records private. Deny writes from anonymous users and ordinary accounts. Verify the administrator’s scope on every change and history request.
- Apply each content change and its history entry in one database transaction. Derive the actor from the authenticated identity and the time on the server. Client roles cannot forge, edit, or delete audit entries. If either write fails, commit neither.
- Recheck permissions, current revision, and current constraints before restoring a prior value. Reject stale edits and invalid restores, such as expired maintenance. Show the difference again before retrying. Restoring a deleted item must preserve its original target.
- Use a publishable key in clients. Never embed a secret key or `service_role` key in the plugin, console, or example. Keep tokens and personal data out of logs.
- Set a network timeout and a cache expiration time. A successful empty result clears the corresponding cached item. A failed request or invalid response preserves its last valid value until expiration. A failed message request must not silently remove a valid update requirement.
- Isolate cached content and local display state by source, app, platform, and feature. Use the relevant publication ID or build for each local record. Prevent late responses from overriding newer decisions. Reevaluate with the installed build and current time. Allow access if no valid blocker remains.
- Keep dismissal and release-note state on the device. V1 needs no installation registry or usage telemetry. Enforce sensitive service restrictions independently on the backend.
- Test with fictional data and a local or dedicated test database. Changing a production policy can block every targeted user. Keep production policies untouched during development and testing.

## Verification

| Area | Cases to cover |
| --- | --- |
| Updates | Missing minimum, below and at the minimum, optional range, latest and newer builds, equal or invalid thresholds, deferral, and a later optional release that preserves an earlier minimum. |
| Maintenance and priority | Early stop, deadline crossed online and offline, retry, overlap with an update requirement, and lower-priority content appearing only when eligible. |
| Messages and What’s New | Dismissal, restart, replacement, withdrawal, first install, upgrade, skipped releases, downgrade, missing notes, and notes waiting behind a blocker. |
| Published languages | Validate original and complete translations in SQL and Dart. Test a language switch offline, regional and script fallback, right-to-left text, translation-only edits and a restore of historical content. |
| Presentation | The same decisions with default views, each custom builder, and the direct Dart API. Check back navigation, deep links, large text, screen readers, keyboard access, and failure to open the store. |
| App lifecycle | Offline startup, valid and expired caches, resume, concurrent checks, and returning from the store with and without an update. |
| Console, data, and history | Isolation by app and platform, anonymous and authenticated access, administrator scope, private history, stale edits, failed audit writes, rollback, and unchanged unrelated settings. |

Use the [accessibility report](docs/accessibility.md) to repeat focus, semantics, contrast and large-text checks when presentation changes. Keep device results separate from widget tests.

For each affected Flutter module, run `dart format` on changed Dart files, then run `flutter analyze` and `flutter test` from the module root. For native changes, verify the example app on each affected platform. Report simulated results separately from checks performed on physical devices and in the stores.

For documentation changes, check local links, examples, and consistency across the documents. Report completed checks and anything still unverified.

## Preparing the open source release

Keep the complete official license text in the root `LICENSE` file and identical copies in `packages/arkanode_app_control/LICENSE` and `apps/admin/LICENSE`. Before each release, verify that all distributions, including the SDK archive, contain the license and any applicable attribution notices.

**During development**, track migrations in the order they run and record any Supabase settings that require manual steps. For each parameter, specify its purpose, source, destination, and whether it is public or secret. Use fictional examples. After schema or permission changes, verify both a clean installation and an upgrade of an existing test database.

Maintain the [Supabase setup guide](docs/supabase-setup.md) and separate [instructions for the AI assistant helping the end user](docs/assistant-setup.md). Keep those setup instructions distinct from these development guidelines. Both setup paths must use the same migrations and checks.

1. Document prerequisites, Supabase project selection, authentication, creation of the first administrator, permissions, console and plugin settings, and a walkthrough of all five features on a test app.
2. Instruct the assistant to start with a read-only inspection. Identify the target project, detect completed steps, ask only for missing information, and show proposed changes before applying them.
3. Use authorized local access. Never ask users to paste secrets into the conversation. When a manual step is necessary, tell users exactly where to perform it and how to verify the result.
4. Preserve existing data. Obtain confirmation before destructive operations or changes that could block real users. Explain how to resume after an interruption, diagnose errors, and restore the previous policy.
5. Validate the manual guide and assisted setup on independent test projects. Verify access controls, all three update decisions, maintenance, messages, release notes, and a restore from history. Repeat setup to check for duplicates or lost settings. The assistant should finish by summarizing completed actions, successful checks, and remaining steps.

## References

- [Flutter — Developing packages and plugins](https://docs.flutter.dev/packages-and-plugins/developing-packages)
- [Flutter — App lifecycle](https://api.flutter.dev/flutter/dart-ui/AppLifecycleState.html)
- [Supabase — API permissions and security](https://supabase.com/docs/guides/api/securing-your-api)
- [Supabase — Publishable and secret keys](https://supabase.com/docs/guides/getting-started/api-keys)
- [PostgreSQL — Trigger behavior and transactions](https://www.postgresql.org/docs/current/trigger-definition.html)
- [App Store — Phased releases](https://developer.apple.com/help/app-store-connect/update-your-app/release-a-version-update-in-phases/)
- [Google Play — Staged rollouts](https://support.google.com/googleplay/android-developer/answer/6346149?hl=en)

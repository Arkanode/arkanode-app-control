# Arkanode App Control

**Product vision · Open source project in development**

Arkanode App Control lets teams manage updates, maintenance, and in-app communications across Flutter apps. Once a team integrates the SDK, it can change what users see without publishing another build. Administrators can review and undo a change for one app on one platform.

Each team can run the console and SDK against its own Supabase project without an Arkanode account or access to private Arkanode infrastructure.

## License

The [Apache License 2.0](LICENSE) (`Apache-2.0`) covers the entire project, including the macOS console, Flutter SDK, server components and migrations developed for Supabase, example app, documentation, and AI assistant instructions.

Apps that integrate the SDK can retain their own licenses, including proprietary licenses. Anyone who redistributes the SDK must comply with the Apache License 2.0. Third-party dependencies retain their respective licenses.

## What ships in V1

| Feature | What an administrator can do | What users experience |
| --- | --- | --- |
| Update management | Recommend a release, require a minimum build, or lift a requirement. | An optional prompt, a required update screen, or normal access. |
| Maintenance mode | Temporarily pause access, explain why, and reopen the app. | A maintenance screen with a return time and a way to check again. |
| In-app messages | Publish or withdraw an announcement as a banner or dialog. | A dismissible notice that never prevents access. |
| What’s New | Attach release notes to a specific build. | A one-time introduction after upgrading to that build. |
| Change history and rollback | Inspect who changed what and restore an earlier setting. | Corrected settings take effect on the next successful check. History stays private to administrators. |

These are the five V1 features. The behaviors below are proposed defaults for implementation and testing. The [roadmap](roadmap.md) tracks delivery and keeps later ideas separate.

## The three components

| Component | Used by | Responsibility |
| --- | --- | --- |
| Flutter admin console for macOS | Administrator | Select the app and platform, edit content, preview the outcome, publish changes, and restore previous settings. |
| Supabase | Console and SDK | Serve published app settings, enforce administrator permissions, and keep a private change history. |
| `arkanode_app_control` Flutter plugin | App developer | Read the installed build, evaluate enabled features, and present the appropriate UI or expose the decision to the host app. |

The Mac can stay offline after publication. The SDK reads published data directly from Supabase before sign-in, independently of the host app’s user session. Each app can enable just the features it needs. Change history belongs to the console and is never delivered to mobile clients.

## 1. Update management

The administrator selects an app and a platform in the console, then enters the latest available version, its build number, the minimum supported build, and an optional message for users.

Selecting **Require this version** sets the minimum to the proposed build. The console shows the current and proposed minimums before publication. The administrator can lower or clear the minimum to lift a requirement. Publishing a later release as optional preserves the existing minimum.

For example, build 140 fixes a data loss issue. Build 150 adds an optional improvement. With the minimum set to 140 and the latest build set to 150, users see the following behavior.

| Installed build | Decision | Available actions |
| --- | --- | --- |
| 139 or earlier | Update required | Update, Check again |
| 140 through 149 | Update recommended | Update, Later |
| 150 or later | Normal access | No prompt |

If only Android needs an urgent fix, the team can raise the Android minimum to 150 and leave iOS unchanged. Lowering the minimum back to 140 takes effect at the next successful check, even when the user runs it from the required update screen.

## 2. Maintenance mode

An administrator selects a target, writes a message, sets an end time, and starts maintenance immediately. For example, an Android app might display “We’re upgrading the service. We expect to be back at 10:30 PM.” The SDK displays the time in the user’s time zone and offers **Check again**.

An administrator can end maintenance early. A successful refresh picks up the change. The SDK also stops enforcing maintenance when the deadline passes, even if the device is offline. It then checks whether any other requirement still applies. Scheduling a future start and keeping selected screens available in read-only mode are later ideas.

## 3. In-app messages

An administrator can publish a service notice, incident update, or announcement to one app and platform. V1 supports a dismissible banner or dialog with a title and body. A message never locks the app or sends a push notification.

V1 supports one active message per target. Dismissing it hides that publication on the current installation, including after a restart. Rechecking or restoring the same publication does not make it reappear for users who dismissed it. A new announcement has a new identifier. When the administrator withdraws a message, the SDK removes it on refresh.

## 4. What’s New

An administrator writes release notes for a specific app, platform, and build. For example, a user moving from build 140 to 150 sees the highlights for 150 once. A fresh installation of 150 establishes a baseline without showing an upgrade announcement.

If a user skips several releases, show only the notes for the installed build. Keep the upgrade pending if the app cannot fetch or read valid notes, or if another screen takes priority. If a successful check confirms there are no notes for that build, let the user continue without a prompt. Record the notes as shown only when they appear. A restart, a repeated check, or an edit to the same build’s notes must not replay them.

## 5. Change history and rollback

Authorized administrators can inspect the actor, time, app, platform, feature, and previous and new values for each published change. Before restoring a revision, the console previews the difference and the effect on users. Restoring one item leaves unrelated settings intact and creates a new history entry.

For example, if an administrator accidentally raises the Android minimum from 140 to 150, they can restore 140 without changing iOS, removing a message, or rolling back an installed binary. The original change remains visible in the history.

## How the SDK chooses what to show

When multiple features apply, the proposed order is **active maintenance → required update → What’s New → recommended update → in-app message**. Evaluate only enabled features. Show one screen or banner at a time. A blocking state takes priority over an optional screen. Reevaluate after a refresh, an action, or a deadline.

For example, if a user upgrades during maintenance, show maintenance first. When it ends, check the installed build again. If the build is supported, show its pending release notes before any optional message. Waiting behind another screen never counts as a dismissal.

## Integrating the SDK into a Flutter app

The host app adds one plugin, supplies its app ID and public connection settings, and selects the features to enable. Update management also needs the app’s App Store and Google Play listing references. The SDK detects the platform and reads the installed build.

**Each app chooses its interface.** Every user-facing feature supports a default view and a custom Flutter builder. Apps that manage their own UI can consume the same decisions and actions directly through the Dart API. In that mode the host is responsible for enforcing blocking decisions and reporting when content is actually displayed or dismissed.

### Default SDK views

In this proposed integration, the `builder` callback of `MaterialApp` wraps the navigator in a single gate. This covers deep links and restored routes.

```dart
AppControlGate(
  config: appControlConfig,
  child: navigator,
)
```

The built-in views are accessible and localizable. For updates, the screen explains the reason, shows the available version, and offers **Update**. The store handles installation. **Later** is available only for recommended updates. If the store fails to open, the screen explains how to find the app and offers a retry.

### Custom app widget

An app can replace just the update screen with `updateBuilder` and keep the defaults elsewhere. The same approach applies to `maintenanceBuilder`, `messageBuilder`, and `whatsNewBuilder`. These API names are proposals for V1.

```dart
AppControlGate(
  config: appControlConfig,
  updateBuilder: (context, update) => CustomUpdateScreen(
    version: update.latestVersion,
    message: update.message,
    isRequired: update.isRequired,
    onUpdate: update.openStore,
    onCheckAgain: update.retry,
    onLater: update.defer,
  ),
  child: navigator,
)
```

The custom widget receives the display data and available actions. It can use the host app’s theme, translations, and components. When an update is required, `update.defer` is `null` and the widget hides **Later**. The SDK controls access to the app’s content, including when the user presses the system back button. Opening the store alone never restores access. The SDK checks the installed build and the policy again when the user returns.

## Published data and availability

Each target is an `(app_id, platform)` pair. The proposed `app_update_policies` table holds at most one update policy per target. Maintenance, announcements, and release notes are separate so they can be changed independently. The following fields describe the update policy.

| Field | Meaning |
| --- | --- |
| `app_id`, `platform` | Stable app identifier and target platform, either `ios` or `android`. |
| `latest_version` | Version label shown to the user, such as `1.5.0`. |
| `latest_build` | Latest build available to the target users. |
| `min_build` | Lowest supported build. SQL `NULL` makes updates optional. |
| `message` | Optional explanation for the update. The SDK uses localized copy when this field is empty. This field is independent of in-app announcements. |

Build numbers must be strictly increasing integers for each app and platform. The minimum cannot exceed the latest build. Apps that reset their build counter for each release must adapt their numbering before using this model.

- **Startup and resume.** Check at launch and refresh enabled features as needed when the app returns to the foreground. Always check again after a store visit or at the user’s request.
- **Offline use.** Reuse valid cached settings for a limited time, respecting earlier maintenance deadlines. If no valid blocking rule remains, allow access and retry later. A successful response that removes a rule clears its cached copy.
- **Release availability.** Verify that the intended users can install the build before requiring it. A staged rollout or a higher minimum OS version may leave some devices without an upgrade path.
- **Access control.** The SDK can only read public, published content. Supabase verifies the console user’s identity and permissions for each target. Neither client may contain a secret administration key. Keep personal information, internal notes, and secrets out of public content.

## Acceptance criteria for the first release

1. An administrator can recommend, require, and lift an update on one target. Users can defer recommendations. Back navigation and a store visit without installation cannot bypass a requirement.
2. The app enters maintenance, then restores access after an early stop or expiration if no other blocker remains. A Supabase outage never causes a permanent lockout.
3. Users can dismiss an announcement and restart the app without seeing the same publication again.
4. Upgrading shows the matching release notes once. A fresh install shows none. A pending announcement cannot obscure a required update.
5. An authorized administrator can preview and restore one change without affecting another target or feature. History retains the original change and the restoration. Mobile clients cannot read it.
6. The example app demonstrates default views, custom widgets, and the Dart API on iOS and Android. All three paths produce the same decisions.

The first release targets a macOS console and Flutter apps for iOS and Android. Only builds that integrate the SDK can respond to these controls. A backend that must deny access during maintenance or reject old clients still needs its own server-side checks.

## Documentation and AI-assisted setup

During development, keep the migrations, configuration settings, and checks needed to reproduce an installation. **Once development is complete**, write and test two setup paths using the release artifacts.

### Manual setup

A step-by-step guide will take users from an empty Supabase project to the first successful check in the example app. It will cover database setup, migrations and permissions, authentication, the first administrator, connecting the console and SDK, and publishing and removing a test policy. Each step will include the expected result and troubleshooting advice.

### Setup with an AI assistant

Users can ask an assistant to configure the tool for their app. Dedicated instructions will help the assistant inspect existing settings, ask only for missing information, explain proposed changes, and perform authorized operations. Secrets stay in the user’s environment. When the assistant lacks access, it will explain the manual steps.

Both paths must produce the same verifiable outcome. On an independent test project, users can sign in to the console, change an update requirement, start and stop maintenance, dismiss a message, see release notes after an upgrade, and restore an earlier setting from history. Running setup again must preserve existing data, accounts, and history.

See [agents.md](agents.md) for development guidelines.

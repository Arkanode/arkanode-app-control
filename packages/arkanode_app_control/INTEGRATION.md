# Integrating the Flutter SDK

Use the [example](example/README.md) to compare the three integration modes first. Installing the console on the developer’s machine is optional. The team needs a configured Supabase project with all three migrations through `20261217213411` and an operator who can undo a publication.

## Install from a release

Extract the SDK archive into the host repository, for example under `vendor/arkanode_app_control/`. In the host’s `pubspec.yaml` add these entries to its existing dependencies.

```yaml
dependencies:
  flutter:
    sdk: flutter
  material_ui: ^1.13.0
  arkanode_app_control:
    path: vendor/arkanode_app_control
```

Run `flutter pub get`. Build with Flutter 3.50.2 and Dart 3.14.2 or compatible versions. Keep the SDK license and third-party notices when redistributing. The package uses existing native Flutter plugins for build detection, local storage and launching HTTPS store URLs.

- **Android** — Include `<uses-permission android:name="android.permission.INTERNET"/>` inside the main manifest. Provide the application ID used on Google Play. Use an increasing positive integer `versionCode`.
- **iOS** — Provide the numeric App Store ID. Use a single increasing positive integer for `CFBundleVersion`. A dotted version belongs in the user-facing version label.
- **Both** — Use integers from 1 through 2147483647. Supply the published project URL and publishable key as in the [quick start](README.md). The URL must be an HTTPS origin. Debug loopback and Android Emulator origins are accepted for local testing. Do not distribute test endpoints or any administrative credentials. Store listings are constructed from host identifiers only.

## Select features

Use a distinct stable `appId` for each product. The device chooses `AppPlatform.ios` or `AppPlatform.android`. Only override the platform for testing. Choose the same app ID and platform in the console.

| Enabled feature | Published data | Display state |
| --- | --- | --- |
| `ControlFeature.update` | Latest label and build, optional minimum, optional message | **Later** remembers each deferred build for this controller session, even after a rollback. A mandatory minimum always wins. |
| `ControlFeature.maintenance` | Explanation and absolute deadline | Only active before the deadline. Early withdrawal takes effect on a successful check. |
| `ControlFeature.message` | Banner or dialog, title, body, publication ID | Dismissed IDs are remembered on the device, including after a restore. |
| `ControlFeature.notes` | Title and body for the installed build | First observation establishes a baseline. Only the newest upgrade can be pending. |

Omitting `enabled` selects updates only. Pass `enabled: {ControlFeature.maintenance}` to use maintenance without store identifiers. Disabled features are never requested. If notes are first enabled after installation, the current build becomes the baseline.

## Default and custom views

Install the gate once in `MaterialApp.builder` above the navigator. Use a stable configuration. A gate created with `config` owns its controller. If using `AppControlGate.controlled`, create one controller for the session and dispose it yourself. English is the fallback language. To select French automatically, include `Locale('fr')` in the host's supported locales and use `GlobalMaterialLocalizations.delegates`. Supply `strings` to translate the default labels into another language. These labels are independent of text published from the console.

### Published languages

Publish one original message and optional complete translations. Each supported tag has a two- or three-letter language, an optional four-letter script and an optional two-letter or three-digit region. Examples include `en`, `fr-CA`, `es-419` and `zh-Hant-TW`. The console normalizes case and underscores. Private-use extensions and variants are outside this format.

The gate follows the locale resolved by the host. Include each locale you want Flutter to select in `supportedLocales`. A host that resolves `fr-CA` to `fr` can pass `contentLocale: 'fr-CA'` to either gate constructor to retain the regional preference. This changes published copy only. Use `AppControlStrings` for buttons, status messages and built-in headings.

The SDK looks for the exact tag, then language with script, then language with region, then the base language, then the original. For `zh-Hant-TW` the sequence is `zh-Hant-TW`, `zh-Hant`, `zh-TW`, `zh` and the original. Matching includes the original at its own tag. A request for `fr` never selects a sibling like `fr-BE` without an exact match unless that is the original. Missing and unsupported tags use the original. Older untagged rows still work.

The gate passes resolved text to all four builders. Use `AppControlText` with the resolved `locale` to provide reading direction and a language hint for assistive technology. Keep the host’s own labels in the UI language. A custom banner must leave the host’s focused controls visible. The built-in banner reserves space above the navigator and keeps its close button outside the scrollable text.

### Custom views

Each builder replaces just one view. Here the host keeps the rest of the defaults.

```dart
AppControlGate(
  config: config,
  updateBuilder: (context, update) => Material(
    child: SafeArea(
      child: ListView(
        padding: const EdgeInsets.all(24),
        children: [
          Text('Version ${update.latestVersion}'),
          if (update.message != null)
            AppControlText(update.message!, locale: update.policy.locale),
          if (update.storeFailed) const Text('Open the store manually or retry.'),
          FilledButton(onPressed: update.openStore, child: const Text('Update')),
          TextButton(
            onPressed: update.checking ? null : update.retry,
            child: const Text('Check again'),
          ),
          if (update.defer != null)
            TextButton(onPressed: update.defer, child: const Text('Later')),
        ],
      ),
    ),
  ),
  child: navigator,
)
```

The other builders receive `MaintenanceViewData` with local return time and retry, `MessageViewData` with its publication and dismissal, or `WhatsNewViewData` with release notes and dismissal. A required update has no defer action. The gate blocks access independently of the builder. Keep custom content accessible, constrain long text, expose errors and always provide retry on a blocker. Build visible content immediately. The gate reports notes after the first visible frame. Use the direct API if the host defers their presentation.

## Direct decisions

The [direct example](example/lib/presentation.dart) keeps the host navigator mounted and owns its visibility. Call `WidgetsFlutterBinding.ensureInitialized()` before starting native lookups.

1. Create `AppControlController(config)` once and register a listener. Call `start()` on launch. Render a waiting view until `ready`.
2. Read `decision.kind` and `decision.blocksAccess`. Obtain display data with `decision.contentFor(languageTag)`. The `content` property always holds the original. Never grant access while blocked. Hide the host navigator, suppress input, focus and semantics, and handle back and deep links. `AppControlBackGuard` can route Android back while a modal is visible.
3. Render only the selected item. Priority is maintenance, required update, What’s New, recommended update, then a message. Report `presented(capturedDecision)` only after a visible frame. Report `dismiss(capturedDecision)` on an optional action. Passing a stale decision cannot dismiss newer content.
4. Call `openStore()` on update. A false result means the host should explain how to open the store manually. Call `refresh()` on retry. The controller handles resume and checks the build again after store visits.
5. Remove listeners and call `dispose()` on shutdown. The standalone `control_core.dart` evaluator also works without Flutter bindings when a host supplies every input explicitly.

For example, a host can render one announcement using the same decision for every language. Rebuild when the active locale changes. Report actions with the captured decision so a new publication cannot be dismissed accidentally.

```dart
final captured = controller.decision;
final copy = captured.contentFor(Localizations.localeOf(context).toLanguageTag());
if (copy is Announcement) {
  return Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      Semantics(header: true, child: AppControlText(copy.title, locale: copy.locale)),
      AppControlText(copy.body, locale: copy.locale),
      TextButton(
        onPressed: () => controller.dismiss(captured),
        child: Text(AppControlStrings.of(context).dismiss),
      ),
    ],
  );
}
```

Cache entries contain all published languages. Locale changes use those entries immediately, including offline. One translation cannot change the build threshold, deadline, presentation, dismissal ID or release build. A malformed response uses the existing per-feature failure path.

## Failure and recovery

The controller checks at launch, every five minutes and on resume when due, after errors or after a store visit. The default **five-second timeout** applies per operation. The default **six-hour cache lifetime** applies per feature. Configure `timeout`, `refreshInterval` and `cacheLifetime` with positive durations. A valid empty response clears only that item. An error retains the last valid item until expiry. An expired maintenance deadline always takes precedence over a longer cache lifetime. Late responses are ignored. Without a valid blocker the app can be used offline. Enforce sensitive restrictions again on your backend.

Cache and local display state are separated by project origin, app ID, platform and feature. Dismissed announcement IDs and release-note progress use separate records. Skipping releases shows only the installed build’s notes. A downgrade, edit or restore never replays seen notes. A failed lookup stays pending. A successful empty lookup resolves it. Clearing app data resets the device’s history. Do not use this state as a durable identity or entitlement.

If a release cannot be installed, an authorized administrator should lower or remove the minimum on the affected platform, or restore a known-good revision. End maintenance early if needed. Refresh on that device and verify the installed build and resulting decision. A device without a connection may retain the prior requirement until the cache expires. The SDK cannot force an installation, reach apps without the integration, or verify store rollout eligibility.

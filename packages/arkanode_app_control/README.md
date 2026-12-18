# Arkanode App Control

A Flutter SDK for iOS and Android apps using a team-owned Supabase project. The SDK reads public content before sign-in. It never uses the host session. Publishing and rollback belong to the separate macOS console.

## Quick start

Apply the three database migrations through `20261217213411` from the matching source checkout. Add `arkanode_app_control` from the extracted SDK directory to your app’s dependencies, then run `flutter pub get`. Include the Android Internet permission in the main manifest. Use an increasing integer build number on each platform.

```dart
import 'package:arkanode_app_control/arkanode_app_control.dart';
import 'package:material_ui/material_ui.dart';

final config = AppControlConfig(
  endpoint: AppControlEndpoint(
    const String.fromEnvironment('SUPABASE_URL'),
    const String.fromEnvironment('SUPABASE_PUBLISHABLE_KEY'),
  ),
  appId: 'com.example.almanac',
  androidPackage: 'com.example.almanac',
  appStoreId: '123456789',
  enabled: ControlFeature.values.toSet(),
);

Widget app(Widget home) => MaterialApp(
  builder: (context, navigator) =>
      AppControlGate(config: config, child: navigator!),
  home: home,
);
```

Replace the example identifiers with the app’s actual target and store listings. Supply a publishable key only. Omit `enabled` for updates alone. The server requires `ios` or `android` and the same app ID as the console.

The gate prioritizes maintenance, mandatory updates, What’s New, optional updates and announcements. It leaves navigation mounted. Network requests time out after 5 seconds by default. Entries expire after 6 hours at most, maintenance ends at its deadline, and the controller checks every 5 minutes while running. Keep server-side restrictions independent of UI enforcement.

English and French interface labels are built in. Publish translated text for all four features from the console. The gate uses the host locale or an explicit `contentLocale`. Custom builders receive the resolved text. Direct callers use `decision.contentFor('fr-CA')`. See [published languages](INTEGRATION.md#published-languages) for fallback, accessibility and offline behavior.

The [example](example/README.md) runs without credentials. It demonstrates custom widgets and direct decisions, including how to report actual presentation and dismissal. See the [integration guide](INTEGRATION.md) for all options and recovery scenarios.

Licensed under the [Apache License 2.0](LICENSE).

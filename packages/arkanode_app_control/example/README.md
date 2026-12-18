# App Control example

Run `flutter pub get` and `flutter run` from this directory on an iPhone or Android target. With no connection settings, the app uses an in-memory simulation. Try **Default**, **Custom**, and **Dart API**. Each simulation lasts one check. Select **Check again** to clear a simulated block. Store launches deliberately fail in the simulation.

The example follows the device language in English and French. The SDK supplies labels for all three modes. Each scenario includes an English original and a French translation. Switch the app language between English and French, then repeat a scenario in all three modes. In a connected project the SDK resolves the published copy independently of its buttons. Missing translations fall back to the original. See the [language contract](../INTEGRATION.md#published-languages).

## Use a test project

Install the V1 migrations. Choose a fictional target such as `com.example.almanac`. From this example directory run the following command using a public settings file accessible to your shell.

```sh
flutter run --dart-define-from-file=/path/to/device.env \
  --dart-define=APP_ID=com.example.almanac \
  --dart-define=EXAMPLE_MODE=standard
```

The file contains only `SUPABASE_URL` and `SUPABASE_PUBLISHABLE_KEY`. For Android Emulator replace the Mac loopback host with `10.0.2.2` and retain its port. Local HTTP is for debug testing. Use HTTPS for hosted projects. The sample never requests an administrator login.

| Option | Effect |
| --- | --- |
| `EXAMPLE_MODE` | `standard`, `custom`, or `direct` at startup. Switch at runtime whenever the app is accessible. |
| `UPDATES_ONLY=true` | Only update rules are requested. |
| `APP_STORE_ID`, `ANDROID_PACKAGE` | Use a real host-owned listing only if provided. Missing identifiers simulate a store failure. |

Use the same signing identity and bundle identifier to install a later build over the previous one. Publish notes for the new build before installation. Check the displayed build in the app. A fresh install has no pending upgrade. With a real project, only an authorized administrator can remove a published blocker.

See [main.dart](lib/main.dart) for configuration, [presentation.dart](lib/presentation.dart) for custom builders and host enforcement, and [the integration scenarios](test/workflow_test.dart) for all six combinations of platform and mode.

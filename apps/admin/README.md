# Arkanode App Control for macOS

Use the console to publish settings for one app and platform, preview the result on a particular build and restore a revision. The interface follows the system language in English and French. The console uses the same [Dart evaluation rules](../../packages/arkanode_app_control/lib/control_core.dart) as the mobile SDK.

## Start the console

Prepare a [local Supabase project](../../supabase/README.md), apply all three migrations through `20261217213411` and [grant an email/password account access](../../docs/supabase-setup.md) to a fictional app. From this directory, run the following with Flutter 3.50.2 and Xcode set up for macOS.

```sh
flutter pub get
flutter run -d macos --dart-define-from-file=../../.env.dev.local
```

You can omit the last argument and enter the project URL and publishable key at sign-in. Only these two public values belong in a build. Use HTTPS unless you are testing on the Mac itself. The console accepts HTTP only for `localhost`, `127.0.0.1` and `[::1]`. Keep the Android Emulator alias `10.0.2.2` in the mobile debug configuration only.

Enter your email address and password in the app. A successful session lives in memory until you sign out, quit or the access token expires. Save work before that time. A signed-in account also needs a grant for at least one app.

## Publish and recover

1. Check the project host, app ID and platform. Each release, message and maintenance window applies to that target only.
2. Enter a draft. In **User preview**, try an installed build and a local date and time in `YYYY-MM-DD HH:mm` format. Leave the time blank for now. Select **Upgraded to this build** to simulate a pending release. The preview assumes no deferrals or dismissed announcements.
3. Choose **Review change**. Verify the target and compare the old and new values. Confirm store availability before setting a minimum. Changing the latest build alone keeps the existing minimum. Clearing the minimum allows older builds.
4. Choose **Publish** and check the verified revision. On a conflict, compare your draft with the refreshed settings. If the result is uncertain, reload and inspect history before retrying.
5. In **Change history**, expand a revision and select **Review restore**. The restore writes a new revision for that item. An earlier withdrawal removes the item. A past maintenance deadline cannot be restored. An announcement retains its original dismissal ID when restored.

Choose **Withdraw** to remove content or **End maintenance** to resume service. A separate update minimum can still block access. Mobile clients refresh at launch, on eligible resumes and during explicit checks. A successful console write cannot force an offline device to reconnect.

## Publish translations

Choose the app and platform first. The same build limits, deadline and presentation apply to every language.

1. Enter the original copy. **Original language** starts with the console language for a new item. Older entries can have an empty tag. Identify the actual language before adding translations.
2. Select **Add translation** and enter a code such as `fr`, `fr-CA` or `zh-Hant`. The editor normalizes case and underscores. Use each code only once, including the original. Enter a full message for an update or maintenance. For announcements and release notes, supply both title and content.
3. In **User preview**, try **Preview language** `fr-CA`. With an English original and only `fr` translated, the preview reports `fr`. Try `es` and check the English original. The preview uses the same [matching rules](../../packages/arkanode_app_control/INTEGRATION.md#published-languages) and priority as the app. A higher-priority policy may hide the draft.
4. Review the changes by language. The trash button removes one translation from the draft after confirmation if it contains text. Publishing saves all languages together. Withdrawing removes the entire item. Restoring a revision restores its complete set of languages.

Correcting only a language tag or translation keeps an announcement's dismissal ID. Changing the original title, body or presentation creates a new announcement. Publishing unchanged copy again intentionally creates a new ID. Editing notes never replays a build already shown.

The interface is available in English and French. Operators supply translations for readers. No translation service receives the text. All languages are public once published. See [accessibility checks](../../docs/accessibility.md) for keyboard controls, zoom and remaining manual tests.

## Verify

```sh
dart format --output=none --set-exit-if-changed lib test tool
flutter analyze
flutter test
flutter build macos --release
```

The default tests use fictional accounts and injected responses. For the [live workflow test](tool/local_workflow_test.dart), use a disposable local Supabase project. Grant a test user access to `com.example.appcontrolqa` and leave `com.example.sketchbook` outside its scope. Keep both test targets empty.

Create a temporary JSON file outside the repository with mode `0600`. Set `SUPABASE_URL` to the local `http://127.0.0.1:PORT` origin, `SUPABASE_PUBLISHABLE_KEY` to the corresponding public key, and `OPERATOR_EMAIL` and `OPERATOR_PASSWORD` to the disposable test account. Keep this file local and delete it afterwards. Never pass it to a build.

```sh
APP_CONTROL_TEST_CONFIG=/path/to/private-test.json flutter test tool/local_workflow_test.dart
```

The test refuses remote hosts and existing published content on the target. It publishes and withdraws settings on iOS and Android and preserves the audit trail. After an interrupted test, review the target in the console and withdraw only the remaining test items before retrying.

This console and its source are licensed under [Apache 2.0](LICENSE).

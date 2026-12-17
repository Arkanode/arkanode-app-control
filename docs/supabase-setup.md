# Set up Supabase for Arkanode App Control

This guide takes a team from an empty project to a test publication and rollback. Use a disposable project first. The console writes through authenticated functions and the mobile SDK reads only published content. Both clients use the same public settings for a given project. The Mac can be closed after publication.

For assisted setup, give your assistant [these separate instructions](assistant-setup.md). For a local-only run, start with the [local stack guide](../supabase/README.md) and continue below. You do not need a hosted account to try the product.

## 1. Select the target before making changes

Use a fresh checkout or extract the **source archive**. The SDK archive alone contains the client and the example. Use the source archive for migrations and the console. The instructions below assume you run commands from the source root. Use Flutter 3.50.2 with Dart 3.14.2, Xcode for macOS and iOS, and an Android toolchain for the emulator. The CLI examples use Supabase CLI **3.6.0**. Check `supabase --version` before following them.

Record the project name, local stack name or hosted reference, URL, intended environment and fictional app ID. The walkthrough uses `com.example.almanac`. Its iOS and Android targets have independent settings. Reserve `com.example.sketchbook` as an app this operator cannot manage. Public content is readable before login. Never put personal data, passwords or internal incident notes in a publication.

- **Local development** — Start the two projects in [the local guide](../supabase/README.md). Use the default project for development. For end-to-end testing select `arkanode-app-control-device` and use its URL in **both** clients. With Git, run the commands on the branch that owns the stacks. A first start applies the migrations and a local-only fixture.
- **Hosted test** — Choose a dedicated Supabase project on PostgreSQL 17 with the Data API enabled. Open **Connect** and confirm the project reference, API URL and publishable key. Use **Project Settings → API Keys** to find the publishable key if needed. Review the [key types](https://supabase.com/docs/guides/getting-started/api-keys). The repository’s local service settings are not automatically applied to hosted projects.
- **Existing installation** — Check the migration list and object ownership first. Reuse an existing installation when all three versions match. If an unrelated object already uses one of the names below, or the database history disagrees with the checkout, pause and reconcile the histories. Take a backup before altering an existing database. Keep existing application migrations and policies intact.

## 2. Install the schema once

Apply only missing migrations, in this order.

| Migration | Purpose |
| --- | --- |
| [20261217190452](../supabase/migrations/20261217190452_create_app_control_private_schema.sql) | Creates `app_control_private` and revokes client schema access. |
| [20261217193700](../supabase/migrations/20261217193700_app_control_v1.sql) | Adds the four published tables, grants and RLS, scoped admins, private history and authenticated functions. |
| [20261217213411](../supabase/migrations/20261217213411_localized_content.sql) | Adds the original language and validated translations to each feature, including publication and restore. |

If the first two versions are installed, review and apply only the third. It keeps existing text untagged and adds an empty translation map. No data backfill, additional credential or change to the exposed schemas is required. Upgrade the database before the console. Older SDKs continue to use the original. Use the updated console to change multilingual publications. An older client cannot overwrite them by accident with a payload missing `translations`.

For a local **device** project, run the following. Omit `--stack arkanode-app-control-device` for the default project.

```sh
unset SUPABASE_STACK
supabase migration list --stack arkanode-app-control-device
supabase db push --dry-run --stack arkanode-app-control-device
supabase migration up --stack arkanode-app-control-device
supabase migration list --stack arkanode-app-control-device
```

For an authorized hosted test project, sign in through `supabase login` if needed. Use a checkout containing only the reviewed migrations for that database. Set `PROJECT_REF` locally to the **verified project reference**, never a database URL. In CLI 3.6.0, omitting `--remote` selects local services. Do not mix in commands from other CLI generations.

```sh
: "${PROJECT_REF:?Set the verified test-project reference first}"
supabase migration list --remote="$PROJECT_REF"
supabase db push --dry-run --remote="$PROJECT_REF"
```

Inspect the target and proposed SQL. Stop if the list includes unexpected migrations. After approval, apply the reviewed changes and check the recorded versions.

```sh
supabase db push --remote="$PROJECT_REF"
supabase migration list --remote="$PROJECT_REF"
```

The local [seed](../supabase/seed.sql) only adds a private view of four fictional targets. It creates no users and publishes nothing. Omit the seed on hosted installations. Avoid reset, history repair and re-running raw `CREATE` statements to resume a partial setup. See [Supabase CLI workflows](https://supabase.com/docs/guides/local-development/cli-workflows).

### Confirm the access boundary

In **SQL Editor**, run this read-only check as the project owner.

```sql
select n.nspname as schema_name, c.relname as table_name,
       c.relrowsecurity as rls,
       has_table_privilege('anon', c.oid, 'select') as public_read,
       has_table_privilege('authenticated', c.oid, 'select') as signed_in_read,
       has_table_privilege('anon', c.oid, 'insert,update,delete') or
       has_table_privilege('authenticated', c.oid, 'insert,update,delete') as client_write
from pg_class c join pg_namespace n on n.oid = c.relnamespace
where (n.nspname = 'public' and c.relname in
       ('app_update_policies','app_maintenance','app_messages','app_release_notes'))
   or (n.nspname = 'app_control_private' and c.relname in ('admins','history'))
order by 1,2;
```

Expect six rows, RLS on, and no direct client writes. Both read columns should be true for exactly the four public tables. Keep `app_control_private` out of the Data API’s exposed schemas. The authenticated entry points are `app_control_apps`, `app_control_read` and `app_control_publish`. Their server-side checks use the caller’s user ID. Administrators also write only through these functions. Avoid blanket grants and direct policy edits in Table Editor.

On a **disposable** database, run [contract.sql](../supabase/tests/contract.sql) in SQL Editor. Expect `App Control database checks passed`. It creates test accounts and exercises audit failure inside a rolled-back transaction. It can temporarily lock tables and advance identity sequences. Do not run this test in production.

## 3. Create the first operator

1. Under **Authentication**, enable the Email provider and password login. For a dedicated console project keep public sign-ups and anonymous sign-ins disabled. Keep email confirmation enabled. On a shared Auth project, review the impact on existing customers before changing any global option. App Control grants still determine publishing access.
2. Open **Authentication → Users → Add user → Create new user**. Enter the operator’s email and a unique password in Studio. For a disposable test identity you control, use **Auto confirm user?**. For a real account verify ownership using the project’s confirmation process. Existing confirmed users can be reused. Do not edit `auth.users` directly.
3. Copy that user’s **UUID** from the Users list. As the database owner, replace the fictional UUID below, confirm the exact app ID and run this in **SQL Editor**. A grant covers both platforms of one app. The operator’s first publication creates its public row.

```sql
insert into app_control_private.admins (user_id, app_id)
select id, 'com.example.almanac'
from auth.users
where id = '00000000-0000-4000-8000-000000000001'
  and email_confirmed_at is not null and is_anonymous is false
on conflict (user_id, app_id) do nothing;

select count(*) as matching_grants
from app_control_private.admins
where user_id = '00000000-0000-4000-8000-000000000001'
  and app_id = 'com.example.almanac';
```

Expect **one** matching grant, even on a second run. Zero means the UUID, confirmation or project needs checking. Never promote an entire Auth role. Grant each additional app separately. Removing only the matching grant revokes future reads and writes for that scope and retains private history. Confirm another administrator can recover the app before revoking the last grant.

## 4. Connect the console and the example

| Setting | Get it from | Put it in | Sensitivity |
| --- | --- | --- | --- |
| `SUPABASE_URL` | Connect dialog, or the selected local stack’s `API_URL` | Console project URL and SDK endpoint | Public HTTPS origin. Debug loopback is supported. |
| `SUPABASE_PUBLISHABLE_KEY` | API Keys, or the same stack’s `PUBLISHABLE_KEY` | Console key and SDK endpoint | Public `sb_publishable_…`. A secret key and legacy JWT are rejected. |
| App ID | The exact identifier in the SQL grant | Console selector and SDK `appId`, or example `APP_ID` | Public, case-sensitive. Use the same ID across platforms. |
| `APP_STORE_ID`, `ANDROID_PACKAGE` | The app’s own numeric Apple listing ID and Google Play package name | The host’s SDK configuration, or example build flags | Public, configured by the host. A database publication cannot redirect the store. |
| Operator email and password | The confirmed Auth account | Sign-in form only | Private. The console keeps the session in memory. |
| Project reference | Hosted project dashboard | CLI remote selector | Identifier. Confirm it for every deployment. |
| CLI access token and database password | Owner’s authorized account and password manager | Local CLI login or secure password prompt | Secret. Never pass them to a client build, commit or chat. |
| Service keys, signing secrets and Auth tokens | Supabase server or privileged session | Server-side tools only | Secret. Neither client needs privileged credentials. |

Run the [console](../apps/admin/README.md) from source or open the trusted macOS build. For local testing, the following commands prefill the two public settings.

```sh
cd apps/admin
flutter pub get
flutter run -d macos --dart-define-from-file=../../.env.device.local
```

Sign in with the operator account. Verify the project host and platform before publishing. The app selector should contain `com.example.almanac` and exclude `com.example.sketchbook`. **First publication** is normal on a new app. An ordinary account with no grants should see an access denial.

For the mobile example, use the same project in a second shell. Start the intended device and substitute its ID from `flutter devices`. On iOS Simulator use `.env.device.local` unchanged. On Android Emulator make a client-only copy replacing the API loopback address with `10.0.2.2`. Keep the port and key unchanged.

```sh
umask 077
sed 's|^SUPABASE_URL=http://127\.0\.0\.1:|SUPABASE_URL=http://10.0.2.2:|' \
  .env.device.local > .env.android.local
cd packages/arkanode_app_control/example
flutter pub get
flutter run -d DEVICE_ID --dart-define-from-file=../../../.env.android.local \
  --dart-define=APP_ID=com.example.almanac
```

Use `../../../.env.device.local` for iOS Simulator. For hosted tests use a private local file with just the two public values from [.env.example](../.env.example). Without those values the example opens a local simulation. There is no network connection in that mode. With a project but no listing IDs, the example simulates a failed store launch. Read [SDK integration](../packages/arkanode_app_control/INTEGRATION.md) before configuring real store destinations or adding the SDK to your own app.

## 5. Exercise the five features

Use only the fictional app on the isolated device project. Start with no published content. On build **145**, check the example says **Live project** and shows the right app and platform. Close and reopen the console between checks if desired. Changes reach the app on its next successful check.

| Console action on Android | Expected on the test device |
| --- | --- |
| Publish version `1.5.0`, latest `150`, minimum `140`. | **Later** permits access. The same optional build stays deferred for this session. |
| Select **Require this version**, review the comparison and publish. Test the acknowledgment only on the disposable target. | After **Check again**, the app is blocked below 150, even if it previously deferred. Returning without installing does not unblock it. |
| Lower the minimum to 140. Then clear the minimum or withdraw the policy. | A previously deferred device can use the app. A successful withdrawal also clears the cached policy. A device on build 150 needs no update. |
| Publish **What’s New** for build 150 before replacing build 145. Install 150 over it without clearing app data. | The notes appear once. Restart to verify no replay. Skipped releases are not shown. |
| Publish a banner. Dismiss, restart, then publish a dialog and dismiss it. | Only a new publication reappears. Restoring the original banner retains its earlier dismissal. |
| Start maintenance with an explanation and a future end time. Require build 151. End maintenance early. | Maintenance takes priority. Ending it reveals the remaining requirement on 150. |
| Open **Change history**, expand a previous update rule that permits 150, choose **Review restore** and confirm. | A new revision restores that policy. The original history, other features, iOS settings and unrelated app remain untouched. |

For a local upgrade on Android, build a second APK from the same directory with the original project settings and certificate. Select only your test emulator. For iOS use the matching simulator and install the second app bundle over the first. Replace the sample device identifiers in the commands.

```sh
flutter build apk --debug --build-number=150 \
  --dart-define-from-file=../../../.env.android.local
adb -s EMULATOR_ID install -r -t build/app/outputs/flutter-apk/app-debug.apk
```

```sh
flutter build ios --simulator --debug --build-number=150 \
  --dart-define-from-file=../../../.env.device.local
xcrun simctl install SIMULATOR_UDID build/ios/iphonesimulator/Runner.app
```

Reopen the example and check the reported build. Use **Custom** or **Dart API** while the app is accessible to compare integrations. Repeat with iOS as the target. For automation, see [the verification record](verification.md).

### Check published languages

On the isolated app, with no active blocker, open **In-app messages**. Enter the original title `Library` and content `Open today`, set **Original language** to `en`, then **Add translation**. Enter `fr`, `Bibliothèque` and `Ouverte aujourd’hui`. In **User preview**, compare `fr-CA` (French), `en` (original) and `es` (original). Add `fr-CA` and confirm it now takes priority over `fr`. The [SDK guide](../packages/arkanode_app_control/INTEGRATION.md#published-languages) covers script and region matching.

Review and publish. Test English and French in the example, then dismiss the announcement. Edit only the translated text and confirm the same device does not show it again. In **Change history** check the languages and restore the earlier revision. Withdraw this test item when done. Do not clear existing app data to repeat a dismissal test.

The console writes public content through the existing authenticated publish function. It uses these fields inside `p_value`.

| Field | Source and destination | Requirements |
| --- | --- | --- |
| `default_locale` | Operator's original language, stored on the public item | Required when any translation is present. Older items may have no tag. |
| `translations` | Operator's translated copy, stored as one JSON object on the item | Use complete, unique language entries. An empty object removes all translations. |
| `message` | Original update or maintenance text and each language entry | Up to 4,000 characters. For a translated update the original is required. |
| `title` and `body` | Original announcement or notes and each language entry | Title up to 160 characters. Body up to 4,000 for announcements or 12,000 for notes. |

A translated message payload for an announcement looks like this.

```json
{
  "title": "Library",
  "body": "Open today",
  "presentation": "banner",
  "default_locale": "en",
  "translations": {
    "fr": { "title": "Bibliothèque", "body": "Ouverte aujourd’hui" }
  }
}
```

Updates and maintenance use `{"fr":{"message":"Courte pause"}}` as the translation map. Build numbers, deadlines, presentation and identifiers stay outside translations. Every language is readable by anonymous clients. Never include private data. Restoring an older revision restores its original copy and languages, including the empty set on historical single-language items.

## 6. Diagnose, recover and resume

| Symptom | Check or action |
| --- | --- |
| The app reports an unavailable project | Compare the project origin and key, confirm all three migrations, check the exposed schema and public Data API. Regenerate local public files after switching stacks. |
| A translation does not appear | Check the selected target, preview language, resolved host locale, title and body, migration `20261217213411`, and SDK version. Reconnect and refresh. A dismissed publication remains dismissed. |
| Login fails or no app is accessible | Check the selected project, confirmed account and matching grant. A session expiry requires a new sign-in. Never put a privileged key in the form. |
| A publication failed or another operator saved first | Keep the draft, reload the current revision and compare it with history. If the intended value is already there, avoid publishing it again. |
| A build blocks users who cannot update | Immediately lower the minimum to a known available build, withdraw it, or restore a known-good revision. Verify the same app and platform, then check from an affected build. Check maintenance independently. |
| A cached blocker remains offline | Reconnect and use **Check again**. Defaults are a five-second timeout per operation, five minutes between checks and up to six hours of cache validity. Maintenance stops at its earlier deadline. |
| A restore fails | Check current app access, selected target and latest revision. An expired maintenance deadline requires a new window. Previous records remain available. |
| A connection was interrupted | Repeat the read-only migration, grant and history checks. Apply only missing steps. Preserve prior content and do not replay announcements to test connectivity. |

At completion record the target, versions, grant result, test builds, scope of any remaining publications and checks still outstanding. Remove test content through the console after verifying the relevant revision IDs. The audit trail stays intact.

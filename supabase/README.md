# Arkanode App Control · Local Supabase setup

This guide starts two local projects with separate PostgreSQL data directories and ports. No hosted account, remote project link, or production credentials are needed. Continue with the [operator and client setup](../docs/supabase-setup.md) after starting them.

| Local project | Purpose | Client settings |
| --- | --- | --- |
| Default project in this checkout | Development and migration work | `.env.dev.local` |
| Named project `arkanode-app-control-device` | Simulator, emulator, and isolated device tests | `.env.device.local` |

## Start both projects

The CLI identifies local stacks by checkout and Git branch. With Git Flow, start the shared development stacks on `develop`. Running the same command on a feature branch can create a different database. Run `supabase stack list` to identify a prior stack and confirm its checkout, branch and name before selecting its ID with `--stack`. A missing default on another branch does not mean data was deleted. A source archive without Git metadata also gets its own identity.

Run the following from the repository root. The verified setup uses Supabase CLI 3.6.0 on Apple silicon, the native runtime, PostgreSQL 17, `curl`, and `jq`. The [named local stack commands](https://supabase.com/docs/guides/local-development/running-multiple-local-projects) are experimental. Retest both projects after a CLI upgrade. The [service lockfile](supabase.lock) pins the service artifacts.

```sh
unset SUPABASE_STACK
export SUPABASE_LOCAL_LISTEN_ADDRESS=127.0.0.1
supabase config validate
supabase start --runtime native --eager --frozen
supabase start --runtime native --eager --frozen --stack arkanode-app-control-device
```

The first start downloads the services and applies migrations and local fixtures. Later starts reuse existing data. Clear any inherited stack selection and set the local listen address in the development shell. Specify the native runtime on first launch so Docker cannot be selected automatically. Keep all listeners on loopback. The standard Docker setup can publish local services to the LAN. Do not share full CLI output, which can include privileged credentials.

Run the [client configuration check](local-env.sh) for each project. It checks the running configuration, loopback address, publishable key format, email and signup settings, and Data API response. It emits only the two public settings from [the example](../.env.example). Save each result in its own ignored file.

```sh
umask 077
./supabase/local-env.sh dev > .env.dev.local
./supabase/local-env.sh device > .env.device.local
```

Use the **device** file for mobile tests. The CLI allocates ports locally. Recheck the values after recreating a project, moving the checkout, or changing branches. Two local projects may use the same test key. Always select the matching URL. To open local Studio, print only its URL.

```sh
supabase status --output-format json | jq -r '.env.STUDIO_URL'
supabase status --stack arkanode-app-control-device --output-format json | jq -r '.env.STUDIO_URL'
```

## Settings and access

| Setting | Source and destination | Exposure |
| --- | --- | --- |
| `SUPABASE_URL` | CLI `API_URL` for the selected project. Use it as the base URL in the console and SDK. | Public endpoint. Keep the local service on the Mac. |
| `SUPABASE_PUBLISHABLE_KEY` | CLI `PUBLISHABLE_KEY` for the same project. Send it as the client API key. | Public. It grants no administrator identity. |
| Database credentials, JWT signing material, secret and `service_role` keys | Managed by the local runtime. No client needs them. | Secret. Keep them out of source control, mobile builds, console settings, logs, graphs, and chat. |

The [project configuration](config.jsonc) exposes only the `public` API schema and disables automatic grants for new tables. The V1 migration installs SQL grants and RLS for published content. Realtime, Storage, Edge Functions, Analytics and bundled mail capture are off. Studio is on.

**Auth setup.** Email authentication is enabled. Email confirmations are required. Self-registration and anonymous Auth accounts are disabled. The SDK reads public content with a publishable key before sign-in. The site URL `http://127.0.0.1:3000` is a development placeholder. For local sign-in, [create a confirmed test user](../docs/supabase-setup.md#3-create-the-first-operator) in Studio. No email delivery is needed.

### Optional test mail

The CLI lock still lists Mailpit 1.31.3, affected by resource exhaustion in [image previews](https://github.com/axllent/mailpit/security/advisories/GHSA-379p-g4f4-hq5h) and [the content proxy](https://github.com/axllent/mailpit/security/advisories/GHSA-9m8h-fcwh-x67p). Keep `local_smtp.enabled` false. When upgrading an existing stack, stop that stack with `supabase stop --stack STACK_ID` and restart it from the updated configuration. The client configuration check rejects a stack advertising a bundled Mailpit URL.

For recovery emails on a single-user test Mac, use a disposable project copy and fictional accounts. Start [Mailpit 1.35.1](https://github.com/axllent/mailpit/releases/tag/v1.35.1) separately in a new temporary directory. These commands verify the Apple silicon archive and bind both interfaces to loopback.

```sh
curl -fL -o mailpit.tar.gz https://github.com/axllent/mailpit/releases/download/v1.35.1/mailpit-darwin-arm64.tar.gz &&
echo 'b4a10f859ceaef30f19aa320571a4ea0c885d127e67dcede2bb4da66dd15443a  mailpit.tar.gz' | shasum -a 256 -c - &&
tar -xzf mailpit.tar.gz mailpit &&
./mailpit --listen 127.0.0.1:18025 --smtp 127.0.0.1:11025 --smtp-auth-accept-any --smtp-auth-allow-insecure
```

In the disposable copy only, replace the value of `auth.email` in `supabase/config.jsonc` with the following object. The local listener accepts any credentials. Use only these dummy values.

```json
{
  "enabled": true,
  "enable_confirmations": true,
  "smtp": {
    "enabled": true, "host": "127.0.0.1", "port": 11025,
    "user": "test", "pass": "test", "admin_email": "noreply@example.invalid"
  }
}
```

Start that copy with the native command above. Send a password recovery email to a confirmed test user from Studio and check the recipient at `http://127.0.0.1:18025`. Stop the test stack and press Ctrl+C in the Mailpit terminal. Remove the disposable SMTP settings before restarting without capture. Never commit the override or use real addresses.

## Verify the database

Keep deployable SQL in [migrations](migrations/). The first migration creates the internal `app_control_private` schema and revokes access for the `public`, `anon`, and `authenticated` roles. Only the [local seed](seed.sql) creates the `demo_targets` view. Do not deploy the seed. In each project’s local Studio SQL editor, run the following query.

```sql
select app_id, platform
from app_control_private.demo_targets
order by app_id, platform;
```

Expect four rows covering `com.example.almanac` and `com.example.sketchbook`, each on `ios` and `android`. The public Data API must not serve this view. A clean migration-only installation has the private schema and no demo view. To check a fresh installation, copy the configuration, lockfile, migrations, and seed into a disposable checkout and start it there. A database reset discards the selected database’s data.

### Upgrade a local checkout

Run the following after reviewing pending migrations. Each command selects one local project. No remote credentials are needed.

```sh
unset SUPABASE_STACK
supabase migration up
supabase migration up --stack arkanode-app-control-device
```

The [first migration](migrations/20261217190452_create_app_control_private_schema.sql) reserves the private schema. The [V1 migration](migrations/20261217193700_app_control_v1.sql) installs the four read-only client tables, administrator grants, revision history and three authenticated RPCs. The [localized content migration](migrations/20261217213411_localized_content.sql) adds `default_locale` and `translations` to these tables, validates language tags and fields, and updates the existing publish function. Apply it before using the latest console. Existing single-language values and historical entries are preserved. No new key, grant, schema exposure or service is required. See the [language walkthrough](../docs/supabase-setup.md#check-published-languages) for the shapes of the public fields.

To check an isolated local test database, run [contract.sql](tests/contract.sql) as the database owner in Studio's SQL editor. Expect `App Control database checks passed`. The test creates temporary fixtures and an audit failure trigger in a rolled-back transaction. Never run this test against live data.

### CI upgrade fixture

In a disposable local stack, start with the migrations from the `v1.0.1` Git tag. The [upgrade fixture](tests/before_upgrade.sql) commits a fictional account, grant and announcement. Restore the candidate’s full migration directory, apply all pending migrations in order with `supabase migration up`, then run the [upgrade assertions](tests/after_upgrade.sql) and the [SQL contract](tests/contract.sql). The assertions roll back the temporary translation and restore. The fixture stays in that disposable stack. The [workflow](../.github/workflows/ci.yml) checks the loopback database origin and runs a separate fresh installation alongside the upgrade. Never apply these test files to a hosted project.

## Connect a test device

- **iOS Simulator on the Mac** uses the generated device URL as is.
- **Android Emulator** uses [the host loopback alias](https://developer.android.com/studio/run/emulator-networking-address) `10.0.2.2` in place of `127.0.0.1`, with the same API port and publishable key. Change only the client URL.
- **Physical devices** cannot normally reach the Mac through their own loopback address. For USB Android, use an authorized ADB reverse mapping for the device API port only. For iOS, use a separate reachable test endpoint over HTTPS. Keep Studio, PostgreSQL, and Mailpit private. A hosted test project is outside this local setup.

See the [example app](../packages/arkanode_app_control/example/README.md) for running a connected Flutter build. The [verification record](../docs/verification.md) distinguishes simulator results from physical devices.

## Stop without deleting data

```sh
supabase stop --stack arkanode-app-control-device
supabase stop
```

To resume, repeat the start commands and regenerate client settings. Keep the two projects separate from all production deployments.

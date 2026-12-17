# Arkanode App Control 1.0.1

Upgrade the macOS console to `1.0.1+2` and the Flutter SDK to `1.0.1`. Rebuild from the release source. Existing installations of 1.0.0 retain the old behavior until replaced.

## Security changes

- The console rejects HTTP outside `localhost`, `127.0.0.1` and `[::1]` before creating a sign-in client. Use HTTPS for hosted projects. The SDK permits the emulator alias `10.0.2.2` over HTTP only in Android debug builds. If you previously used this address with a real password on a Mac, rotate that password and review the account's sessions.
- The Android example includes the Gradle 9.9.4 wrapper. The wrapper verifies the distribution checksum. CI checks the wrapper JAR against its [published hash](https://gradle.org/release-checksums/). Use the supplied launcher on a clean checkout. The sample uses debug signing and is intended for testing.
- The local Supabase configuration disables bundled mail capture. The CLI lock still describes the inactive 1.31.3 package. Restart existing local stacks with the updated configuration and rerun the [client checks](../supabase/README.md#start-both-projects). Use [standalone Mailpit 1.35.1](../supabase/README.md#optional-test-mail) only when testing email delivery.

## Compatibility and checks

There is no database migration for this patch. A new 1.0.1 installation uses the [private schema](../supabase/migrations/20261217190452_create_app_control_private_schema.sql) followed by the [V1 schema](../supabase/migrations/20261217193700_app_control_v1.sql). Keep any later migrations already installed. No hosted project changes are required.

The patch passed formatting, analysis and 53 Flutter tests on Flutter 3.50.2 and Dart 3.14.2. The SDK ran 30 tests, the console 15 and the example 8. The [SQL contract](../supabase/tests/contract.sql) passed on an isolated native Supabase CLI 3.6.0 stack with PostgreSQL 17.12. A separate local test captured a fictional password recovery email with Mailpit 1.35.1. No physical devices, hosted services or store submissions were involved in these checks.

For a local build, run `./tool/package.sh` from a clean release checkout on macOS, then run `shasum -a 256 -c SHA256SUMS` inside `dist/1.0.1`. The [packaging procedure](release-1.0.0.md#build-and-verify-the-archives) still applies with the new version. Developer ID signing and notarization are separate distribution steps.

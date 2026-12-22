# Arkanode App Control 1.1.0

**Release candidate.** SDK `1.1.0`, console `1.1.0+3`. Check [qualification](qualification.md) before distribution. The [release list](https://github.com/Arkanode/arkanode-app-control/releases) shows published versions.

## What changes

Operators can publish a complete translation for each selected language and review the differences before saving or restoring. Mobile clients can switch languages while offline with a valid cache. The gate, custom views, direct decisions and console preview share the same selection logic. The SDK keeps the original text accessible through `decision.content` and exposes `decision.contentFor` and `AppControlText`. No new store identifiers or keys are required.

Keyboard focus, scrolling, screen reader labels, large text and right-to-left layouts have additional coverage. The [accessibility report](accessibility.md) lists the remaining manual checks.

## Upgrade from 1.0.1

1. Confirm the test project, take a backup and record the current settings and history. Check the [migration list](supabase-setup.md#2-install-the-schema-once). A fresh installation needs all three migrations in order.
2. On the two-migration 1.0.1 schema apply only [20261217213411](../supabase/migrations/20261217213411_localized_content.sql). Verify access and the identity of an existing announcement before changing clients.
3. Upgrade the console, then the SDK. Existing SDKs can display the original text. Older consoles cannot safely manage multilingual content. Keep translations intact when rolling back a client.
4. Use the [language walkthrough](supabase-setup.md#check-published-languages) to test a translated publication and a restore. Check dismissal, history and the other platform. To recover, restore an individual revision from the current console. Do not remove the migration or delete audit rows.

## Build and installation

With Git 2.38 or newer, Python 3, Flutter 3.50.2 and Dart 3.14.2, use a clean checkout of the intended release commit. Run `./tool/package.sh --source-only` for the two source archives, or `./tool/package.sh` on macOS with Xcode to also build an ad hoc console. Pass an unused output directory after the option to preserve previous builds. Run `shasum -a 256 -c SHA256SUMS` in the output directory, which defaults to `dist/1.1.0`.

| File | Purpose |
| --- | --- |
| `arkanode-app-control-1.1.0.tar.gz` | Full source, Supabase migrations, console and guides |
| `arkanode_app_control-1.1.0.tar.gz` | SDK, notices and example for [local integration](../packages/arkanode_app_control/INTEGRATION.md) |
| `Arkanode-App-Control-1.1.0-macOS.zip` | Optional local test build only, pending Developer ID signing and notarization |
| `SHA256SUMS` | Checksums for exactly the archives produced together |

## Android compatibility

The example declares Kotlin 2.5.0, Android Gradle Plugin 9.5.3 and Gradle 9.9.4. The [Kotlin compatibility table](https://kotlinlang.org/docs/gradle-configure-project.html) lists fully supported maxima of AGP 9.4.1 and Gradle 9.8.1 for this Kotlin plugin. Keep this exception visible until a supported combination passes the same checks. [PR 3](https://github.com/Arkanode/arkanode-app-control/pull/3) reports successful debug and release launches on an API 36 emulator. Recheck both builds on a clean runner before release. The example uses debug signing even in release mode. Host apps keep their own build and signing configuration.

# Arkanode App Control

[![CI on main](https://github.com/Arkanode/arkanode-app-control/actions/workflows/ci.yml/badge.svg?branch=main)](https://github.com/Arkanode/arkanode-app-control/actions/workflows/ci.yml)
[![Apache 2.0](https://img.shields.io/badge/license-Apache%202.0-blue)](LICENSE)
[![Source candidate 1.1.0](https://img.shields.io/badge/candidate-1.1.0-orange)](docs/release-1.1.0.md)
![SDK for iOS and Android, console for macOS](https://img.shields.io/badge/platforms-iOS%20%7C%20Android%20%7C%20macOS-555)

Control app updates, maintenance, in-app messages and release notes on iOS and Android. A Flutter SDK reads published settings from **your Supabase project**. A macOS console lets your team preview a change, publish it and restore a previous revision.

![macOS console comparing a published Android update policy with the experience on build 149](docs/images/admin.png)

**Trying the source?** This checkout prepares 1.1.0. Use the [release notes](docs/release-1.1.0.md) for compatibility and the [qualification checklist](docs/qualification.md) for outstanding checks. See [GitHub Releases](https://github.com/Arkanode/arkanode-app-control/releases) for published downloads. You can run the example directly from this repository.

## Try it without an account

Use Flutter 3.50.2 with an iOS Simulator or Android Emulator. From the repository root, run the example without any connection settings.

```sh
cd packages/arkanode_app_control/example
flutter pub get
flutter run
```

Choose **Default**, **Custom**, or **Dart API**. Try a required update and select **Check again** to clear the simulated block. No network request or real store launch occurs in simulation mode.

## What V1 controls

| Feature | Behavior |
| --- | --- |
| Updates | Recommend a new build, set a mandatory minimum or lift it. A user can defer an optional release for the session. |
| Maintenance | Pause access immediately. Set a return time or reopen early. The deadline still applies offline. |
| Announcements | Display a banner or dialog. A dismissal stays on the device for that publication. |
| What’s New | Show release notes once after an upgrade to the matching build. |
| History and rollback | Inspect the actor, time and previous values. Restore a single item as a new revision. |

<p>
  <img src="docs/images/recommended-android.png" width="30%" alt="Optional Android update with Update and Later actions">
  <img src="docs/images/required-ios.png" width="30%" alt="Required iOS update without a deferral option">
  <img src="docs/images/whats-new-ios.png" width="30%" alt="Release notes after an upgrade on iOS">
</p>

## Connect your project

1. Follow [Supabase setup](docs/supabase-setup.md) for a local or hosted test project. The [assistant instructions](docs/assistant-setup.md) cover the same steps with an AI assistant.
2. Run the [macOS console](apps/admin/README.md). Sign in, select your authorized app and platform, then review and publish a test change.
3. Connect the [example app](packages/arkanode_app_control/example/README.md) to the same project. Verify the decision, then test a restore in **Change history**.
4. Add the [Flutter SDK](packages/arkanode_app_control/README.md) to your own app. Use the [integration guide](packages/arkanode_app_control/INTEGRATION.md) for feature selection, custom widgets, direct decisions, store listings and recovery.

For example, publishing build 150 with a minimum of 140 blocks build 139, offers a recommendation on build 145 and allows build 150. Publishing 151 as optional keeps the previous minimum. Always verify that targeted devices can install a supported build before raising the minimum.

The SDK works before login and leaves the host’s Auth session alone. It uses integer builds, caches public content for up to six hours by default and stores dismissal and upgrade state on the device. It cannot install updates for users. Enforce sensitive restrictions independently in your backend. Neither client needs a Supabase secret key.

## Publish in more than one language

Write the original once and add translations in the [console](apps/admin/README.md#publish-translations). Preview a specific language before publishing. A reader using `fr-CA` sees the Canadian French translation when available, then French, then the original. The SDK keeps language changes independent of access decisions and prior dismissals. No translation service is required.

The current source requires [three migrations](docs/supabase-setup.md#2-install-the-schema-once) for the updated console. The [accessibility report](docs/accessibility.md) records automated and native checks, fixes and remaining device work. The 1.0.1 security release uses the two original migrations. Apply the third migration before upgrading the console from 1.0.1.

## Development

Read the [architecture](docs/architecture.md), [changelog](CHANGELOG.md) and [contribution guide](CONTRIBUTING.md). For questions and bug reports see [support](SUPPORT.md) and the [code of conduct](CODE_OF_CONDUCT.md). Report security issues through the [private reporting process](SECURITY.md).

See the [vision](vision.md), [roadmap and later ideas](roadmap.md), [development guidelines](agents.md), [local Supabase commands](supabase/README.md) and [verification record](docs/verification.md). The console and example support English and French. The SDK can use host-supplied translations.

Arkanode App Control, including the SDK, migrations and documentation, is licensed under the [Apache License 2.0](LICENSE). Third-party software retains its own licenses.

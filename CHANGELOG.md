# Changelog

## 1.1.0 — Release candidate

- Publish, preview and restore translated text for all four mobile features. The SDK selects a language from cached content without replaying dismissed announcements or release notes.
- Improve keyboard navigation, focus restoration, scrolling, labels, large text and right-to-left layouts.
- Upgrade the example to Kotlin 2.5.0 and Android Gradle Plugin 9.5.3. See the [compatibility note](docs/release-1.1.0.md).
- Add contributor guides, native builds, release checks and a database upgrade rehearsal to CI.

Apply migration `20261217213411` before upgrading the console. See the [upgrade procedure](docs/release-1.1.0.md) and [SDK changelog](packages/arkanode_app_control/CHANGELOG.md).

## 1.0.1

[Security update](docs/release-1.0.1.md) for sign-in URLs, Android wrapper checks and local mail isolation. No schema change.

## 1.0.0

[Initial release](docs/release-1.0.0.md) with update management, maintenance, announcements, release notes, private history and rollback.

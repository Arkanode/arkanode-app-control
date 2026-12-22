# Contributing to Arkanode App Control

Start with the [example](packages/arkanode_app_control/example/README.md). It works in simulation mode without an account. See the [architecture](docs/architecture.md) and [roadmap](roadmap.md) before proposing a change. Use [private reporting](SECURITY.md) for security issues.

## Set up a checkout

Fork the repository, clone your fork and create a branch from an up-to-date `develop`. Use `feature/` for new behavior and `bugfix/` for fixes. Maintainers use `release/` for stabilization and `hotfix/` from `main` for urgent stable fixes. Version tags start with `v`.

Use Flutter 3.50.2 with Dart 3.14.2 for the CI baseline. Native checks need the Android SDK or a Mac with Xcode. For database work follow the [local Supabase guide](supabase/README.md). Use fictional data and disposable projects. Never include local settings, credentials, signing files or customer data in a change or an issue.

## Verify the change

Run the following from the repository root. Resolve the example before analyzing its parent package.

```sh
set -e
(cd packages/arkanode_app_control && flutter pub get --no-example)
(cd packages/arkanode_app_control/example && flutter pub get --enforce-lockfile)
(cd apps/admin && flutter pub get --enforce-lockfile)
for module in packages/arkanode_app_control packages/arkanode_app_control/example apps/admin
do
  (
    cd "$module"
    dart format --output=none --set-exit-if-changed lib test
    flutter analyze --no-pub
    flutter test --no-pub
  )
done
dart format --output=none --set-exit-if-changed apps/admin/tool
python3 tool/check_release.py
```

Update application lockfiles intentionally when changing dependencies. Include regression tests and update the example and integration guide for SDK changes. Check both clean installation and upgrade for migrations. For UI work repeat the [accessibility checks](docs/accessibility.md).

## Open a pull request

Target `develop`. Describe the user impact, reproduction, changes, tests and remaining gaps. Separate automated results, simulated behavior, physical-device checks and store checks. Flag breaking changes, new permissions and migration order. Keep documentation and identifiers in English and localize interface text. Contributions follow the [Apache 2.0 license](LICENSE) and [code of conduct](CODE_OF_CONDUCT.md).

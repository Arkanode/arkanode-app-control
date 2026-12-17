# Arkanode App Control 1.0.0

This first release lets a team manage updates, timed maintenance, announcements and What’s New from its own Supabase project. The macOS console previews a change for a specific app, platform and build. An authorized administrator can restore one item from private history. The restore adds a revision and preserves the earlier entries.

The [Flutter SDK](../packages/arkanode_app_control/README.md) runs before sign-in. Use the default English and French views, replace individual widgets or consume decisions in Dart. The [example](../packages/arkanode_app_control/example/README.md) demonstrates all three approaches. Apps that only need updates can leave the other modules disabled.

## Compatibility

| Component | Version and tested environment |
| --- | --- |
| SDK | `1.0.0` with Flutter 3.50.2, Dart 3.14.2 and `material_ui` 1.14.0. Tested on the iOS 27.2 simulator and Android 16 emulator (API 36). |
| Console | `1.0.0+1`. Universal binary for macOS 12 or later. Tested on Apple silicon with macOS 27.3 and Xcode 27.3. |
| Database | Supabase CLI 3.6.0 with PostgreSQL 17. Both clients require both migrations below. |

On a new project, apply [the private schema](../supabase/migrations/20261217190452_create_app_control_private_schema.sql) followed by [the V1 schema and access rules](../supabase/migrations/20261217193700_app_control_v1.sql). If the first migration is already recorded, apply only the pending migration. Follow the [setup guide](supabase-setup.md) or [assistant instructions](assistant-setup.md) to verify permissions and grant access to the first operator.

## Build and verify the archives

Use a clean Git checkout on a Mac with the tested Flutter SDK, Xcode and command line tools. The build needs access to dependencies or a populated package cache. From the repository root, run

```sh
./tool/package.sh
cd dist/1.0.0
shasum -a 256 -c SHA256SUMS
```

The [packaging script](../tool/package.sh) builds the console from a fresh extraction of the committed source and enforces the console lockfile. To keep an earlier build, pass a new directory as the first argument. The checksums identify one build. Timestamps, toolchains and signatures can change the bytes of a rebuild.

| Archive | How to use it |
| --- | --- |
| `arkanode-app-control-1.0.0.tar.gz` | Extract the source, migrations, tests and guides. Use a Git checkout to run the packaging script again. |
| `arkanode_app_control-1.0.0.tar.gz` | Extract the SDK and its example. Rename the extracted folder to `vendor/arkanode_app_control` in the host app and follow the [integration guide](../packages/arkanode_app_control/INTEGRATION.md). |
| `Arkanode-App-Control-1.0.0-macOS.zip` | Expand the ZIP with Archive Utility. Copy `Arkanode App Control.app` to Applications. Follow the included `README.txt`. No project key or operator account is bundled. |

Keep the [Apache 2.0 license](../LICENSE) and [third-party notices](../packages/arkanode_app_control/THIRD_PARTY_NOTICES.md) with redistributed source. The console ZIP includes the Flutter dependency notices in `THIRD_PARTY_NOTICES.txt`.

## Distribution status

The SDK is available as a local archive. It has not been published to pub.dev. The console is a local ad hoc build. Public Mac distribution still needs Developer ID signing and notarization. If macOS cannot verify the app, build from reviewed source using the [console instructions](../apps/admin/README.md).

The [verification record](verification.md) distinguishes local tests from release checks on physical devices, real stores and hosted infrastructure. Confirm that each targeted user can install the required build before raising a minimum. An app gate cannot enforce a restriction on a backend service.

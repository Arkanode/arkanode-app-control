# Release qualification for 1.1.0

Record the tested commit, platform and OS, tool versions, environment type, outcome and redacted evidence for each pass. An unchecked item is unverified. Keep credentials, account names, project references and real user data out of evidence. Use only dedicated test systems.

## Build and review

- [x] Run the [CI workflow](../.github/workflows/ci.yml) on the candidate. Verify Flutter, Android debug and release, iOS Simulator, macOS, SQL fresh and upgrade paths, links, history scan and package validation. See [the verified run and local results](verification.md). Repeat on the final release commit.
- [ ] Review the [database access tests](../supabase/tests/contract.sql) and confirm administrator scope, public reads, private history, stale restore rejection and failed audit rollback with a second reviewer.
- [ ] Check open dependency alerts and verify private reporting from a non-maintainer account without submitting a report. Confirm the [security contact](../SECURITY.md) works before announcing.
- [x] Scan the full clone and extracted source and SDK directories in CI with `./tool/scan-secrets.sh`.
- [ ] Repeat with the extracted final distribution directory as the argument, including any signed binaries. Investigate matches privately and rotate exposed credentials before release.
- [ ] Install the extracted SDK in a clean host. Test the [quick start](../packages/arkanode_app_control/README.md) with updates alone, then all features. Verify licenses, notices, the example and the checksums.

## Two independent hosted projects

Use isolated projects on PostgreSQL 17 with fictional accounts. Follow the [manual setup](supabase-setup.md) on project A from empty. Follow the [assisted setup](assistant-setup.md) on project B starting from a 1.0.1 fixture. Confirm each target and review pending changes first. Never deploy the local seed or CI fixtures to hosted projects.

| Evidence required | A manual | B assisted |
| --- | --- | --- |
| Correct migrations, only public API schema exposed, first scoped administrator | Pending | Pending |
| Anonymous and ordinary readers cannot write or read history, unrelated app denied | Pending | Pending |
| Builds 139, 145 and 150 with minimum 140 and latest 150 give required, optional and allowed | Pending | Pending |
| Early maintenance stop, expiry, new message and notes after upgrade | Pending | Pending |
| Translation-only edit keeps dismissal, restore adds one revision and leaves the other target unchanged | Pending | Pending |
| Repeat setup with identical settings, account and grant counts, publication IDs and history | Pending | Pending |

## Physical phones and stores

Use a test app you control with two installable builds. Record actual build numbers and availability for each target OS, region and rollout group. Keep policies isolated from production. Run [the end-to-end sequence](../roadmap.md#8-test-the-full-workflow-on-ios-android-and-macos) and repeat with the other platform targeted. Record default, custom and direct modes separately.

| Expected behavior | iPhone | Android |
| --- | --- | --- |
| Defer a recommendation, then require that build in the same session | Pending | Pending |
| Back, deep links, restart and return from the actual store without installing preserve the blocker | Pending | Pending |
| Install the available upgrade over the old build, unblock and show notes once across restart | Pending | Pending |
| Offline maintenance expires, revealing any cached required update, then online withdrawal restores access | Pending | Pending |
| Dismiss a banner, change language offline and restore the same publication without replay | Pending | Pending |
| Publish a new dialog and restore a policy without changing another app or platform | Pending | Pending |
| Listen to VoiceOver or TalkBack, verify reading order, large text, rotations and keyboard recovery | Pending | Pending |

Repeat the [spoken and keyboard checks](accessibility.md#remaining-manual-checks) on macOS with VoiceOver. Verify an Intel runtime separately before claiming it was tested.

## Distribution decisions

1. Review the [release notes](release-1.1.0.md), exact release commit, changelogs and outstanding checks. Update candidate labels only when the corresponding release is approved. Keep older tags intact.
2. Prepare a GitHub Release from that commit with the two source archives and matching checksums. Suggested repository topics include `flutter`, `dart`, `supabase`, `app-updates`, `maintenance-mode`, `ios`, `android` and `macos`.
3. Separately run `dart pub publish --dry-run` inside the SDK, review the file list and package ownership, then obtain explicit publication approval. Confirm the published version resolves from a fresh host before advertising it.
4. For a public Mac download, follow [Apple’s distribution process](https://developer.apple.com/documentation/security/notarizing-macos-software-before-distribution) using an authorized Developer ID identity. Verify nested signatures, hardened runtime, entitlements, notarization, stapling and Gatekeeper on a clean Mac. Replace the local-only instructions with distribution instructions, retain licenses and notices, rebuild the ZIP and regenerate checksums before attaching it. Never distribute the ad hoc ZIP as a signed release.

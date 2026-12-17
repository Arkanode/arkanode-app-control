# Accessibility audit

**Scope.** The current Flutter SDK's built-in views on iOS and Android and the macOS console. The review used the [WCAG 2.2 Level AA criteria](https://www.w3.org/TR/WCAG22/) applicable to these tasks and [W3C guidance for non-web software](https://www.w3.org/TR/wcag2ict-22/). This is an engineering audit of the listed paths. A conformance claim would require a wider assessment of the complete host app, its content and assistive technologies.

## Findings and fixes

| Area and criteria | Finding | Correction and evidence |
| --- | --- | --- |
| Modal navigation · 2.1.1, 2.1.2, 2.4.3 | Closing an optional update could lose the host's keyboard focus. | Keep keyboard focus, pointer input and screen-reader navigation inside the dialog. Escape closes optional views. Required updates and maintenance retain their recovery actions. Restore focus only if the previous control and route still exist. Tests replace a route behind the dialog. |
| Banner · 2.4.11, 4.1.2, 4.1.3 | A large announcement covered the top of the host. A tooltip alone did not expose a distinct name for the close action in the semantics tree. | The default banner reserves space above the navigator. The message scrolls separately from its named close button. The host remains usable. A regression test preserves the first field's text and focus. The corrected layout was inspected on Android at 200%. |
| iOS scrolling · 1.3.1, 4.1.2 | Apple's audit reported an unnamed native scroll area at accessibility text size. A label around the standard scroll view created a different semantic node. | The iOS notice supplies a name, current position, extents and scroll actions on the scroll element itself. Its children remain individually accessible. The original automated audit now passes after scrolling to the actions. See the [Flutter issue](https://github.com/flutter/flutter/issues/99011). |
| Information and feedback · 1.3.1, 3.3.1, 3.3.2, 4.1.3 | Loading, the app selector and headings needed clearer labels. An invalid form could leave its first error outside the window. | Added named progress and selection controls, headings, focus and scrolling to the first invalid field. Live regions expose errors and status messages. The SDK tests check the offline notice with a cached blocker. |
| Language · 3.1.1, 3.1.2 | Translated or fallback content may have a different language and direction from the surrounding controls. | Published copy uses its resolved reading language and direction. An Arabic message at 240% remains scrollable at 320 × 568. The [language guide](../packages/arkanode_app_control/INTEGRATION.md#published-languages) explains host integration. Untagged legacy text inherits the host language until the operator supplies a tag. |
| Contrast and comparison · 1.4.1, 1.4.3, 1.4.11 | Field and outlined-button borders had contrast ratios of 1.69 to 1 and 1.29 to 1 on white. Comparing languages as raw JSON was difficult. | Interactive outlines now use `#6E8185`, giving 4.08 to 1 on white and 3.79 to 1 on the page background. Muted text is 6.22 to 1 on white. Ratios use relative luminance. Review and history name each changed field and distinguish both sides in words. |
| Text size and reflow · 1.4.4, 1.4.10 | French content overflowed the compact console at 200%. Some narrow controls sat side by side. | Navigation wraps and scrolls, tall forms use one column, and confirmation content scrolls independently of its actions. Tested at the console's minimum 520 × 500 window and at 1180 × 800. |
| Controls · 2.5.8 | Several desktop actions were 32 logical pixels high. | The console uses standard control density and padded targets. A 44 × 44 check for desktop is a project target. Mobile checks use 48 × 48 for Android and 44 × 44 for iOS. These targets exceed the WCAG minimum size criterion. |

## Repeat the automated checks

Use the [tested toolchain and commands](verification.md). The [Flutter accessibility checks](https://docs.flutter.dev/ui/accessibility/accessibility-testing) cover named tap targets, target dimensions and text contrast in the tested renders. They cannot establish reading order, spoken output or full conformance by themselves.

- [SDK tests](../packages/arkanode_app_control/test/accessibility_test.dart) cover maintenance, required and recommended updates, announcements, What’s New, loading and recovery. The suite checks light and dark themes, keyboard behavior, the active semantics tree, iOS scroll actions and enlarged text.
- [SDK language tests](../packages/arkanode_app_control/test/localization_test.dart) check fallback, malformed data, offline selection, custom builders and locale changes without replay. The [example tests](../packages/arkanode_app_control/example/test/workflow_test.dart) exercise the three integration modes.
- [Console accessibility tests](../apps/admin/test/accessibility_test.dart) cover login, keyboard order, validation, feature editors, review and history. [Translation tests](../apps/admin/test/localization_test.dart) cover duplicate tags, preview, publication, recovery and restore. Run the [live test](../apps/admin/README.md#verify) only on an isolated local database.

## Native checks

The additional native checks used temporary test harnesses and fictional data. They are separate from `flutter test`.

| Environment | Observations |
| --- | --- |
| iPhone 16 Pro simulator, iOS 27.2 | Ran [Apple's accessibility audit](https://developer.apple.com/videos/play/wwdc2023/10035/) using XCTest on the French required update, store error, optional update, maintenance, banner, dialog and release notes. The host requested Canadian French and received the published French text. Upgrading from build 145 to 146 displayed the translated notes. At `accessibility-extra-large` the test scrolled to both required-update controls and activated retry. |
| Android 16 emulator | Used 200% font scale and high-contrast text. With TalkBack enabled, followed the focus highlight using Tab through Update and Check again. Enter activated the simulated recovery. Verified the banner left the host heading and focused control visible. Separately checked Android Back on a required update and the simulated store failure. |
| Apple silicon Mac, macOS 27.3 | A separate native build used a fictional console session. Inspected sign-in, navigation, a bilingual announcement, language fallback, review, publication and history at regular and enlarged sizes. The live API tests used separate disposable Supabase projects. |

## Remaining manual checks

1. On physical phones and a Mac, use VoiceOver or TalkBack to listen to headings, language changes, button labels and error announcements. Check pronunciation with installed voices, focus after dismissal and navigation when a new blocker arrives.
2. With the largest device text settings and both orientations, verify that each action remains reachable. Repeat with a hardware keyboard and switch access. Check focus order, visibility, escape behavior, contrast and recovery after a failed store visit.
3. Recheck each host's custom widgets, app theme, supported locales and direct-API presentation. Include real store returns and content written by operators. Test only with policies that cannot block real users.

The simulator runs did not assess speech quality, a live VoiceOver session, physical devices or customer-specific themes. The console is designed for macOS. Its minimum window size does not demonstrate arbitrary-width web reflow.

import 'dart:async';
import 'dart:ui' show SemanticsAction;

import 'package:arkanode_app_control/arkanode_app_control.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'support.dart';

Widget app(
  AppControlController controller, {
  bool dark = false,
  double scale = 1,
  String? contentLocale,
  FocusNode? hostFocus,
}) => MaterialApp(
  theme: ThemeData(brightness: dark ? Brightness.dark : Brightness.light),
  locale: const Locale('fr'),
  supportedLocales: const [Locale('fr')],
  localizationsDelegates: GlobalMaterialLocalizations.delegates,
  builder: (context, child) => MediaQuery(
    data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(scale)),
    child: AppControlGate.controlled(
      controller: controller,
      contentLocale: contentLocale,
      child: child!,
    ),
  ),
  home: Scaffold(
    body: Center(
      child: TextButton(
        focusNode: hostFocus,
        onPressed: () {},
        child: const Text('Host action'),
      ),
    ),
  ),
);

Future<void> checkView(WidgetTester tester) async {
  expect(tester.takeException(), isNull);
  await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
  await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
  await expectLater(tester, meetsGuideline(iOSTapTargetGuideline));
  await expectLater(tester, meetsGuideline(textContrastGuideline));
}

void main() {
  final mobile = TargetPlatformVariant(<TargetPlatform>{
    TargetPlatform.iOS,
    TargetPlatform.android,
  });
  testWidgets(
    'iOS scroll regions have their own name and allow scrolling to each action',
    (tester) async {
      tester.view.physicalSize = const Size(375, 660);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final f = Fixture();
      f.data[update] = policy(150);
      final c = f.controller();
      addTearDown(c.dispose);
      await tester.pumpWidget(app(c, scale: 2.4));
      await tester.pumpAndSettle();
      final region = find.semantics.byLabel(
        AppControlStrings.french.contentAndActions,
      );
      final node = region.evaluate().single;
      final data = node.getSemanticsData();
      expect(data.flagsCollection.hasImplicitScrolling, isTrue);
      expect(data.hasAction(SemanticsAction.scrollUp), isTrue);
      expect(data.hasAction(SemanticsAction.scrollDown), isFalse);
      tester.semantics.performAction(region, SemanticsAction.scrollUp);
      await tester.pumpAndSettle();
      expect(
        region.evaluate().single.getSemanticsData().scrollPosition,
        greaterThan(0),
      );
      expect(
        region.evaluate().single.getSemanticsData().hasAction(
          SemanticsAction.scrollDown,
        ),
        isTrue,
      );
      await tester.ensureVisible(find.text('Vérifier à nouveau'));
      await tester.pumpAndSettle();
      expect(find.text('Vérifier à nouveau').hitTestable(), findsOneWidget);
      expect(find.semantics.byLabel('Mettre à jour'), findsOneWidget);
      await tester.tap(find.text('Vérifier à nouveau'));
      await tester.pumpAndSettle();
      expect(c.decision.blocksAccess, isTrue);
      await tester.pumpWidget(const SizedBox());
    },
    variant: TargetPlatformVariant.only(TargetPlatform.iOS),
  );
  testWidgets(
    'checking is labeled and a failed refresh announces the offline blocker',
    (tester) async {
      final f = Fixture();
      final build = Completer<int>();
      final c = f.controller(getBuild: () => build.future);
      addTearDown(c.dispose);
      f.data[maintenance] = f.window();
      await tester.pumpWidget(app(c));
      await tester.pump();
      expect(
        find.semantics.byLabel(AppControlStrings.french.checking),
        findsOneWidget,
      );
      expect(find.semantics.byLabel('Host action'), findsNothing);
      build.complete(f.build);
      await tester.pumpAndSettle();
      final title = find.semantics.byLabel(
        AppControlStrings.french.maintenance,
      );
      expect(
        title.evaluate().single.getSemanticsData().flagsCollection.isHeader,
        isTrue,
      );
      f.offline = true;
      await c.refresh();
      await tester.pumpAndSettle();
      final offline = find.semantics.byLabel(AppControlStrings.french.offline);
      expect(
        offline
            .evaluate()
            .single
            .getSemanticsData()
            .flagsCollection
            .isLiveRegion,
        isTrue,
      );
      expect(find.semantics.byLabel('Host action'), findsNothing);
      await checkView(tester);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'dismissal does not return focus to a route replaced behind a dialog',
    (tester) async {
      final f = Fixture();
      final c = f.controller();
      final navigator = GlobalKey<NavigatorState>();
      final previous = FocusNode();
      addTearDown(c.dispose);
      addTearDown(previous.dispose);
      await tester.pumpWidget(
        MaterialApp(
          navigatorKey: navigator,
          builder: (context, child) =>
              AppControlGate.controlled(controller: c, child: child!),
          home: Scaffold(body: TextField(focusNode: previous)),
        ),
      );
      await tester.pumpAndSettle();
      previous.requestFocus();
      await tester.pumpAndSettle();
      expect(previous.hasFocus, isTrue);
      f.data[message] = notice('dialog', 'dialog');
      await c.refresh();
      await tester.pumpAndSettle();
      navigator.currentState!.pushReplacement(
        MaterialPageRoute<void>(
          builder: (_) => const Scaffold(body: Text('New route')),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.semantics.byLabel('New route'), findsNothing);
      await tester.tap(find.text('Dismiss'));
      await tester.pumpAndSettle();
      expect(find.semantics.byLabel('New route'), findsOneWidget);
      expect(previous.hasFocus, isFalse);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );

  for (final dark in [false, true]) {
    testWidgets(
      'built-in views expose labeled targets, readable text and isolation (dark: $dark)',
      (tester) async {
        tester.view.physicalSize = const Size(430, 920);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        final f = Fixture();
        final c = f.controller();
        addTearDown(c.dispose);
        await tester.pumpWidget(app(c, dark: dark));
        await tester.pumpAndSettle();
        f.build++;
        f.data.addAll({
          maintenance: f.window(),
          update: policy(150),
          notes: release(f.build),
          message: notice('first', 'dialog'),
        });
        Future<void> check(String button, {bool banner = false}) async {
          await c.refresh();
          await tester.pumpAndSettle();
          expect(
            find.semantics.byLabel('Host action'),
            banner ? findsOneWidget : findsNothing,
          );
          expect(find.semantics.byLabel(button), findsOneWidget);
          await checkView(tester);
        }

        await check('Vérifier à nouveau');
        f.data.remove(maintenance);
        await check('Mettre à jour');
        f.openResult = false;
        await tester.tap(find.text('Mettre à jour'));
        await tester.pumpAndSettle();
        expect(
          find.bySemanticsLabel(AppControlStrings.french.storeError),
          findsOneWidget,
        );
        await checkView(tester);
        f.data[update] = policy(140);
        await check('Continuer');
        await tester.tap(find.text('Continuer'));
        await check('Plus tard');
        await tester.tap(find.text('Plus tard'));
        await check('Fermer');
        await tester.tap(find.text('Fermer'));
        f.data[message] = notice('other');
        await check('Fermer', banner: true);
        await tester.tap(find.byIcon(Icons.close_rounded));
        await tester.pumpAndSettle();
        expect(c.decision.kind, DecisionKind.allow);
        await tester.pumpWidget(const SizedBox());
      },
      variant: mobile,
    );
  }

  testWidgets(
    'dialog keeps keyboard focus, escape closes optional views only and returns focus',
    (tester) async {
      final f = Fixture();
      final host = FocusNode();
      final c = f.controller();
      addTearDown(c.dispose);
      addTearDown(host.dispose);
      await tester.pumpWidget(app(c, hostFocus: host));
      await tester.pumpAndSettle();
      host.requestFocus();
      await tester.pumpAndSettle();
      expect(host.hasFocus, isTrue);
      f.data[update] = policy(150);
      await c.refresh();
      await tester.pumpAndSettle();
      for (var i = 0; i < 4; i++) {
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.pumpAndSettle();
        expect(host.hasFocus, isFalse);
        final current = FocusManager.instance.primaryFocus?.context;
        expect(
          current?.findAncestorWidgetOfExactType<FilledButton>() ??
              current?.findAncestorWidgetOfExactType<TextButton>(),
          isNotNull,
        );
      }
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(c.decision.blocksAccess, isTrue);
      f.data[update] = policy(140);
      await c.refresh();
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(c.decision.kind, DecisionKind.allow);
      expect(host.hasFocus, isTrue);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'a banner leaves the first host field visible and keeps its input and focus',
    (tester) async {
      final f = Fixture();
      final c = f.controller();
      addTearDown(c.dispose);
      final field = find.byType(TextField);
      await tester.pumpWidget(
        MaterialApp(
          builder: (context, child) =>
              AppControlGate.controlled(controller: c, child: child!),
          home: const Scaffold(body: SafeArea(child: TextField())),
        ),
      );
      await tester.pumpAndSettle();
      await tester.enterText(field, 'Draft');
      f.data[message] = notice('visible');
      await c.refresh();
      await tester.pumpAndSettle();
      expect(
        tester.getTopLeft(field).dy,
        greaterThan(tester.getBottomLeft(find.byIcon(Icons.close_rounded)).dy),
      );
      expect(
        tester
            .widget<EditableText>(find.byType(EditableText))
            .focusNode
            .hasFocus,
        isTrue,
      );
      await tester.tap(find.byIcon(Icons.close_rounded));
      await tester.pumpAndSettle();
      expect(find.text('Draft'), findsOneWidget);
      expect(tester.getTopLeft(field).dy, 0);
      await tester.pumpWidget(const SizedBox());
    },
    variant: mobile,
  );
  testWidgets(
    'long RTL copy can scroll at 240% without hiding the banner close action',
    (tester) async {
      tester.view.physicalSize = const Size(320, 568);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final f = Fixture();
      final c = f.controller();
      addTearDown(c.dispose);
      final body = 'معلومات إضافية ' * 60;
      f.data[message] = {
        ...notice(),
        'default_locale': 'en',
        'translations': {
          'ar': {'title': 'رسالة', 'body': body.trim()},
        },
      };
      await tester.pumpWidget(app(c, scale: 2.4, contentLocale: 'ar-EG'));
      await tester.pumpAndSettle();
      final text = tester.widget<Text>(find.text('رسالة'));
      expect(text.textDirection, TextDirection.rtl);
      expect(text.locale, const Locale('ar'));
      expect(find.byIcon(Icons.close_rounded).hitTestable(), findsOneWidget);
      expect(tester.takeException(), isNull);
      f.data[message]!['presentation'] = 'dialog';
      await c.refresh();
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Fermer'));
      await tester.pumpAndSettle();
      expect(find.text('Fermer').hitTestable(), findsOneWidget);
      await tester.tap(find.text('Fermer'));
      await tester.pumpAndSettle();
      expect(c.decision.kind, DecisionKind.allow);
      await tester.pumpWidget(const SizedBox());
    },
    variant: mobile,
  );
}

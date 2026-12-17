import 'package:arkanode_app_control/arkanode_app_control.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'support.dart';

Widget host(
  AppControlController c, {
  bool custom = false,
  GlobalKey<NavigatorState>? navigator,
  double scale = 1,
  Locale locale = const Locale('en'),
}) => MaterialApp(
  restorationScopeId: 'host',
  navigatorKey: navigator,
  locale: locale,
  localizationsDelegates: GlobalMaterialLocalizations.delegates,
  supportedLocales: const [Locale('en'), Locale('fr')],
  routes: {'/private': (_) => const Scaffold(body: Text('Private route'))},
  builder: (context, child) => MediaQuery(
    data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(scale)),
    child: AppControlGate.controlled(
      controller: c,
      updateBuilder: custom
          ? (context, data) => Material(
              child: Column(
                children: [
                  Text('Custom version ${data.latestVersion}'),
                  if (data.defer != null)
                    TextButton(
                      onPressed: data.defer,
                      child: const Text('Defer'),
                    ),
                  TextButton(
                    onPressed: data.retry,
                    child: const Text('Refresh'),
                  ),
                ],
              ),
            )
          : null,
      maintenanceBuilder: custom
          ? (context, data) =>
                Material(child: Text('Custom maintenance ${data.message}'))
          : null,
      messageBuilder: custom
          ? (context, data) => Material(
              child: TextButton(
                onPressed: data.dismiss,
                child: Text('Message ${data.message.title}'),
              ),
            )
          : null,
      whatsNewBuilder: custom
          ? (context, data) => Material(
              child: TextButton(
                onPressed: data.dismiss,
                child: Text('Notes ${data.notes.build}'),
              ),
            )
          : null,
      child: child!,
    ),
  ),
  home: const Scaffold(
    body: SafeArea(
      child: Column(
        children: [
          Text('Host application'),
          TextField(
            restorationId: 'draft',
            decoration: InputDecoration(labelText: 'Draft'),
          ),
        ],
      ),
    ),
  ),
);

void main() {
  late Fixture f;
  late AppControlController c;
  setUp(() {
    f = Fixture();
    c = f.controller();
  });

  for (final custom in [false, true]) {
    testWidgets(
      'gate protects a live navigator, restoration, back and deep links (custom $custom)',
      (tester) async {
        final key = GlobalKey<NavigatorState>();
        await tester.pumpWidget(host(c, custom: custom, navigator: key));
        await tester.pumpAndSettle();
        await tester.enterText(find.byType(TextField), 'keep this draft');
        f.data[update] = policy(150);
        await c.refresh();
        await tester.pumpAndSettle();
        expect(find.text('Host application'), findsNothing);
        final required = find.text(
          custom ? 'Custom version 1.5' : 'Update required',
        );
        expect(required, findsOneWidget);
        expect(find.text(custom ? 'Defer' : 'Later'), findsNothing);
        key.currentState!.restorablePushNamed('/private');
        await tester.pump();
        expect(find.text('Private route'), findsNothing);
        await tester.restartAndRestore();
        await tester.pumpAndSettle();
        expect(required, findsOneWidget);
        expect(find.text('Private route'), findsNothing);
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(required, findsOneWidget);
        f.data.clear();
        await tester.tap(find.text(custom ? 'Refresh' : 'Check again'));
        await tester.pumpAndSettle();
        if (key.currentState!.canPop()) {
          key.currentState!.pop();
          await tester.pumpAndSettle();
        }
        expect(find.text('keep this draft'), findsOneWidget);
        await tester.pumpWidget(const SizedBox());
        c.dispose();
      },
    );

    testWidgets('same priority and optional actions (custom $custom)', (
      tester,
    ) async {
      await tester.pumpWidget(host(c, custom: custom));
      await tester.pumpAndSettle();
      f.build = 146;
      f.data.addAll({
        update: policy(),
        maintenance: f.window(),
        message: notice(),
        notes: release(146),
      });
      await c.refresh();
      await tester.pumpAndSettle();
      expect(
        find.text(
          custom ? 'Custom maintenance Upgrading the service.' : 'Back soon',
        ),
        findsOneWidget,
      );
      expect(find.text(custom ? 'Notes 146' : 'What’s new'), findsNothing);
      f.data.remove(maintenance);
      await c.refresh();
      await tester.pumpAndSettle();
      expect(c.decision.kind, DecisionKind.whatsNew);
      await tester.tap(find.text(custom ? 'Notes 146' : 'Continue'));
      await tester.pumpAndSettle();
      expect(c.decision.kind, DecisionKind.recommendedUpdate);
      await tester.tap(find.text(custom ? 'Defer' : 'Later'));
      await tester.pumpAndSettle();
      expect(c.decision.kind, DecisionKind.message);
      expect(
        find.text(custom ? 'Message A new announcement' : 'A new announcement'),
        findsOneWidget,
      );
      if (custom) {
        await tester.tap(find.text('Message A new announcement'));
      } else {
        await tester.tap(find.byIcon(Icons.close_rounded));
      }
      await tester.pumpAndSettle();
      expect(c.decision.kind, DecisionKind.allow);
      f.data[message] = notice('other', 'dialog');
      await c.refresh();
      await tester.pumpAndSettle();
      await tester.tap(
        find.text(custom ? 'Message A new announcement' : 'Dismiss'),
      );
      await tester.pumpAndSettle();
      expect(c.decision.kind, DecisionKind.allow);
      await tester.pumpWidget(const SizedBox());
      c.dispose();
    });
  }

  testWidgets(
    'store failure, retry and unchanged return preserve required state',
    (tester) async {
      f.openResult = false;
      f.data[update] = policy(150);
      await tester.pumpWidget(host(c));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Update'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Could not open'), findsOneWidget);
      expect(find.text('Host application'), findsNothing);
      f.openResult = true;
      await tester.tap(find.text('Update'));
      await tester.pumpAndSettle();
      c.didChangeAppLifecycleState(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(c.decision.blocksAccess, isTrue);
      f.build = 150;
      f.data[notes] = release(150);
      await tester.tap(find.text('Check again'));
      await tester.pumpAndSettle();
      expect(find.text('What’s new'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      c.dispose();
    },
  );

  testWidgets('localized accessible actions at large text on a compact phone', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    f.data[update] = policy(150);
    await tester.pumpWidget(host(c, scale: 2.4, locale: const Locale('fr')));
    await tester.pumpAndSettle();
    expect(find.text('Mise à jour requise'), findsOneWidget);
    await tester.ensureVisible(find.text('Vérifier à nouveau'));
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel('Vérifier à nouveau'), findsOneWidget);
    await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
    expect(tester.takeException(), isNull);
    semantics.dispose();
    await tester.pumpWidget(const SizedBox());
    c.dispose();
  });
}

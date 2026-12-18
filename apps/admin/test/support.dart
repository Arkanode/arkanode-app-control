import 'package:arkanode_admin/api.dart';
import 'package:arkanode_admin/main.dart';
import 'package:arkanode_app_control/control_core.dart';
import 'package:arkanode_app_control/endpoint.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

const ios = (app: 'com.example.almanac', platform: AppPlatform.ios);
const update = (feature: ControlFeature.update, build: 0);

class TestApi extends ConsoleApi {
  TestApi()
    : super(
        AppControlEndpoint('http://127.0.0.1:25001', 'sb_publishable_sample'),
      );
  final ledger = <Target, List<Revision>>{};
  bool signedOut = false;
  Problem? nextFailure;
  Problem? loginFailure;
  Duration lifetime = const Duration(hours: 1);
  int serial = 0;

  @override
  DateTime get expiresAt => DateTime.now().add(lifetime);

  @override
  Future<List<String>> signIn(String email, String password) async {
    if (loginFailure != null) throw loginFailure!;
    return [ios.app, 'com.example.sketchbook'];
  }

  @override
  Future<void> signOut() async {
    signedOut = true;
    super.signOut();
  }

  @override
  Future<List<Revision>> read(
    Target target, {
    bool history = false,
    int? before,
  }) async {
    final entries = ledger[target] ?? [];
    if (history) return entries.reversed.toList();
    return {for (final revision in entries) revision.item: revision}.values
        .toList();
  }

  @override
  Future<int> publish(
    Target target,
    Item item,
    int expected,
    Json? value, {
    int? restore,
  }) async {
    final entries = ledger.putIfAbsent(target, () => []);
    final previous = entries.reversed.where((e) => e.item == item).firstOrNull;
    final failure = nextFailure;
    nextFailure = null;
    if (failure != null) throw failure;
    if (expected != (previous?.id ?? 0)) throw Problem.conflict;
    final data = restore == null
        ? value
        : entries.firstWhere((e) => e.id == restore).value;
    final revision = Revision(
      item,
      ++serial,
      data,
      before: previous?.value,
      changed: DateTime.utc(2026, 12, 17, 12),
      actor: '00000000-0000-4000-8000-000000000001',
      restoredFrom: restore,
    );
    entries.add(revision);
    return serial;
  }
}

Finder field(String label) => find.byWidgetPredicate(
  (w) => w is TextField && w.decoration?.labelText == label,
);

Future<void> tap(WidgetTester tester, Finder f) async {
  await tester.ensureVisible(f);
  await tester.pumpAndSettle();
  await tester.tap(f);
  await tester.pumpAndSettle();
}

Future<void> enter(WidgetTester tester, String label, String text) async {
  await tester.ensureVisible(field(label));
  await tester.enterText(field(label), text);
  await tester.pumpAndSettle();
}

Future<void> open(
  WidgetTester tester,
  TestApi api, {
  double width = 1180,
  double height = 800,
  bool french = false,
}) async {
  tester.view.physicalSize = Size(width, height);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    AdminApp(makeApi: (_) => api, locale: Locale(french ? 'fr' : 'en')),
  );
  await tester.pumpAndSettle();
  final fields = find.byType(TextFormField);
  final entries = [
    'http://127.0.0.1:25001',
    'sb_publishable_sample',
    'user@example.com',
    'sample',
  ];
  for (final (index, text) in entries.indexed) {
    await tester.enterText(fields.at(index), text);
  }
  await tap(tester, find.text(french ? 'Se connecter' : 'Sign in'));
}

Future<void> review(
  WidgetTester tester, {
  bool require = false,
  String action = 'Publish',
}) async {
  await tap(tester, find.text('Review change'));
  expect(find.byType(AlertDialog), findsOneWidget);
  if (require) {
    final button = find.widgetWithText(FilledButton, action);
    expect(tester.widget<FilledButton>(button).onPressed, isNull);
    await tap(tester, find.textContaining('I verified'));
  }
  await tap(tester, find.widgetWithText(FilledButton, action));
}

Future<void> close(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox());
  await tester.pumpAndSettle();
}

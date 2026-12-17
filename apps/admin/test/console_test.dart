import 'package:arkanode_admin/api.dart';
import 'package:arkanode_admin/design.dart' show ProjectLabel;
import 'package:arkanode_admin/main.dart';
import 'package:arkanode_app_control/control_core.dart';
import 'package:arkanode_app_control/endpoint.dart';
import 'package:flutter/services.dart';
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

void main() {
  testWidgets('only loopback projects are labeled local on macOS', (
    tester,
  ) async {
    for (final (url, label) in [
      ('https://10.0.2.2', 'Hosted project'),
      ('http://127.0.0.1:25001', 'Local project'),
    ]) {
      await tester.pumpWidget(
        MaterialApp(home: Scaffold(body: ProjectLabel(Uri.parse(url)))),
      );
      expect(find.text(label), findsOneWidget);
    }
  });

  testWidgets('rejects emulator HTTP before creating the sign-in client', (
    tester,
  ) async {
    await tester.pumpWidget(
      AdminApp(
        makeApi: (_) => fail('The console must reject the URL before sign-in'),
        locale: const Locale('en'),
      ),
    );
    await enter(tester, 'Project URL', 'http://10.0.2.2:25001');
    await enter(tester, 'Publishable key', 'sb_publishable_sample');
    await enter(tester, 'Email address', 'user@example.com');
    await enter(tester, 'Password', 'sample');
    await tap(tester, find.text('Sign in'));
    expect(find.textContaining('Check the project URL'), findsOneWidget);
    await close(tester);
  });

  testWidgets('a first publication, optional next release and scoped restore', (
    tester,
  ) async {
    final api = TestApi();
    await open(tester, api);
    expect(find.text('First publication'), findsOneWidget);
    await enter(tester, 'Version label', '1.5');
    await enter(tester, 'Latest build', '150');
    await enter(tester, 'Minimum build', '151');
    await tap(tester, find.text('Review change'));
    expect(find.text('Above latest build'), findsOneWidget);
    await enter(tester, 'Minimum build', '140');
    await review(tester, require: true);
    expect(api.ledger[ios]!.last.value!['min_build'], 140);
    await tap(tester, find.text('Require this version'));
    await review(tester, require: true);
    expect(api.ledger[ios]!.last.value!['min_build'], 150);
    await enter(tester, 'Latest build', '151');
    await review(tester, require: true);
    expect(api.ledger[ios]!.last.value!['min_build'], 150);
    await tap(tester, find.text('Android'));
    expect(find.text('First publication'), findsOneWidget);
    await tap(tester, find.text('iOS'));
    await tap(tester, find.text('Change history'));
    await tap(tester, find.textContaining('#1  ·'));
    await tap(tester, find.text('Review restore'));
    await tap(tester, find.textContaining('I verified'));
    await tap(tester, find.widgetWithText(FilledButton, 'Restore'));
    expect(api.ledger[ios]!.last.restoredFrom, 1);
    expect(api.ledger[ios]!.last.value!['min_build'], 140);
    expect(api.ledger.length, 1);
    await tap(tester, find.text('Sign out'));
    expect(api.signedOut, isTrue);
    expect(find.text('Sign in'), findsOneWidget);
    await close(tester);
  });

  testWidgets(
    'stale and failed writes retain form input, keep editing cancels navigation',
    (tester) async {
      final api = TestApi();
      await open(tester, api);
      await enter(tester, 'Version label', '1.6');
      await enter(tester, 'Latest build', '160');
      await tap(tester, find.text('Maintenance'));
      await tap(tester, find.text('Keep editing'));
      api.nextFailure = Problem.conflict;
      await review(tester);
      expect(find.textContaining('Another change'), findsOneWidget);
      expect(find.text('160'), findsOneWidget);
      api.nextFailure = Problem.network;
      await review(tester);
      expect(find.textContaining('Cannot reach'), findsOneWidget);
      await tap(tester, find.text('Reload settings'));
      expect(find.text('1.6'), findsOneWidget);
      await review(tester);
      expect(api.ledger[ios]!.last.value!['latest_build'], 160);
      await close(tester);
    },
  );

  testWidgets(
    'maintenance, message, withdrawal and notes have separate records',
    (tester) async {
      final api = TestApi();
      await open(tester, api);
      await tap(tester, find.text('Maintenance'));
      await enter(tester, 'Public explanation', 'Brief pause');
      await tap(tester, find.text('+30 min'));
      await review(tester);
      expect(api.ledger[ios]!.last.item.feature, ControlFeature.maintenance);
      await tap(tester, find.text('End maintenance'));
      await tap(tester, find.widgetWithText(FilledButton, 'Withdraw'));
      expect(api.ledger[ios]!.last.value, isNull);
      await tap(tester, find.text('In-app messages'));
      await enter(tester, 'Title', 'Notice');
      await enter(tester, 'Content', 'Hello');
      await tap(tester, find.text('Dialog'));
      await review(tester);
      expect(api.ledger[ios]!.last.value!['presentation'], 'dialog');
      await tap(tester, find.text('Withdraw'));
      await tap(tester, find.widgetWithText(FilledButton, 'Withdraw'));
      await tap(tester, find.text('What’s New'));
      await enter(tester, 'Release build', '155');
      await enter(tester, 'Title', 'This release');
      await enter(tester, 'Content', 'Improved reading');
      await tap(tester, find.text('Upgraded to this build'));
      expect(find.textContaining('Improved reading'), findsAtLeastNWidgets(2));
      await review(tester);
      expect(api.ledger[ios]!.last.item, (
        feature: ControlFeature.notes,
        build: 155,
      ));
      await enter(tester, 'Title', 'Revised title');
      await tap(tester, find.byType(DropdownButton<int>));
      await tap(tester, find.text('New release').last);
      await tap(tester, find.text('Keep editing'));
      expect(
        tester
            .widget<DropdownButton<int>>(find.byType(DropdownButton<int>))
            .value,
        155,
      );
      expect(find.text('Revised title'), findsOneWidget);
      await tap(tester, find.byType(DropdownButton<int>));
      await tap(tester, find.text('New release').last);
      await tap(tester, find.text('Discard'));
      expect(find.text('Revised title'), findsNothing);
      await close(tester);
    },
  );

  testWidgets('French compact layout, resizing and keyboard focus', (
    tester,
  ) async {
    final api = TestApi();
    await open(tester, api, width: 520, height: 500, french: true);
    expect(find.text('Première publication'), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pumpAndSettle();
    expect(FocusManager.instance.primaryFocus, isNotNull);
    expect(tester.takeException(), isNull);
    tester.view.physicalSize = const Size(1024, 680);
    await tester.pumpAndSettle();
    expect(find.text('Projet local'), findsOneWidget);
    await tap(tester, find.text('Historique'));
    expect(find.textContaining('Aucune publication'), findsOneWidget);
    await close(tester);
  });

  testWidgets(
    'expired session and access denial return distinct login messages',
    (tester) async {
      final api = TestApi()..lifetime = const Duration(seconds: 3);
      await open(tester, api);
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();
      expect(find.textContaining('Session expired'), findsOneWidget);
      final second = TestApi()..loginFailure = Problem.denied;
      await close(tester);
      await open(tester, second);
      expect(find.textContaining('No access to this app'), findsOneWidget);
      await close(tester);
    },
  );
}

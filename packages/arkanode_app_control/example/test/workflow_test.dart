import 'package:app_control_example/main.dart';
import 'package:app_control_example/simulation.dart';
import 'package:arkanode_app_control/arkanode_app_control.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  for (final mode in Mode.values) {
    for (final platform in AppPlatform.values) {
      testWidgets(
        '${platform.name}, ${mode.name}: full upgrade and recovery flow',
        (tester) async {
          final items = <ControlFeature, Map<String, dynamic>>{};
          final storage = ControlSimulation();
          int build = 145;
          final config = AppControlConfig(
            appId: 'com.example.almanac',
            platform: platform,
            endpoint: AppControlEndpoint(
              'https://example.invalid',
              'sb_publishable_sample',
            ),
            enabled: ControlFeature.values.toSet(),
            appStoreId: '123456789',
            androidPackage: 'com.example.almanac',
          );
          late AppControlController c;
          Future<void> start() async {
            c = AppControlController(
              config,
              storage: storage,
              buildNumber: () async => build,
              read: (feature, _) async => items[feature],
              openUrl: (_) async => true,
            );
            await tester.pumpWidget(
              ExampleApp(controller: c, initialMode: mode),
            );
            await tester.pumpAndSettle();
          }

          Future<void> stop() async {
            await c.persisted;
            await tester.pumpWidget(const SizedBox());
          }

          Future<void> refresh(DecisionKind expected) async {
            await c.refresh();
            await tester.pumpAndSettle();
            expect(c.decision.kind, expected);
            if (c.decision.blocksAccess) {
              expect(find.text('App Control'), findsNothing);
            }
          }

          Future<void> tap(String text) async {
            final action = find.text(text).hitTestable();
            expect(action, findsOneWidget);
            await tester.tap(action);
            await tester.pumpAndSettle();
          }

          void publish(int min, [int latest = 150]) {
            items[ControlFeature.update] = {
              'latest_version': '1.5',
              'latest_build': latest,
              'min_build': min,
            };
          }

          void announce(String id, String style) {
            items[ControlFeature.message] = {
              'publication_id': id,
              'presentation': style,
              'title': 'A new message',
              'body': 'Hello from App Control.',
            };
          }

          await start();
          expect(c.decision.kind, DecisionKind.allow);
          await tester.enterText(find.byType(TextField), 'Keep me');
          publish(140);
          await refresh(DecisionKind.recommendedUpdate);
          await tap('Later');
          expect(c.decision.kind, DecisionKind.allow);
          publish(150);
          await refresh(DecisionKind.requiredUpdate);
          expect(find.text('Later'), findsNothing);
          await tap('Update');
          c.didChangeAppLifecycleState(AppLifecycleState.resumed);
          await tester.pumpAndSettle();
          expect(c.decision.blocksAccess, isTrue);
          await tester.binding.handlePopRoute();
          await tester.pumpAndSettle();
          expect(c.decision.blocksAccess, isTrue);
          publish(140);
          await tap('Check again');
          expect(c.decision.kind, DecisionKind.allow);
          expect(find.text('Keep me'), findsOneWidget);
          items[ControlFeature.notes] = {
            'build': 150,
            'title': 'Release highlights',
            'body': 'Changes',
          };
          publish(150);
          await refresh(DecisionKind.requiredUpdate);
          build = 150;
          await tap('Check again');
          expect(find.text('Release highlights'), findsOneWidget);
          expect(c.decision.kind, DecisionKind.whatsNew);
          await tap('Continue');
          await stop();
          await start();
          expect(c.decision.kind, DecisionKind.allow);
          announce('old', 'banner');
          await refresh(DecisionKind.message);
          expect(find.text('A new message'), findsOneWidget);
          if (mode == Mode.standard) {
            await tester.tap(find.byIcon(Icons.close_rounded));
            await tester.pumpAndSettle();
          } else {
            await tap('Dismiss');
          }
          await stop();
          await start();
          expect(c.decision.kind, DecisionKind.allow);
          announce('next', 'dialog');
          await refresh(DecisionKind.message);
          await tap('Dismiss');
          items[ControlFeature.maintenance] = {
            'message': 'Back soon.',
            'ends_at': DateTime.now()
                .toUtc()
                .add(const Duration(hours: 2))
                .toIso8601String(),
          };
          await refresh(DecisionKind.maintenance);
          publish(151, 151);
          await refresh(DecisionKind.maintenance);
          items.remove(ControlFeature.maintenance);
          await refresh(DecisionKind.requiredUpdate);
          publish(150);
          await refresh(DecisionKind.allow);
          await stop();
        },
      );
    }
  }

  for (final french in [false, true]) {
    testWidgets(
      'standalone simulation switches integration and recovers (fr=$french)',
      (tester) async {
        tester.platformDispatcher.localesTestValue = [
          Locale(french ? 'fr' : 'en'),
        ];
        addTearDown(tester.platformDispatcher.clearLocalesTestValue);
        final demo = ControlSimulation();
        final config = AppControlConfig(
          appId: 'test',
          platform: AppPlatform.android,
          endpoint: AppControlEndpoint(
            'https://demo.invalid',
            'sb_publishable_sample',
          ),
          androidPackage: 'com.example.app',
          enabled: ControlFeature.values.toSet(),
        );
        final c = AppControlController(
          config,
          read: demo.fetch,
          buildNumber: () async => demo.build,
          storage: demo,
        );
        await tester.pumpWidget(ExampleApp(controller: c, simulation: demo));
        await tester.pumpAndSettle();
        for (final mode
            in french
                ? ['Personnalisé', 'API Dart', 'Par défaut']
                : ['Custom', 'Dart API', 'Default']) {
          await tester.ensureVisible(find.text(mode));
          await tester.tap(find.text(mode));
          await tester.pumpAndSettle();
          final start = find.text(
            french ? 'Exiger une mise à jour' : 'Require an update',
          );
          await tester.scrollUntilVisible(start, 140);
          await tester.pumpAndSettle();
          await tester.tap(start);
          await tester.pumpAndSettle();
          expect(c.decision.kind, DecisionKind.requiredUpdate);
          expect(
            find.textContaining(
              french
                  ? 'Cette version corrige la synchronisation.'
                  : 'This build fixes a sync issue.',
            ),
            findsOneWidget,
          );
          await tester.tap(
            find.text(french ? 'Vérifier à nouveau' : 'Check again'),
          );
          await tester.pumpAndSettle();
          expect(c.decision.kind, DecisionKind.allow);
        }
        await tester.pumpWidget(const SizedBox());
      },
    );
  }
}

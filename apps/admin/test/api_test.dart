import 'dart:convert';

import 'package:arkanode_admin/api.dart';
import 'package:arkanode_admin/model.dart';
import 'package:arkanode_admin/workspace.dart' show matchesPublication;
import 'package:arkanode_app_control/control_core.dart';
import 'package:arkanode_app_control/endpoint.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  const item = (feature: ControlFeature.update, build: 0);
  const target = (app: 'com.example.almanac', platform: AppPlatform.android);
  const update = {
    'latest_build': 150,
    'min_build': 140,
    'latest_version': '1.5',
  };
  final endpoint = AppControlEndpoint(
    'https://example.invalid',
    'sb_publishable_test',
  );

  test('positive builds, strict local time and minimum preservation', () {
    expect(buildNumber('000'), isNull);
    expect(buildNumber('1.5'), isNull);
    expect(buildNumber('2147483648'), isNull);
    expect(buildNumber('140'), 140);
    expect(requiresLatest('150', '150'), isTrue);
    expect(requiresLatest('151', '150'), isFalse);
    expect(requiresLatest('', ''), isFalse);
    expect(localDate('2026-02-31 13:15'), isNull);
    expect(localDate('2026-02-28 13:15'), DateTime(2026, 2, 28, 13, 15));
    expect(localDate('2026-02-28T13:15Z'), isNull);
  });
  test(
    'preview includes current blockers and only the selected build’s notes',
    () {
      final clock = DateTime.utc(2027);
      const notes = (feature: ControlFeature.notes, build: 145);
      const maintenance = (feature: ControlFeature.maintenance, build: 0);
      final state = {
        item: const Revision(item, 3, update),
        notes: const Revision(notes, 4, {'title': 'Release', 'body': 'Hello'}),
        maintenance: const Revision(maintenance, 5, {
          'message': 'Pause',
          'ends_at': '2027-01-01T01:00:00Z',
        }),
      };
      const proposal = Change(item, {
        'latest_version': '1.5',
        'latest_build': 150,
        'min_build': 150,
      });
      expect(proposal.requiresAvailability, isTrue);
      expect(proposal.interrupts, isTrue);
      expect(
        proposal
            .preview(
              state,
              build: 145,
              upgrade: true,
              time: clock,
              proposed: true,
            )
            .kind,
        DecisionKind.maintenance,
      );
      final end = clock.add(const Duration(hours: 1));
      expect(
        proposal
            .preview(
              state,
              build: 145,
              upgrade: true,
              time: end,
              proposed: true,
            )
            .kind,
        DecisionKind.requiredUpdate,
      );
      expect(
        proposal
            .preview(
              state,
              build: 145,
              upgrade: true,
              time: end,
              proposed: false,
            )
            .kind,
        DecisionKind.whatsNew,
      );
      expect(
        proposal
            .preview(
              state,
              build: 145,
              upgrade: false,
              time: end,
              proposed: false,
            )
            .kind,
        DecisionKind.recommendedUpdate,
      );
      expect(
        const Change(item, null)
            .preview(
              state,
              build: 151,
              upgrade: true,
              time: end,
              proposed: true,
            )
            .kind,
        DecisionKind.allow,
      );
      expect(
        Change(maintenance, state[maintenance]!.value).valid(end),
        isFalse,
      );
      expect(
        matchesPublication({
          'ends_at': '2027-01-01T02:00:00+01:00',
        }, state[maintenance]!.value),
        isTrue,
      );
      expect(
        matchesPublication(update, {...update, 'min_build': 150}),
        isFalse,
      );
    },
  );
  test('authenticated reads, change conflict, restore with no payload and local sign-out', () async {
    int calls = 0;
    final api = ConsoleApi(
      endpoint,
      client: MockClient((request) async {
        expect(request.followRedirects, isFalse);
        expect(request.headers['apikey'], endpoint.publishableKey);
        expect(request.url.host, 'example.invalid');
        calls++;
        final payload = jsonDecode(request.body) as Json;
        if (request.url.path == '/auth/v1/token') {
          expect(request.headers['authorization'], isNull);
          expect(payload['email'], 'someone@example.com');
          return http.Response(
            '{"access_token":"sample","expires_in":3600}',
            200,
          );
        }
        expect(request.headers['authorization'], 'Bearer sample');
        switch (request.url.path) {
          case '/rest/v1/rpc/app_control_apps':
            return http.Response('["com.example.almanac"]', 200);
          case '/rest/v1/rpc/app_control_read':
            expect(payload['p_platform'], 'android');
            return http.Response(
              '[{"feature":"update","revision":5,"build":0,"after_value":null}]',
              200,
            );
          case '/rest/v1/rpc/app_control_publish':
            if (payload['p_expected'] != 5) {
              return http.Response('{"code":"40001"}', 500);
            }
            expect(payload['p_restore'], 3);
            expect(payload['p_value'], isNull);
            return http.Response('6', 200);
          case '/auth/v1/logout':
            expect(request.url.queryParameters['scope'], 'local');
            return http.Response('', 204);
          default:
            throw StateError('Unexpected URL');
        }
      }),
    );
    expect(await api.signIn('someone@example.com', 'test'), [target.app]);
    expect((await api.read(target)).single.id, 5);
    await expectLater(
      api.publish(target, item, 1, update),
      throwsA(Problem.conflict),
    );
    expect(await api.publish(target, item, 5, update, restore: 3), 6);
    await api.signOut();
    await expectLater(api.read(target), throwsA(Problem.expired));
    expect(calls, 6);
  });
  for (final (status, body, issue) in [
    (400, '{}', Problem.login),
    (401, '{}', Problem.login),
    (503, 'Unavailable', Problem.network),
    (200, 'not JSON', Problem.unavailable),
    (302, '', Problem.unavailable),
  ]) {
    test('login classifies $status', () async {
      final api = ConsoleApi(
        endpoint,
        client: MockClient((_) async => http.Response(body, status)),
      );
      await expectLater(
        api.signIn('operator@example.com', 'secret'),
        throwsA(issue),
      );
      await api.signOut();
    });
  }
}

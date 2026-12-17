import 'dart:async';
import 'dart:convert';

import 'package:arkanode_app_control/arkanode_app_control.dart';
import 'package:arkanode_app_control/src/io.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'support.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Fixture f;
  setUp(() => f = Fixture());

  test('desktop HTTP is limited to loopback even for an Android target', () {
    for (final host in ['localhost', '127.0.0.1', '[::1]']) {
      final url = 'http://$host:25001';
      expect(f.config(url: url).endpoint.base, Uri.parse(url));
    }
    for (final url in [
      'http://10.0.2.2',
      'http://10.0.2.2:25001/',
      'http://[::ffff:10.0.2.2]',
      'http://localhost@10.0.2.2',
    ]) {
      expect(() => f.config(url: url), throwsFormatException, reason: url);
    }
    const secure = 'https://10.0.2.2:25001';
    expect(f.config(url: secure).endpoint.base, Uri.parse(secure));
  });

  test('only public credentials and host-selected HTTPS stores', () {
    for (final url in [
      'http://example.org',
      'https://user@example.com',
      'https://test.com/a',
      'file:///tmp',
      'https://test.com?data',
    ]) {
      expect(() => f.config(url: url), throwsFormatException);
    }
    expect(
      () => AppControlEndpoint('https://example.com', 'private'),
      throwsFormatException,
    );
    expect(
      f.config(platform: AppPlatform.ios).storeUri.toString(),
      'https://apps.apple.com/app/id123456789',
    );
    expect(
      f.config().storeUri.toString(),
      'https://play.google.com/store/apps/details?id=com.example.almanac',
    );
    final endpoint = f.config().endpoint;
    expect(
      () => AppControlConfig(
        appId: 'app',
        platform: AppPlatform.ios,
        endpoint: endpoint,
      ),
      throwsArgumentError,
    );
    expect(
      () => AppControlConfig(
        appId: 'app',
        platform: AppPlatform.android,
        endpoint: endpoint,
        androidPackage: 'https://example.org',
      ),
      throwsArgumentError,
    );
    expect(
      AppControlConfig(
        appId: 'app',
        platform: AppPlatform.ios,
        endpoint: endpoint,
        enabled: {maintenance},
      ).storeUri,
      isNull,
    );
  });

  test(
    'public lookup validates targets and keeps the host session out',
    () async {
      final config = f.config();
      final valid = {
        'app_id': config.appId,
        'platform': 'android',
        ...release(145),
      };
      var response = http.Response(jsonEncode([valid]), 200);
      final reader = PublicReader(
        config,
        client: () => MockClient((request) async {
          expect(request.url.path, '/rest/v1/app_release_notes');
          expect(request.url.queryParameters, {
            'app_id': 'eq.com.example.almanac',
            'platform': 'eq.android',
            'build': 'eq.145',
            'limit': '2',
          });
          expect(request.headers['apikey'], 'sb_publishable_sample');
          expect(request.headers.containsKey('authorization'), isFalse);
          expect(request.followRedirects, isFalse);
          return response;
        }),
      );
      expect(await reader(notes, 145), valid);
      response = http.Response('[]', 200);
      expect(await reader(notes, 145), isNull);
      for (final invalid in [
        http.Response('[]', 500),
        http.Response('[]', 302),
        http.Response('{}', 200),
        http.Response('bad', 200),
        http.Response(jsonEncode([valid, valid]), 200),
        for (final change in [
          {'platform': 'ios'},
          {'app_id': 'other'},
          {'build': 144},
        ])
          http.Response(
            jsonEncode([
              {...valid, ...change},
            ]),
            200,
          ),
      ]) {
        response = invalid;
        await expectLater(reader(notes, 145), throwsFormatException);
      }
    },
  );

  test('invalid and failed responses keep unexpired content until a valid empty result', () async {
    final c = f.controller();
    addTearDown(c.dispose);
    f.data[update] = policy(150);
    f.data[message] = notice();
    await c.start();
    expect(c.decision.blocksAccess, isTrue);
    f.data[update] = policy(170);
    f.data[message] = {'title': false};
    await c.refresh();
    expect(c.unavailableFeatures, {update, message});
    expect(c.decision.blocksAccess, isTrue);
    f.data.remove(update);
    await c.refresh();
    expect(c.decision.kind, DecisionKind.message);
    f.data.remove(message);
    await c.refresh();
    expect(c.decision.kind, DecisionKind.allow);
    expect(f.storage.values.keys.where((s) => s.contains('/cache/')), isEmpty);
  });

  test(
    'cache isolation and offline expiry for app, platform and project',
    () async {
      f.data[update] = policy(150);
      f.data[maintenance] = f.window();
      final c = f.controller();
      await c.start();
      c.dispose();
      f.offline = true;
      for (final setup in [
        f.config(platform: AppPlatform.ios),
        f.config(appId: 'com.example.sketchbook'),
        f.config(url: 'https://other.invalid'),
      ]) {
        final isolated = f.controller(setup: setup);
        await isolated.start();
        expect(isolated.decision.kind, DecisionKind.allow);
        isolated.dispose();
      }
      final offline = f.controller();
      addTearDown(offline.dispose);
      await offline.start();
      expect(offline.decision.kind, DecisionKind.maintenance);
      f.now = f.now.add(const Duration(minutes: 1));
      await offline.refresh();
      expect(offline.decision.kind, DecisionKind.requiredUpdate);
      f.now = f.now.add(const Duration(hours: 6));
      await offline.refresh();
      expect(offline.decision.kind, DecisionKind.allow);
      f.offline = false;
      await offline.refresh();
      expect(offline.decision.kind, DecisionKind.requiredUpdate);
    },
  );

  test('fresh install, upgraded offline, pending notes, preemption, successful empty', () async {
    f.data[notes] = release(145);
    final c = f.controller();
    await c.start();
    expect(c.decision.kind, DecisionKind.allow);
    expect(f.requested, isNot(contains(notes)));
    f.build = 150;
    f.offline = true;
    await c.refresh();
    expect(c.unavailableFeatures, contains(notes));
    f.offline = false;
    f.data[maintenance] = f.window();
    await c.refresh();
    expect(c.unavailableFeatures, contains(notes)); // 145 does not match 150.
    f.data[notes] = release(150);
    await c.refresh();
    expect(c.decision.kind, DecisionKind.maintenance);
    c.dispose();
    f.offline = true;
    f.now = f.now.add(const Duration(minutes: 1));
    final next = f.controller();
    await next.start();
    expect(next.decision.kind, DecisionKind.whatsNew);
    next.presented(next.decision);
    await next.persisted;
    next.dispose();
    f.offline = false;
    final restart = f.controller();
    addTearDown(restart.dispose);
    await restart.start();
    expect(restart.decision.kind, DecisionKind.allow);
    f.build = 151;
    f.data.remove(notes);
    await restart.refresh();
    f.data[notes] = release(151);
    await restart.refresh();
    expect(restart.decision.kind, DecisionKind.allow);
  });

  test(
    'hidden and stale announcements cannot dismiss a new publication',
    () async {
      f.data[message] = notice();
      final c = f.controller();
      await c.start();
      final first = c.decision;
      c.dismiss(first);
      await c.persisted;
      c.dispose();
      final next = f.controller();
      addTearDown(next.dispose);
      await next.start();
      expect(next.decision.kind, DecisionKind.allow);
      f.data[message] = notice('second', 'dialog');
      await next.refresh();
      next.dismiss(first);
      expect(next.decision.kind, DecisionKind.message);
      f.data[maintenance] = f.window();
      await next.refresh();
      f.data.clear();
      await next.refresh();
      expect(next.decision.kind, DecisionKind.allow);
      f.data[message] = notice();
      await next.refresh();
      expect(next.decision.kind, DecisionKind.allow);
    },
  );

  test(
    'simultaneous notes and message integrations preserve each other’s records',
    () async {
      f.data[message] = notice();
      final messages = f.controller(setup: f.config(enabled: {message}));
      final releases = f.controller(setup: f.config(enabled: {notes}));
      await messages.start();
      await releases.start();
      messages.dismiss(messages.decision);
      await messages.persisted;
      f.build = 150;
      f.data[notes] = release(150);
      await releases.refresh();
      releases.presented(releases.decision);
      await releases.persisted;
      messages.dispose();
      releases.dispose();
      final combined = f.controller();
      addTearDown(combined.dispose);
      await combined.start();
      expect(combined.decision.kind, DecisionKind.allow);
    },
  );

  test(
    'optional releases stay deferred after a rollback within a session',
    () async {
      final c = f.controller();
      addTearDown(c.dispose);
      for (final latest in [150, 151]) {
        f.data[update] = policy(null, latest);
        await c.refresh();
        expect(c.decision.kind, DecisionKind.recommendedUpdate);
        c.dismiss(c.decision);
      }
      f.data[update] = policy();
      await c.refresh();
      expect(c.decision.kind, DecisionKind.allow);
      f.data[update] = policy(150);
      await c.refresh();
      expect(c.decision.kind, DecisionKind.requiredUpdate);
    },
  );

  test('latest check wins including on disk when responses arrive in reverse order', () async {
    final slow = Completer<Map<String, dynamic>?>();
    final sent = Completer<void>();
    final setup = f.config(enabled: {update});
    final c = f.controller(
      setup: setup,
      reader: (feature, build) async {
        if (!sent.isCompleted) {
          sent.complete();
          return slow.future;
        }
        return policy(150);
      },
    );
    final first = c.start();
    await sent.future;
    await c.refresh();
    slow.complete(null);
    await first;
    expect(c.decision.blocksAccess, isTrue);
    c.dispose();
    f.offline = true;
    final next = f.controller(setup: setup);
    addTearDown(next.dispose);
    await next.start();
    expect(next.decision.blocksAccess, isTrue);
  });

  test(
    'updates only, session-scoped Later, no bypass and store failure',
    () async {
      final setup = f.config(enabled: {update});
      f.data[update] = policy();
      f.data[maintenance] = f.window();
      final c = f.controller(setup: setup);
      await c.start();
      expect(f.requested, [update]);
      final recommendation = c.decision;
      c.dismiss(recommendation);
      await c.refresh();
      expect(c.decision.kind, DecisionKind.allow);
      f.data[update] = policy(150);
      await c.refresh();
      c.dismiss(c.decision);
      c.dismiss(recommendation);
      expect(c.decision.blocksAccess, isTrue);
      f.openResult = false;
      expect(await c.openStore(), isFalse);
      expect(c.storeFailed, isTrue);
      expect(f.opened, setup.storeUri);
      f.openResult = true;
      expect(await c.openStore(), isTrue);
      expect(c.decision.blocksAccess, isTrue);
      final calls = f.checks;
      c.didChangeAppLifecycleState(AppLifecycleState.resumed);
      await Future<void>.delayed(Duration.zero);
      expect(f.checks, calls + 1);
      expect(c.decision.blocksAccess, isTrue);
      f.data[update] = policy(140, 151);
      await c.refresh();
      expect(c.decision.kind, DecisionKind.recommendedUpdate);
      c.dispose();
      f.data[update] = policy();
      final next = f.controller(setup: setup);
      addTearDown(next.dispose);
      await next.start();
      expect(next.decision.kind, DecisionKind.recommendedUpdate);
    },
  );

  test(
    'timeout, unavailable build and malformed persisted data are bounded',
    () async {
      final never = Completer<Map<String, dynamic>?>();
      final setup = f.config(timeout: const Duration(milliseconds: 20));
      final c = f.controller(
        setup: setup,
        reader: (feature, build) => never.future,
      );
      await c.start();
      expect(c.ready, isTrue);
      expect(c.unavailableFeatures, {update, message, maintenance});
      c.dispose();
      for (final key in f.storage.values.keys.toList()) {
        f.storage.values[key] = 'bad';
      }
      f.data[maintenance] = f.window();
      final noBuild = f.controller(
        getBuild: () async => throw StateError('unavailable'),
      );
      addTearDown(noBuild.dispose);
      await noBuild.start();
      expect(noBuild.buildUnavailable, isTrue);
      expect(noBuild.storageUnavailable, isTrue);
      expect(noBuild.decision.kind, DecisionKind.maintenance);
    },
  );

  testWidgets('maintenance expires offline without waiting for a refresh', (
    tester,
  ) async {
    f.data[update] = policy(150);
    f.data[maintenance] = f.window(10);
    final c = f.controller();
    await c.start();
    expect(c.decision.kind, DecisionKind.maintenance);
    f.offline = true;
    f.now = f.now.add(const Duration(seconds: 10));
    await tester.pump(const Duration(seconds: 10));
    expect(c.decision.kind, DecisionKind.requiredUpdate);
    c.dispose();
  });
}

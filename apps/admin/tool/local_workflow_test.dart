// Run explicitly against a disposable loopback project. See README.md.
import 'dart:convert';
import 'dart:io';

import 'package:arkanode_admin/api.dart';
import 'package:arkanode_admin/model.dart';
import 'package:arkanode_admin/workspace.dart' show matchesPublication;
import 'package:arkanode_app_control/arkanode_app_control.dart';
import 'package:flutter_test/flutter_test.dart';

class _LocalStore implements AppControlStorage {
  final values = <String, String>{};
  @override
  Future<String?> read(String key) async => values[key];
  @override
  Future<void> write(String key, String? value) async {
    if (value == null) {
      values.remove(key);
    } else {
      values[key] = value;
    }
  }
}

void main() {
  const app = 'com.example.appcontrolqa';
  const update = (feature: ControlFeature.update, build: 0);
  const maintenance = (feature: ControlFeature.maintenance, build: 0);
  const message = (feature: ControlFeature.message, build: 0);
  const notes = (feature: ControlFeature.notes, build: 150);
  for (final platform in AppPlatform.values) {
    test('Live console and SDK on ${platform.name}', () async {
      final path = Platform.environment['APP_CONTROL_TEST_CONFIG'];
      if (path == null) {
        fail('Set APP_CONTROL_TEST_CONFIG to the local JSON path.');
      }
      final env = jsonDecode(await File(path).readAsString()) as Json;
      final endpoint = AppControlEndpoint(
        env['SUPABASE_URL'],
        env['SUPABASE_PUBLISHABLE_KEY'],
      );
      if (endpoint.base.host != '127.0.0.1' ||
          endpoint.base.scheme != 'http' ||
          !endpoint.base.hasPort) {
        fail('Expected a local test endpoint on 127.0.0.1.');
      }
      final target = (app: app, platform: platform);
      final other = (
        app: app,
        platform: platform == AppPlatform.android
            ? AppPlatform.ios
            : AppPlatform.android,
      );
      final admin = ConsoleApi(endpoint);
      addTearDown(admin.signOut);
      final apps = await admin.signIn(
        env['OPERATOR_EMAIL'],
        env['OPERATOR_PASSWORD'],
      );
      expect(apps, contains(app));
      await expectLater(
        admin.read((
          app: 'com.example.sketchbook',
          platform: platform,
        ), history: true),
        throwsA(Problem.denied),
      );
      final baseline = await admin.read(other, history: true);
      final state = {for (final r in await admin.read(target)) r.item: r};
      if (state.values.any((r) => r.value != null)) {
        fail('Test target already has live content.');
      }
      final config = AppControlConfig(
        appId: app,
        endpoint: endpoint,
        enabled: ControlFeature.values.toSet(),
        platform: platform,
        appStoreId: '123456789',
        androidPackage: app,
      );
      int build = 145;
      final storage = _LocalStore();
      AppControlController launch() => AppControlController(
        config,
        storage: storage,
        buildNumber: () async => build,
      );
      var sdk = launch();
      addTearDown(() => sdk.dispose());

      String? textInFrench(AppDecision decision) =>
          switch (decision.contentFor('fr-CA')) {
            UpdatePolicy p => p.message,
            Maintenance m => m.message,
            ReleaseNotes n => n.body,
            Announcement a => a.body,
            null => null,
          };
      Future<void> check(
        DecisionKind expected, {
        bool upgrade = false,
        bool local = false,
        String? french,
      }) async {
        await sdk.refresh();
        expect(sdk.unavailableFeatures, isEmpty);
        expect(sdk.decision.kind, expected);
        if (!local) {
          final preview = const Change(update, null).preview(
            state,
            build: build,
            upgrade: upgrade,
            time: DateTime.now(),
            proposed: false,
          );
          expect(preview.kind, expected);
          if (french != null) {
            expect(textInFrench(preview), french);
            expect(textInFrench(sdk.decision), french);
            expect(sdk.decision.contentFor('fr-CA')!.locale, 'fr');
            expect(sdk.decision.contentFor('de')!.locale, 'en');
          }
        }
      }

      Future<int> save(Item item, Json? value, {int? restore}) async {
        final revision = await admin.publish(
          target,
          item,
          state[item]?.id ?? 0,
          value,
          restore: restore,
        );
        final current = {for (final r in await admin.read(target)) r.item: r};
        expect(current[item]?.id, revision);
        if (restore == null) {
          expect(matchesPublication(value, current[item]?.value), isTrue);
        }
        for (final key in state.keys.where((key) => key != item)) {
          expect(current[key]?.id, state[key]!.id);
        }
        state[item] = current[item]!;
        final sibling = await admin.read(other, history: true);
        expect(sibling.map((r) => r.id), baseline.map((r) => r.id));
        return revision;
      }

      Future<int> policy(int minimum, [int latest = 150]) => save(update, {
        'latest_version': '1.5.0',
        'latest_build': latest,
        'min_build': minimum,
        'message': 'New version',
        'default_locale': 'en',
        'translations': {
          'fr': {'message': 'Nouvelle version'},
        },
      });
      Future<void> restart() async {
        await sdk.persisted;
        sdk.dispose();
        sdk = launch();
      }

      await check(DecisionKind.allow);
      final optional = await policy(140);
      await check(DecisionKind.recommendedUpdate, french: 'Nouvelle version');
      sdk.dismiss(sdk.decision);
      final required = await policy(150);
      await check(DecisionKind.requiredUpdate, french: 'Nouvelle version');
      await policy(150, 151);
      build = 149;
      await check(DecisionKind.requiredUpdate);
      await expectLater(
        admin.publish(target, update, required, null, restore: optional),
        throwsA(Problem.conflict),
      );
      await save(update, null, restore: optional);
      await check(DecisionKind.allow, local: true);
      await save(notes, {
        'title': 'Release highlights',
        'body': 'A faster journal.',
        'default_locale': 'en',
        'translations': {
          'fr': {'title': 'Nouveautés', 'body': 'Un journal plus rapide.'},
        },
      });
      await save(maintenance, {
        'message': 'Pause',
        'default_locale': 'en',
        'translations': {
          'fr': {'message': 'Courte pause'},
        },
        'ends_at': DateTime.now()
            .toUtc()
            .add(const Duration(minutes: 10))
            .toIso8601String(),
      });
      await save(update, null, restore: required);
      await check(DecisionKind.maintenance, french: 'Courte pause');
      build = 150;
      await check(DecisionKind.maintenance, upgrade: true);
      await save(maintenance, null);
      await check(
        DecisionKind.whatsNew,
        upgrade: true,
        french: 'Un journal plus rapide.',
      );
      sdk.presented(sdk.decision);
      await restart();
      await check(DecisionKind.allow);
      Json announcement(String body) => {
        'title': 'Journal',
        'body': 'Sync restored',
        'presentation': 'banner',
        'default_locale': 'en',
        'translations': {
          'fr': {'title': 'Journal', 'body': body},
        },
      };
      final banner = await save(
        message,
        announcement('Synchronisation rétablie'),
      );
      final publication = state[message]!.value!['publication_id'];
      await check(DecisionKind.message, french: 'Synchronisation rétablie');
      sdk.dismiss(sdk.decision);
      await restart();
      await check(DecisionKind.allow, local: true);
      await save(
        message,
        announcement('Synchronisation de nouveau disponible'),
      );
      expect(state[message]!.value!['publication_id'], publication);
      await check(DecisionKind.allow, local: true);
      await save(message, {
        'default_locale': 'en',
        'translations': {
          'fr': {'title': 'Journal', 'body': 'Nouvelle annonce'},
        },
        'title': 'Journal',
        'body': 'New announcement',
        'presentation': 'dialog',
      });
      expect(state[message]!.value!['publication_id'], isNot(publication));
      await check(DecisionKind.message);
      sdk.dismiss(sdk.decision);
      final restored = await save(message, null, restore: banner);
      expect(state[message]!.value!['publication_id'], publication);
      await check(DecisionKind.allow, local: true);
      final history = await admin.read(target, history: true);
      expect(history.first.id, restored);
      expect(history.first.restoredFrom, banner);
      expect(
        history.first.value!['translations'],
        announcement('Synchronisation rétablie')['translations'],
      );
      expect(history.first.actor, isNotNull);
      expect(history.first.changed, isNotNull);
      expect(
        history.map((r) => r.id),
        containsAll([optional, required, banner]),
      );
      await save(message, null);
      await save(notes, null);
      await save(update, null);
      await check(DecisionKind.allow);
    });
  }
}

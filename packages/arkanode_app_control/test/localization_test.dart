import 'package:arkanode_app_control/arkanode_app_control.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'support.dart';

Map<String, dynamic> localized(
  Map<String, dynamic> base,
  Map<String, dynamic> copy,
) => {...base, 'default_locale': 'en', 'translations': copy};

void main() {
  test(
    'matches a whole translation by region, script, language or original',
    () {
      final raw = localized(notice(), {
        for (final tag in [
          'fr',
          'fr-CA',
          'zh',
          'zh-Hant',
          'zh-TW',
          'zh-Hant-HK',
          'es-419',
        ])
          tag: {'title': 'Title $tag', 'body': 'Body $tag'},
      });
      final decision = evaluateAppControl(
        installedBuild: 2,
        now: DateTime.utc(2026),
        items: {message: ControlContent.parse(message, raw)},
        display: const DisplayState(),
      );
      raw['translations'].clear();
      for (final (String? request, String tag) in <(String?, String)>[
        ('fr_ca', 'fr-CA'),
        ('fr-BE', 'fr'),
        ('ZH_hAnt_hk', 'zh-Hant-HK'),
        ('zh-Hant-TW', 'zh-Hant'),
        ('zh-Hans-TW', 'zh-TW'),
        ('zh-CN', 'zh'),
        ('es-419', 'es-419'),
        ('de', 'en'),
        ('invalid input', 'en'),
        (null, 'en'),
      ]) {
        final resolved = decision.contentFor(request) as Announcement;
        expect(resolved.locale, tag, reason: request);
        expect(resolved.publicationId, 'first');
        expect(resolved.style, MessageStyle.banner);
        expect(
          resolved.title,
          tag == 'en' ? 'A new announcement' : 'Title $tag',
        );
        expect(resolved.body, tag == 'en' ? 'A short message.' : 'Body $tag');
      }
      expect(decision.contentFor('en'), same(decision.content));
      expect(AppDecision.allow.contentFor('fr'), isNull);
    },
  );

  test('an exact original outranks a less specific translation', () {
    final row = {
      ...policy(150),
      'default_locale': 'fr-CA',
      'translations': {
        'fr': {'message': 'Generic'},
      },
    };
    final decision = evaluateAppControl(
      installedBuild: 130,
      now: DateTime.utc(2026),
      items: {update: ControlContent.parse(update, row)},
      display: const DisplayState(),
    );
    expect(decision.contentFor('fr-CA'), same(decision.content));
    expect((decision.contentFor('fr-FR') as UpdatePolicy).message, 'Generic');
    expect(decision.blocksAccess, isTrue);
  });

  test('malformed translations cannot override a policy or mix languages', () {
    for (final invalid in [
      {'default_locale': 'en', 'translations': null},
      {'default_locale': 'unlisted value'},
      {
        'translations': {
          'de': {'message': 'Neues'},
        },
      },
      localized({}, {
        'en': {'message': 'Duplicate'},
      }),
      localized({}, {
        'de_DE': {'message': 'Noncanonical'},
      }),
      localized({}, {
        'de': {'message': ' '},
      }),
      localized({}, {
        'fr': {'message': 'Salut', 'min_build': 0},
      }),
      localized({}, {
        'fr': {'message': false},
      }),
      localized({}, {
        'fr': {'message': 'é' * 4001},
      }),
    ]) {
      expect(
        () => ControlContent.parse(update, {...policy(150), ...invalid}),
        throwsFormatException,
      );
    }
    for (final invalid in [
      {'title': 'Info'},
      {'body': 'Texte'},
      {'title': 'Info', 'body': 'A', 'id': 'forged'},
      {'title': 'Info', 'body': ''},
    ]) {
      expect(
        () =>
            ControlContent.parse(message, localized(notice(), {'fr': invalid})),
        throwsFormatException,
      );
    }
  });

  test('offline cache keeps all variants, prior blocker and dismissal across language changes', () async {
    final f = Fixture();
    f.data[update] = localized(policy(150), {
      'fr': {'message': 'Installer'},
    });
    f.data[message] = localized(notice(), {
      'fr': {'title': 'Alerte', 'body': 'Texte'},
    });
    var c = f.controller();
    await c.start();
    final captured = c.decision;
    expect((captured.contentFor('fr') as UpdatePolicy).message, 'Installer');
    c.dismiss(captured);
    expect(c.decision.blocksAccess, isTrue);
    f.data[update]!['translations'] = {
      'de': {'min_build': 0},
    };
    await c.refresh();
    expect(c.unavailableFeatures, contains(update));
    expect(c.decision.blocksAccess, isTrue);
    c.dispose();
    f.offline = true;
    c = f.controller();
    await c.start();
    final policyFr = c.decision.contentFor('fr-CA') as UpdatePolicy;
    expect(policyFr.message, 'Installer');
    expect(policyFr.minBuild, 150);
    expect(c.decision.blocksAccess, isTrue);
    f.offline = false;
    f.data.remove(update);
    await c.refresh();
    final shown = c.decision;
    expect((shown.contentFor('fr') as Announcement).title, 'Alerte');
    c.dismiss(shown);
    await c.persisted;
    c.dispose();
    c = f.controller();
    await c.start();
    expect(c.decision.kind, DecisionKind.allow);
    c.dispose();
  });

  for (final custom in [false, true]) {
    testWidgets('locale changes without refetch or replay, custom=$custom', (
      tester,
    ) async {
      final f = Fixture();
      final c = f.controller();
      addTearDown(c.dispose);
      Widget app(String tag, {String? override}) => MaterialApp(
        locale: Locale(tag),
        supportedLocales: const [Locale('fr'), Locale('en')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        home: const Text('Host'),
        builder: (context, child) => AppControlGate.controlled(
          controller: c,
          contentLocale: override,
          maintenanceBuilder: custom
              ? (_, data) => Material(child: Text(data.message))
              : null,
          updateBuilder: custom
              ? (_, data) => Material(child: Text(data.message!))
              : null,
          whatsNewBuilder: custom
              ? (_, data) => Material(child: Text(data.notes.title))
              : null,
          messageBuilder: custom
              ? (_, data) => Material(child: Text(data.message.title))
              : null,
          child: child!,
        ),
      );
      await tester.pumpWidget(app('en'));
      await tester.pumpAndSettle();
      f.build++;
      f.data.addAll({
        maintenance: localized(f.window(), {
          'fr': {'message': 'Intervention'},
        }),
        update: localized(policy(150), {
          'fr': {'message': 'Installer'},
        }),
        notes: localized(release(f.build), {
          'fr': {'title': 'Résumé', 'body': 'Notes'},
        }),
        message: localized(notice(), {
          'fr': {'title': 'Annonce', 'body': 'Contenu'},
        }),
      });
      for (final (feature, english, french) in [
        (maintenance, 'Upgrading the service.', 'Intervention'),
        (update, 'Please update.', 'Installer'),
        (notes, 'Release 146', 'Résumé'),
        (message, 'A new announcement', 'Annonce'),
      ]) {
        await c.refresh();
        await tester.pumpAndSettle();
        final shown = c.decision;
        final checks = f.checks;
        expect(find.text(english), findsOneWidget);
        await tester.pumpWidget(app('fr'));
        await tester.pumpAndSettle();
        expect(find.text(french), findsOneWidget);
        expect(c.decision, same(shown));
        expect(f.checks, checks);
        await tester.pumpWidget(app('en', override: 'fr-CA'));
        await tester.pumpAndSettle();
        expect(find.text(french), findsOneWidget);
        if (!shown.blocksAccess) c.dismiss(shown);
        await tester.pumpWidget(app('en'));
        await tester.pumpAndSettle();
        if (feature == maintenance || feature == update) f.data.remove(feature);
      }
      await c.refresh();
      await tester.pumpAndSettle();
      expect(c.decision.kind, DecisionKind.allow);
      await tester.pumpWidget(const SizedBox());
    });
  }
}

import 'dart:convert';

import 'package:arkanode_admin/api.dart';
import 'package:arkanode_admin/model.dart';
import 'package:arkanode_admin/workspace.dart' show matchesPublication;
import 'package:arkanode_app_control/control_core.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'support.dart';

void main() {
  test(
    'readback checks actual language keys and text, independent of JSON order',
    () {
      const original = {
        'title': 'Library',
        'body': 'Open',
        'presentation': 'dialog',
        'default_locale': 'en',
        'translations': {
          'fr': {'title': 'Bibliothèque', 'body': 'Ouverte'},
          'es': {'title': 'Biblioteca', 'body': 'Abierta'},
        },
      };
      final saved = jsonDecode(jsonEncode(original)) as Json;
      const message = (feature: ControlFeature.message, build: 0);
      final change = Change(message, original);
      expect(matchesPublication(original, saved), isTrue);
      expect(change.translationOnly(saved), isFalse);
      saved['translations']['fr']['body'] = 'Fermée';
      expect(matchesPublication(original, saved), isFalse);
      expect(change.translationOnly(saved), isTrue);
      expect(
        change.translationOnly({...saved, 'presentation': 'banner'}),
        isFalse,
      );
      expect(
        matchesPublication(
          {'title': 'Old'},
          {
            'title': 'Old',
            'translations': {
              'fr': {'title': 'Ancien', 'body': 'Test'},
            },
          },
        ),
        isFalse,
      );
      expect(
        matchesPublication(
          {'title': 'Old'},
          {'title': 'Old', 'translations': <String, dynamic>{}},
        ),
        isTrue,
      );
    },
  );

  testWidgets(
    'a translation can be previewed, saved, edited, removed and restored',
    (tester) async {
      final api = TestApi();
      await open(tester, api);
      await tap(tester, find.text('In-app messages'));
      await enter(tester, 'Title', 'Library');
      await enter(tester, 'Content', 'Open today');
      await tap(tester, find.text('Add translation'));
      final code = find.descendant(
        of: field('Language code'),
        matching: find.byType(EditableText),
      );
      expect(tester.widget<EditableText>(code).focusNode.hasFocus, isTrue);
      await enter(tester, 'Language code', 'FR');
      await enter(tester, 'Translated title', 'Bibliothèque');
      await enter(tester, 'Translated text', 'Ouverte aujourd’hui');
      await enter(tester, 'Preview language', 'fr-CA');
      expect(find.text('Fallback for fr-CA · fr'), findsOneWidget);
      expect(find.text('Bibliothèque\nOuverte aujourd’hui'), findsOneWidget);
      await enter(tester, 'Preview language', 'es');
      expect(find.text('Fallback for es · en'), findsOneWidget);
      expect(find.text('Library\nOpen today'), findsOneWidget);
      await tap(tester, find.text('Review change'));
      expect(find.text('fr · Title · Changed'), findsOneWidget);
      expect(find.textContaining('{fr:'), findsNothing);
      await tap(tester, find.widgetWithText(FilledButton, 'Publish'));
      final first = api.ledger[ios]!.single.value!;
      expect(first['default_locale'], 'en');
      expect(first['translations'], {
        'fr': {'title': 'Bibliothèque', 'body': 'Ouverte aujourd’hui'},
      });
      await enter(tester, 'Translated text', 'Ouvert ce jour');
      await tap(tester, find.text('Review change'));
      expect(find.textContaining('Only translations changed'), findsOneWidget);
      api.nextFailure = Problem.network;
      await tap(tester, find.widgetWithText(FilledButton, 'Publish'));
      expect(find.text('Ouvert ce jour'), findsOneWidget);
      await tap(tester, find.text('Reload settings'));
      await review(tester);
      await tap(tester, find.byIcon(Icons.delete_outline));
      await tap(tester, find.text('Cancel'));
      expect(find.text('Ouvert ce jour'), findsOneWidget);
      await tap(tester, find.byIcon(Icons.delete_outline));
      await tap(tester, find.text('Remove'));
      await review(tester);
      expect(api.ledger[ios]!.last.value!['translations'], isEmpty);
      await tap(tester, find.text('Change history'));
      await tap(tester, find.textContaining('#1  ·'));
      await tap(tester, find.text('Review restore'));
      expect(find.text('Ouverte aujourd’hui'), findsWidgets);
      await tap(tester, find.widgetWithText(FilledButton, 'Restore'));
      expect(api.ledger[ios]!.last.value, first);
      await close(tester);
    },
  );

  testWidgets(
    'canonical duplicates and incomplete translations are rejected before publishing',
    (tester) async {
      final api = TestApi();
      await open(tester, api);
      await enter(tester, 'Version label', '1.5');
      await enter(tester, 'Latest build', '150');
      await tap(tester, find.text('Add translation'));
      await enter(tester, 'Language code', 'en');
      await tap(tester, find.text('Review change'));
      expect(find.text('This language is already in use.'), findsNWidgets(2));
      expect(find.text('Required'), findsNWidgets(2));
      final first = find.descendant(
        of: field('Message'),
        matching: find.byType(EditableText),
      );
      expect(tester.widget<EditableText>(first).focusNode.hasFocus, isTrue);
      await enter(tester, 'Message', 'A new version');
      await enter(tester, 'Translated text', 'Une nouvelle version');
      await enter(tester, 'Language code', 'fr/CA');
      await tap(tester, find.text('Review change'));
      expect(find.textContaining('Use a code like'), findsOneWidget);
      await enter(tester, 'Language code', 'fr_ca');
      await tap(tester, find.text('Add translation'));
      await tester.enterText(field('Language code').last, 'FR-CA');
      await tap(tester, find.text('Review change'));
      expect(find.text('This language is already in use.'), findsNWidgets(2));
      expect(api.ledger, isEmpty);
      await tap(tester, find.byIcon(Icons.delete_outline).last);
      await review(tester);
      expect(api.ledger[ios]!.single.value!['translations'], {
        'fr-CA': {'message': 'Une nouvelle version'},
      });
      await close(tester);
    },
  );
}

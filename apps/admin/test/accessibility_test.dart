import 'package:arkanode_admin/main.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'support.dart';

Future<void> audit(WidgetTester tester) async {
  expect(tester.takeException(), isNull);
  await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
  await expectLater(tester, meetsGuideline(iOSTapTargetGuideline));
  await expectLater(tester, meetsGuideline(textContrastGuideline));
}

void main() {
  final desktop = TargetPlatformVariant.only(TargetPlatform.macOS);
  testWidgets(
    'login fields have accessible labels, keyboard order and errors',
    (tester) async {
      tester.view.physicalSize = const Size(1180, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        AdminApp(makeApi: (_) => TestApi(), locale: const Locale('en')),
      );
      await tester.pumpAndSettle();
      await audit(tester);
      for (final label in [
        'Project URL',
        'Publishable key',
        'Email address',
        'Password',
      ]) {
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.pumpAndSettle();
        expect(
          tester
              .widget<EditableText>(
                find.descendant(
                  of: field(label),
                  matching: find.byType(EditableText),
                ),
              )
              .focusNode
              .hasFocus,
          isTrue,
          reason: label,
        );
      }
      await tap(tester, find.text('Sign in'));
      expect(find.text('Required'), findsNWidgets(4));
      expect(
        tester
            .widget<EditableText>(find.byType(EditableText).first)
            .focusNode
            .hasFocus,
        isTrue,
      );
      await audit(tester);
      await close(tester);
    },
    variant: desktop,
  );

  testWidgets(
    'macOS workspace, editors and review have labeled actions and readable text',
    (tester) async {
      final api = TestApi();
      await open(tester, api);
      expect(
        find.semantics.byLabel(
          RegExp('Application.*com.example.almanac', dotAll: true),
        ),
        findsOneWidget,
      );
      await audit(tester);
      await enter(tester, 'Version label', '1.5');
      await enter(tester, 'Latest build', '150');
      await tap(tester, find.text('Review change'));
      await audit(tester);
      await tap(tester, find.widgetWithText(FilledButton, 'Publish'));
      for (final name in [
        'Maintenance',
        'In-app messages',
        'What’s New',
        'Change history',
      ]) {
        await tap(tester, find.text(name));
        await audit(tester);
      }
      await tap(tester, find.textContaining('#1  ·'));
      await audit(tester);
      await close(tester);
    },
    variant: desktop,
  );

  testWidgets(
    'French at 200% in a compact window reaches translations and review',
    (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final api = TestApi();
      await open(tester, api, width: 520, height: 500, french: true);
      await enter(tester, 'Version', '1.5');
      await enter(tester, 'Dernier build', '150');
      await enter(tester, 'Message · facultatif', 'Un nouveau départ');
      await tap(tester, find.text('Ajouter une traduction'));
      await enter(tester, 'Code de langue', 'en');
      await enter(tester, 'Texte traduit', 'A fresh start');
      await audit(tester);
      await tap(tester, find.text('Vérifier la modification'));
      expect(find.textContaining('A fresh start'), findsWidgets);
      await tap(tester, find.widgetWithText(FilledButton, 'Publier'));
      expect(api.ledger[ios]!.single.value!['default_locale'], 'fr');
      tester.view.physicalSize = const Size(1024, 500);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await close(tester);
    },
    variant: desktop,
  );
}

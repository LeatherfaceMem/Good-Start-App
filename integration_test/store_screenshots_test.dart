import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:good_start/main.dart';
import 'package:good_start/study.dart';
import 'package:integration_test/integration_test.dart';
import 'package:sqflite/sqflite.dart';

import 'galaxy_test.dart' show OfflineHttp, finishSplash, waitFor;
import 'review_bank_test.dart' show tapVisible;

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  binding.framePolicy = LiveTestWidgetsFlutterBindingFramePolicy.onlyPumps;

  for (final (locale, testName, settings, privacy, submit) in [
    (
      'hy',
      'Թեստ 1',
      'Կարգավորումներ',
      'Գաղտնիության քաղաքականություն',
      'Ավարտել',
    ),
    ('ru', 'Тест 1', 'Настройки', 'Политика конфиденциальности', 'Завершить'),
    ('en', 'Test 1', 'Settings', 'Privacy Policy', 'Submit'),
  ]) {
    testWidgets('$locale store screens on the current device', (tester) async {
      HttpOverrides.global = OfflineHttp();
      addTearDown(() => HttpOverrides.global = null);
      final name = 'store_${DateTime.now().microsecondsSinceEpoch}.db';
      final study = await SqliteStore.load(databaseName: name);
      final db = (study.store as SqliteStore).db;
      addTearDown(() async {
        study.dispose();
        await db.close();
        await deleteDatabase('${await getDatabasesPath()}/$name');
      });
      await study.setting('onboarded', true);
      await study.setting('language', locale);
      await study.setting('theme', 'light');

      Finder key(String name) => find.byKey(Key(name));
      Future<void> back() async {
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
      }

      Future<void> capture(String name) async {
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        if (Platform.isIOS) {
          await Future<void>.delayed(const Duration(milliseconds: 250));
          await binding.takeScreenshot('$locale-$name');
        }
      }

      await tester.pumpWidget(GoodStart(key: ValueKey(locale), study: study));
      await finishSplash(tester);
      expect(key('open-practice'), findsOneWidget);
      await capture('01-home');

      await tapVisible(tester, key('open-practice'));
      final test = find.text(testName);
      expect(test, findsOneWidget);
      await capture('02-tests');
      await tapVisible(tester, test);
      expect(key('expand-diagram'), findsWidgets);
      await capture('03-diagram');
      await tapVisible(tester, key('answer-0'));
      await tapVisible(tester, key('question-overview'));
      await tapVisible(tester, find.text('20'));
      await tapVisible(tester, key('session-next'));
      await tapVisible(
        tester,
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.text(submit),
        ),
      );
      expect(key('result-title'), findsOneWidget);
      await capture('07-results');
      await back();
      await tapVisible(tester, key('tab-0'));

      await tapVisible(tester, key('open-topics'));
      await tapVisible(tester, key('psychological-topic'));
      final counter = key('question-counter');
      await waitFor(tester, counter);
      expect(tester.widget<Text>(counter).data, '1 / 77');
      await capture('04-psychological');
      await back();
      await study.complete(study.active!);
      await tapVisible(tester, key('first-aid-topic'));
      await waitFor(tester, counter);
      expect(tester.widget<Text>(counter).data, '1 / 49');
      await capture('05-first-aid');
      await back();
      await tapVisible(tester, key('tab-0'));

      await tapVisible(tester, key('open-exam'));
      expect(key('start-exam').hitTestable(), findsOneWidget);
      await capture('06-mock-exam');
      await back();
      await tapVisible(tester, key('tab-2'));
      await tapVisible(tester, find.text(settings));
      await capture('08-settings');
      await tapVisible(tester, find.text(privacy));
      expect(find.textContaining('goodstartcontact@gmail.com'), findsOneWidget);
      await capture('09-privacy');
      await tester.pumpWidget(const SizedBox.shrink());
    });
  }
}

import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:good_start/branding.dart';
import 'package:good_start/main.dart';
import 'package:good_start/study.dart';
import 'package:integration_test/integration_test.dart';
import 'package:sqflite/sqflite.dart';

class OfflineHttp extends HttpOverrides {
  @override
  HttpClient createHttpClient(SecurityContext? context) {
    throw UnsupportedError('HTTP disabled for offline study test');
  }
}

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets(
    'onboarding, practice, exam, appearance, and SQLite persistence',
    (tester) async {
      HttpOverrides.global = OfflineHttp();
      addTearDown(() => HttpOverrides.global = null);
      final name = 'galaxy_test_${DateTime.now().microsecondsSinceEpoch}.db';
      final study = await SqliteStore.load(
        databaseName: name,
        testFixtures: true,
      );
      addTearDown(
        () async => deleteDatabase('${await getDatabasesPath()}/$name'),
      );

      Future<void> tap(Finder target) async {
        for (var i = 0; i < 30 && target.evaluate().isEmpty; i++) {
          await tester.pump(const Duration(milliseconds: 100));
        }
        await tester.ensureVisible(target);
        await tester.tap(target);
        await tester.pumpAndSettle();
      }

      Finder key(String name) => find.byKey(Key(name));
      Future<void> openApp() async {
        await tester.pumpWidget(GoodStart(study: study));
        await finishSplash(tester);
      }

      if (kProfileMode) {
        HttpOverrides.global = null;
        try {
          await binding.watchPerformance(openApp, reportKey: 'splash');
        } finally {
          HttpOverrides.global = OfflineHttp();
        }
      } else {
        await openApp();
      }
      await waitFor(tester, find.text('Սովորիր վարելու կանոնները'));
      for (var i = 0; i < 3; i++) {
        await tap(key('onboarding-next'));
      }
      await waitFor(tester, key('open-practice'));
      expect(study.onboarded, isTrue);
      if (kProfileMode) {
        HttpOverrides.global = null;
        try {
          await binding.watchPerformance(() async {
            for (var i = 0; i < 3; i++) {
              await tap(key('open-topics'));
              await tap(key('tab-0'));
            }
          }, reportKey: 'catalog_navigation');
        } finally {
          HttpOverrides.global = OfflineHttp();
        }
      }
      await tap(key('open-practice'));
      await tap(find.text('Թեստ 1'));
      final question = study.active!.questions.first;
      await tap(key('answer-${(question.key + 1) % question.options.length}'));
      expect(key('answer-feedback'), findsOneWidget);
      expect(find.text('Սխալ պատասխան'), findsOneWidget);
      await tap(key('bookmark-question'));
      await tap(key('session-next'));
      await tap(key('answer-${study.active!.questions[1].key}'));
      expect(find.text('Ճիշտ պատասխան'), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(study.active!.index, 1);
      await tap(key('tab-0'));
      await tap(find.text('Շարունակել'));
      expect(find.text('Ճիշտ պատասխան'), findsOneWidget);
      await tap(key('session-next'));
      await tap(key('session-next'));
      await tap(key('session-next'));
      await tap(find.text('Ավարտել').last);
      expect(key('result-title'), findsOneWidget);
      expect(study.history.single.correct, 1);
      expect(study.history.single.wrong, 1);
      expect(study.history.single.unanswered, 2);
      expect(study.mistakes.single.identity, question.identity);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      await tap(key('tab-0'));
      await tap(key('open-exam'));
      await tap(key('start-exam'));
      expect(key('exam-timer'), findsOneWidget);
      await tap(key('answer-0'));
      expect(key('answer-feedback'), findsNothing);
      await tap(key('question-overview'));
      await tap(find.text('4'));
      expect(study.active!.index, 3);
      await tap(key('session-next'));
      await tap(find.text('Ավարտել').last);
      expect(study.history.last.exam, isTrue);
      expect(key('result-title'), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      await tap(key('tab-2'));
      await tap(find.text('Կարգավորումներ'));
      await tap(find.widgetWithText(ChoiceChip, 'English'));
      for (
        var i = 0;
        i < 30 && find.text('Appearance').evaluate().isEmpty;
        i++
      ) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(find.text('Appearance'), findsOneWidget);
      await tap(key('theme-dark'));
      expect(
        Theme.of(tester.element(key('theme-dark'))).brightness,
        Brightness.dark,
      );
      await tap(key('theme-light'));
      expect(
        Theme.of(tester.element(key('theme-light'))).brightness,
        Brightness.light,
      );
      await tap(key('theme-dark'));

      await (study.store as SqliteStore).db.close();
      final reopened = await SqliteStore.load(
        databaseName: name,
        testFixtures: true,
      );
      expect(reopened.onboarded, isTrue);
      expect(reopened.language, 'en');
      expect(reopened.settings['theme'], 'dark');
      expect(reopened.bookmarks, contains(question.identity));
      expect(reopened.history.length, 2);
      expect(reopened.active, isNull);
      final storage = reopened.store as SqliteStore;
      final expired = Session(
        id: 'expired-exam',
        label: 'Timed exam',
        questions: reopened.examQuestions(),
        started: DateTime.now().subtract(const Duration(minutes: 3)),
        deadline: DateTime.now().subtract(const Duration(minutes: 1)),
        version: reopened.version,
        pass: 3,
      );
      await storage.write('active', expired.toJson());
      await storage.db.close();
      final afterExpiry = await SqliteStore.load(
        databaseName: name,
        testFixtures: true,
      );
      await Future<void>.delayed(Duration.zero);
      await afterExpiry.finalization;
      expect(afterExpiry.active, isNull);
      expect(afterExpiry.history.last.finished, expired.deadline);
      expect(afterExpiry.history.last.unanswered, 4);
      await (afterExpiry.store as SqliteStore).db.close();
    },
  );
  testWidgets('offline catalog diagrams and data from the previous app', (
    tester,
  ) async {
    HttpOverrides.global = OfflineHttp();
    addTearDown(() => HttpOverrides.global = null);
    final name = 'galaxy_upgrade_${DateTime.now().microsecondsSinceEpoch}.db';
    addTearDown(
      () async => deleteDatabase('${await getDatabasesPath()}/$name'),
    );
    final old = await SqliteStore.load(databaseName: name, testFixtures: true);
    await old.setting('onboarded', true);
    final previous = old.catalog.first;
    await old.bookmark(previous);
    final attempt = await old.begin('Previous practice', [previous]);
    attempt.answers[0] = previous.key;
    await old.complete(attempt);
    final store = old.store as SqliteStore;
    await store.db.insert('bank', {
      'version': 'previous-bank',
      'content': '{"version":"previous-bank","questions":[]}',
    });
    await store.db.close();

    final study = await SqliteStore.load(databaseName: name);
    expect(study.catalog.length, 12);
    expect(study.examQuestions(), isEmpty);
    expect(study.history.single.correct, 1);
    expect(study.bookmarks, contains(previous.identity));
    expect(
      study.libraryQuestions.map((q) => q.identity),
      contains(previous.identity),
    );
    await tester.pumpWidget(GoodStart(key: ValueKey(name), study: study));
    await finishSplash(tester);
    final topics = find.byKey(const Key('open-topics'));
    await waitFor(tester, topics);
    await tester.tap(topics);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('psychological-topic')), findsOneWidget);
    expect(find.byKey(const Key('first-aid-topic')), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('open-practice')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Թեստ 1'));
    await waitFor(tester, find.byKey(const Key('answer-0')));
    final question = study
        .practiceDraft(study.practiceTests.first.id)!
        .questions
        .first;
    expect(question.image, isNotNull);
    final diagram = find.byWidgetPredicate(
      (w) =>
          w is Image &&
          w.image is AssetImage &&
          (w.image as AssetImage).assetName == question.image,
    );
    await tester.ensureVisible(diagram);
    await tester.tap(diagram);
    await tester.pumpAndSettle();
    expect(find.byType(InteractiveViewer), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    final correctAnswer = find.byKey(Key('answer-${question.key}'));
    await tester.ensureVisible(correctAnswer);
    await tester.tap(correctAnswer);
    await tester.pumpAndSettle();
    expect(find.text('Ճիշտ պատասխան'), findsOneWidget);
    final current = study.store as SqliteStore;
    expect(
      await current.db.query(
        'bank',
        where: 'version = ?',
        whereArgs: ['previous-bank'],
      ),
      hasLength(1),
    );
    await current.db.close();
  });
}

Future<void> waitFor(WidgetTester tester, Finder target) async {
  for (var i = 0; i < 80 && target.evaluate().isEmpty; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
  expect(target, findsOneWidget);
}

Future<void> finishSplash(WidgetTester tester) async {
  final splash = find.byType(GoodStartSplashScreen);
  for (var i = 0; i < 90 && splash.evaluate().isNotEmpty; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
  expect(splash, findsNothing);
}

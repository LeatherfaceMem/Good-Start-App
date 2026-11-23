import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:good_start/main.dart';
import 'package:good_start/session_view.dart';
import 'package:good_start/study.dart';
import 'package:integration_test/integration_test.dart';
import 'package:sqflite/sqflite.dart';

import 'galaxy_test.dart' show OfflineHttp, finishSplash, waitFor;

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets(
    'V9 loads imported psychological practice and first aid offline',
    (tester) async {
      HttpOverrides.global = OfflineHttp();
      addTearDown(() => HttpOverrides.global = null);
      final name = 'v9_catalog_${DateTime.now().microsecondsSinceEpoch}.db';
      final study = await SqliteStore.load(databaseName: name);
      final storage = study.store as SqliteStore;
      addTearDown(() async {
        study.dispose();
        await storage.db.close();
        await deleteDatabase('${await getDatabasesPath()}/$name');
      });
      await study.setting('onboarded', true);
      await tester.pumpWidget(GoodStart(study: study));
      await finishSplash(tester);
      await tapVisible(tester, find.byKey(const Key('open-exam')));
      expect(find.text('Վարորդական տեսական քննություն'), findsWidgets);
      final picker = tester.widget<DropdownButton<String>>(
        find.byKey(const Key('license-category')),
      );
      expect(picker.items!.map((item) => item.value), Study.licenseCategories);
      expect(study.mockExam.hasEnoughTheory, isTrue);
      final plates = study.mockExam.psychological;
      expect(plates, hasLength(77));
      expect(plates.map((q) => q.image).toSet(), hasLength(77));
      expect(
        plates.where((q) => q.data['sourceProvider'] == 'bibip.am'),
        hasLength(76),
      );
      expect(
        plates.where((q) => q.data['sourceProvider'] == 'varord.am'),
        hasLength(1),
      );
      expect(
        plates.expand((q) => q.data['alternateSources'] as List? ?? []).length,
        8,
      );
      expect(
        tester
            .widget<FilledButton>(find.byKey(const Key('start-exam')))
            .onPressed,
        isNotNull,
      );

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      await tapVisible(tester, find.byKey(const Key('open-topics')));
      final psychological = find.byKey(const Key('psychological-topic'));
      final aid = find.byKey(const Key('first-aid-topic'));
      expect(psychological, findsOneWidget);
      expect(aid, findsOneWidget);
      expect(find.text('Լուսացույց և ազդանշաններ'), findsNothing);
      await tapVisible(tester, psychological);
      final counter = find.byKey(const Key('question-counter'));
      await waitFor(tester, counter);
      expect(tester.widget<Text>(counter).data, '1 / 77');
      final plate = study.active!.questions.first;
      expect(plate.image, isNotNull);
      await tapVisible(tester, find.byKey(const Key('expand-diagram')));
      expect(find.byType(InteractiveViewer), findsOneWidget);
      final viewer = find.byType(InteractiveViewer);
      final image = tester.widget<Image>(
        find.descendant(of: viewer, matching: find.byType(Image)),
      );
      expect(image.fit, BoxFit.contain);
      expect((image.image as AssetImage).assetName, plate.image);
      await tapVisible(tester, find.byType(CloseButton));
      await tapVisible(tester, find.byKey(Key('answer-${plate.key}')));
      expect(find.byKey(const Key('answer-feedback')), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      await study.complete(study.active!);
      await tapVisible(tester, aid);
      await waitFor(tester, counter);
      expect(tester.widget<Text>(counter).data, '1 / 49');
      expect(study.active!.questions.map((q) => q.officialNumber), [
        for (var i = 1; i <= 51; i++)
          if (i != 33 && i != 34) i,
      ]);
      await tapVisible(
        tester,
        find.byKey(Key('answer-${study.active!.questions.first.key}')),
      );
      expect(find.byKey(const Key('answer-feedback')), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'V9 real 23-question offline exam gate, SQLite restore, and results',
    (tester) async {
      HttpOverrides.global = OfflineHttp();
      addTearDown(() => HttpOverrides.global = null);
      final name = 'v9_mock_${DateTime.now().microsecondsSinceEpoch}.db';
      final study = await SqliteStore.load(databaseName: name);
      final storage = study.store as SqliteStore;
      await study.setting('onboarded', true);
      await study.setting('haptics', false);
      addTearDown(() async {
        study.dispose();
        if (storage.db.isOpen) await storage.db.close();
        await deleteDatabase('${await getDatabasesPath()}/$name');
      });
      await tester.pumpWidget(GoodStart(study: study));
      await finishSplash(tester);
      await tapVisible(tester, find.byKey(const Key('open-exam')));
      await tapVisible(tester, find.byKey(const Key('start-exam')));
      final counter = find.byKey(const Key('question-counter'));
      final next = find.byKey(const Key('session-next'));
      await waitFor(tester, counter);
      var attempt = study.active!;
      final before = attempt.questions.map((q) => q.identity).toList();
      expect(before.toSet(), hasLength(23));
      expect(
        attempt.questions.take(3).map((q) => q.section),
        everyElement('psychological'),
      );
      expect(study.mockExam.firstAid, contains(attempt.questions.last));
      expect(
        attempt.deadline!.difference(attempt.started),
        const Duration(minutes: 30),
      );
      expect(
        attempt.questions.skip(3).take(19).map((q) => q.officialGroup),
        everyElement(inInclusiveRange(1, 9)),
      );
      expect(tester.widget<Text>(counter).data, '1 / 23');
      for (var i = 0; i < 3; i++) {
        final question = attempt.questions[i];
        final option = i == 1
            ? (question.key + 1) % question.options.length
            : question.key;
        await tapVisible(tester, find.byKey(Key('answer-$option')));
        expect(attempt.answers[i], option);
        expect(find.byKey(const Key('answer-feedback')), findsNothing);
        await tapVisible(tester, next);
      }
      await waitFor(tester, find.byKey(const Key('result-title')));
      expect(study.history.single.screeningStatus, ScreeningStatus.failed);
      expect(study.history.single.questions, hasLength(23));
      await tapVisible(tester, find.text('Փորձել կրկին'));
      await waitFor(tester, counter);
      attempt = study.active!;
      expect(attempt.questions.map((q) => q.identity), isNot(before));
      for (var i = 0; i < 3; i++) {
        await tapVisible(
          tester,
          find.byKey(Key('answer-${attempt.questions[i].key}')),
        );
        expect(attempt.answers[i], attempt.questions[i].key);
        await tapVisible(tester, next);
      }
      expect(tester.widget<Text>(counter).data, '4 / 23');
      expect(attempt.screeningStatus, ScreeningStatus.passed);
      expect(find.byKey(const Key('exam-timer')), findsOneWidget);
      final order = attempt.questions.map((q) => q.identity).toList();
      await tester.pumpWidget(const SizedBox.shrink());
      await storage.db.close();
      final restored = await SqliteStore.load(databaseName: name);
      expect(restored.active!.questions.map((q) => q.identity), order);
      expect(restored.active!.index, 3);
      expect(restored.active!.deadline, attempt.deadline);
      expect(restored.active!.examFormat, 'good-start-23-v1');
      expect(restored.active!.screeningStatus, ScreeningStatus.passed);
      expect(restored.history.single.screeningStatus, ScreeningStatus.failed);
      final resumed = restored.active!;
      for (var index = 3; index < 22; index++) {
        resumed.answers[index] = resumed.questions[index].key;
      }
      resumed.index = 22;
      await restored.save(resumed);
      await tester.pumpWidget(GoodStart(study: restored));
      await finishSplash(tester);
      await tapVisible(tester, find.byKey(const Key('open-exam')));
      await tapVisible(tester, find.byKey(const Key('start-exam')));
      await waitFor(tester, counter);
      expect(tester.widget<Text>(counter).data, '23 / 23');
      await tapVisible(
        tester,
        find.byKey(Key('answer-${resumed.questions.last.key}')),
      );
      await tapVisible(tester, next);
      await tapVisible(tester, find.text('Ավարտել').last);
      await waitFor(tester, find.byKey(const Key('result-title')));
      expect(restored.history.last.passed, isTrue);
      expect(restored.history.last.totalCorrect, 23);
      expect(restored.history.last.firstAidCorrect, isTrue);
      await tester.pumpWidget(const SizedBox.shrink());
      restored.dispose();
      await (restored.store as SqliteStore).db.close();
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('all numbered sets, resume and completion work offline', (
    tester,
  ) async {
    HttpOverrides.global = OfflineHttp();
    addTearDown(() => HttpOverrides.global = null);
    final name = 'abc_review_${DateTime.now().microsecondsSinceEpoch}.db';
    final initial = await SqliteStore.load(databaseName: name);
    addTearDown(
      () async => deleteDatabase('${await getDatabasesPath()}/$name'),
    );
    final originalQuestions = initial.reviewQuestions.take(147).toList();
    final legacy = Session(
      id: 'legacy-group',
      label: 'Խումբ 1',
      questions: originalQuestions,
      started: DateTime.utc(2025),
      version: initial.practiceTests.first.version,
      index: 1,
      answers: {0: originalQuestions.first.key},
    );
    await initial.store.write('active', legacy.toJson());
    await initial.store.write('history', [
      {
        ...legacy.toJson(),
        'id': 'legacy-result',
        'finished': DateTime.utc(2025, 2).toIso8601String(),
      },
    ]);
    await (initial.store as SqliteStore).db.close();
    initial.dispose();
    var study = await SqliteStore.load(databaseName: name);
    await study.setting('onboarded', true);
    await tester.pumpWidget(GoodStart(study: study));
    await finishSplash(tester);

    Finder key(String name) => find.byKey(Key(name));
    Future<void> tap(Finder target) async {
      await waitFor(tester, target);
      await tester.ensureVisible(target);
      await tester.pumpAndSettle();
      await tester.tap(target);
      await tester.pumpAndSettle();
    }

    Future<void> back() async {
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
    }

    expect(study.reviewQuestions, hasLength(1050));
    expect(study.reviewQuestions.where((q) => q.image != null), hasLength(715));
    expect(
      study.reviewQuestions.every(
        (q) => q.language == 'hy' && q.group == 'ABC',
      ),
      isTrue,
    );
    expect(
      study.reviewQuestions.map((q) => q.identity).toSet(),
      hasLength(1050),
    );
    final tests = study.practiceTests;
    expect(tests, hasLength(53));
    expect(
      tests.take(52).map((test) => test.questions.length),
      everyElement(20),
    );
    expect(tests.last.questions, hasLength(10));
    expect(
      tests.expand((test) => test.questions).map((q) => q.identity),
      orderedEquals(study.reviewQuestions.map((q) => q.identity)),
    );
    expect(study.active!.id, legacy.id);
    expect(study.history.single.id, 'legacy-result');
    await tap(key('open-practice'));

    Future<void> openTest(PracticeTest test) async {
      final card = key('practice-${test.id}');
      await tester.scrollUntilVisible(
        card,
        240,
        scrollable: find.byType(Scrollable).first,
      );
      await tap(card);
    }

    final first = tests.first;
    await openTest(first);
    expect(key('practice-resume'), findsNothing);
    final draft = study.practiceDraft(first.id)!;
    final bookmarked = draft.questions.first.identity;
    expect(draft.questions.first.image, isNotNull);
    final answer = key('answer-${draft.questions.first.key}');
    await tap(answer);
    expect(find.text('Ճիշտ պատասխան'), findsOneWidget);
    await tap(key('bookmark-question'));
    await tap(key('expand-diagram'));
    expect(find.byType(InteractiveViewer), findsOneWidget);
    expect(
      tester.widget<Dialog>(find.byType(Dialog)).backgroundColor,
      Colors.black,
    );
    final viewer = find.byType(InteractiveViewer);
    final center = tester.getCenter(viewer);
    final left = await tester.startGesture(
      center - const Offset(32, 0),
      pointer: 1,
    );
    final right = await tester.startGesture(
      center + const Offset(32, 0),
      pointer: 2,
    );
    await left.moveBy(const Offset(-68, 0));
    await right.moveBy(const Offset(68, 0));
    await tester.pump();
    final image = find.descendant(of: viewer, matching: find.byType(Image));
    expect(
      tester.getRect(image).width,
      greaterThan(tester.getSize(viewer).width),
    );
    await left.up();
    await right.up();
    await tester.pumpAndSettle();
    final beforePan = tester.getCenter(image);
    await tester.drag(viewer, const Offset(-65, 38));
    await tester.pumpAndSettle();
    expect(tester.getCenter(image), isNot(beforePan));
    await tap(find.byType(CloseButton));
    expect(tester.widget<GoodStartAnswerOption>(answer).chosen, isTrue);
    await tap(key('session-next'));
    final secondAnswer = key('answer-${draft.questions[1].key}');
    await tap(secondAnswer);
    expect(study.practiceDraft(first.id)!.answers.length, 2);
    await back();
    expect(find.text('10%'), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    await (study.store as SqliteStore).db.close();
    study.dispose();
    study = await SqliteStore.load(databaseName: name);
    await tester.pumpWidget(GoodStart(study: study));
    await finishSplash(tester);
    await tap(key('open-practice'));
    await openTest(first);
    await tap(key('practice-cancel'));
    expect(key('question-counter'), findsNothing);
    expect(study.practiceDraft(first.id)!.id, draft.id);
    expect(study.practiceDraft(first.id)!.answers.length, 2);
    await openTest(first);
    await tap(key('practice-resume'));
    expect(tester.widget<Text>(key('question-counter')).data, '2 / 20');
    expect(tester.widget<GoodStartAnswerOption>(secondAnswer).chosen, isTrue);
    expect(find.text('Ճիշտ պատասխան'), findsOneWidget);
    await back();
    await openTest(first);
    await tap(key('practice-restart'));
    expect(tester.widget<Text>(key('question-counter')).data, '1 / 20');
    expect(study.practiceDraft(first.id)!.id, isNot(draft.id));
    expect(study.practiceDraft(first.id)!.answers, isEmpty);
    expect(study.bookmarks, contains(bookmarked));
    expect(study.active!.id, legacy.id);
    expect(study.history.single.id, 'legacy-result');
    await back();

    for (final test in tests.skip(1)) {
      await openTest(test);
      await waitFor(tester, key('question-counter'));
      final count = test.questions.length;
      expect(tester.widget<Text>(key('question-counter')).data, '1 / $count');
      final session = study.practiceDraft(test.id)!;
      expect(
        session.questions.map((q) => q.identity),
        orderedEquals(test.questions.map((q) => q.identity)),
      );
      expect(find.text(session.questions.first.prompt), findsOneWidget);
      if (test != tests.last) await back();
    }

    final session = study.practiceDraft(tests.last.id)!;
    for (final (index, question) in session.questions.indexed) {
      final answer = index == 0
          ? (question.key + 1) % question.options.length
          : question.key;
      await tap(key('answer-$answer'));
      await tap(key('session-next'));
    }
    await tap(find.text('Ավարտել').last);
    expect(key('result-title'), findsOneWidget);
    expect(study.history.last.correct, 9);
    expect(study.history.last.wrong, 1);
    expect(study.history.last.unanswered, 0);
    expect(study.mistakes.single.identity, session.questions.first.identity);
    await back();
    expect(find.text('90%'), findsOneWidget);
    await openTest(tests.last);
    expect(key('practice-resume'), findsNothing);
    expect(study.practiceDraft(tests.last.id)!.answers, isEmpty);
    expect(tester.takeException(), isNull);

    await tester.pumpWidget(const SizedBox.shrink());
    await (study.store as SqliteStore).db.close();
    final reopened = await SqliteStore.load(databaseName: name);
    expect(reopened.bookmarks, contains(bookmarked));
    expect(reopened.active!.id, legacy.id);
    expect(reopened.history.first.id, 'legacy-result');
    expect(reopened.history.last.correct, 9);
    expect(reopened.history.last.version, session.version);
    expect(reopened.practiceDraft(tests.last.id), isNotNull);
    expect(reopened.reviewQuestions, hasLength(1050));
    final storage = reopened.store as SqliteStore;
    expect(
      await storage.db.query(
        'bank',
        where: 'version = ?',
        whereArgs: [session.version],
      ),
      hasLength(1),
    );
    await storage.db.close();
  });

  testWidgets('diagram viewer leaves the exam clock running', (tester) async {
    final name = 'diagram_clock_${DateTime.now().microsecondsSinceEpoch}.db';
    final study = await SqliteStore.load(databaseName: name);
    final storage = study.store as SqliteStore;
    addTearDown(() async {
      await storage.db.close();
      await deleteDatabase('${await getDatabasesPath()}/$name');
    });
    final question = study.reviewQuestions.firstWhere((q) => q.image != null);
    final now = DateTime.now();
    final session = Session(
      id: 'timer-check',
      label: 'Timer check',
      questions: [question],
      started: now,
      version: study.version,
      deadline: now.add(const Duration(seconds: 20)),
    );
    await tester.pumpWidget(
      MaterialApp(
        home: SessionView(study: study, session: session),
      ),
    );
    final timer = find.descendant(
      of: find.byKey(const Key('exam-timer')),
      matching: find.byType(Text),
    );
    final before = tester.widget<Text>(timer).data;
    await tester.tap(find.byKey(const Key('expand-diagram')));
    await tester.pumpAndSettle();
    expect(find.byType(InteractiveViewer), findsOneWidget);
    await Future<void>.delayed(const Duration(seconds: 2));
    await tester.pump();
    await tester.tap(find.byType(CloseButton));
    await tester.pumpAndSettle();
    expect(tester.widget<Text>(timer).data!.compareTo(before!), lessThan(0));
    await tester.pumpWidget(const SizedBox.shrink());
    study.dispose();
  });
}

Future<void> tapVisible(WidgetTester tester, Finder finder) async {
  await waitFor(tester, finder);
  await Scrollable.ensureVisible(tester.element(finder), alignment: .4);
  await tester.pumpAndSettle();
  expect(finder.hitTestable(), findsOneWidget);
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

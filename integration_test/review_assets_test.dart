import 'dart:io';
import 'dart:math';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:good_start/study.dart';
import 'package:integration_test/integration_test.dart';
import 'package:sqflite/sqflite.dart';

import 'galaxy_test.dart' show OfflineHttp;

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('all three languages finish the same offline mock exam', (
    tester,
  ) async {
    HttpOverrides.global = OfflineHttp();
    addTearDown(() => HttpOverrides.global = null);
    final name = 'localized_mock_${DateTime.now().microsecondsSinceEpoch}.db';
    final study = await SqliteStore.load(databaseName: name);
    final db = (study.store as SqliteStore).db;
    addTearDown(() async {
      study.dispose();
      await db.close();
      await deleteDatabase('${await getDatabasesPath()}/$name');
    });
    List<String>? expectedOrder;
    for (final language in ['hy', 'ru', 'en']) {
      await study.setting('language', language);
      final exam = (await study.beginMockExam('Offline', random: Random(23)))!;
      final order = exam.questions.map((q) => q.identity).toList();
      expectedOrder ??= order;
      expect(order, expectedOrder);
      expect(order.toSet(), hasLength(23));
      final deadline = exam.deadline;
      for (final (i, canonical) in exam.questions.indexed) {
        final display = study.displayQuestion(canonical);
        expect(display.language, language, reason: canonical.identity);
        final mapping = study.translationOf(canonical)?.optionOrder;
        exam.answers[i] = mapping == null ? display.key : mapping[display.key];
        exam.index = i;
        if (i == 2) exam.submitScreening();
      }
      expect(exam.deadline, deadline);
      expect(exam.screeningCorrect, 3);
      expect(exam.correct, 20);
      expect(exam.passed, isTrue);
      await study.complete(exam);
    }
    expect(study.history, hasLength(3));
  });

  testWidgets('the offline catalog seeds SQLite and preserves saved progress', (
    tester,
  ) async {
    HttpOverrides.global = OfflineHttp();
    addTearDown(() => HttpOverrides.global = null);
    final name = 'review_assets_${DateTime.now().microsecondsSinceEpoch}.db';
    final path = '${await getDatabasesPath()}/$name';
    addTearDown(() => deleteDatabase(path));

    final study = await SqliteStore.load(databaseName: name);
    final db = (study.store as SqliteStore).db;
    addTearDown(() async {
      study.dispose();
      if (db.isOpen) await db.close();
    });

    expect(study.reviewQuestions, hasLength(1050));
    expect(study.practiceTests, hasLength(53));
    expect(
      study.practiceTests.take(52).map((test) => test.questions.length),
      everyElement(20),
    );
    expect(study.practiceTests.last.questions, hasLength(10));
    expect(study.mockExam.psychological, hasLength(77));
    expect(study.mockExam.firstAid, hasLength(49));
    expect(await db.query('bank'), hasLength(3));

    final questions = [
      ...study.reviewQuestions,
      ...study.mockExam.psychological,
    ];
    for (final language in ['en', 'ru']) {
      await study.setting('language', language);
      for (final question in questions) {
        expect(question.verifiedAnswer, isTrue, reason: question.identity);
        expect(question.key, inInclusiveRange(0, question.options.length - 1));
        final translation = study.translationOf(question);
        expect(translation, isNotNull, reason: question.identity);
        final localized = translation!.question;
        expect(localized.language, language, reason: question.identity);
        expect(
          translation.optionOrder[localized.key],
          question.key,
          reason: question.identity,
        );
        expect(localized.image, question.image, reason: question.identity);
      }
      expect(
        study.mockExam.firstAid
            .map(study.displayQuestion)
            .map((q) => q.section),
        everyElement('firstAid'),
      );
    }
    final images = questions
        .map((question) => question.image)
        .whereType<String>()
        .toSet();
    expect(images, hasLength(783));
    final manifest = await AssetManifest.loadFromAssetBundle(rootBundle);
    expect(manifest.listAssets().toSet(), containsAll(images));
    for (final path in [
      'assets/sounds/correct.mp3',
      'assets/sounds/incorrect.mp3',
    ]) {
      expect((await rootBundle.load(path)).lengthInBytes, greaterThan(0));
    }

    final exam = (await study.beginMockExam(
      'Offline review',
      random: Random(23),
    ))!;
    expect(
      exam.questions.map((question) => question.identity).toSet(),
      hasLength(23),
    );
    expect(
      exam.questions.take(3).map((question) => question.section),
      everyElement('psychological'),
    );
    expect(
      exam.questions.skip(3).take(19).map((question) => question.officialGroup),
      everyElement(inInclusiveRange(1, 9)),
    );
    expect(study.mockExam.firstAid, contains(exam.questions.last));
    expect(
      exam.deadline!.difference(exam.started),
      const Duration(minutes: 30),
    );
    final before = exam.questions.map((q) => q.identity).toList();
    for (var i = 0; i < 3; i++) {
      exam.index = i;
      final translation = study.translationOf(exam.questions[i])!;
      exam.answers[i] = translation.optionOrder[translation.question.key];
    }
    exam.submitScreening();
    expect(exam.screeningPassed, isTrue);
    await study.setting('language', 'hy');
    expect(exam.questions.map((q) => q.identity), before);
    expect(exam.screeningCorrect, 3);
    expect(
      exam.deadline!.difference(exam.started),
      const Duration(minutes: 30),
    );
    await study.setting('language', 'ru');
    final legacyQuestion = exam.questions.first;
    final image = legacyQuestion.image!;
    await study.bookmark(legacyQuestion);
    await study.setting('onboarded', true);
    final snapshot = exam.toJson();
    (snapshot['questions'] as List).first = {
      ...legacyQuestion.data,
      'image': 'assets/psychological_review/${image.split('/').last}',
    };
    final diagramIndex = exam.questions.indexWhere(
      (question) => question.image?.endsWith('.webp') == true,
    );
    expect(diagramIndex, greaterThanOrEqualTo(3));
    final diagramQuestion = exam.questions[diagramIndex];
    final diagram = diagramQuestion.image!;
    (snapshot['questions'] as List)[diagramIndex] = {
      ...diagramQuestion.data,
      'image': '${diagram.substring(0, diagram.length - 5)}.png',
    };
    await study.store.write('active', snapshot);
    await study.store.write('history', [
      {
        ...snapshot,
        'id': 'legacy-attempt',
        'finished': exam.started.toIso8601String(),
      },
    ]);
    final savedProgress = await db.query('state', orderBy: 'key');
    await db.close();

    final reopened = await SqliteStore.load(databaseName: name);
    final reopenedDb = (reopened.store as SqliteStore).db;
    addTearDown(() async {
      reopened.dispose();
      await reopenedDb.close();
    });
    expect(
      reopened.active!.questions.map((question) => question.identity),
      exam.questions.map((question) => question.identity),
    );
    expect(reopened.active!.deadline, exam.deadline);
    expect(reopened.active!.answers, exam.answers);
    expect(reopened.language, 'ru');
    expect(reopened.active!.questions.first.image, image);
    expect(reopened.history.single.questions.first.image, image);
    expect(
      reopened.questionImage(reopened.active!.questions[diagramIndex]),
      diagram,
    );
    expect(
      reopened.questionImage(reopened.history.single.questions[diagramIndex]),
      diagram,
    );
    expect(reopened.bookmarks, contains(legacyQuestion.identity));
    expect(reopened.onboarded, isTrue);
    expect(await reopenedDb.query('state', orderBy: 'key'), savedProgress);
  });
}

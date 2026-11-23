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
    for (final question in questions) {
      expect(question.verifiedAnswer, isTrue, reason: question.identity);
      expect(question.key, inInclusiveRange(0, question.options.length - 1));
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
    final legacyQuestion = exam.questions.first;
    final image = legacyQuestion.image!;
    await study.bookmark(legacyQuestion);
    await study.setting('onboarded', true);
    final snapshot = exam.toJson();
    (snapshot['questions'] as List).first = {
      ...legacyQuestion.data,
      'image': 'assets/psychological_review/${image.split('/').last}',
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
    expect(reopened.active!.questions.first.image, image);
    expect(reopened.history.single.questions.first.image, image);
    expect(reopened.bookmarks, contains(legacyQuestion.identity));
    expect(reopened.onboarded, isTrue);
    expect(await reopenedDb.query('state', orderBy: 'key'), savedProgress);
  });
}

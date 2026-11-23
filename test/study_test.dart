import 'dart:convert';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:good_start/study.dart';

void main() {
  test(
    '23-question exam draws across the official pool and places first aid last',
    () {
      final theory = [for (var i = 1; i <= 40; i++) mockQuestion(i)];
      final psychology = [
        for (var i = 60; i < 65; i++) mockQuestion(i, 'psychological'),
      ];
      final aid = [mockQuestion(80, 'firstAid'), mockQuestion(81, 'firstAid')];
      final bank = [
        ...theory,
        theory.first,
        ...psychology,
        ...aid,
        Question({...mockQuestion(90).data, 'verified': false}),
        Question({...mockQuestion(91).data, 'group': 'DT'}),
      ];
      final pool = MockExamPool(bank);
      final variations = <String>{};
      for (var i = 0; i < 30; i++) {
        final questions = pool.draw(Random(i))!;
        expect(questions, hasLength(23));
        expect(questions.map((q) => q.identity).toSet(), hasLength(23));
        expect(questions.take(3), everyElement(isIn(psychology)));
        final knowledge = questions.skip(3).take(19);
        expect(knowledge, everyElement(isIn(theory)));
        expect(knowledge, anyElement(isIn(theory.take(20))));
        expect(knowledge, anyElement(isIn(theory.skip(20))));
        expect(questions.last, isIn(aid));
        variations.add(questions.map((q) => q.id).join(','));
      }
      expect(variations.length, greaterThan(2));
      expect(MockExamPool([...theory, ...aid]).draw(Random(0)), isNull);
      expect(
        MockExamPool([...theory.take(18), theory.first, ...psychology, ...aid])
            .draw(Random(0)),
        isNull,
      );
      expect(MockExamPool([...theory, ...psychology]).draw(Random(0)), isNull);
    },
  );

  test(
    'saved custom exam preserves order, category, deadline and stage outcome',
    () async {
      final store = MemoryStore();
      final bank = [
        for (var i = 1; i <= 20; i++) mockQuestion(i),
        for (var i = 21; i <= 23; i++) mockQuestion(i, 'psychological'),
        mockQuestion(24, 'firstAid'),
      ];
      Study load() =>
          Study(store, ExamRules({'seconds': 1800}), bank, 'v1', store.data);
      final study = load();
      await study.setting('licenseCategory', 'A1');
      final attempt = (await study.beginMockExam('Exam', random: Random(10)))!;
      final ids = attempt.questions.map((q) => q.identity).toList();
      attempt.index = 2;
      attempt.answers.addAll({0: 0, 1: 0, 2: 0});
      expect(attempt.screeningPassed, isFalse);
      attempt.submitScreening();
      expect(attempt.screeningPassed, isTrue);
      expect(attempt.index, 3);
      await study.save(attempt);
      final reopened = load();
      final resumed = reopened.active!;
      expect(resumed.questions.map((q) => q.identity), ids);
      expect(resumed.toJson()['orderedExamQuestionIds'], ids);
      expect(resumed.deadline, attempt.deadline);
      expect(
        resumed.deadline!.difference(resumed.started),
        const Duration(minutes: 30),
      );
      expect(resumed.examCategory, 'A1');
      expect(resumed.examFormat, 'good-start-23-v1');
      expect(resumed.screeningStatus, ScreeningStatus.passed);
      expect(resumed.index, 3);
      for (var i = 3; i < 22; i++) {
        resumed.answers[i] = 0;
      }
      resumed.answers[22] = 1;
      expect(resumed.passed, isTrue);
      expect(resumed.theoryCorrect, 19);
      expect(resumed.firstAidCorrect, isFalse);
      await reopened.complete(resumed);
      final next = (await reopened.beginMockExam('Exam', random: Random(19)))!;
      expect(next.questions.map((q) => q.identity), isNot(ids));
      next.index = 2;
      next.answers.addAll({0: 0, 1: 1, 2: 0});
      next.submitScreening();
      await reopened.complete(next);
      final results = load();
      expect(results.history.last.screeningStatus, ScreeningStatus.failed);
      expect(results.history.last.passed, isFalse);
      expect(results.history.last.questions, hasLength(23));
      expect(results.history.first.passed, isTrue);
      results.dispose();
      reopened.dispose();
      study.dispose();
    },
  );

  test('V8 exam retains its 20-question order and original passing score', () {
    final now = DateTime.utc(2026);
    final previous = Session(
      id: 'legacy-20',
      label: 'V8',
      version: 'legacy',
      questions: [for (var i = 1; i <= 20; i++) mockQuestion(i)],
      started: now,
      deadline: now.add(const Duration(minutes: 30)),
      screening: 3,
      pass: 16,
      index: 19,
      sourcePracticeTestId: 'legacy:ABC:2',
      screeningStatus: ScreeningStatus.passed,
      answers: {for (var i = 0; i < 19; i++) i: 0},
    );
    final restored = Session.from(previous.toJson());
    expect(restored.customExam, isTrue);
    expect(restored.questions, hasLength(20));
    expect(restored.sourcePracticeTestId, previous.sourcePracticeTestId);
    expect(restored.answers, previous.answers);
    expect(restored.passed, isTrue);
  });

  test('numbered sets preserve every source position and the remainder', () {
    const counts = [147, 82, 59, 181, 136, 95, 127, 53, 119, 51];
    final original = [
      for (final (index, count) in counts.indexed)
        for (var number = 1; number <= count; number++)
          sourceQuestion(index + 1, number),
    ];
    final tests = PracticeTest.split('edition-1', [
      sourceQuestion(1, 1, category: 'DT'),
      sourceQuestion(1, 1, language: 'ru'),
      ...original.reversed,
    ]);
    final questions = tests.expand((test) => test.questions).toList();
    expect(tests, hasLength(53));
    expect(
      tests.take(52).map((test) => test.questions.length),
      everyElement(20),
    );
    expect(tests.last.questions, hasLength(10));
    expect(questions, orderedEquals(original));
    expect(
      questions.map((question) => question.identity).toSet(),
      hasLength(1050),
    );
    expect(tests[7].questions[6].identity, 'hy:ABC-1-147');
    expect(tests[7].questions[7].identity, 'hy:ABC-2-1');
    expect(
      tests.map((test) => test.id),
      orderedEquals(
        PracticeTest.split('edition-1', original).map((test) => test.id),
      ),
    );
    expect(
      PracticeTest.split('edition-2', original).first.id,
      isNot(tests.first.id),
    );
  });

  test(
    'drafts, restart and completed scores use versioned question references',
    () async {
      final store = MemoryStore();
      final original = [for (var i = 1; i <= 21; i++) sourceQuestion(1, i)];
      final changed = [
        for (var i = 1; i <= 21; i++) sourceQuestion(1, i, key: 1),
      ];
      Study open(String version, List<Question> bank) => Study(
        store,
        ExamRules({}),
        bank,
        version,
        store.data,
        questionVersions: {
          'v1': {for (final q in original) q.identity: q},
          'v2': {for (final q in changed) q.identity: q},
        },
      );
      final legacy = Session(
        id: 'legacy',
        label: 'Խումբ 1',
        questions: original,
        started: DateTime.utc(2025),
        version: 'v1',
        answers: {0: 0},
        index: 1,
      );
      await store.write('active', legacy.toJson());
      final study = open('v1', original);
      addTearDown(study.dispose);
      final (first, last) = (
        study.practiceTests.first,
        study.practiceTests.last,
      );
      final draft = await study.beginPractice(first, 'Թեստ 1');
      draft.answers[0] = 0;
      draft.index = 1;
      await study.save(draft);
      await study.bookmark(original.first);
      final short = await study.beginPractice(last, 'Թեստ 2');
      short.answers[0] = 0;
      await study.complete(short);
      expect(study.active!.id, legacy.id);
      expect(study.practiceDraft(first.id), same(draft));
      expect(draft.toJson(), contains('questionIds'));
      expect(draft.toJson(), isNot(contains('questions')));
      await expectLater(study.beginPractice(first, 'Թեստ 1'), throwsStateError);

      final upgraded = open('v2', changed);
      addTearDown(upgraded.dispose);
      expect(upgraded.history.single.correct, 1);
      expect(upgraded.bookmarks, contains(original.first.identity));
      expect(upgraded.active!.answers, legacy.answers);
      final restored = upgraded.practiceDraft(first.id)!;
      expect(restored.index, 1);
      expect(restored.answers, {0: 0});
      expect(restored.correct, 1);
      expect(restored.updated, draft.updated);
      expect(upgraded.practiceDraft(upgraded.practiceTests.first.id), isNull);
      final fresh = await upgraded.beginPractice(
        first,
        'Թեստ 1',
        replace: restored,
      );
      expect(fresh.id, isNot(restored.id));
      expect(fresh.index, 0);
      expect(fresh.answers, isEmpty);
      expect(upgraded.history.single.id, short.id);
      await upgraded.save(restored);
      expect(open('v2', changed).practiceDraft(first.id)!.answers, isEmpty);
    },
  );

  test('official exam draws section quotas and requires screening', () {
    final rules = ExamRules({
      'psychological': 3,
      'sections': {'law': 2, 'traffic': 15, 'vehicle': 2, 'firstAid': 1},
      'pass': 18,
      'seconds': 1800,
    });
    final pool = [
      for (final entry in {'psychological': 3, ...rules.sections}.entries)
        for (var i = 0; i < entry.value + 1; i++)
          Question({'id': '${entry.key}-$i', 'section': entry.key, 'key': 1}),
    ];
    final selected = rules.draw(pool, random: Random(1));
    expect(selected.length, 23);
    expect(
      selected.take(3).map((q) => q.section),
      everyElement('psychological'),
    );
    for (final entry in rules.sections.entries) {
      expect(selected.where((q) => q.section == entry.key).length, entry.value);
    }
    expect(rules.draw(pool.where((q) => q.section != 'law').toList()), isEmpty);
    final session = Session(
      id: 'one',
      label: 'Exam',
      questions: selected,
      started: DateTime.utc(2026),
      version: 'approved-1',
      deadline: DateTime.utc(2026, 1, 1, 0, 30),
      pass: rules.pass,
      screening: rules.screening,
      answers: {for (var i = 0; i < 21; i++) i: 1, 0: 0, 21: 0},
    );
    expect(session.correct, 18);
    expect(session.wrong, 1);
    expect(session.unanswered, 1);
    expect(session.passed, isFalse);
    session.answers[0] = 1;
    final restored = Session.from(jsonDecode(jsonEncode(session.toJson())));
    expect(restored.passed, isTrue);
    expect(restored.deadline, session.deadline);
    expect(restored.version, 'approved-1');
  });
}

Question mockQuestion(int number, [String section = 'traffic']) => Question({
  ...sourceQuestion(1, number).data,
  'section': section,
  'prompt': 'QA question $number',
  'options': ['1', '2'],
  'verified': true,
  'verificationReference': 'QA fixture',
});

Question sourceQuestion(
  int group,
  int number, {
  String category = 'ABC',
  String language = 'hy',
  int key = 0,
}) => Question({
  'id': '$category-$group-$number',
  'group': category,
  'language': language,
  'source':
      'https://roadpolice.am/exam/${category.toLowerCase()}/$language/$group.pdf',
  'number': number,
  'key': key,
});

class MemoryStore implements StudyStore {
  final data = <String, dynamic>{};

  @override
  Future<void> write(String key, Object? value) async => data[key] = value;

  @override
  Future<void> reset() async => data.clear();
}

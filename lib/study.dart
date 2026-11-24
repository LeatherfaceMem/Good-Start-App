import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:sqflite/sqflite.dart';

import 'answer_sounds.dart';
import 'study_schema.dart';

typedef Json = Map<String, dynamic>;

class Question {
  Question(this.data);
  final Json data;
  String get id => data['id'];
  String get language => data['language'];
  String get topic => data['topic'] as String? ?? 'Խումբ $officialGroup';
  String get group => data['group'];
  String get section => data['section'] as String? ?? '';
  String get prompt => data['prompt'];
  List<String> get options => List<String>.from(data['options']);
  int get key => data['key'];
  String? get image {
    final path = data['image'] as String?;
    if (path != null &&
        (path.startsWith('assets/official_review/') ||
            path.startsWith('assets/psychological_review/'))) {
      // Legacy sessions contain the original image paths in their snapshots.
      return '$_catalogPath/images/${path.split('/').last}';
    }
    return path;
  }

  String? get explanation => data['explanation'];
  String? get source => data['source'];
  int? get officialGroup => officialGroupOf(source)?.group;
  int? get officialNumber =>
      officialGroup == null ? null : data['number'] as int?;
  String? get verificationReference => data['verificationReference'];
  bool get instructional => data['origin'] == 'instructional';
  bool get internalReview => data['origin'] == 'official-review';
  bool get fixture => id.startsWith('fixture-');
  List<String> get sets => List<String>.from(data['sets'] ?? []);
  String get identity => '$language:$id';
  bool get verifiedAnswer =>
      (data['verified'] == true || internalReview && officialGroup != null) &&
      (verificationReference?.isNotEmpty ?? false) &&
      data['key'] is int &&
      key >= 0 &&
      key < options.length;

  bool matchesGroup(String selected) =>
      group == selected ||
      instructional &&
          (data['practiceGroups'] as List? ?? []).contains(selected);
}

/// An offline display record with a reviewed mapping to the canonical answers.
class QuestionTranslation {
  QuestionTranslation(
    this.canonicalIdentity,
    this.canonicalPrompt,
    List<String> canonicalOptions,
    this.question,
    List<int> optionOrder,
  ) : canonicalOptions = List.unmodifiable(canonicalOptions),
      optionOrder = List.unmodifiable(optionOrder);

  factory QuestionTranslation.from(Json record) => QuestionTranslation(
    record['canonicalIdentity'] as String,
    record['canonicalPrompt'] as String,
    (record['canonicalOptions'] as List).cast<String>(),
    Question(record['question'] as Json),
    (record['optionOrder'] as List).cast<int>(),
  );

  final String canonicalIdentity, canonicalPrompt;
  final List<String> canonicalOptions;
  final Question question;

  /// For each display position, the answer index in the saved session.
  final List<int> optionOrder;

  bool matches(Question canonical) {
    final count = canonical.options.length;
    return canonical.identity == canonicalIdentity &&
        canonical.prompt == canonicalPrompt &&
        listEquals(canonical.options, canonicalOptions) &&
        canonical.id == question.id &&
        canonical.group == question.group &&
        canonical.language != question.language &&
        question.options.length == count &&
        question.key >= 0 &&
        question.key < count &&
        optionOrder.length == count &&
        optionOrder.toSet().length == count &&
        optionOrder.every((index) => index >= 0 && index < count) &&
        optionOrder[question.key] == canonical.key;
  }
}

class ExamRules {
  ExamRules(this.data);
  final Json data;
  Map<String, int> get sections => Map<String, int>.from(data['sections']);
  Map<String, dynamic> get groups => Map<String, dynamic>.from(data['groups']);
  int get count => sections.values.reduce((a, b) => a + b);
  int get seconds => data['seconds'];
  int get pass => data['pass'];
  int get screening => data['psychological'];

  List<Question> draw(List<Question> pool, {Random? random}) {
    final selected = <Question>[];
    for (final entry in {'psychological': screening, ...sections}.entries) {
      final candidates = pool.where((q) => q.section == entry.key).toList();
      if (candidates.length < entry.value) return [];
      candidates.shuffle(random);
      selected.addAll(candidates.take(entry.value));
    }
    return [
      ...selected.take(screening),
      ...(selected.skip(screening).toList()..shuffle(random)),
    ];
  }
}

class PracticeTest {
  PracticeTest(this.version, this.number, List<Question> questions)
    : questions = List.unmodifiable(questions);

  final String version;
  final int number;
  final List<Question> questions;
  String get id => '$version:ABC:$number';

  static List<PracticeTest> split(String version, Iterable<Question> bank) {
    final ordered =
        bank.where((question) {
          final source = officialGroupOf(question.source);
          return question.language == 'hy' &&
              question.group == 'ABC' &&
              source?.category == 'ABC' &&
              source?.language == 'hy' &&
              question.officialNumber != null &&
              question.data['section'] != 'psychological';
        }).toList()..sort((a, b) {
          final group = a.officialGroup!.compareTo(b.officialGroup!);
          return group == 0
              ? a.officialNumber!.compareTo(b.officialNumber!)
              : group;
        });
    return [
      for (var start = 0; start < ordered.length; start += 20)
        PracticeTest(
          version,
          start ~/ 20 + 1,
          ordered.sublist(start, min(start + 20, ordered.length)),
        ),
    ];
  }
}

class MockExamPool {
  MockExamPool(Iterable<Question> questions) {
    final verified = {
      for (final question in questions)
        if (question.language == 'hy' &&
            question.group == 'ABC' &&
            !question.instructional &&
            question.verifiedAnswer)
          question.identity: question,
    };
    psychological = List.unmodifiable(
      verified.values.where((q) => q.section == 'psychological'),
    );
    firstAid = List.unmodifiable(verified.values.where(_isFirstAid));
    final excluded = firstAid.map((q) => q.identity).toSet();
    _theory = verified.values.where((q) {
      final source = officialGroupOf(q.source);
      return source?.category == 'ABC' &&
          source?.language == 'hy' &&
          q.section != 'psychological' &&
          !excluded.contains(q.identity) &&
          (q.section == 'law' ||
              q.section == 'traffic' ||
              q.section == 'vehicle' ||
              q.internalReview && q.officialGroup != 10);
    }).toList();
  }

  static const screeningCount = 3;
  static const theoryCount = 19;
  static const questionCount = screeningCount + theoryCount + 1;
  static const passingKnowledgeCount = 18;
  late final List<Question> psychological, firstAid;
  late final List<Question> _theory;
  bool get hasEnoughTheory => _theory.length >= theoryCount;
  bool get ready =>
      psychological.length >= screeningCount &&
      firstAid.isNotEmpty &&
      hasEnoughTheory;

  List<Question>? draw(Random random) {
    if (!ready) return null;
    final screening = [...psychological]..shuffle(random);
    final theory = [..._theory]..shuffle(random);
    return [
      ...screening.take(screeningCount),
      ...theory.take(theoryCount),
      firstAid[random.nextInt(firstAid.length)],
    ];
  }

  static bool _isFirstAid(Question question) {
    if (question.section == 'firstAid') return true;
    // The audited Group 10 revision includes two injury-mechanism questions.
    final number = question.officialNumber;
    return question.officialGroup == 10 &&
        question.data['sourceDocumentSha256'] ==
            'f78ba265c35920e99f6f8c830ac41c82ffb696437e7f2a3f260a956b86d56c0d' &&
        number != null &&
        number >= 1 &&
        number <= 51 &&
        number != 33 &&
        number != 34;
  }
}

enum ScreeningStatus { pending, passed, failed }

class Session {
  Session({
    required this.id,
    required this.label,
    required this.questions,
    required this.started,
    required this.version,
    this.deadline,
    this.pass = 0,
    this.screening = 0,
    this.index = 0,
    Map<int, int>? answers,
    this.finished,
    this.testId,
    this.testNumber,
    this.sourcePracticeTestId,
    this.examFormat,
    this.examCategory,
    this.screeningStatus = ScreeningStatus.pending,
    DateTime? updated,
  }) : answers = answers ?? {},
       updated = updated ?? started;

  factory Session.from(Json data, {Map<String, Question>? questionIndex}) =>
      Session(
        id: data['id'],
        label: data['label'],
        questions: switch (data['questionIds']) {
          final List ids => [
            for (final id in ids)
              questionIndex?[id] ??
                  (throw FormatException(
                    'Question $id missing from bank ${data['version']}',
                  )),
          ],
          _ =>
            (data['questions'] as List).cast<Json>().map(Question.new).toList(),
        },
        started: DateTime.parse(data['started']),
        version: data['version'],
        deadline: DateTime.tryParse(data['deadline'] ?? ''),
        pass: data['pass'],
        screening: data['screening'] ?? 0,
        index: data['index'],
        answers: (data['answers'] as Json).map(
          (k, v) => MapEntry(int.parse(k), v as int),
        ),
        finished: DateTime.tryParse(data['finished'] ?? ''),
        updated: DateTime.tryParse(data['updated'] ?? ''),
        testId: data['testId'],
        testNumber: data['testNumber'],
        sourcePracticeTestId: data['sourcePracticeTestId'],
        examFormat: data['examFormat'],
        examCategory: data['examCategory'],
        screeningStatus: ScreeningStatus.values.byName(
          data['screeningStatus'] as String? ?? 'pending',
        ),
      );

  final String id, label, version;
  final String? testId;
  final int? testNumber;
  final String? sourcePracticeTestId, examFormat, examCategory;
  final List<Question> questions;
  final DateTime started;
  final DateTime? deadline;
  final int pass, screening;
  final Map<int, int> answers;
  int index;
  DateTime updated;
  DateTime? finished;
  ScreeningStatus screeningStatus;
  bool get exam => deadline != null;
  bool get customExam => examFormat != null || sourcePracticeTestId != null;
  Iterable<int> get _screeningIndices => Iterable.generate(screening);
  int get screeningCorrect =>
      _screeningIndices.where((i) => answers[i] == questions[i].key).length;
  bool get screeningReady => _screeningIndices.every(answers.containsKey);
  bool get screeningPassed => customExam
      ? screeningStatus == ScreeningStatus.passed
      : screeningCorrect == screening;
  bool get screeningLocked =>
      customExam && screeningStatus != ScreeningStatus.pending;
  bool get screeningBoundary =>
      customExam && !screeningLocked && index == screening - 1;
  bool get firstAidCorrect =>
      customExam && answers[questions.length - 1] == questions.last.key;
  int get theoryCorrect => correct - (firstAidCorrect ? 1 : 0);
  int get totalCorrect => correct + screeningCorrect;

  void submitScreening() {
    if (!screeningBoundary || !screeningReady) return;
    screeningStatus = screeningCorrect == screening
        ? ScreeningStatus.passed
        : ScreeningStatus.failed;
    if (screeningPassed) index = screening;
  }

  int get correct => answers.entries
      .where((a) => a.key >= screening && a.value == questions[a.key].key)
      .length;
  int get wrong => answers.keys.where((i) => i >= screening).length - correct;
  int get unanswered => questions.length - screening - correct - wrong;
  bool get passed => exam && screeningPassed && correct >= pass;
  Duration get elapsed => (finished ?? DateTime.now()).difference(started);
  Json toJson() => {
    'id': id,
    'label': label,
    'version': version,
    if (testId == null)
      'questions': questions.map((q) => q.data).toList()
    else ...{
      'testId': testId,
      'testNumber': testNumber,
      'questionIds': questions.map((q) => q.identity).toList(),
    },
    'started': started.toIso8601String(),
    'updated': updated.toIso8601String(),
    'deadline': deadline?.toIso8601String(),
    'finished': finished?.toIso8601String(),
    'pass': pass,
    'screening': screening,
    if (customExam) ...{
      if (sourcePracticeTestId != null)
        'sourcePracticeTestId': sourcePracticeTestId,
      if (examFormat != null) 'examFormat': examFormat,
      'examCategory': examCategory,
      'orderedExamQuestionIds': questions.map((q) => q.identity).toList(),
      'screeningStatus': screeningStatus.name,
      'examStatus': finished == null ? 'active' : 'finished',
      if (finished != null) 'passed': passed,
    },
    'index': index,
    'answers': answers.map((i, answer) => MapEntry('$i', answer)),
  };
}

const _draftPrefix = 'practice-draft:';
const _resultPrefix = 'practice-result:';
const _catalogPath = 'assets/catalog/v1';

Future<({Map<String, Json> editions, List<QuestionTranslation> translations})>
_loadBundledCatalog() async {
  final bytes = await rootBundle.load('$_catalogPath/questions.sqlite');
  final directory = await Directory.systemTemp.createTemp(
    'good-start-catalog-',
  );
  try {
    final file = await File('${directory.path}/questions.sqlite').writeAsBytes(
      bytes.buffer.asUint8List(bytes.offsetInBytes, bytes.lengthInBytes),
    );
    final catalog = await openDatabase(file.path, readOnly: true);
    try {
      final editions = <String, Json>{
        for (final row in await catalog.query('edition'))
          row['kind'] as String: {
            'version': row['version'],
            'source': row['source'],
            'questions': <Json>[],
          },
      };
      for (final row in await catalog.query('question', orderBy: 'position')) {
        final edition = editions[row['kind']]!;
        (edition['questions'] as List<Json>).add(
          jsonDecode(row['record'] as String) as Json,
        );
      }
      final hasTranslations = await catalog.query(
        'sqlite_master',
        columns: ['name'],
        where: "type = 'table' AND name = 'question_translation'",
      );
      final translations = hasTranslations.isEmpty
          ? const <QuestionTranslation>[]
          : [
              for (final row in await catalog.query('question_translation'))
                QuestionTranslation.from(
                  jsonDecode(row['record'] as String) as Json,
                ),
            ];
      return (editions: editions, translations: translations);
    } finally {
      await catalog.close();
    }
  } finally {
    await directory.delete(recursive: true);
  }
}

abstract interface class StudyStore {
  Future<void> write(String key, Object? value);
  Future<void> reset();
}

class SqliteStore implements StudyStore {
  SqliteStore(this.db);
  final Database db;

  static Future<Study> load({
    String? databaseName,
    bool testFixtures = false,
  }) async {
    final approved = jsonDecode(
      await rootBundle.loadString('assets/questions/bank.json'),
    ) as Json;
    final hasApproved = (approved['questions'] as List).any(
      (row) => row['verified'] == true,
    );
    final bank = hasApproved
        ? approved
        : jsonDecode(
            await rootBundle.loadString('assets/questions/primer.json'),
          ) as Json;
    final bundledCatalog = testFixtures ? null : await _loadBundledCatalog();
    final bundled = bundledCatalog?.editions ?? const <String, Json>{};
    final review = testFixtures ? null : bundled['official']!;
    final psychological = testFixtures ? null : bundled['psychological']!;
    final rules = ExamRules(
      jsonDecode(
        await rootBundle.loadString('assets/questions/exam_rules.json'),
      ),
    );
    final school =
        jsonDecode(await rootBundle.loadString('assets/school.json')) as Json;
    final root = await getDatabasesPath();
    final db = await openDatabase(
      '$root/${databaseName ?? "good_start${kReleaseMode ? '' : '_development'}.db"}',
      version: 1,
      onCreate: (db, _) async {
        await db.execute(
          'CREATE TABLE state (key TEXT PRIMARY KEY, value TEXT NOT NULL)',
        );
        await db.execute(
          'CREATE TABLE bank (version TEXT PRIMARY KEY, content TEXT NOT NULL)',
        );
      },
    );
    await db.transaction((transaction) async {
      for (final edition in [bank, ?review, ?psychological]) {
        await transaction.insert('bank', {
          'version': edition['version'],
          'content': jsonEncode(edition),
        }, conflictAlgorithm: ConflictAlgorithm.ignore);
      }
    });
    final versions = <String, Json>{
      for (final row in await db.query('bank'))
        row['version'] as String: jsonDecode(row['content'] as String) as Json,
      for (final edition in bundled.values)
        edition['version'] as String: edition,
    };
    final installed = versions[bank['version']]!;
    final state = {
      for (final row in await db.query('state'))
        row['key'] as String: jsonDecode(row['value'] as String),
    };
    final questions = (installed['questions'] as List)
        .cast<Json>()
        .where((row) => row['verified'] == true)
        .map(Question.new)
        .toList();
    final reviewQuestions = review == null
        ? <Question>[]
        : (versions[review['version']]!['questions'] as List)
              .cast<Json>()
              .map(Question.new)
              .toList();
    final demo = !kReleaseMode && (testFixtures || questions.isEmpty);
    final archived = [
      for (final edition in versions.values)
        if (edition != installed &&
            edition != review &&
            edition != psychological &&
            (edition['distribution'] != 'internal-review' || review != null))
          ...(edition['questions'] as List)
              .cast<Json>()
              .where(
                (row) =>
                    row['verified'] == true ||
                    edition['distribution'] == 'internal-review',
              )
              .map(Question.new),
      if (!kReleaseMode && !demo) ...demoQuestions(),
    ];
    return Study(
      SqliteStore(db),
      rules,
      demo ? demoQuestions() : questions,
      demo ? 'development-fixtures-1' : installed['version'],
      state,
      demo: demo,
      archived: archived,
      reviewQuestions: reviewQuestions,
      psychologicalQuestions: psychological == null
          ? const []
          : (versions[psychological['version']]!['questions'] as List)
                .cast<Json>()
                .map(Question.new)
                .toList(),
      reviewVersion: review?['version'] as String?,
      questionVersions: {
        for (final entry in versions.entries)
          entry.key: {
            for (final row in (entry.value['questions'] as List).cast<Json>())
              Question(row).identity: Question(row),
          },
      },
      source: installed['source'],
      school: school,
      translations: bundledCatalog?.translations ?? const [],
    );
  }

  @override
  Future<void> write(String key, Object? value) => db.insert('state', {
    'key': key,
    'value': jsonEncode(value),
  }, conflictAlgorithm: ConflictAlgorithm.replace);

  @override
  Future<void> reset() => db.delete(
    'state',
    where:
        "key IN ('active', 'history', 'bookmarks') "
        "OR key LIKE ? OR key LIKE ?",
    whereArgs: ['$_draftPrefix%', '$_resultPrefix%'],
  );

  Future<void> finishPractice(Session session) => db.transaction((tx) async {
    await tx.insert('state', {
      'key': '$_resultPrefix${session.id}',
      'value': jsonEncode(session.toJson()),
    }, conflictAlgorithm: ConflictAlgorithm.replace);
    await tx.delete(
      'state',
      where: 'key = ?',
      whereArgs: ['$_draftPrefix${session.testId}'],
    );
  });
}

class Study extends ChangeNotifier {
  Study(
    this.store,
    this.rules,
    this.questions,
    this.version,
    Json state, {
    this.demo = false,
    this.archived = const [],
    this.reviewQuestions = const [],
    this.psychologicalQuestions = const [],
    String? reviewVersion,
    Map<String, Map<String, Question>> questionVersions = const {},
    AnswerSounds? answerSounds,
    this.school = const {},
    this.source = 'https://roadpolice.am/hy/viv-exam',
    Iterable<QuestionTranslation> translations = const [],
  }) : _examBankVersion = reviewVersion ?? version,
       _translations = {
         for (final translation in translations)
           (translation.canonicalIdentity, translation.question.language):
               translation,
       },
       answerSounds = answerSounds ?? AnswerSounds(),
       settings = {...?state['settings'] as Json?},
       bookmarks = {...?(state['bookmarks'] as List?)?.cast<String>()},
       history = (state['history'] as List? ?? [])
           .cast<Json>()
           .map(Session.from)
           .toList(),
       active = state['active'] == null ? null : Session.from(state['active']) {
    practiceTests = PracticeTest.split(
      reviewVersion ?? version,
      reviewQuestions.isEmpty ? questions : reviewQuestions,
    );
    mockExam = MockExamPool([
      ...questions,
      ...reviewQuestions,
      ...psychologicalQuestions,
    ]);
    for (final entry in state.entries) {
      if (entry.value == null ||
          (!entry.key.startsWith(_draftPrefix) &&
              !entry.key.startsWith(_resultPrefix))) {
        continue;
      }
      final data = entry.value as Json;
      final attempt = Session.from(
        data,
        questionIndex: questionVersions[data['version']],
      );
      if (entry.key.startsWith(_draftPrefix)) {
        _practiceDrafts[attempt.testId!] = attempt;
      } else {
        history.add(attempt);
      }
    }
    history.sort((a, b) => a.finished!.compareTo(b.finished!));
    scheduleExpiry();
  }

  final StudyStore store;
  final ExamRules rules;
  final List<Question> questions;
  final String version;
  final bool demo;
  final List<Question> archived;
  final List<Question> reviewQuestions;
  final List<Question> psychologicalQuestions;
  final String _examBankVersion;
  final Map<(String, String), QuestionTranslation> _translations;
  QuestionTranslation? translationOf(Question canonical) {
    final translation = _translations[(canonical.identity, language)];
    return translation != null && translation.matches(canonical)
        ? translation
        : null;
  }

  Question displayQuestion(Question canonical) =>
      translationOf(canonical)?.question ?? canonical;

  late final _optimizedDiagrams = {
    for (final question in reviewQuestions)
      if (question.image case final String path when path.endsWith('.webp'))
        '${path.substring(0, path.length - '.webp'.length)}.png': path,
  };

  String? questionImage(Question question) {
    final path = question.image;
    // Saved attempts can still refer to the PNG from an older release.
    return _optimizedDiagrams[path] ?? path;
  }

  late final List<PracticeTest> practiceTests;
  late final MockExamPool mockExam;
  final _practiceDrafts = <String, Session>{};
  Session? practiceDraft(String id) => _practiceDrafts[id];
  Iterable<Session> get practiceDrafts => _practiceDrafts.values;
  final Json school;
  final String source;
  final Json settings;
  final AnswerSounds answerSounds;
  final Set<String> bookmarks;
  final List<Session> history;
  Session? active;
  Timer? expiry;
  Future<void>? finalization;
  String get language => settings['language'] ?? 'hy';
  bool get onboarded => settings['onboarded'] ?? false;
  bool get haptics => settings['haptics'] ?? true;
  bool get soundEffects => settings['soundEffects'] ?? true;
  String get group => 'ABC';
  static const licenseCategories = ['A', 'AM', 'A1', 'B', 'B1', 'C', 'C1'];
  String get licenseCategory {
    final selected = settings['licenseCategory'];
    return licenseCategories.contains(selected) ? selected as String : 'B';
  }

  List<Question> get catalog {
    final available = questions.where(
      (q) => q.matchesGroup(group) && q.section != 'psychological',
    );
    final localized = available.where((q) => q.language == language).toList();
    if (localized.isNotEmpty) return localized;
    return available
        .where((q) => q.instructional && q.language == 'hy')
        .toList();
  }

  Iterable<Question> get libraryQuestions {
    final byId = <String, Question>{
      for (final q in archived) q.identity: q,
      for (final session in history)
        for (final q in session.questions) q.identity: q,
      for (final q in catalog) q.identity: q,
      for (final q in reviewQuestions) q.identity: q,
      for (final q in psychologicalQuestions) q.identity: q,
    };
    return byId.values.where(
      (q) =>
          (q.internalReview ||
                  q.data['origin'] == 'third-party-psychological') &&
              reviewQuestions.isNotEmpty ||
          q.matchesGroup(group) && (q.language == language || q.instructional),
    );
  }

  List<Question> examQuestions({String? inLanguage, String? inGroup}) {
    final pool = questions
        .where(
          (q) =>
              q.language == (inLanguage ?? language) &&
              q.group == (inGroup ?? group) &&
              !q.instructional,
        )
        .toList();
    return demo ? (pool..shuffle()) : rules.draw(pool);
  }

  void scheduleExpiry() {
    expiry?.cancel();
    final session = active;
    final deadline = session?.deadline;
    if (session == null || deadline == null) return;
    expiry = Timer(
      deadline.difference(DateTime.now()),
      () => complete(session),
    );
  }

  @override
  void dispose() {
    expiry?.cancel();
    unawaited(answerSounds.dispose());
    super.dispose();
  }

  Iterable<({Session session, Question question, bool correct})>
  get responses sync* {
    for (final session in history) {
      for (final entry in session.answers.entries) {
        if (entry.key < session.screening) continue;
        final q = session.questions[entry.key];
        yield (session: session, question: q, correct: entry.value == q.key);
      }
    }
  }

  List<Question> get mistakes {
    final remaining = <String, int>{};
    for (final response in responses) {
      final id = response.question.identity;
      if (!response.correct) {
        remaining[id] = 2;
      } else if ((remaining[id] ?? 0) > 0) {
        remaining[id] = remaining[id]! - 1;
      }
    }
    return libraryQuestions
        .where((q) => (remaining[q.identity] ?? 0) > 0)
        .toList();
  }

  int get streak {
    final days = history.map((s) {
      final d = s.finished!.toLocal();
      return DateTime.utc(d.year, d.month, d.day);
    }).toSet();
    final now = DateTime.now();
    var day = DateTime.utc(now.year, now.month, now.day);
    if (!days.contains(day)) day = day.subtract(const Duration(days: 1));
    var count = 0;
    while (days.contains(day)) {
      count++;
      day = day.subtract(const Duration(days: 1));
    }
    return count;
  }

  Future<void> setting(String key, Object value) async {
    settings[key] = value;
    if (key == 'soundEffects' && value == false) {
      unawaited(answerSounds.stop());
    }
    await store.write('settings', settings);
    notifyListeners();
  }

  Future<void> bookmark(Question question) async {
    if (!bookmarks.remove(question.identity)) bookmarks.add(question.identity);
    await store.write('bookmarks', bookmarks.toList());
    notifyListeners();
  }

  Future<Session> begin(
    String label,
    List<Question> questions, {
    bool exam = false,
  }) async {
    final now = DateTime.now();
    final session = Session(
      id: '${now.microsecondsSinceEpoch}',
      label: label,
      questions: questions,
      started: now,
      version:
          questions.firstOrNull?.data['contentVersion'] as String? ?? version,
      pass: exam ? (demo ? 3 : rules.pass) : 0,
      screening: exam && !demo ? rules.screening : 0,
      deadline: exam
          ? now.add(Duration(seconds: demo ? 120 : rules.seconds))
          : null,
    );
    active = session;
    scheduleExpiry();
    await save(session);
    return session;
  }

  Future<Session>? beginMockExam(String label, {Random? random}) {
    final draw = mockExam.draw(random ?? Random());
    if (draw == null) return null;
    final now = DateTime.now().toUtc();
    final session = Session(
      id: '${now.microsecondsSinceEpoch}',
      label: label,
      questions: draw,
      started: now,
      version: _examBankVersion,
      deadline: now.add(Duration(seconds: rules.seconds)),
      pass: MockExamPool.passingKnowledgeCount,
      screening: MockExamPool.screeningCount,
      examFormat: 'good-start-23-v1',
      examCategory: licenseCategory,
    );
    return _activateMockExam(session);
  }

  Future<Session> _activateMockExam(Session session) async {
    await finalization;
    final previous = active;
    expiry?.cancel();
    active = session;
    try {
      await store.write('active', session.toJson());
    } catch (_) {
      active = previous;
      scheduleExpiry();
      rethrow;
    }
    scheduleExpiry();
    notifyListeners();
    return session;
  }

  Future<Session> beginPractice(
    PracticeTest test,
    String label, {
    Session? replace,
  }) async {
    final previous = practiceDraft(test.id);
    if (!identical(previous, replace) || previous?.finished != null) {
      throw StateError('The unfinished attempt changed');
    }
    final now = DateTime.now().toUtc();
    final session = Session(
      id: '${now.microsecondsSinceEpoch}',
      label: label,
      questions: test.questions,
      started: now,
      version: test.version,
      testId: test.id,
      testNumber: test.number,
    );
    _practiceDrafts[test.id] = session;
    try {
      await store.write('$_draftPrefix${test.id}', session.toJson());
    } catch (_) {
      if (previous == null) {
        _practiceDrafts.remove(test.id);
      } else {
        _practiceDrafts[test.id] = previous;
      }
      rethrow;
    }
    notifyListeners();
    return session;
  }

  Future<void> save(Session session) async {
    final testId = session.testId;
    final current = testId == null ? active : practiceDraft(testId);
    if (!identical(current, session) || session.finished != null) return;
    session.updated = DateTime.now().toUtc();
    await store.write(
      testId == null ? 'active' : '$_draftPrefix$testId',
      session.toJson(),
    );
    notifyListeners();
  }

  Future<void> complete(Session session) async {
    if (session.testId case final id?) {
      if (!identical(practiceDraft(id), session) || session.finished != null) {
        return;
      }
      session.finished = DateTime.now().toUtc();
      session.updated = session.finished!;
      final storage = store;
      try {
        if (storage is SqliteStore) {
          await storage.finishPractice(session);
        } else {
          await storage.write('$_resultPrefix${session.id}', session.toJson());
          await storage.write('$_draftPrefix$id', null);
        }
      } catch (_) {
        session.finished = null;
        rethrow;
      }
      _practiceDrafts.remove(id);
      history.add(session);
      notifyListeners();
      return;
    }
    if (session.finished != null) {
      await finalization;
      return;
    }
    if (!identical(active, session)) return;
    expiry?.cancel();
    finalization = persistCompleted(session);
    await finalization;
  }

  Future<void> persistCompleted(Session session) async {
    final now = DateTime.now();
    final deadline = session.deadline;
    session.finished = deadline != null && now.isAfter(deadline)
        ? deadline
        : now;
    history.add(session);
    active = null;
    // Keep active session and history in the same SQLite transaction.
    final storage = store;
    if (storage is SqliteStore) {
      await storage.db.transaction((tx) async {
        await tx.insert('state', {
          'key': 'history',
          'value': jsonEncode(
            history
                .where((s) => s.testId == null)
                .map((s) => s.toJson())
                .toList(),
          ),
        }, conflictAlgorithm: ConflictAlgorithm.replace);
        await tx.delete('state', where: 'key = ?', whereArgs: ['active']);
      });
    } else {
      await storage.write(
        'history',
        history.where((s) => s.testId == null).map((s) => s.toJson()).toList(),
      );
      await storage.write('active', null);
    }
    notifyListeners();
  }

  Future<void> reset() async {
    expiry?.cancel();
    await finalization;
    await store.reset();
    active = null;
    _practiceDrafts.clear();
    history.clear();
    bookmarks.clear();
    notifyListeners();
  }
}

List<Question> demoQuestions() {
  const sample = [
    [
      'Ի՞նչ պետք է ամրացնել մեքենան շարժելուց առաջ։',
      'Անվտանգության գոտին',
      'Ձայնային ազդանշանը',
      'Լուսարձակները',
      'Что нужно пристегнуть перед началом движения?',
      'Ремень безопасности',
      'Звуковой сигнал',
      'Фары',
      'What should you buckle before moving?',
      'Seat belt',
      'Horn',
      'Headlights',
    ],
    [
      'Ե՞րբ է ավելի դժվար կանգնեցնել մեքենան։',
      'Թաց ճանապարհին',
      'Չոր ճանապարհին',
      'Կանգնած վիճակում',
      'Когда сложнее остановить автомобиль?',
      'На мокрой дороге',
      'На сухой дороге',
      'На стоянке',
      'When is it harder to stop a car?',
      'On a wet road',
      'On a dry road',
      'While parked',
    ],
    [
      'Ի՞նչ է ցույց տալիս կարմիր լուսացույցը։',
      'Կանգ առնել',
      'Արագացնել',
      'Շարունակել երթևեկությունը',
      'Что означает красный сигнал светофора?',
      'Остановиться',
      'Ускориться',
      'Продолжить движение',
      'What does a red traffic light indicate?',
      'Stop',
      'Speed up',
      'Continue',
    ],
    [
      'Ի՞նչ է պետք անել շրջադարձից առաջ։',
      'Միացնել շրջադարձի ցուցիչը',
      'Անջատել լուսարձակները',
      'Բացել դուռը',
      'Что нужно сделать перед поворотом?',
      'Включить указатель поворота',
      'Выключить фары',
      'Открыть дверь',
      'What should you do before turning?',
      'Signal your turn',
      'Turn off the headlights',
      'Open your door',
    ],
  ];
  const topics = [
    ['Անվտանգություն', 'Безопасность', 'Safety'],
    ['Անվտանգություն', 'Безопасность', 'Safety'],
    ['Լուսացույցներ', 'Светофоры', 'Traffic lights'],
    ['Մանևրում', 'Маневрирование', 'Manoeuvring'],
  ];
  return [
    for (final (languageIndex, language) in ['hy', 'ru', 'en'].indexed)
      for (final (i, row) in sample.indexed)
        Question({
          'id': 'fixture-$i',
          'language': language,
          'group': 'ABC',
          'topic': topics[i][languageIndex],
          'section': 'traffic',
          'prompt': row[languageIndex * 4],
          'options': [
            for (var j = 0; j < 3; j++)
              row[languageIndex * 4 + 1 + ((j + i) % 3)],
          ],
          'key': (3 - i % 3) % 3,
          'sets': ['1', if (i >= 2) '2'],
        }),
  ];
}

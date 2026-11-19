import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:sqflite/sqflite.dart';

typedef Json = Map<String, dynamic>;

class Question {
  Question(this.data);
  final Json data;
  String get id => data['id'];
  String get language => data['language'];
  String get topic => data['topic'];
  String get group => data['group'];
  String get section => data['section'];
  String get prompt => data['prompt'];
  List<String> get options => List<String>.from(data['options']);
  int get key => data['key'];
  String? get image => data['image'];
  String? get explanation => data['explanation'];
  String? get source => data['source'];
  String? get verificationReference => data['verificationReference'];
  bool get instructional => data['origin'] == 'instructional';
  bool get fixture => id.startsWith('fixture-');
  List<String> get sets => List<String>.from(data['sets'] ?? []);
  String get identity => '$language:$id';

  bool matchesGroup(String selected) =>
      group == selected ||
      instructional &&
          (data['practiceGroups'] as List? ?? []).contains(selected);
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
  }) : answers = answers ?? {};

  factory Session.from(Json data) => Session(
    id: data['id'],
    label: data['label'],
    questions: (data['questions'] as List)
        .cast<Json>()
        .map(Question.new)
        .toList(),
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
  );

  final String id, label, version;
  final List<Question> questions;
  final DateTime started;
  final DateTime? deadline;
  final int pass, screening;
  final Map<int, int> answers;
  int index;
  DateTime? finished;
  bool get exam => deadline != null;
  bool get screeningPassed => List.generate(
    screening,
    (i) => i,
  ).every((i) => answers[i] == questions[i].key);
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
    'questions': questions.map((q) => q.data).toList(),
    'started': started.toIso8601String(),
    'deadline': deadline?.toIso8601String(),
    'finished': finished?.toIso8601String(),
    'pass': pass,
    'screening': screening,
    'index': index,
    'answers': answers.map((i, answer) => MapEntry('$i', answer)),
  };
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
    await db.insert('bank', {
      'version': bank['version'],
      'content': jsonEncode(bank),
    }, conflictAlgorithm: ConflictAlgorithm.ignore);
    final versions = {
      for (final row in await db.query('bank'))
        row['version']: jsonDecode(row['content'] as String) as Json,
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
    final demo = !kReleaseMode && (testFixtures || questions.isEmpty);
    final archived = [
      for (final version in versions.values)
        if (version != installed)
          ...(version['questions'] as List)
              .cast<Json>()
              .where((row) => row['verified'] == true)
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
      source: installed['source'],
      school: school,
    );
  }

  @override
  Future<void> write(String key, Object? value) => db.insert('state', {
    'key': key,
    'value': jsonEncode(value),
  }, conflictAlgorithm: ConflictAlgorithm.replace);

  @override
  Future<void> reset() =>
      db.delete('state', where: "key IN ('active', 'history', 'bookmarks')");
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
    this.school = const {},
    this.source = 'https://roadpolice.am/hy/viv-exam',
  }) : settings = {...?state['settings'] as Json?},
       bookmarks = {...?(state['bookmarks'] as List?)?.cast<String>()},
       history = (state['history'] as List? ?? [])
           .cast<Json>()
           .map(Session.from)
           .toList(),
       active = state['active'] == null ? null : Session.from(state['active']) {
    scheduleExpiry();
  }

  final StudyStore store;
  final ExamRules rules;
  final List<Question> questions;
  final String version;
  final bool demo;
  final List<Question> archived;
  final Json school;
  final String source;
  final Json settings;
  final Set<String> bookmarks;
  final List<Session> history;
  Session? active;
  Timer? expiry;
  Future<void>? finalization;
  String get language => settings['language'] ?? 'hy';
  bool get onboarded => settings['onboarded'] ?? false;
  bool get haptics => settings['haptics'] ?? true;
  String get group => settings['group'] ?? 'ABC';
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
    };
    return byId.values.where(
      (q) =>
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
      version: version,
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

  Future<void> save(Session session) async {
    if (!identical(active, session) || session.finished != null) return;
    await store.write('active', session.toJson());
    notifyListeners();
  }

  Future<void> complete(Session session) async {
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
          'value': jsonEncode(history.map((s) => s.toJson()).toList()),
        }, conflictAlgorithm: ConflictAlgorithm.replace);
        await tx.delete('state', where: 'key = ?', whereArgs: ['active']);
      });
    } else {
      await storage.write('history', history.map((s) => s.toJson()).toList());
      await storage.write('active', null);
    }
    notifyListeners();
  }

  Future<void> reset() async {
    expiry?.cancel();
    await finalization;
    await store.reset();
    active = null;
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

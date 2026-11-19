import 'dart:convert';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:good_start/study.dart';

void main() {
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

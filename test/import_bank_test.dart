import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import '../tool/import_bank.dart';

void main() {
  late Directory directory;
  late Map<String, dynamic> row;
  late Map<String, dynamic> export;

  setUp(() {
    directory = Directory.systemTemp.createTempSync('good-start-import-test');
    row = {
      'id': 'test-q1',
      'language': 'hy',
      'group': 'ABC',
      'section': 'traffic',
      'topic': 'Signals',
      'prompt': 'Sample question for validation',
      'options': ['Move', 'Stop', 'Turn'],
      'key': 1,
      'printedKey': 1,
      'verified': true,
      'source': 'https://example.invalid/questions.pdf',
      'sourcePage': 3,
      'sourceGroup': 2,
      'number': 1,
      'sourceDocument': 'Questions.pdf',
      'verificationReference': 'Printed answer 2, page 3',
      'sets': ['1'],
      'image': 'diagram.png',
    };
    File('${directory.path}/diagram.png').writeAsBytesSync(
      File('assets/questions/primer-red-signal.png').readAsBytesSync(),
    );
    export = {
      'version': 'approved-example',
      'source': row['source'],
      'permission': 'Synthetic test only',
      'questions': [row],
    };
  });

  tearDown(() => directory.deleteSync(recursive: true));

  File write() =>
      File('${directory.path}/export.json')
        ..writeAsStringSync(jsonEncode(export));

  test(
    'keeps original option order, printed answer evidence, and diagram link',
    () {
      final validated = prepareBank(write());
      final result = (validated.content['questions'] as List).single as Map;
      expect(result['options'], row['options']);
      expect(result['sourcePage'], 3);
      expect(result['key'], 1);
      expect(
        validated.images,
        contains('assets/questions/approved-example-diagram.png'),
      );
    },
  );

  test('blocks missing permission, unresolved review, and changed keys', () {
    export['permission'] = null;
    expect(() => prepareBank(write()), throwsFormatException);
    export['permission'] = 'Synthetic test only';
    row['reviewReasons'] = ['Diagram ownership unknown'];
    expect(() => prepareBank(write()), throwsFormatException);
    row['reviewReasons'] = [];
    row['key'] = 0;
    expect(() => prepareBank(write()), throwsFormatException);
    row['answerReview'] = 'Synthetic corrected source for test';
    expect(prepareBank(write()).content['questions'], hasLength(1));
  });

  test(
    'preserves official positions and rejects duplicate group positions',
    () {
      row['source'] = 'https://roadpolice.am/exam/abc/hy/2.pdf?v=1';
      final other = {
        ...row,
        'id': 'test-q2',
        'source': 'https://roadpolice.am/exam/abc/hy/3.pdf?v=1',
        'sourceGroup': 3,
      };
      export['questions'] = [row, other];
      expect(prepareBank(write()).content['questions'], hasLength(2));
      other['sourceGroup'] = 2;
      expect(() => prepareBank(write()), throwsFormatException);
      other['source'] = row['source'];
      expect(() => prepareBank(write()), throwsFormatException);
    },
  );
}

import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:good_start/branding.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('default bundle contains the SQLite catalog, all image assets, and feedback media', () async {
    final manifest = await AssetManifest.loadFromAssetBundle(rootBundle);
    final assets = manifest.listAssets();
    const catalog = 'assets/catalog/v1';
    final sqlite = await rootBundle.load('$catalog/questions.sqlite');
    expect(
      ascii.decode(sqlite.buffer.asUint8List(sqlite.offsetInBytes, 16)),
      'SQLite format 3\u0000',
    );
    expect(
      assets.where((path) => path.startsWith('$catalog/images/')),
      hasLength(783),
    );
    expect(
      assets.where(
        (path) =>
            path.startsWith('assets/official_review/') ||
            path.startsWith('assets/psychological_review/'),
      ),
      isEmpty,
    );

    final approved = await _load('assets/questions/bank.json');
    final primer = await _load('assets/questions/primer.json');
    final questions = (primer['questions'] as List)
        .cast<Map<String, dynamic>>();
    expect(approved['questions'], isA<List<dynamic>>());
    expect(questions, hasLength(12));
    for (final row in questions) {
      expect(row['verified'], isTrue, reason: row['id'] as String);
      expect(
        row['key'],
        inInclusiveRange(0, (row['options'] as List).length - 1),
      );
    }

    final diagrams = questions
        .map((row) => row['image'])
        .whereType<String>()
        .toSet();
    expect(diagrams, hasLength(2));
    for (final path in [
      ...diagrams,
      'assets/sounds/correct.mp3',
      'assets/sounds/incorrect.mp3',
      logoAsset,
      iconAsset,
      carAsset,
      'assets/animations/LICENSE-LottieFiles.txt',
      'assets/brand/good_start_logo_traced.svg',
      'assets/brand/good_start_shield_layer.png',
      'assets/brand/good_start_good_layer.png',
      'assets/brand/good_start_start_layer.png',
      'assets/fonts/NotoSansArmenian.ttf',
      'assets/fonts/OFL-NotoSansArmenian.txt',
    ]) {
      expect(
        (await rootBundle.load(path)).lengthInBytes,
        greaterThan(0),
        reason: path,
      );
    }
    expect(await _load('assets/questions/exam_rules.json'), isNotEmpty);
    expect(await _load('assets/school.json'), isNotEmpty);
  });
}

Future<Map<String, dynamic>> _load(String path) async =>
    jsonDecode(await rootBundle.loadString(path)) as Map<String, dynamic>;

import 'dart:convert';
import 'dart:io';

import 'package:good_start/study_schema.dart';

void main(List<String> args) {
  final checkOnly = args.contains('--check');
  args = args.where((argument) => argument != '--check').toList();
  if (args.length != 1) {
    stderr.writeln(
      'Usage: dart run tool/import_bank.dart [--check] <approved-export.json>',
    );
    exitCode = 64;
    return;
  }
  try {
    final input = File(args.single).absolute;
    final currentFile = File('assets/questions/bank.json');
    final current = jsonDecode(currentFile.readAsStringSync()) as Map;
    final prepared = prepareBank(
      input,
      currentVersion: checkOnly ? null : current['version'],
    );
    final questions = prepared.content['questions'] as List;
    if (checkOnly) {
      stdout.writeln(
        'Validated ${questions.length} approved questions and ${prepared.images.length} diagrams.',
      );
      return;
    }
    for (final entry in prepared.images.entries) {
      entry.value.copySync(entry.key);
    }
    final temp = File('${currentFile.path}.tmp')
      ..writeAsStringSync(
        '${const JsonEncoder.withIndent('  ').convert(prepared.content)}\n',
        flush: true,
      );
    temp.renameSync(currentFile.path);
    stdout.writeln(
      'Installed ${questions.length} approved questions and ${prepared.images.length} diagrams (${prepared.content['version']}).',
    );
  } on Object catch (error) {
    stderr.writeln('Import failed. $error');
    exitCode = 1;
  }
}

({Map<String, dynamic> content, Map<String, File> images}) prepareBank(
  File input, {
  String? currentVersion,
}) {
  final bank = jsonDecode(input.readAsStringSync()) as Map<String, dynamic>;
  final version = requireText(bank, 'version');
  if (version == currentVersion ||
      !RegExp(r'^[a-zA-Z0-9_.-]+$').hasMatch(version)) {
    throw const FormatException(
      'Provide a new version using letters, numbers, dots, underscores or hyphens.',
    );
  }
  requireSource(bank);
  requireText(bank, 'permission');
  final report = bank['report'] as Map?;
  if ((report?['documentIssues'] as List? ?? []).isNotEmpty) {
    throw const FormatException(
      'Resolve the document issues in the staging report before publication.',
    );
  }
  final candidates = (bank['questions'] as List).cast<Map<String, dynamic>>();
  if (candidates.isEmpty) {
    throw const FormatException('The export contains no questions.');
  }
  final seen = <String>{};
  final officialNumbers = <(String, String, int, int)>{};
  final prompts = <String, Map<String, dynamic>>{};
  final images = <String, File>{};
  final questions = <Map<String, dynamic>>[];
  for (final row in candidates) {
    final id = requireText(row, 'id');
    final language = requireText(row, 'language');
    final group = requireText(row, 'group');
    final section = requireText(row, 'section');
    final prompt = requireText(row, 'prompt');
    requireText(row, 'topic');
    requireSource(row);
    requireText(row, 'verificationReference');
    if ((row['reviewReasons'] as List? ?? []).isNotEmpty) {
      throw FormatException('Unresolved review items for $id.');
    }
    if (Uri.parse(row['source'] as String).path
        .toLowerCase()
        .endsWith('.pdf')) {
      requireText(row, 'sourceDocument');
      for (final field in ['number', 'sourceGroup', 'sourcePage']) {
        final value = row[field];
        if (value is! int || value < 1) {
          throw FormatException('Missing positive $field in PDF question $id.');
        }
      }
    }
    final official = officialGroupOf(row['source']);
    if (official != null) {
      if (official.category != group ||
          official.language != language ||
          official.group != row['sourceGroup']) {
        throw FormatException(
          'Official source and question metadata differ for $id.',
        );
      }
      final number = row['number'] as int;
      if (!officialNumbers.add((language, group, official.group, number))) {
        throw FormatException('Repeated official question number for $id.');
      }
    }
    if (row['explanation'] != null) {
      requireText(row, 'explanation');
      requireText(row, 'explanationReference');
    }
    if (!supportedLanguages.contains(language) ||
        !examGroups.contains(group) ||
        !examSections.contains(section)) {
      throw FormatException('Invalid language, group or section for $id.');
    }
    if (!seen.add('$language:$id')) {
      throw FormatException('Duplicate question ID $id ($language).');
    }
    final options = (row['options'] as List).cast<String>();
    final normalizedOptions = options.map(normalize).toList()..sort();
    final key = row['key'];
    if (row['verified'] != true ||
        options.length < 2 ||
        options.length > 5 ||
        options.any((item) => item.trim().isEmpty) ||
        normalizedOptions.toSet().length != options.length ||
        key is! int ||
        key < 0 ||
        key >= options.length) {
      throw FormatException(
        'Missing verified answer or invalid options for $id.',
      );
    }
    if (row['printedKey'] != null && row['printedKey'] != key) {
      requireText(row, 'answerReview');
    }
    final sets = (row['sets'] as List? ?? []).cast<String>();
    if (sets.any((set) => set.trim().isEmpty) ||
        sets.toSet().length != sets.length) {
      throw FormatException('Invalid or duplicate test set for $id.');
    }
    final rowImage = row['image'];
    String? asset;
    if (rowImage != null) {
      requireText(row, 'image');
      if (rowImage is! String ||
          !RegExp(
            r'^[a-zA-Z0-9_.-]+\.(png|jpg|jpeg|webp)$',
            caseSensitive: false,
          ).hasMatch(rowImage)) {
        throw FormatException(
          'Place the diagram for $id beside the JSON and use its filename.',
        );
      }
      final image = File.fromUri(input.uri.resolve(rowImage));
      if (!image.existsSync() || !hasImageHeader(image)) {
        throw FormatException('Missing or invalid diagram $rowImage.');
      }
      asset = 'assets/questions/$version-$rowImage';
      images[asset] = image;
    }
    final signature = jsonEncode([
      language,
      group,
      official?.group,
      normalize(prompt),
      rowImage,
      normalizedOptions,
    ]);
    final duplicate = prompts[signature];
    if (duplicate != null && official == null) {
      throw FormatException(
        '${duplicate['id']} and $id share a question. Combine their set memberships and check their answer keys.',
      );
    }
    prompts[signature] = row;
    questions.add({...row, 'image': asset, 'sets': sets});
  }
  return (
    content: {...bank, 'questions': questions}..remove('report'),
    images: images,
  );
}

String normalize(String value) =>
    value.trim().replaceAll(RegExp(r'\s+'), ' ').toLowerCase();

bool hasImageHeader(File image) {
  final handle = image.openSync();
  try {
    final header = handle.readSync(12);
    if (header.length < 12) return false;
    final name = image.path.toLowerCase();
    if (name.endsWith('.png')) {
      return const [
        137,
        80,
        78,
        71,
        13,
        10,
        26,
        10,
      ].indexed.every((entry) => header[entry.$1] == entry.$2);
    }
    if (name.endsWith('.webp')) {
      return String.fromCharCodes(header.take(4)) == 'RIFF' &&
          String.fromCharCodes(header.skip(8)) == 'WEBP';
    }
    return header[0] == 255 && header[1] == 216 && header[2] == 255;
  } finally {
    handle.closeSync();
  }
}

String requireText(Map<String, dynamic> row, String field) {
  final value = row[field];
  if (value is! String || value.trim().isEmpty) {
    throw FormatException(
      'Missing $field${row['id'] == null ? '' : " in ${row['id']}"}',
    );
  }
  return value;
}

void requireSource(Map<String, dynamic> row) {
  final url = Uri.tryParse(requireText(row, 'source'));
  if (url == null || url.scheme != 'https' || url.host.isEmpty) {
    throw const FormatException('Source must be an HTTPS URL.');
  }
}

import 'dart:io';

import 'package:integration_test/integration_test_driver_extended.dart';

Future<void> main() async {
  final path = Platform.environment['GOOD_START_SCREENSHOT_DIR'];
  if (path == null) throw StateError('Set GOOD_START_SCREENSHOT_DIR');
  final output = await Directory(path).create(recursive: true);
  await integrationDriver(
    onScreenshot: (name, bytes, [args]) async {
      await File('${output.path}/$name.png').writeAsBytes(bytes);
      return true;
    },
    responseDataCallback: null,
  );
}

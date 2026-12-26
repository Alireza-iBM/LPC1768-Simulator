import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:flutter_application_embeddedsystems/features/ide/project_sources.dart';

void main() {
  test('build includes closed sources and live header edits', () async {
    final root = await Directory.systemTemp.createTemp('lpc-project-');
    addTearDown(() => root.delete(recursive: true));
    for (final name in [
      'src/main.c',
      'lib/io.c',
      'include/io.h',
      'notes.txt',
    ]) {
      final file = File(p.join(root.path, name));
      await file.create(recursive: true);
      await file.writeAsString('disk');
    }
    expect(await projectSources(root, {p.join('include', 'io.h'): 'edited'}), {
      'src/main.c': 'disk',
      'lib/io.c': 'disk',
      'include/io.h': 'edited',
    });
  });
}

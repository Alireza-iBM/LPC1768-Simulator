import 'dart:io';

import 'package:path/path.dart' as p;

Future<Map<String, String>> projectSources(
  Directory root,
  Map<String, String> buffers,
) async {
  final files = <String, String>{};
  await for (final file in root.list(recursive: true, followLinks: false)) {
    if (file is! File) continue;
    final extension = p.extension(file.path).toLowerCase();
    if (extension != '.c' && extension != '.h') continue;
    final relative = p.relative(file.path, from: root.path);
    files[p.split(relative).join('/')] =
        buffers[relative] ?? await file.readAsString();
  }
  if (!files.keys.any((name) => name.toLowerCase().endsWith('.c'))) {
    throw StateError('Project contains no C source files.');
  }
  // The old generated GPIO-only stub shadows the toolchain CMSIS header.
  const key = 'include/LPC17xx.h';
  if (files[key]?.replaceAll('\r\n', '\n').trim() == legacyHeader.trim())
    files.remove(key);
  return files;
}

const String legacyHeader = '''// LPC1768 Header File

#ifndef LPC17XX_H
#define LPC17XX_H

typedef struct {
    volatile unsigned int FIODIR;
    volatile unsigned int RESERVED0[3];
    volatile unsigned int FIOMASK;
    volatile unsigned int FIOPIN;
    volatile unsigned int FIOSET;
    volatile unsigned int FIOCLR;
} GPIO_TypeDef;

#define LPC_GPIO1 ((GPIO_TypeDef *)0x2009C020)

#endif
''';

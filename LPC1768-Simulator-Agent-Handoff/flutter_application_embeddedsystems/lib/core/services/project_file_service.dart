
import 'dart:io';

import 'package:path/path.dart' as p;

class ProjectFileService {
  /// Creates a project directory and its initial files.
  Future<String> createProject({
    required String parentDirectory,
    required String projectName,
    required String microcontroller,
  }) async {
    final name = projectName.trim();

    _validateProjectName(name);

    final parent = Directory(parentDirectory);

    if (!await parent.exists()) {
      throw FileSystemException(
        'Selected directory does not exist.',
        parentDirectory,
      );
    }

    final projectPath = p.join(parent.path, name);
    final projectDirectory = Directory(projectPath);

    if (await projectDirectory.exists()) {
      throw FileSystemException(
        'A folder with this project name already exists.',
        projectPath,
      );
    }

    try {
      // Create project folders.
      await Directory(p.join(projectPath, 'src'))
          .create(recursive: true);

      await Directory(p.join(projectPath, 'include'))
          .create(recursive: true);

      // Create initial files.
      await _writeFile(
        projectPath,
        'src/main.c',
        _mainFileContent(microcontroller),
      );

      await _writeFile(
        projectPath,
        'src/startup.s',
        _startupFileContent,
      );

      await _writeFile(
        projectPath,
        'include/LPC17xx.h',
        _headerFileContent,
      );

      await _writeFile(
        projectPath,
        'linker.ld',
        _linkerFileContent,
      );

      await _writeFile(
        projectPath,
        'README.md',
        _readmeContent(name, microcontroller),
      );

      return projectPath;
    } catch (_) {
      // Remove an incomplete project if creation fails.
      if (await projectDirectory.exists()) {
        await projectDirectory.delete(recursive: true);
      }

      rethrow;
    }
  }

  /// Writes content into a file inside the project directory.
  Future<void> _writeFile(
    String projectPath,
    String relativePath,
    String content,
  ) async {
    final filePath = p.join(projectPath, relativePath);
    final file = File(filePath);

    await file.parent.create(recursive: true);
    await file.writeAsString(content, flush: true);
  }

  /// Validates the project folder name.
  void _validateProjectName(String name) {
    if (name.isEmpty) {
      throw ArgumentError('Project name cannot be empty.');
    }

    if (name == '.' || name == '..') {
      throw ArgumentError('Invalid project name.');
    }

    if (RegExp(r'[<>:"/\\|?*]').hasMatch(name)) {
      throw ArgumentError(
        'Project name contains invalid characters.',
      );
    }

    if (name.endsWith('.') || name.endsWith(' ')) {
      throw ArgumentError(
        'Project name cannot end with a dot or space.',
      );
    }
  }

  String _mainFileContent(String microcontroller) {
    return '''// $microcontroller sample firmware

#include "LPC17xx.h"

int main(void) {
    // Configure GPIO
    LPC_GPIO1->FIODIR |= (1 << 18);

    while (1) {
        LPC_GPIO1->FIOSET = (1 << 18);

        for (volatile int i = 0; i < 100000; i++);

        LPC_GPIO1->FIOCLR = (1 << 18);

        for (volatile int i = 0; i < 100000; i++);
    }
}
''';
  }

  static const String _startupFileContent = '''; Cortex-M3 Startup Assembly

    AREA RESET, DATA, READONLY
    EXPORT __Vectors

__Vectors
    DCD 0x10008000
    DCD Reset_Handler

    AREA |.text|, CODE, READONLY

Reset_Handler
    BL main
    B .

    END
''';

  static const String _headerFileContent = '''// LPC1768 Header File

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

  static const String _linkerFileContent = '''/* LPC1768 Linker Script */

MEMORY
{
    FLASH (rx)  : ORIGIN = 0x00000000, LENGTH = 512K
    RAM   (rwx) : ORIGIN = 0x10000000, LENGTH = 32K
}

SECTIONS
{
    .text :
    {
        *(.text*)
        *(.rodata*)
    } > FLASH

    .data :
    {
        *(.data*)
    } > RAM

    .bss :
    {
        *(.bss*)
    } > RAM
}
''';

  String _readmeContent(
    String projectName,
    String microcontroller,
  ) {
    return '''# $projectName

Embedded systems project.

## Target
$microcontroller

## Project Structure
- src/main.c
- src/startup.s
- include/LPC17xx.h
- linker.ld

''';
  }
}

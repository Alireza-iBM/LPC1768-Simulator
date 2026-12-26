import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_application_embeddedsystems/app/app_dependencies.dart';
import 'package:flutter_application_embeddedsystems/core/backend/backend_controller.dart';
import 'package:flutter_application_embeddedsystems/features/ide/pages/ide_workspace_page.dart';
import 'package:flutter_application_embeddedsystems/features/ide/project_sources.dart';
import 'package:flutter_application_embeddedsystems/features/cpu/pages/cpu_page.dart';
import 'package:flutter_application_embeddedsystems/features/memory/pages/memory_page.dart';

void main() {
  testWidgets('resize console and hide inspection controls before load', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1200, 760);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final backend = BackendController();
    addTearDown(backend.dispose);
    Widget page(Widget child) => AppDependenciesScope(
      dependencies: AppDependencies.offline(backend),
      child: MaterialApp(home: Scaffold(body: child)),
    );
    for (final child in [const CpuPage(), const MemoryPage()]) {
      await tester.pumpWidget(page(child));
      expect(find.text('Read snapshot'), findsNothing);
      expect(find.text('Step'), findsNothing);
    }
    await tester.pumpWidget(page(const IdeWorkspacePage()));
    await tester.pumpAndSettle();
    final grip = find.byKey(const ValueKey('console-resizer'));
    final y = tester.getCenter(grip).dy;
    await tester.drag(grip, const Offset(0, -130));
    await tester.pumpAndSettle();
    expect(tester.getCenter(grip).dy, lessThan(y - 75));
  });
  test('only bypass unmodified template', () async {
    final root = Directory.systemTemp.createTempSync('legacy');
    addTearDown(() => root.deleteSync(recursive: true));
    File('${root.path}/main.c').writeAsStringSync('int main(void){}');
    final h = File('${root.path}/include/LPC17xx.h')
      ..createSync(recursive: true)
      ..writeAsStringSync(legacyHeader);
    expect(await projectSources(root, {}), hasLength(1));
    h.writeAsStringSync(legacyHeader + '// edited');
    expect(await projectSources(root, {}), hasLength(2));
  });
}

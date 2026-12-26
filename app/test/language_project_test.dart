import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_application_embeddedsystems/app/app.dart';
import 'package:flutter_application_embeddedsystems/app/user_settings.dart';
import 'package:flutter_application_embeddedsystems/core/repositories/project_repository.dart';

void main() {
  testWidgets('Switch UI direction and keep the code editor LTR', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1600, 1050);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const LPC1768SimulatorApp());
    await tester.pumpAndSettle();
    Future<void> tap(String text) async {
      await tester.tap(find.text(text).last);
      await tester.pumpAndSettle();
    }

    await tap('Settings');
    await tap('فارسی');
    expect(
      Directionality.of(tester.element(find.text('داشبورد'))),
      TextDirection.rtl,
    );
    await tap('داشبورد');
    expect(find.text('باز کردن پروژهٔ موجود'), findsOneWidget);
    await tap('محیط برنامه‌نویسی');
    expect(find.text('باز کردن پروژهٔ موجود'), findsOneWidget);
    await tap('شبیه‌ساز');
    expect(
      tester
          .widgetList<TextField>(find.byType(TextField))
          .any((e) => e.textDirection == TextDirection.ltr),
      isTrue,
    );
    await tap('پردازنده و حافظه');
    for (final page in [
      'پردازنده',
      'حافظه',
      'سخت‌افزار',
      'گزارش‌ها',
      'دربارهٔ برنامه',
    ]) {
      await tap(page);
      expect(tester.takeException(), isNull);
    }
    await tap('تنظیمات');
    await tap('English');
    expect(
      Directionality.of(tester.element(find.text('Dashboard'))),
      TextDirection.ltr,
    );
  });
  testWidgets('keeps simulator text until the user clears it', (tester) async {
    tester.view.physicalSize = const Size(1400, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const LPC1768SimulatorApp());
    await tester.pumpAndSettle();
    await tester.tap(find.text('Simulator').last);
    await tester.pumpAndSettle();
    final editor = find.byType(TextField);
    const source = 'int main(void) { for (;;) {} }';
    await tester.enterText(editor, source);
    await tester.tap(find.text('Hardware'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Simulator').last);
    await tester.pumpAndSettle();
    expect(tester.widget<TextField>(editor).controller!.text, source);
    await tester.tap(find.text('Clear source'));
    await tester.pumpAndSettle();
    expect(tester.widget<TextField>(editor).controller!.text, isEmpty);
  });

  test(
    'open folder twice without writing templates, restore recent entry',
    () async {
      final dir = Directory.systemTemp.createTempSync('lpc-folder');
      addTearDown(() => dir.deleteSync(recursive: true));
      final folder = Directory('${dir.path}/پروژه')..createSync();
      final file = File('${folder.path}/main.c')
        ..writeAsStringSync('int main(void){}');
      final repo = SessionProjectRepository();
      final first = await openExistingProject(repo, folder.path);
      expect((await openExistingProject(repo, folder.path)).id, first.id);
      expect(await repo.getProjects(), hasLength(1));
      expect(folder.listSync(), hasLength(1));
      expect(file.readAsStringSync(), 'int main(void){}');
      final db = '${dir.path}/test.db';
      UserSettings.open(db)
        ..remember(first.path, 'one')
        ..remember(first.path, 'two')
        ..close();
      final next = UserSettings.open(db);
      addTearDown(next.close);
      expect(next.recentProjects, ['two']);
      await expectLater(
        openExistingProject(repo, '${folder.path}/missing'),
        throwsA(isA<FileSystemException>()),
      );
    },
  );
}

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_application_embeddedsystems/app/user_settings.dart';
import 'package:flutter_application_embeddedsystems/app/app_palette.dart';
import 'package:sqlite3/sqlite3.dart';

void main() {
  late String path;
  setUp(() {
    final dir = Directory.systemTemp.createTempSync('lpc-settings');
    path = dir.path + '/settings.sqlite3';
    addTearDown(() => dir.deleteSync(recursive: true));
  });
  test('first launch, restart and tutorial resume', () {
    final first = UserSettings.open(path);
    try {
      expect(first.firstLaunch, isTrue);
      expect(first.language, isNull);
      expect(first.tutorial.state, TutorialState.pending);
      expect(first.dark, isTrue);
      expect(first.fontScale, 1);
      first.setFontScale(1.25);
      first.setDark(false);
      first.setPalette(AppPalette.neonPink);
      first.setCollapsed(true);
      first.setLanguage('fa');
      first.setTutorial(TutorialState.inProgress, step: 3);
    } finally {
      first.close();
    }
    final next = UserSettings.open(path);
    addTearDown(next.close);
    expect(next.firstLaunch, isFalse);
    expect(next.dark, isFalse);
    expect(next.fontScale, 1.25);
    expect(next.collapsed, isTrue);
    expect(next.palette, AppPalette.neonPink);
    expect(next.language, 'fa');
    expect(next.tutorial, (state: TutorialState.inProgress, step: 3));
    next.setLanguage('en');
    next.setTutorial(TutorialState.completed);
    expect(() => next.setLanguage('xx'), throwsA(isA<SqliteException>()));
    expect(
      () => next.setTutorial(TutorialState.pending, step: -1),
      throwsA(isA<SqliteException>()),
    );
    expect(next.language, 'en');
    expect(next.tutorial.state, TutorialState.completed);
  });
  test('keeps preferences when upgrading an existing version 1 database', () {
    sqlite3.open(path)
      ..execute("""
        CREATE TABLE preferences (id INTEGER PRIMARY KEY, launches INTEGER, palette TEXT);
        INSERT INTO preferences VALUES (1, 3, 'ember');
        PRAGMA user_version = 1;
      """)
      ..close();
    final settings = UserSettings.open(path);
    addTearDown(settings.close);
    expect(settings.firstLaunch, isFalse);
    expect(settings.palette, AppPalette.ember);
    expect(settings.fontScale, 1);
  });
  test('restores a simulator draft across launches', () {
    UserSettings.open(path)
      ..setSimulatorSource('int main(void) {}')
      ..close();
    final settings = UserSettings.open(path);
    addTearDown(settings.close);
    expect(settings.simulatorSource, 'int main(void) {}');
    settings.setSimulatorSource('');
    expect(settings.simulatorSource, '');
  });

  test('does not replace a newer schema', () {
    sqlite3.open(path)
      ..userVersion = 3
      ..close();
    expect(() => UserSettings.open(path), throwsStateError);
    final db = sqlite3.open(path);
    addTearDown(db.close);
    expect(db.userVersion, 3);
  });
}

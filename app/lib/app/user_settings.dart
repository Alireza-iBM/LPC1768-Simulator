import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:sqlite3/sqlite3.dart';

import 'app_palette.dart';

const minFontScale = .85;
const maxFontScale = 1.35;

enum TutorialState { pending, inProgress, completed, skipped }

class UserSettings {
  final Database _db;
  final bool firstLaunch;
  Row get _current => _db.select('SELECT * FROM preferences WHERE id=1').single;
  UserSettings._(this._db, this.firstLaunch);

  static UserSettings open([String? filename]) {
    if (filename == null) {
      final env = Platform.environment;
      final base = Platform.isWindows
          ? env['LOCALAPPDATA']!
          : env['XDG_CONFIG_HOME'] ?? p.join(env['HOME']!, '.config');
      final folder = Directory(p.join(base, 'LPC1768'))
        ..createSync(recursive: true);
      filename = p.join(folder.path, 'settings.sqlite3');
    }
    final db = sqlite3.open(filename);
    try {
      db.execute('PRAGMA busy_timeout = 1000');
      db.execute('BEGIN IMMEDIATE');
      if (db.userVersion > 2) throw StateError('Newer settings database');
      if (db.userVersion == 0) {
        db.execute("""
          CREATE TABLE preferences (
            id INTEGER PRIMARY KEY CHECK(id=1),
            first_opened TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP,
            launches INTEGER NOT NULL DEFAULT 0,
            language TEXT CHECK(language IN ('fa','en')),
            tutorial TEXT NOT NULL DEFAULT 'pending'
              CHECK(tutorial IN ('pending','inProgress','completed','skipped')),
            step INTEGER NOT NULL DEFAULT 0 CHECK(step >= 0),
            dark INTEGER NOT NULL DEFAULT 1 CHECK(dark IN (0,1)),
            palette TEXT NOT NULL DEFAULT 'midnight',
            collapsed INTEGER NOT NULL DEFAULT 0 CHECK(collapsed IN (0,1))
          );
          INSERT INTO preferences(id) VALUES(1);
          PRAGMA user_version = 1;
        """);
      }
      if (db.userVersion == 1) {
        db.execute(
          'ALTER TABLE preferences ADD COLUMN font_scale REAL NOT NULL '
          'DEFAULT 1.0 CHECK(font_scale BETWEEN 0.85 AND 1.35)',
        );
        db.userVersion = 2;
      }
      db.execute(
        'CREATE TABLE IF NOT EXISTS recent_projects (path TEXT PRIMARY KEY, model TEXT NOT NULL)',
      );
      db.execute(
        'CREATE TABLE IF NOT EXISTS simulator_draft (id INTEGER PRIMARY KEY CHECK(id=1), source TEXT NOT NULL)',
      );
      db.execute(
        'CREATE TABLE IF NOT EXISTS community_settings (key TEXT PRIMARY KEY, value TEXT NOT NULL)',
      );
      db.execute(
        'CREATE TABLE IF NOT EXISTS exercise_drafts (id TEXT PRIMARY KEY, files TEXT NOT NULL)',
      );
      db.execute(
        "INSERT OR IGNORE INTO community_settings (key, value) "
        "SELECT 'welcomePending', '1' FROM preferences WHERE launches=0",
      );
      db.execute('UPDATE preferences SET launches = launches + 1 WHERE id=1');
      final row = db.select('SELECT * FROM preferences WHERE id=1').single;
      db.execute('COMMIT');
      return UserSettings._(db, row['launches'] == 1);
    } catch (_) {
      db.close();
      rethrow;
    }
  }

  List<String> get recentProjects => _db
      .select('SELECT model FROM recent_projects ORDER BY rowid DESC LIMIT 20')
      .map((r) => r['model'] as String)
      .toList();
  void remember(String path, String model) {
    _db.execute(
      'INSERT OR REPLACE INTO recent_projects(path,model) VALUES (?,?)',
      [path, model],
    );
    _db.execute(
      'DELETE FROM recent_projects WHERE rowid NOT IN (SELECT rowid FROM recent_projects ORDER BY rowid DESC LIMIT 20)',
    );
  }

  String? exerciseDraft(String id) =>
      _db.select('SELECT files FROM exercise_drafts WHERE id=?', [
            id,
          ]).firstOrNull?['files']
          as String?;

  void setExerciseDraft(String id, String files) => _db.execute(
    'INSERT OR REPLACE INTO exercise_drafts (id, files) VALUES (?,?)',
    [id, files],
  );

  String? _communityValue(String key) =>
      _db.select('SELECT value FROM community_settings WHERE key=?', [
            key,
          ]).firstOrNull?['value']
          as String?;

  bool get communityWelcomePending => _communityValue('welcomePending') == '1';

  void markCommunityWelcomeShown() =>
      _db.execute("DELETE FROM community_settings WHERE key='welcomePending'");

  String get simulatorSource =>
      _db
              .select('SELECT source FROM simulator_draft WHERE id=1')
              .firstOrNull?['source']
          as String? ??
      '';

  void setSimulatorSource(String source) => _db.execute(
    'INSERT INTO simulator_draft (id, source) VALUES (1, ?) '
    'ON CONFLICT(id) DO UPDATE SET source=excluded.source',
    [source],
  );

  double get fontScale => (_current['font_scale'] as num).toDouble();
  void setFontScale(double value) => _db.execute(
    'UPDATE preferences SET font_scale=? WHERE id=1',
    [value.clamp(minFontScale, maxFontScale)],
  );

  bool get dark => _current['dark'] == 1;
  bool get collapsed => _current['collapsed'] == 1;
  AppPalette get palette => AppPalette.values.firstWhere(
    (v) => EnumName(v).name == _current['palette'],
    orElse: () => AppPalette.midnight,
  );
  String? get language =>
      _db.select('SELECT language FROM preferences').single['language']
          as String?;
  ({TutorialState state, int step}) get tutorial {
    final row = _db.select('SELECT tutorial,step FROM preferences').single;
    return (
      state: TutorialState.values.byName(row['tutorial'] as String),
      step: row['step'] as int,
    );
  }

  void setLanguage(String value) =>
      _db.execute('UPDATE preferences SET language=?', [value]);
  void setTutorial(TutorialState state, {int step = 0}) => _db.execute(
    'UPDATE preferences SET tutorial=?,step=?',
    [state.name, step],
  );
  void setDark(bool value) =>
      _db.execute('UPDATE preferences SET dark=?', [value ? 1 : 0]);
  void setCollapsed(bool value) =>
      _db.execute('UPDATE preferences SET collapsed=?', [value ? 1 : 0]);
  void setPalette(AppPalette value) =>
      _db.execute('UPDATE preferences SET palette=?', [EnumName(value).name]);
  void close() => _db.close();
}

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;

import 'backend_api.dart';

enum BackendStatus { idle, starting, ready, error }

class BackendController extends ChangeNotifier {
  BackendController({String? host, int? port})
    : host = host ?? '127.0.0.1',
      port =
          port ??
          int.tryParse(Platform.environment['LPC_LAB_PORT'] ?? '') ??
          8765;

  final String host;
  int port;
  Future<void>? _starting;
  Future<void>? _stopping;
  Completer<void>? _cancelStart;

  BackendStatus status = BackendStatus.idle;

  String? lastError;

  String? boardName;

  String? boardModel;

  String? backendDescription;
  List<Map<String, dynamic>> ertsExercises = const [];

  Map<String, dynamic>? snapshot;

  String processLogs = '';

  bool _disposed = false;

  Timer? _pollTimer;

  BackendProcess? _process;

  BackendApi? _api;

  bool get isReady => status == BackendStatus.ready;

  bool get isBusy => status == BackendStatus.starting;

  bool get isOm11043Board => boardModel == 'OM11043';

  BoardSnapshot get board => BoardSnapshot(snapshot ?? const {});

  Future<void> start() {
    if (_disposed || Platform.environment.containsKey('FLUTTER_TEST')) {
      return Future.value();
    }
    if (_stopping != null || isReady) return Future.value();
    if (_starting case final pending?) return pending;

    final cancel = _cancelStart = Completer<void>();
    return _starting = Future.microtask(() => _start(cancel)).whenComplete(() {
      _starting = null;
      _cancelStart = null;
    });
  }

  Future<void> _start(Completer<void> cancel) async {
    if (cancel.isCompleted) return;
    _setStatus(BackendStatus.starting, error: null);
    processLogs = '';
    try {
      await _process?.stop();
      _process = null;
      if (cancel.isCompleted) return;
      final process = await BackendProcess.launch(
        port: port,
        cancelled: cancel.future,
        onLog: _appendLog,
      );
      _process = process;
      if (cancel.isCompleted) return;

      final api = _api = BackendApi(
        host: host,
        port: process.port,
        instance: process.instance,
      );
      final info = await api.getInfo().timeout(const Duration(seconds: 3));
      if (cancel.isCompleted) return;
      if (!process.isRunning) {
        throw StateError('Backend exited during startup.');
      }

      port = process.port;
      _applyInfo(info);
      unawaited(process.exitCode.then((code) => _onProcessExit(process, code)));
      _setStatus(BackendStatus.ready, error: null);
      _beginPolling();
      unawaited(_pollState());
    } catch (error) {
      if (cancel.isCompleted) return;
      _clearConnection();
      try {
        await _process?.stop();
        _process = null;
      } catch (stopError) {
        _appendLog('$stopError\n');
      }
      if (!cancel.isCompleted) {
        _setStatus(
          BackendStatus.error,
          error: 'Could not start the backend: $error. ${_lastLogs()}',
        );
      }
    }
  }

  Future<void> stop() => _stopping ??= _stop().whenComplete(() {
    _stopping = null;
  });

  Future<void> _stop() async {
    _cancelStart?.complete();
    _clearConnection();
    try {
      await _starting;
      await _process?.stop();
      _process = null;
    } finally {
      _setStatus(BackendStatus.idle, error: null);
    }
  }

  void _clearConnection() {
    _pollTimer?.cancel();
    _pollTimer = null;
    _api?.close();
    _api = null;
    snapshot = null;
  }

  Future<Map<String, dynamic>> compileProject(Map<String, String> files) =>
      _command(() => _requireApi().compileProject(files));

  Future<Map<String, dynamic>> compile(String source) async {
    return _command(() => _requireApi().compile(source));
  }

  Future<Map<String, dynamic>> loadFirmware(String hex, String name) async {
    return _command(() => _requireApi().loadFirmware(hex, name));
  }

  Future<Map<String, dynamic>> control(String action) =>
      (action == 'run' || action == 'resume')
      ? _startProgram(() => _requireApi().control(action))
      : _command(() => _requireApi().control(action));

  Future<Map<String, dynamic>> patchLab(Map<String, dynamic> op) =>
      _command(() => _requireApi().postJson('/api/lab', op));

  Future<Map<String, dynamic>> getExerciseSource(String id) =>
      _requireApi().getExerciseSource(id);

  Future<Map<String, dynamic>> runExercise(
    String id, {
    String? source,
    Map<String, String>? files,
  }) => _startProgram(
    () => _requireApi().runExercise(id, source: source, files: files),
  );

  Future<Map<String, dynamic>> cancelExercise(String id) =>
      _command(() => _requireApi().cancelExercise(id));

  bool _startingProgram = false;
  Future<Map<String, dynamic>> _startProgram(
    Future<Map<String, dynamic>> Function() start,
  ) async {
    if (_startingProgram || board.status == 'running') {
      throw const ApiException(409, 'Program is already running.');
    }
    _startingProgram = true;
    try {
      return await _command(start);
    } finally {
      _startingProgram = false;
    }
  }

  Future<Map<String, dynamic>> connectEsp(bool enabled, {int port = 1}) =>
      _command(
        () => _requireApi().postJson('/api/esp', {
          'enabled': enabled,
          if (port != 1) 'port': port,
        }),
      );
  Future<Map<String, dynamic>> drive(int dip, int? level) => _command(
    () =>
        _requireApi().postJson('/api/gpio/input', {'dip': dip, 'level': level}),
  );
  Future<Map<String, dynamic>> inspect(Map<String, dynamic> request) =>
      _requireApi().postJson('/api/debug', request);
  Future<Map<String, dynamic>> uartReceive(String text, {int port = 1}) =>
      _command(() => _requireApi().uartReceive(text, port: port));

  Future<Map<String, dynamic>> uartDrainTransmit({int port = 1}) =>
      _command(() => _requireApi().uartDrainTransmit(port: port));

  Future<Map<String, dynamic>> getExample(String id) async {
    return _requireApi().getExample(id);
  }

  Future<Map<String, dynamic>> getInfo() async {
    return _requireApi().getInfo();
  }

  BackendApi _requireApi() {
    final api = _api;

    if (api == null || !isReady) {
      throw const ApiException(0, 'Backend is not connected.');
    }

    return api;
  }

  Future<Map<String, dynamic>> _command(
    Future<Map<String, dynamic>> Function() action,
  ) async {
    final api = _api;
    final result = await action();
    if (_disposed || !identical(_api, api)) return result;
    final next = result['state'] is Map<String, dynamic>
        ? result['state'] as Map<String, dynamic>
        : result;

    if (next['boardModel'] is String && _stateChanged(next)) {
      snapshot = next;
      notifyListeners();
    }

    return result;
  }

  void _applyInfo(Map<String, dynamic> info) {
    final board = info['board'];

    if (board is Map<String, dynamic>) {
      final identity = board['board'];

      if (identity is Map<String, dynamic>) {
        boardName = identity['name'] as String?;
        boardModel = identity['model'] as String?;
      }
    }

    backendDescription = info['backend'] as String?;
    final exercises = info['ertsExercises'];
    ertsExercises = exercises is List
        ? exercises.whereType<Map<String, dynamic>>().toList()
        : const [];
  }

  void _beginPolling() {
    _pollTimer?.cancel();
    _pollTimer = Timer.periodic(const Duration(milliseconds: 100), (timer) {
      if (board.status == 'running' || timer.tick % 5 == 0)
        unawaited(_pollState());
    });
  }

  bool _polling = false;
  Future<void> _pollState() async {
    if (_polling || _disposed || !isReady || _api == null) {
      return;
    }

    try {
      _polling = true;
      final previous = snapshot;
      final api = _api!;
      final state = await api.getState();
      if (_disposed ||
          !identical(api, _api) ||
          !identical(snapshot, previous)) {
        return;
      }

      if (_stateChanged(state)) {
        snapshot = state;
        notifyListeners();
      }
    } on ApiException {
      return;
    } finally {
      _polling = false;
    }
  }

  bool _stateChanged(Map<String, dynamic> state) {
    if (snapshot == null || snapshot?['ticks'] != state['ticks']) {
      return true;
    }

    return jsonEncode(state) != jsonEncode(snapshot);
  }

  void _onProcessExit(BackendProcess process, int exitCode) {
    if (_disposed || _stopping != null || !identical(_process, process)) return;

    _process = null;
    _clearConnection();
    _setStatus(
      BackendStatus.error,
      error: exitCode == 0
          ? 'The backend process was terminated.'
          : 'The backend process exited with code $exitCode. ${_lastLogs()}',
    );
  }

  void _appendLog(String line) {
    processLogs = (processLogs + line).length > 4000
        ? (processLogs + line).substring((processLogs + line).length - 4000)
        : processLogs + line;
  }

  String _lastLogs() {
    final logs = processLogs.trim();

    return logs.isEmpty ? '' : 'Backend output: $logs';
  }

  void _setStatus(BackendStatus value, {String? error}) {
    status = value;
    lastError = error;
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    unawaited(
      stop().catchError((Object error) {
        debugPrint('Backend shutdown: $error');
      }),
    );
    super.dispose();
  }
}

class BoardSnapshot {
  const BoardSnapshot(this.raw);

  final Map<String, dynamic> raw;

  bool get isEmpty => raw.isEmpty;

  String? get boardModel => raw['boardModel'] as String?;

  String? get boardName => raw['boardName'] as String?;

  String get status => raw['status'] as String? ?? 'unknown';

  bool get loaded => raw['loaded'] == true;

  String? get firmwareName => raw['firmwareName'] as String?;
  String? get firmwareId => raw['firmwareId'] as String?;
  String? get exerciseId => raw['exerciseId'] as String?;

  String? get diagnostics => raw['diagnostics'] as String?;

  String? get error => raw['error'] as String?;

  String? get programCounter => raw['pc'] as String?;

  num get ticks => raw['ticks'] is num ? raw['ticks'] as num : 0;

  num get elapsedSeconds =>
      raw['elapsedSeconds'] is num ? raw['elapsedSeconds'] as num : 0;

  List<BoardLed> get leds {
    final list = raw['leds'];

    if (list is! List) {
      return const [];
    }

    return [
      for (final item in list)
        if (item is Map<String, dynamic>) BoardLed(item),
    ];
  }

  List<Map<String, dynamic>> get gpioPorts {
    final list = raw['gpio'];

    if (list is! List) {
      return const [];
    }

    return [
      for (final item in list)
        if (item is Map<String, dynamic>) item,
    ];
  }

  Map<String, dynamic>? get uart1 {
    final value = raw['uart1'];

    return value is Map<String, dynamic> ? value : null;
  }

  static ({bool output, bool level, int value})? pinState(
    List<Map<String, dynamic>> ports,
    int port,
    int pin,
  ) {
    if (port < 0 || port >= ports.length) {
      return null;
    }

    final direction = _parseHex(ports[port]['direction'] as String?);
    final latch = _parseHex(ports[port]['latch'] as String?);
    final value = _parseHex(ports[port]['value'] as String?);

    if (direction == null || latch == null || value == null) {
      return null;
    }

    final bit = 1 << pin;

    return (
      output: direction & bit != 0,
      level: latch & bit != 0,
      value: (value & bit) != 0 ? 1 : 0,
    );
  }

  static int? _parseHex(String? text) {
    if (text == null || !text.startsWith('0x')) {
      return null;
    }

    return int.tryParse(text.substring(2), radix: 16);
  }
}

class BoardLed {
  const BoardLed(this.raw);

  final Map<String, dynamic> raw;

  String? get id => raw['id'] as String?;

  String? get gpio => raw['gpio'] as String?;

  int? get output => raw['output'] is int ? raw['output'] as int : null;

  bool? get on => raw['on'] is bool ? raw['on'] as bool : null;
}

class BackendProcess {
  BackendProcess._(this._process, this.backendDirectory, this.instance, onLog) {
    // A close can race with a process that has already exited.
    unawaited(_process.stdin.done.catchError((Object _) {}));
    _process.stdout
        .transform(const Utf8Decoder(allowMalformed: true))
        .transform(const LineSplitter())
        .listen((line) {
          const prefix = 'LPC_DESKTOP_READY ';
          if (!line.startsWith(prefix) || _ready.isCompleted) {
            onLog('$line\n');
            return;
          }
          try {
            if (jsonDecode(line.substring(prefix.length))
                case [int port, String executable]
                when port > 0 && port <= 65535) {
              _ready.complete((port: port, executable: executable));
              return;
            }
          } on FormatException {
            // Report malformed readiness output with other startup diagnostics.
          }
          onLog('Invalid backend readiness message: $line\n');
        });
    _process.stderr
        .transform(const Utf8Decoder(allowMalformed: true))
        .listen(onLog);
    exitCode = _process.exitCode.then((code) {
      _isRunning = false;
      if (!_ready.isCompleted) _ready.complete(null);
      return code;
    });
  }

  final Process _process;
  final String backendDirectory;
  final String instance;
  final _ready = Completer<({int port, String executable})?>();
  late final Future<int> exitCode;
  late final int port;
  late final String executable;
  bool get isRunning => _isRunning;
  bool _isRunning = true;
  Future<void>? _stopping;

  static Future<BackendProcess> launch({
    int? port,
    Future<void>? cancelled,
    void Function(int exitCode)? onExit,
    required void Function(String output) onLog,
  }) async {
    final backendDirectory = _locateBackendDirectory();
    if (backendDirectory == null) {
      throw StateError(
        'The backend directory was not found. Set LPC_BACKEND_DIR to the '
        'checkout folder that contains simulator/server.py.',
      );
    }

    final random = Random.secure();
    final instance = base64UrlEncode(
      List.generate(16, (_) => random.nextInt(256)),
    );
    final environment = {
      ...Platform.environment,
      'LPC_BOARD_MODEL': 'om11043',
      'LPC_FIRMWARE_ESP': '1',
      'LPC_LAB_PORT':
          port?.toString() ?? Platform.environment['LPC_LAB_PORT'] ?? '8765',
      'LPC_DESKTOP_INSTANCE': instance,
    };
    final override = environment['LPC_PYTHON']?.trim();
    final installDir = p.dirname(Platform.resolvedExecutable);
    final bundledPython = p.join(installDir, 'python', 'python.exe');
    final useBundle =
        Platform.isWindows &&
        p.equals(p.absolute(backendDirectory), p.join(installDir, 'backend')) &&
        File(bundledPython).existsSync();
    final candidates = override != null && override.isNotEmpty
        ? [override]
        : useBundle
        ? [bundledPython]
        : Platform.isWindows
        ? ['python', 'py', 'python3']
        : ['python3', 'python'];

    var stopping = false;
    final cancellation = cancelled?.then((_) {
      stopping = true;
    });
    Object? lastError;
    for (final candidate in candidates) {
      if (stopping) break;
      final Process process;
      try {
        process = await Process.start(
          candidate,
          [
            if (candidate == 'py') '-3',
            if (candidate == bundledPython) '-B',
            '-m',
            'simulator.server',
            '--desktop',
          ],
          workingDirectory: backendDirectory,
          environment: environment,
        );
      } on ProcessException catch (error) {
        lastError = error;
        continue;
      }

      final handle = BackendProcess._(
        process,
        backendDirectory,
        instance,
        onLog,
      );
      var keep = false;
      try {
        final ready = await Future.any([
          handle._ready.future,
          if (cancellation != null) cancellation.then((_) => null),
        ]).timeout(const Duration(seconds: 15));
        if (ready != null && handle.isRunning && !stopping) {
          handle.port = ready.port;
          handle.executable = ready.executable;
          if (onExit != null) unawaited(handle.exitCode.then(onExit));
          keep = true;
          return handle;
        }
        if (!stopping) {
          lastError = '$candidate exited with code ${await handle.exitCode}';
        }
      } finally {
        if (!keep) await handle.stop();
      }
    }

    if (stopping) throw StateError('Backend startup was cancelled.');
    throw StateError(
      'No Python interpreter could launch the backend ($lastError). '
      'Set LPC_PYTHON to a Python 3.11+ interpreter with the backend '
      'requirements installed.',
    );
  }

  static String? _locateBackendDirectory() {
    final fromEnvironment = Platform.environment['LPC_BACKEND_DIR'];

    if (fromEnvironment != null &&
        File('$fromEnvironment/simulator/server.py').existsSync()) {
      return fromEnvironment;
    }

    final current = Directory.current.path;

    final candidates = [
      p.join(p.dirname(Platform.resolvedExecutable), 'backend'),
      '$current/backend',
      '${_parent(current)}/backend',
      '${_parent(_parent(current))}/backend',
    ];

    for (final candidate in candidates) {
      if (File('$candidate/simulator/server.py').existsSync()) {
        return candidate;
      }
    }

    return null;
  }

  static String _parent(String path) {
    final index = path.lastIndexOf(Platform.pathSeparator);

    return index <= 0 ? path : path.substring(0, index);
  }

  Future<void> stop() => _stopping ??= _stop();

  Future<void> _stop() async {
    unawaited(_process.stdin.close().catchError((Object _) {}));
    try {
      await exitCode.timeout(const Duration(seconds: 4));
    } on TimeoutException {
      _process.kill(ProcessSignal.sigkill);
      await exitCode.timeout(const Duration(seconds: 2));
    }
  }
}

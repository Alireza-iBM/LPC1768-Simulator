
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

import 'backend_api.dart';

/// Backend process status as seen by the Flutter application.
enum BackendStatus {
  idle,
  starting,
  ready,
  error,
}

/// Launches and supervises the existing Python/Flask backend as a child
/// process bound to loopback, and exposes the authoritative board state.
///
/// The controller never invents hardware state locally; everything shown in
/// the UI comes from `/api/info` and `/api/state`.
class BackendController extends ChangeNotifier {
  BackendController({this.host = '127.0.0.1', this.port = 8765});

  final String host;
  final int port;

  BackendStatus status = BackendStatus.idle;

  String? lastError;

  /// Board identity reported by `/api/info`.
  String? boardName;

  String? boardModel;

  String? backendDescription;

  /// Latest authoritative state snapshot from `/api/state`.
  Map<String, dynamic>? snapshot;

  /// Last portion of the backend process output, for diagnostics.
  String processLogs = '';

  bool _disposed = false;

  Timer? _pollTimer;

  BackendProcess? _process;

  BackendApi? _api;

  bool get isReady => status == BackendStatus.ready;

  bool get isBusy => status == BackendStatus.starting;

  /// True when the state reports OM11043; the UI must not show ALS trainer
  /// peripherals (LCD, seven-segment, jumpers, switches) for this board.
  bool get isOm11043Board => boardModel == 'OM11043';

  BoardSnapshot get board => BoardSnapshot(snapshot ?? const {});

  /// Starts the backend child process and waits until it is ready.
  ///
  /// Skipped automatically under `flutter test`; the widget test only checks
  /// that the shell builds.
  Future<void> start() async {
    if (Platform.environment.containsKey('FLUTTER_TEST')) {
      return;
    }

    if (status == BackendStatus.starting || isReady) {
      return;
    }

    _setStatus(BackendStatus.starting, error: null);

    try {
      _process = await BackendProcess.launch(
        onExit: _onProcessExit,
        onLog: _appendLog,
      );
    } catch (error) {
      _setStatus(
        BackendStatus.error,
        error: 'Could not start the backend process: $error',
      );
      return;
    }

    final api = _api = BackendApi(host: host, port: port);

    // The Flask server binds and imports slowly on first start; poll the
    // info endpoint instead of assuming readiness.
    for (var attempt = 0; attempt < 30; attempt++) {
      if (_process?.isRunning == false) {
        _setStatus(
          BackendStatus.error,
          error: 'The backend process exited during startup. '
              '${_lastLogs()}',
        );
        return;
      }

      try {
        final info = await api.getInfo();

        _applyInfo(info);
        _setStatus(BackendStatus.ready, error: null);
        _beginPolling();
        unawaited(_pollState());
        return;
      } on ApiException catch (error) {
        await Future<void>.delayed(const Duration(milliseconds: 500));
        if (error.statusCode >= 500) {
          lastError = error.message;
          notifyListeners();
        }
      } catch (_) {
        await Future<void>.delayed(const Duration(milliseconds: 500));
      }
    }

    _setStatus(
      BackendStatus.error,
      error: 'The backend did not become ready in time. ${_lastLogs()}',
    );
  }

  /// Stops the child process and returns to the idle state.
  Future<void> stop() async {
    _pollTimer?.cancel();
    _pollTimer = null;
    await _process?.stop();
    _process = null;
    _api = null;
    snapshot = null;
    _setStatus(BackendStatus.idle, error: null);
  }

  // -------------------------------------------------------------------
  // Backend operations. Each one returns the authoritative state and
  // rethrows API errors so the calling page can show the real message.
  // -------------------------------------------------------------------

  Future<Map<String, dynamic>> compile(String source) async {
    return _command(() => _requireApi().compile(source));
  }

  Future<Map<String, dynamic>> loadFirmware(String hex, String name) async {
    return _command(() => _requireApi().loadFirmware(hex, name));
  }

  Future<Map<String, dynamic>> control(String action) async {
    return _command(() => _requireApi().control(action));
  }

  Future<Map<String, dynamic>> uartReceive(String text) async {
    return _command(() => _requireApi().uartReceive(text));
  }

  Future<Map<String, dynamic>> uartDrainTransmit() async {
    return _command(() => _requireApi().uartDrainTransmit());
  }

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
    final result = await action();

    if (result['state'] is Map<String, dynamic>) {
      snapshot = result['state'] as Map<String, dynamic>;
      notifyListeners();
    }

    return result;
  }

  // -------------------------------------------------------------------
  // Internals
  // -------------------------------------------------------------------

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
  }

  void _beginPolling() {
    _pollTimer?.cancel();
    _pollTimer = Timer.periodic(
      const Duration(milliseconds: 400),
      (_) => unawaited(_pollState()),
    );
  }

  Future<void> _pollState() async {
    if (!isReady || _api == null) {
      return;
    }

    try {
      final state = await _api!.getState();

      if (_stateChanged(state)) {
        snapshot = state;
        notifyListeners();
      }
    } on ApiException {
      // A single failed poll is not fatal; the process-exit handler and the
      // operation error paths surface real failures.
    }
  }

  bool _stateChanged(Map<String, dynamic> state) {
    if (snapshot == null) {
      return true;
    }

    return jsonEncode(state) != jsonEncode(snapshot);
  }

  void _onProcessExit(int exitCode) {
    if (_disposed || status == BackendStatus.idle) {
      return;
    }

    _pollTimer?.cancel();
    _pollTimer = null;
    _api = null;
    snapshot = null;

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
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _pollTimer?.cancel();
    unawaited(_process?.stop());
    _process = null;
    super.dispose();
  }
}

/// Typed view over the authoritative `/api/state` snapshot.
///
/// Only fields the OM11043 model actually returns are modeled; everything
/// absent from a snapshot reads as unavailable.
class BoardSnapshot {
  const BoardSnapshot(this.raw);

  final Map<String, dynamic> raw;

  bool get isEmpty => raw.isEmpty;

  String? get boardModel => raw['boardModel'] as String?;

  String? get boardName => raw['boardName'] as String?;

  String get status => raw['status'] as String? ?? 'unknown';

  bool get loaded => raw['loaded'] == true;

  String? get firmwareName => raw['firmwareName'] as String?;

  String? get diagnostics => raw['diagnostics'] as String?;

  String? get error => raw['error'] as String?;

  String? get programCounter => raw['pc'] as String?;

  num get ticks => raw['ticks'] is num ? raw['ticks'] as num : 0;

  num get elapsedSeconds =>
      raw['elapsedSeconds'] is num ? raw['elapsedSeconds'] as num : 0;

  /// Onboard LEDs with their simulated MCU GPIO output level.
  ///
  /// `output` is 0/1 when the pin is driven as GPIO, otherwise null.
  /// `on` is the physical illumination and is always null: the active
  /// polarity of the onboard LEDs is not verified.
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

  /// GPIO ports 0-4 with direction/latch/value as hex strings.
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

  /// UART1 state as reported by the backend (fifoSize, rxCount, txCount).
  Map<String, dynamic>? get uart1 {
    final value = raw['uart1'];

    return value is Map<String, dynamic> ? value : null;
  }

  /// Per-pin direction/latch/value for one GPIO port from the snapshot.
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

/// One onboard LED as reported by the backend snapshot.
class BoardLed {
  const BoardLed(this.raw);

  final Map<String, dynamic> raw;

  String? get id => raw['id'] as String?;

  String? get gpio => raw['gpio'] as String?;

  int? get output => raw['output'] is int ? raw['output'] as int : null;

  bool? get on => raw['on'] is bool ? raw['on'] as bool : null;
}

/// Launches the Python Flask backend as a supervised child process.
class BackendProcess {
  const BackendProcess._(
    this._process,
    this.backendDirectory,
    this.executable, {
    required this.onExit,
    required this.onLog,
  });

  final Process _process;

  final String backendDirectory;

  final String executable;

  final void Function(int exitCode) onExit;

  final void Function(String output) onLog;

  bool get isRunning => _isRunning;

  bool _isRunning = true;

  /// Resolves the backend directory and Python interpreter, then starts
  /// `python -m simulator.server` with `LPC_BOARD_MODEL=om11043`.
  static Future<BackendProcess> launch({
    required void Function(int exitCode) onExit,
    required void Function(String output) onLog,
  }) async {
    final backendDirectory = _locateBackendDirectory();

    if (backendDirectory == null) {
      throw StateError(
        'The backend directory was not found. Set LPC_BACKEND_DIR to the '
        'checkout folder that contains simulator/server.py.',
      );
    }

    final environment = {
      ...Platform.environment,
      'LPC_BOARD_MODEL': 'om11043',
      if (Platform.environment['LPC_LAB_PORT'] == null) 'LPC_LAB_PORT': '8765',
    };

    final candidates = Platform.isWindows
        ? ['python', 'python3']
        : ['python3', 'python'];

    Object? lastError;

    for (final executable in candidates) {
      try {
        final process = await Process.start(
          executable,
          const ['-m', 'simulator.server'],
          workingDirectory: backendDirectory,
          environment: environment,
          mode: ProcessStartMode.normal,
        );

        process.stdout.transform(utf8.decoder).listen(onLog);
        process.stderr.transform(utf8.decoder).listen(onLog);

        final handle = BackendProcess._(
          process,
          backendDirectory,
          executable,
          onExit: onExit,
          onLog: onLog,
        );

        unawaited(
          process.exitCode.then((code) {
            handle._isRunning = false;
            onExit(code);
          }),
        );

        return handle;
      } catch (error) {
        lastError = error;
      }
    }

    throw StateError(
      'No Python interpreter could launch the backend ($lastError). '
      'Set LPC_PYTHON to a Python 3.11+ interpreter with the backend '
      'requirements installed.',
    );
  }

  /// Finds the checkout folder containing `simulator/server.py`.
  ///
  /// Order: `LPC_BACKEND_DIR`, then the current directory and its two
  /// parents (covers `flutter run` from the app folder and the repo root).
  static String? _locateBackendDirectory() {
    final fromEnvironment = Platform.environment['LPC_BACKEND_DIR'];

    if (fromEnvironment != null &&
        File('$fromEnvironment/simulator/server.py').existsSync()) {
      return fromEnvironment;
    }

    final current = Directory.current.path;

    final candidates = [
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

  /// Kills the child process. `Future` so callers can await cleanup.
  Future<void> stop() async {
    _process.kill();
    await _process.exitCode.timeout(
      const Duration(seconds: 3),
      onTimeout: () {
        _process.kill(ProcessSignal.sigkill);
        return -1;
      },
    );
  }
}

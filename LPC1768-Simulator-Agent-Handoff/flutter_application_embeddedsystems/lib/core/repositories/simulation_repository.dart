
import 'dart:io';

import '../backend/backend_api.dart';
import '../backend/backend_controller.dart';
import '../models/build_result_model.dart';
import '../models/simulation_model.dart';
import 'build_repository.dart';

abstract class SimulationRepository {
  Future<SimulationModel> startSimulation({
    required String projectId,
    required String microcontroller,
  });

  Future<SimulationModel?> getSimulation(String simulationId);

  Future<SimulationModel> pauseSimulation(String simulationId);

  Future<SimulationModel> resumeSimulation(String simulationId);

  Future<SimulationModel> stopSimulation(String simulationId);
}

class MockSimulationRepository implements SimulationRepository {
  final Map<String, SimulationModel> _simulations = {};

  @override
  Future<SimulationModel> startSimulation({
    required String projectId,
    required String microcontroller,
  }) async {
    final now = DateTime.now();

    final simulation = SimulationModel(
      id: 'simulation-${now.microsecondsSinceEpoch}',
      projectId: projectId,
      microcontroller: microcontroller,
      status: SimulationStatus.running,
      registers: const {
        'R0': '0x00000000',
        'R1': '0x00000000',
        'R2': '0x00000000',
        'R3': '0x00000000',
        'PC': '0x00000000',
        'SP': '0x10000000',
      },
      programCounter: 0,
      cycleCount: 0,
      startedAt: now,
      lastUpdatedAt: now,
    );

    _simulations[simulation.id] = simulation;

    return simulation;
  }

  @override
  Future<SimulationModel?> getSimulation(String simulationId) async {
    return _simulations[simulationId];
  }

  @override
  Future<SimulationModel> pauseSimulation(String simulationId) async {
    final simulation = _getExistingSimulation(simulationId);

    final updatedSimulation = simulation.copyWith(
      status: SimulationStatus.paused,
      lastUpdatedAt: DateTime.now(),
    );

    _simulations[simulationId] = updatedSimulation;

    return updatedSimulation;
  }

  @override
  Future<SimulationModel> resumeSimulation(String simulationId) async {
    final simulation = _getExistingSimulation(simulationId);

    final updatedSimulation = simulation.copyWith(
      status: SimulationStatus.running,
      lastUpdatedAt: DateTime.now(),
    );

    _simulations[simulationId] = updatedSimulation;

    return updatedSimulation;
  }

  @override
  Future<SimulationModel> stopSimulation(String simulationId) async {
    final simulation = _getExistingSimulation(simulationId);

    final updatedSimulation = simulation.copyWith(
      status: SimulationStatus.stopped,
      lastUpdatedAt: DateTime.now(),
    );

    _simulations[simulationId] = updatedSimulation;

    return updatedSimulation;
  }

  SimulationModel _getExistingSimulation(String simulationId) {
    final simulation = _simulations[simulationId];

    if (simulation == null) {
      throw Exception('Simulation not found');
    }

    return simulation;
  }
}


/// Simulation repository backed by the running Flask backend.
///
/// Run/pause/resume/stop are forwarded to `/api/control` and every state
/// read comes from the backend snapshot, never from local state.
class LiveSimulationRepository implements SimulationRepository {
  LiveSimulationRepository(this._backend);

  final BackendController _backend;

  SimulationModel _current() {
    final snapshot = _backend.board;

    final startedAt = DateTime.now();

    final status = switch (snapshot.status) {
      'running' => SimulationStatus.running,
      'paused' => SimulationStatus.paused,
      'error' => SimulationStatus.error,
      _ => SimulationStatus.stopped,
    };

    return SimulationModel(
      id: 'backend',
      projectId: 'om11043',
      microcontroller: snapshot.boardModel ?? 'OM11043',
      status: status,
      registers: {
        if (snapshot.programCounter != null) 'PC': snapshot.programCounter!,
        'TICKS': '${snapshot.ticks}',
      },
      programCounter: 0,
      cycleCount: snapshot.ticks.toInt(),
      startedAt: startedAt,
      lastUpdatedAt: startedAt,
      errorMessage: snapshot.error,
    );
  }

  @override
  Future<SimulationModel> startSimulation({
    required String projectId,
    required String microcontroller,
  }) async {
    return _control('run');
  }

  @override
  Future<SimulationModel?> getSimulation(String simulationId) async {
    if (!_backend.isReady || _backend.board.isEmpty) {
      return null;
    }

    return _current();
  }

  @override
  Future<SimulationModel> pauseSimulation(String simulationId) async {
    return _control('pause');
  }

  @override
  Future<SimulationModel> resumeSimulation(String simulationId) async {
    return _control('run');
  }

  @override
  Future<SimulationModel> stopSimulation(String simulationId) async {
    return _control('stop');
  }

  Future<SimulationModel> _control(String action) async {
    await _backend.control(action);

    return _current();
  }
}

/// Compile repository backed by the backend's `/api/compile` endpoint.
class LiveBuildRepository implements BuildRepository {
  LiveBuildRepository(this._backend);

  final BackendController _backend;

  final Map<String, BuildResultModel> _lastBuilds = {};

  @override
  Future<BuildResultModel> buildProject({
    required String projectId,
    required String sourcePath,
    required String microcontroller,
  }) async {
    final startedAt = DateTime.now();

    try {
      final source = await File(sourcePath).readAsString();
      final result = await _backend.compile(source);
      final diagnostics = result['diagnostics'] as String? ?? '';

      final build = BuildResultModel(
        id: 'build-${startedAt.microsecondsSinceEpoch}',
        status: BuildStatus.success,
        message:
            diagnostics.isEmpty ? 'Compiled and loaded firmware.' : diagnostics,
        errors: const [],
        warnings: const [],
        startedAt: startedAt,
        finishedAt: DateTime.now(),
        durationMs: DateTime.now().difference(startedAt).inMilliseconds,
      );

      _lastBuilds[projectId] = build;

      return build;
    } on ApiException catch (error) {
      final build = BuildResultModel(
        id: 'build-${startedAt.microsecondsSinceEpoch}',
        status: BuildStatus.failed,
        message: error.message,
        errors: [error.message],
        warnings: const [],
        startedAt: startedAt,
        finishedAt: DateTime.now(),
        durationMs: DateTime.now().difference(startedAt).inMilliseconds,
      );

      _lastBuilds[projectId] = build;

      return build;
    }
  }

  @override
  Future<BuildResultModel?> getLastBuild(String projectId) async {
    return _lastBuilds[projectId];
  }
}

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
      programCounter: int.parse(
        snapshot.programCounter ?? (throw StateError('PC unavailable')),
      ),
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
        message: diagnostics.isEmpty
            ? 'Compiled and loaded firmware.'
            : diagnostics,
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

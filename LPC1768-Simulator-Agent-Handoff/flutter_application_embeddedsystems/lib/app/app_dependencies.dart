
import 'package:flutter/widgets.dart';

import '../core/backend/backend_controller.dart';
import '../core/repositories/project_repository.dart';
import '../core/repositories/build_repository.dart';
import '../core/repositories/simulation_repository.dart';

class AppDependencies {
  final BackendController backend;

  final ProjectRepository projectRepository;
  final BuildRepository buildRepository;
  final SimulationRepository simulationRepository;

  const AppDependencies({
    required this.backend,
    required this.projectRepository,
    required this.buildRepository,
    required this.simulationRepository,
  });

  /// Repositories bound to the running backend.
  factory AppDependencies.live(BackendController backend) {
    return AppDependencies(
      backend: backend,
      projectRepository: MockProjectRepository(),
      buildRepository: LiveBuildRepository(backend),
      simulationRepository: LiveSimulationRepository(backend),
    );
  }

  /// Repositories used while the backend is starting or unavailable.
  ///
  /// Simulation controls in this state are disabled in the UI; nothing
  /// pretends to be backend state.
  factory AppDependencies.offline(BackendController backend) {
    return AppDependencies(
      backend: backend,
      projectRepository: MockProjectRepository(),
      buildRepository: MockBuildRepository(),
      simulationRepository: MockSimulationRepository(),
    );
  }
}

class AppDependenciesScope extends InheritedWidget {
  final AppDependencies dependencies;

  const AppDependenciesScope({
    super.key,
    required this.dependencies,
    required super.child,
  });

  static AppDependencies of(BuildContext context) {
    final scope = context
        .dependOnInheritedWidgetOfExactType<AppDependenciesScope>();

    if (scope == null) {
      throw StateError(
        'AppDependenciesScope not found in widget tree.',
      );
    }

    return scope.dependencies;
  }

  @override
  bool updateShouldNotify(AppDependenciesScope oldWidget) {
    return dependencies != oldWidget.dependencies;
  }
}

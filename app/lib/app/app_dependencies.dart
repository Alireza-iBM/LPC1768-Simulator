import 'package:flutter/widgets.dart';

import '../core/backend/backend_controller.dart';
import '../core/repositories/project_repository.dart';
import '../core/repositories/build_repository.dart';
import '../core/repositories/simulation_repository.dart';
import 'user_settings.dart';

class AppDependencies {
  static final projects = SessionProjectRepository();
  final BackendController backend;
  final UserSettings? settings;

  final ProjectRepository projectRepository;
  final BuildRepository buildRepository;
  final SimulationRepository simulationRepository;

  const AppDependencies({
    required this.backend,
    this.settings,
    required this.projectRepository,
    required this.buildRepository,
    required this.simulationRepository,
  });

  factory AppDependencies.live(
    BackendController backend, {
    UserSettings? settings,
  }) {
    return AppDependencies(
      backend: backend,
      settings: settings,
      projectRepository: projects,
      buildRepository: LiveBuildRepository(backend),
      simulationRepository: LiveSimulationRepository(backend),
    );
  }

  factory AppDependencies.offline(BackendController backend) {
    return AppDependencies(
      backend: backend,
      projectRepository: projects,
      buildRepository: LiveBuildRepository(backend),
      simulationRepository: LiveSimulationRepository(backend),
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
      throw StateError('AppDependenciesScope not found in widget tree.');
    }

    return scope.dependencies;
  }

  @override
  bool updateShouldNotify(AppDependenciesScope oldWidget) {
    return dependencies != oldWidget.dependencies;
  }
}

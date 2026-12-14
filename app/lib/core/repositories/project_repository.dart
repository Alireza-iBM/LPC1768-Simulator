
import '../models/project_model.dart';

abstract class ProjectRepository {
  Future<List<ProjectModel>> getProjects();

  Future<ProjectModel?> getProjectById(String id);

  Future<ProjectModel> createProject({
    required String name,
    required String path,
    required String microcontroller,
  });

  Future<ProjectModel> updateProject(ProjectModel project);

  Future<void> deleteProject(String id);
}

class MockProjectRepository implements ProjectRepository {
  final List<ProjectModel> _projects = [
    ProjectModel(
      id: 'project-1',
      name: 'LPC1768 LED Project',
      path: 'D:/EmbeddedProjects/LPC1768_LED',
      microcontroller: 'LPC1768',
      createdAt: DateTime(2026, 11, 20),
      updatedAt: DateTime(2026, 11, 25),
    ),
    ProjectModel(
      id: 'project-2',
      name: 'GPIO Test',
      path: 'D:/EmbeddedProjects/GPIO_Test',
      microcontroller: 'LPC1768',
      createdAt: DateTime(2026, 11, 22),
      updatedAt: DateTime(2026, 11, 26),
    ),
  ];

  @override
  Future<List<ProjectModel>> getProjects() async {
    return List.unmodifiable(_projects);
  }

  @override
  Future<ProjectModel?> getProjectById(String id) async {
    try {
      return _projects.firstWhere((project) => project.id == id);
    } catch (_) {
      return null;
    }
  }

  @override
  Future<ProjectModel> createProject({
    required String name,
    required String path,
    required String microcontroller,
  }) async {
    final now = DateTime.now();

    final project = ProjectModel(
      id: 'project-${now.microsecondsSinceEpoch}',
      name: name,
      path: path,
      microcontroller: microcontroller,
      createdAt: now,
      updatedAt: now,
    );

    _projects.add(project);

    return project;
  }

  @override
  Future<ProjectModel> updateProject(ProjectModel project) async {
    final index = _projects.indexWhere(
      (item) => item.id == project.id,
    );

    if (index == -1) {
      throw Exception('Project not found');
    }

    _projects[index] = project;

    return project;
  }

  @override
  Future<void> deleteProject(String id) async {
    _projects.removeWhere((project) => project.id == id);
  }
}

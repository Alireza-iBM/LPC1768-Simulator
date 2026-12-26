import 'dart:io';

import 'package:path/path.dart' as p;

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

class SessionProjectRepository implements ProjectRepository {
  final List<ProjectModel> _projects = [];
  void restore(Iterable<ProjectModel> items) {
    _projects
      ..clear()
      ..addAll(items);
  }

  void touch(ProjectModel item) {
    _projects.removeWhere((old) => p.equals(old.path, item.path));
    _projects.insert(0, item);
  }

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

    touch(project);

    return project;
  }

  @override
  Future<ProjectModel> updateProject(ProjectModel project) async {
    final index = _projects.indexWhere((item) => item.id == project.id);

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

Future<ProjectModel> openExistingProject(
  ProjectRepository repository,
  String path,
) async {
  final folder = Directory(p.normalize(p.absolute(path)));
  if (!await folder.exists())
    throw const FileSystemException('Project directory does not exist.');
  await folder.list(followLinks: false).take(1).drain<void>();
  for (final item in await repository.getProjects()) {
    if (p.equals(item.path, folder.path)) return item;
  }
  return repository.createProject(
    name: p.basename(folder.path),
    path: folder.path,
    microcontroller: 'LPC1768',
  );
}

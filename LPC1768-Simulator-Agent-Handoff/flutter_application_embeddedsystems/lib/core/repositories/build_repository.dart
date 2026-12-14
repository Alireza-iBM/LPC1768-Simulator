
import '../models/build_result_model.dart';

abstract class BuildRepository {
  Future<BuildResultModel> buildProject({
    required String projectId,
    required String sourcePath,
    required String microcontroller,
  });

  Future<BuildResultModel?> getLastBuild(String projectId);
}

class MockBuildRepository implements BuildRepository {
  final Map<String, BuildResultModel> _buildResults = {};

  @override
  Future<BuildResultModel> buildProject({
    required String projectId,
    required String sourcePath,
    required String microcontroller,
  }) async {
    final startedAt = DateTime.now();

    // Simulate build processing time.
    await Future.delayed(const Duration(seconds: 2));

    final result = BuildResultModel(
      id: 'build-${startedAt.microsecondsSinceEpoch}',
      status: BuildStatus.success,
      message: 'Build completed successfully.',
      errors: const [],
      warnings: const [],
      startedAt: startedAt,
      finishedAt: DateTime.now(),
      durationMs: 2000,
      outputPath: '$sourcePath/build/output.elf',
    );

    _buildResults[projectId] = result;

    return result;
  }

  @override
  Future<BuildResultModel?> getLastBuild(String projectId) async {
    return _buildResults[projectId];
  }
}

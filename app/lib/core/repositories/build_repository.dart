import '../models/build_result_model.dart';

abstract class BuildRepository {
  Future<BuildResultModel> buildProject({
    required String projectId,
    required String sourcePath,
    required String microcontroller,
  });

  Future<BuildResultModel?> getLastBuild(String projectId);
}

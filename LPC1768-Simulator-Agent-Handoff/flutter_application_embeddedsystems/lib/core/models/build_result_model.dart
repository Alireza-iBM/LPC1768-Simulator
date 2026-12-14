
enum BuildStatus {
  success,
  failed,
  running,
  cancelled,
}

class BuildResultModel {
  final String id;
  final BuildStatus status;
  final String message;
  final List<String> errors;
  final List<String> warnings;
  final DateTime startedAt;
  final DateTime? finishedAt;
  final int? durationMs;
  final String? outputPath;

  const BuildResultModel({
    required this.id,
    required this.status,
    required this.message,
    this.errors = const [],
    this.warnings = const [],
    required this.startedAt,
    this.finishedAt,
    this.durationMs,
    this.outputPath,
  });

  // Create a BuildResultModel from JSON data.
  factory BuildResultModel.fromJson(Map<String, dynamic> json) {
    return BuildResultModel(
      id: json['id'] as String,
      status: BuildStatus.values.firstWhere(
        (value) => value.name == json['status'],
        orElse: () => BuildStatus.failed,
      ),
      message: json['message'] as String,
      errors: List<String>.from(json['errors'] ?? []),
      warnings: List<String>.from(json['warnings'] ?? []),
      startedAt: DateTime.parse(json['startedAt'] as String),
      finishedAt: json['finishedAt'] != null
          ? DateTime.parse(json['finishedAt'] as String)
          : null,
      durationMs: json['durationMs'] as int?,
      outputPath: json['outputPath'] as String?,
    );
  }

  // Convert BuildResultModel to JSON data.
  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'status': status.name,
      'message': message,
      'errors': errors,
      'warnings': warnings,
      'startedAt': startedAt.toIso8601String(),
      'finishedAt': finishedAt?.toIso8601String(),
      'durationMs': durationMs,
      'outputPath': outputPath,
    };
  }

  // Create a copy with updated values.
  BuildResultModel copyWith({
    String? id,
    BuildStatus? status,
    String? message,
    List<String>? errors,
    List<String>? warnings,
    DateTime? startedAt,
    DateTime? finishedAt,
    int? durationMs,
    String? outputPath,
  }) {
    return BuildResultModel(
      id: id ?? this.id,
      status: status ?? this.status,
      message: message ?? this.message,
      errors: errors ?? this.errors,
      warnings: warnings ?? this.warnings,
      startedAt: startedAt ?? this.startedAt,
      finishedAt: finishedAt ?? this.finishedAt,
      durationMs: durationMs ?? this.durationMs,
      outputPath: outputPath ?? this.outputPath,
    );
  }
}

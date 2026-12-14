
class ProjectModel {
  final String id;
  final String name;
  final String path;
  final String microcontroller;
  final DateTime createdAt;
  final DateTime updatedAt;

  const ProjectModel({
    required this.id,
    required this.name,
    required this.path,
    required this.microcontroller,
    required this.createdAt,
    required this.updatedAt,
  });

  // Create a ProjectModel from JSON data.
  factory ProjectModel.fromJson(Map<String, dynamic> json) {
    return ProjectModel(
      id: json['id'] as String,
      name: json['name'] as String,
      path: json['path'] as String,
      microcontroller: json['microcontroller'] as String,
      createdAt: DateTime.parse(json['createdAt'] as String),
      updatedAt: DateTime.parse(json['updatedAt'] as String),
    );
  }

  // Convert ProjectModel to JSON data.
  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'name': name,
      'path': path,
      'microcontroller': microcontroller,
      'createdAt': createdAt.toIso8601String(),
      'updatedAt': updatedAt.toIso8601String(),
    };
  }

  // Create a copy with updated values.
  ProjectModel copyWith({
    String? id,
    String? name,
    String? path,
    String? microcontroller,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) {
    return ProjectModel(
      id: id ?? this.id,
      name: name ?? this.name,
      path: path ?? this.path,
      microcontroller: microcontroller ?? this.microcontroller,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }
}

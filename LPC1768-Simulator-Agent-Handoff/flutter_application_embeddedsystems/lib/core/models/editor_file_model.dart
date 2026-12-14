
class EditorFileModel {
  final String id;
  final String name;
  final String path;
  final String extension;
  final String language;
  final String content;
  final bool isModified;
  final DateTime? lastModified;

  const EditorFileModel({
    required this.id,
    required this.name,
    required this.path,
    required this.extension,
    required this.language,
    required this.content,
    this.isModified = false,
    this.lastModified,
  });

  // Create an EditorFileModel from JSON data.
  factory EditorFileModel.fromJson(Map<String, dynamic> json) {
    return EditorFileModel(
      id: json['id'] as String,
      name: json['name'] as String,
      path: json['path'] as String,
      extension: json['extension'] as String,
      language: json['language'] as String,
      content: json['content'] as String,
      isModified: json['isModified'] as bool? ?? false,
      lastModified: json['lastModified'] != null
          ? DateTime.parse(json['lastModified'] as String)
          : null,
    );
  }

  // Convert EditorFileModel to JSON data.
  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'name': name,
      'path': path,
      'extension': extension,
      'language': language,
      'content': content,
      'isModified': isModified,
      'lastModified': lastModified?.toIso8601String(),
    };
  }

  // Create a copy with updated values.
  EditorFileModel copyWith({
    String? id,
    String? name,
    String? path,
    String? extension,
    String? language,
    String? content,
    bool? isModified,
    DateTime? lastModified,
  }) {
    return EditorFileModel(
      id: id ?? this.id,
      name: name ?? this.name,
      path: path ?? this.path,
      extension: extension ?? this.extension,
      language: language ?? this.language,
      content: content ?? this.content,
      isModified: isModified ?? this.isModified,
      lastModified: lastModified ?? this.lastModified,
    );
  }
}

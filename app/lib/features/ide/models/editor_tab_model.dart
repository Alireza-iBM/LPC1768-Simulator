
class EditorTabModel {
  final String id;
  final String name;
  final String relativePath;
  String content;
  String savedContent;

  EditorTabModel({
    required this.id,
    required this.name,
    required this.relativePath,
    required this.content,
    String? savedContent,
  }) : savedContent = savedContent ?? content;

  bool get isDirty => content != savedContent;

  void markAsSaved() {
    savedContent = content;
  }
}

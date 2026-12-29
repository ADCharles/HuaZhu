class StudentWorkbookItem {
  const StudentWorkbookItem({
    required this.serial,
    required this.name,
    required this.relativePath,
  });

  final String serial;
  final String name;

  final String relativePath;

  String get fileName => relativePath.split('/').last;
}

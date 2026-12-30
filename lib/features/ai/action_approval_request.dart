class AiActionApprovalRequest {
  const AiActionApprovalRequest({
    required this.id,
    required this.title,
    required this.details,
    this.models = const [],
  });
  final int id;
  final List<String> models;
  final String title, details;
  Map<String, Object?> toJson() => {
    'id': id,
    if (models.isNotEmpty) 'models': models,
    'title': title,
    'details': details,
  };
  factory AiActionApprovalRequest.fromJson(Map json) => AiActionApprovalRequest(
    id: json['id'] as int,
    models: (json['models'] as List?)?.whereType<String>().toList() ?? const [],
    title: json['title'] as String,
    details: json['details'] as String,
  );
}

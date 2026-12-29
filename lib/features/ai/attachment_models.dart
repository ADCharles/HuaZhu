enum AiAttachmentKind { image, pdf, document, text }

class AiAttachmentSummary {
  const AiAttachmentSummary({
    required this.id,
    required this.name,
    required this.mimeType,
    required this.byteLength,
    required this.kind,
    this.partialText = false,
    this.imageNumber,
  });
  final String id;
  final String name;
  final String mimeType;
  final int byteLength;
  final AiAttachmentKind kind;
  final bool partialText;
  final int? imageNumber;
  String get label => imageNumber == null ? name : '第$imageNumber张图片：$name';

  Map<String, Object?> toJson() => {
    'id': id,
    'name': name,
    'mimeType': mimeType,
    'byteLength': byteLength,
    'kind': kind.name,
    'partialText': partialText,
    if (imageNumber != null) 'imageNumber': imageNumber,
  };
  factory AiAttachmentSummary.fromJson(Map value) => AiAttachmentSummary(
    id: value['id'] as String,
    name: value['name'] as String,
    mimeType: value['mimeType'] as String,
    byteLength: value['byteLength'] as int,
    kind: AiAttachmentKind.values.byName(value['kind'] as String),
    partialText: value['partialText'] == true,
    imageNumber: value['imageNumber'] as int?,
  );
}

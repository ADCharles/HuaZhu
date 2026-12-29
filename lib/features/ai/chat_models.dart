import 'attachment_models.dart';

enum AiReasoningEffort {
  off('关闭'),
  low('低'),
  medium('中'),
  high('高'),
  xhigh('更高'),
  max('最高');

  const AiReasoningEffort(this.label);
  final String label;
}

enum AiChatEntryKind { user, assistant, notice }

class AiChatEntry {
  const AiChatEntry({
    required this.entryId,
    required this.kind,
    required this.versions,
    this.currentVersion = 0,
    this.isPending = false,
    this.elapsedMilliseconds,
    this.attachments = const [],
  });

  final String entryId;
  final AiChatEntryKind kind;
  final List<String> versions;
  final int currentVersion;
  final bool isPending;
  final int? elapsedMilliseconds;
  final List<AiAttachmentSummary> attachments;

  String get text => versions[currentVersion];
  int get variantCount => versions.length;

  AiChatEntry select(int index) => AiChatEntry(
    entryId: entryId,
    kind: kind,
    versions: versions,
    attachments: attachments,
    currentVersion: index,
    elapsedMilliseconds: elapsedMilliseconds,
  );

  AiChatEntry revise(String text, {bool pending = false, int? elapsed}) =>
      AiChatEntry(
        entryId: entryId,
        kind: kind,
        versions: [...versions, text],
        currentVersion: versions.length,
        attachments: attachments,
        isPending: pending,
        elapsedMilliseconds: elapsed,
      );

  Map<String, Object?> toJson() => {
    'id': entryId,
    'kind': kind.name,
    'versions': versions,
    'version': currentVersion,
    if (elapsedMilliseconds != null) 'elapsed': elapsedMilliseconds,
    if (attachments.isNotEmpty) 'attachments': attachments,
  };

  factory AiChatEntry.fromJson(Map value) {
    final texts = List<String>.from(value['versions'] as List);
    final index = value['version'] as int;
    if (index < 0 || index >= texts.length) throw const FormatException();
    return AiChatEntry(
      entryId: value['id'] as String,
      kind: AiChatEntryKind.values.byName(value['kind'] as String),
      versions: texts,
      currentVersion: index,
      elapsedMilliseconds: value['elapsed'] as int?,
      attachments: _attachments(value['attachments']),
    );
  }
}

List<AiAttachmentSummary> _attachments(Object? raw) => [
  for (final item in raw as List? ?? const [])
    AiAttachmentSummary.fromJson(item as Map),
];

class AiChatTimelineItem {
  const AiChatTimelineItem.message(this.index, this.entry);
  final int index;
  final AiChatEntry entry;
}

class AiChatSession {
  AiChatSession({
    required this.id,
    this.title = '新对话',
    this.pinned = false,
    this.draft = '',
    this.entries = const [],
    this.staged = const [],
  });
  final String id;
  String title;
  bool pinned;
  String draft;
  List<AiChatEntry> entries;
  List<AiAttachmentSummary> staged;

  bool get isEmptyPlaceholder =>
      entries.isEmpty &&
      draft.trim().isEmpty &&
      staged.isEmpty &&
      !pinned &&
      title == '新对话';

  Map<String, Object?> toJson() => {
    'id': id,
    'title': title,
    'pinned': pinned,
    'draft': draft,
    'entries': entries,
    'staged': staged,
  };

  factory AiChatSession.fromJson(Map value) => AiChatSession(
    id: value['id'] as String,
    title: value['title'] as String,
    pinned: value['pinned'] == true,
    draft: value['draft'] as String? ?? '',
    entries: [
      for (final entry in value['entries'] as List)
        AiChatEntry.fromJson(entry as Map),
    ],
    staged: _attachments(value['staged']),
  );
}

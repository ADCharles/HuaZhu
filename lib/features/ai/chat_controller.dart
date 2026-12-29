import 'dart:async';
import 'dart:convert';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'attachment_models.dart';
import 'chat_models.dart';
import 'local_replies.dart';

class AiChatController extends ChangeNotifier {
  AiChatController() {
    sessions.add(_active);
    unawaited(_load());
  }

  static const configuredModels = localChatModels;
  static const defaultContextLimit = 64000;
  static const minContextLimit = 2048;
  static const maxContextLimit = 67108864;
  static const _storageKey = 'huazhu.local.chat.v1';
  static int _serial = 0;
  static String _id() =>
      '${DateTime.now().microsecondsSinceEpoch}-${_serial++}';

  final sessions = <AiChatSession>[];
  AiChatSession _active = AiChatSession(id: _id());
  final _replies = <String, Timer>{};
  TextEditingController? _input;
  Timer? _draftTimer;
  SharedPreferences? _prefs;
  bool _disposed = false;
  bool loading = true;
  bool saving = false;
  String? memoryError;
  String model = configuredModels.first;
  AiReasoningEffort reasoningEffort = AiReasoningEffort.medium;
  int contextTokenLimit = defaultContextLimit;

  bool get busy => _replies.containsKey(activeSessionId);
  String get activeSessionId => _active.id;
  String get activeConversationTitle => _active.title;
  List<AiChatEntry> get entries => _active.entries;
  Set<String> get runningConversations => _replies.keys.toSet();
  int get estimatedContextTokens => entries
      .fold<int>(0, (total, entry) => total + entry.text.length)
      .clamp(0, contextTokenLimit);

  Future<void> _load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (_disposed) return;
      final raw = prefs.getString(_storageKey);
      if (raw != null) {
        final data = jsonDecode(raw) as Map;
        final loaded = [
          for (final session in data['sessions'] as List)
            AiChatSession.fromJson(session as Map),
        ];
        if (loaded.isNotEmpty) {
          sessions
            ..clear()
            ..addAll(loaded);
          _active = sessions.firstWhere(
            (s) => s.id == data['active'],
            orElse: () => sessions.first,
          );
        }
        if (configuredModels.contains(data['model'])) {
          model = data['model'] as String;
        }
        reasoningEffort = AiReasoningEffort.values.firstWhere(
          (e) => e.name == data['effort'],
          orElse: () => AiReasoningEffort.medium,
        );
        if (data['limit'] case final int limit) {
          contextTokenLimit = limit.clamp(minContextLimit, maxContextLimit);
        }
      }
      _prefs = prefs;
      if (_input?.text.isNotEmpty == true) {
        _active.draft = _input!.text;
      } else {
        _restoreDraft();
      }
    } catch (_) {
      memoryError = '无法读取本地对话记录，本次对话仅在当前页面保留。';
    } finally {
      loading = false;
      if (!_disposed) notifyListeners();
    }
  }

  Future<void> _save() async {
    final prefs = _prefs;
    if (prefs == null) return;
    final previous = memoryError;
    try {
      final ok = await prefs.setString(
        _storageKey,
        jsonEncode({
          'active': activeSessionId,
          'model': model,
          'effort': reasoningEffort.name,
          'limit': contextTokenLimit,
          'sessions': sessions,
        }),
      );
      memoryError = ok ? null : '对话记录保存失败';
    } catch (_) {
      memoryError = '对话记录保存失败';
    }
    if (!_disposed && previous != memoryError) notifyListeners();
  }

  void bindDraft(TextEditingController input) {
    _input = input;
    if (!loading) _restoreDraft();
    input.addListener(_editDraft);
  }

  void unbindDraft(TextEditingController input) {
    if (!identical(input, _input)) return;
    input.removeListener(_editDraft);
    saveDraft();
    _input = null;
  }

  void _restoreDraft() {
    _input?.value = TextEditingValue(
      text: _active.draft,
      selection: TextSelection.collapsed(offset: _active.draft.length),
    );
  }

  void _editDraft() {
    if (loading || _input == null || _active.draft == _input!.text) return;
    _active.draft = _input!.text;
    _draftTimer?.cancel();
    _draftTimer = Timer(const Duration(milliseconds: 450), saveDraft);
  }

  void saveDraft() {
    _draftTimer?.cancel();
    if (!loading && !_disposed) unawaited(_save());
  }

  Future<void> _activate(AiChatSession session) async {
    _active = session;
    attachmentError = null;
    _restoreDraft();
    notifyListeners();
    await _save();
  }

  Future<void> newConversation() async {
    if (loading || _active.isEmptyPlaceholder) return;
    sessions.removeWhere((s) => s.isEmptyPlaceholder);
    final next = AiChatSession(id: _id());
    sessions.insert(0, next);
    await _activate(next);
  }

  Future<void> switchConversation(String id) async {
    if (loading || activeSessionId == id) return;
    final next = sessions.where((s) => s.id == id).firstOrNull;
    if (next == null) return;
    if (_active.isEmptyPlaceholder) sessions.remove(_active);
    await _activate(next);
  }

  Future<void> renameConversation(String id, String name) async {
    final session = sessions.where((s) => s.id == id).firstOrNull;
    if (session == null || name.trim().isEmpty) return;
    session.title = name.trim();
    notifyListeners();
    await _save();
  }

  Future<void> togglePinned(String id) async {
    final session = sessions.where((s) => s.id == id).firstOrNull;
    if (session == null) return;
    session.pinned = !session.pinned;
    notifyListeners();
    await _save();
  }

  Future<void> deleteConversation(String id) async {
    final target = sessions.where((s) => s.id == id).firstOrNull;
    if (target == null) return;
    _replies.remove(id)?.cancel();
    for (final file in [
      ...target.staged,
      ...target.entries.expand((e) => e.attachments),
    ]) {
      _images.remove(file.id);
    }
    sessions.remove(target);
    if (sessions.isEmpty) sessions.add(AiChatSession(id: _id()));
    if (target == _active) {
      await _activate(sessions.first);
    } else {
      notifyListeners();
      await _save();
    }
  }

  Future<void> changeModel(String value) =>
      configure(value, reasoningEffort, contextTokenLimit);

  Future<void> changeEffort(AiReasoningEffort value) =>
      configure(model, value, contextTokenLimit);

  Future<void> configure(
    String value,
    AiReasoningEffort effort,
    int limit,
  ) async {
    if (busy || loading || saving || !configuredModels.contains(value)) return;
    saving = true;
    model = value;
    reasoningEffort = effort;
    contextTokenLimit = limit.clamp(minContextLimit, maxContextLimit);
    notifyListeners();
    await _save();
    saving = false;
    if (!_disposed) notifyListeners();
  }

  Future<void> send(String text) async {
    final input = text.trim();
    if (loading ||
        saving ||
        busy ||
        importingAttachments ||
        (input.isEmpty && _active.staged.isEmpty)) {
      return;
    }
    final message = AiChatEntry(
      entryId: _id(),
      kind: AiChatEntryKind.user,
      versions: [input],
      attachments: _active.staged,
    );
    if (entries.isEmpty && _active.title == '新对话') {
      final title = input.isEmpty
          ? message.attachments.first.name
          : input.split('\n').first;
      _active.title = AiChatConversationApi.mobileTitles
          ? AiChatConversationApi.shortTitle(title)
          : title.characters.take(40).toString();
    }
    _active.staged = const [];
    attachmentError = null;
    _input?.clear();
    _active.draft = '';
    _draftTimer?.cancel();
    _active.entries = [...entries, message];
    sessions
      ..remove(_active)
      ..insert(0, _active);
    _reply(entries.length - 1);
    await _save();
  }

  void _replace(AiChatSession session, int index, AiChatEntry value) {
    session.entries = [...session.entries]..[index] = value;
  }

  void _reply(int question) {
    final session = _active;
    final index = question + 1;
    final original =
        index < entries.length &&
            entries[index].kind == AiChatEntryKind.assistant
        ? entries[index]
        : null;
    final answer = localReply(
      entries: entries,
      question: question,
      variation: original?.variantCount ?? 0,
      model: model,
      effort: reasoningEffort,
      limit: contextTokenLimit,
    );
    if (original == null && index < entries.length) {
      session.entries = [...entries]
        ..insert(
          index,
          AiChatEntry(
            entryId: _id(),
            kind: AiChatEntryKind.assistant,
            versions: [answer],
          ),
        );
      notifyListeners();
      return;
    }
    if (index < entries.length - 1) {
      _replace(session, index, original!.revise(answer));
      notifyListeners();
      return;
    }
    final id = original?.entryId ?? _id();
    final characters = answer.characters;
    final length = characters.length;
    final clock = Stopwatch()..start();
    _replies[session.id] = Timer.periodic(const Duration(milliseconds: 42), (
      timer,
    ) {
      final end = timer.tick * 6;
      final done = end >= length;
      final output = done ? answer : characters.take(end).toString();
      final elapsed = done ? clock.elapsedMilliseconds : null;
      final entry =
          original?.revise(output, pending: !done, elapsed: elapsed) ??
          AiChatEntry(
            entryId: id,
            kind: AiChatEntryKind.assistant,
            versions: [output],
            isPending: !done,
            elapsedMilliseconds: elapsed,
          );
      if (index == session.entries.length) {
        session.entries = [...session.entries, entry];
      } else {
        _replace(session, index, entry);
      }
      if (done) {
        _replies.remove(session.id)?.cancel();
        unawaited(_save());
      }
      if (done || session == _active) notifyListeners();
    });
    notifyListeners();
  }

  void cancel() {
    if (!busy) return;
    _replies.remove(activeSessionId)?.cancel();
    if (entries.last.isPending) {
      _replace(
        _active,
        entries.length - 1,
        entries.last.select(entries.last.currentVersion),
      );
    }
    notifyListeners();
    unawaited(_save());
  }

  Future<bool> submitMessageEdit(String id, String value) async {
    final index = entries.indexWhere((e) => e.entryId == id);
    if (busy ||
        index < 0 ||
        value.trim().isEmpty ||
        entries[index].kind != AiChatEntryKind.user) {
      return false;
    }
    if (entries[index].text == value.trim()) return true;
    _replace(_active, index, entries[index].revise(value.trim()));
    _reply(index);
    await _save();
    return true;
  }

  Future<bool> submitRegeneration(String id) async {
    final index = entries.indexWhere((e) => e.entryId == id);
    if (busy || index < 1 || entries[index].kind != AiChatEntryKind.assistant) {
      return false;
    }
    _reply(index - 1);
    await _save();
    return true;
  }

  Future<void> selectMessageVersion(String id, int version) async {
    final index = entries.indexWhere((e) => e.entryId == id);
    if (busy ||
        index < 0 ||
        version < 0 ||
        version >= entries[index].variantCount) {
      return;
    }
    _replace(_active, index, entries[index].select(version));
    notifyListeners();
    await _save();
  }

  static const _maxAttachments = 6;
  static const _maxImageBytes = 16 * 1024 * 1024;
  static const _imageTypes = XTypeGroup(
    label: '图片',
    extensions: ['png', 'jpg', 'jpeg', 'webp', 'gif'],
    mimeTypes: ['image/*'],
    uniformTypeIdentifiers: ['public.image'],
  );

  final _images = <String, Uint8List>{};
  bool importingAttachments = false;
  String? attachmentError;
  List<AiAttachmentSummary> get stagedAttachments => _active.staged;

  Future<Uint8List?> readAttachmentBytes(String id) async => _images[id];

  void _stage(AiAttachmentSummary summary, [Uint8List? bytes]) {
    if (bytes != null) {
      var total = _images.values.fold<int>(
        bytes.length,
        (n, image) => n + image.length,
      );
      while (total > _maxImageBytes && _images.isNotEmpty) {
        total -= _images.remove(_images.keys.first)!.length;
      }
      _images[summary.id] = bytes;
    }
    _active.staged = [..._active.staged, summary];
  }

  void stageClipboardImage(Uint8List bytes) {
    if (loading || importingAttachments || bytes.isEmpty) return;
    if (stagedAttachments.length >= _maxAttachments) {
      attachmentError = '每条消息最多添加 6 个附件';
    } else if (bytes.length > _maxImageBytes) {
      attachmentError = '图片大小不能超过 16 MB';
    } else {
      attachmentError = null;
      _stage(
        AiAttachmentSummary(
          id: _id(),
          name: '粘贴的图片',
          mimeType: 'image/*',
          byteLength: bytes.length,
          kind: AiAttachmentKind.image,
        ),
        bytes,
      );
      saveDraft();
    }
    notifyListeners();
  }

  Future<void> pickAttachments({required bool imagesOnly}) async {
    if (loading || importingAttachments) return;
    final session = _active;
    importingAttachments = true;
    attachmentError = null;
    notifyListeners();
    try {
      final files = await openFiles(
        acceptedTypeGroups: imagesOnly ? const [_imageTypes] : const [],
      );
      for (final file in files) {
        if (_disposed || session != _active) return;
        if (stagedAttachments.length >= _maxAttachments) {
          attachmentError = '每条消息最多添加 6 个附件';
          break;
        }
        final extension = file.name.split('.').last.toLowerCase();
        final kind = switch (extension) {
          'png' || 'jpeg' || 'jpg' || 'webp' || 'gif' => AiAttachmentKind.image,
          'pdf' => AiAttachmentKind.pdf,
          'txt' || 'md' => AiAttachmentKind.text,
          _ => AiAttachmentKind.document,
        };
        final length = await file.length();
        Uint8List? bytes;
        if (kind == AiAttachmentKind.image) {
          if (length > _maxImageBytes) {
            attachmentError = '图片大小不能超过 16 MB';
            continue;
          }
          bytes = await file.readAsBytes();
        }
        if (_disposed || session != _active) return;
        _stage(
          AiAttachmentSummary(
            id: _id(),
            name: file.name,
            kind: kind,
            byteLength: length,
            mimeType: file.mimeType ?? 'application/octet-stream',
          ),
          bytes,
        );
      }
      saveDraft();
    } catch (_) {
      if (session == _active) attachmentError = '无法读取选中的文件';
    } finally {
      importingAttachments = false;
      if (!_disposed) notifyListeners();
    }
  }

  void removeStagedAttachment(String id) {
    _active.staged = [
      for (final f in _active.staged)
        if (f.id != id) f,
    ];
    _images.remove(id);
    attachmentError = null;
    notifyListeners();
    saveDraft();
  }

  @override
  void dispose() {
    _disposed = true;
    _input?.removeListener(_editDraft);
    _draftTimer?.cancel();
    for (final reply in _replies.values) {
      reply.cancel();
    }
    _images.clear();
    super.dispose();
  }
}

extension AiChatConversationApi on AiChatController {
  static const mobileTitleLimit = 12;
  static bool get mobileTitles =>
      defaultTargetPlatform == TargetPlatform.android ||
      defaultTargetPlatform == TargetPlatform.iOS;

  static String shortTitle(String value) =>
      value.trim().characters.take(mobileTitleLimit).toString().trimRight();
}

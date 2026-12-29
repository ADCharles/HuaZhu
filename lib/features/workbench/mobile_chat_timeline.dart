import 'dart:async';
import 'dart:typed_data';
import 'mobile_messages_models.dart';
import 'mobile_chat_content.dart';

class MobileChatLine {
  const MobileChatLine(
    this.text, {
    this.id = '',
    this.mine = false,
    this.type = 'txt',
    this.state = '',
    this.errorReason = '',
    this.serverId = '',
    this.imageBytes,
    this.timestamp = 0,
  });
  final String text, id, type, state, serverId, errorReason;
  final bool mine;
  final Uint8List? imageBytes;
  final int timestamp;
  MobileChatLine withState(
    String value, {
    String? serverId,
    String? errorReason,
    Uint8List? imageBytes,
  }) => MobileChatLine(
    text,
    id: id,
    mine: mine,
    type: type,
    state: value,
    errorReason: value == '发送失败' || value == '未确认'
        ? errorReason ?? this.errorReason
        : '',
    serverId: serverId ?? this.serverId,
    imageBytes: imageBytes ?? this.imageBytes,
    timestamp: timestamp,
  );
}

List<MobileChatLine> mergeMobileChatLines(
  Iterable<MobileChatLine> previous,
  Iterable<MobileChatLine> incoming,
) {
  final byId = <String, MobileChatLine>{};
  for (final line in [...previous, ...incoming]) {
    final key = line.serverId.isEmpty ? line.id : line.serverId;
    if (key.isEmpty) continue;
    final old = byId[key];
    if (old == null) {
      byId[key] = line;
      continue;
    }
    final state = mobileChatDeliveryState(old.state, line.state);
    byId[key] = MobileChatLine(
      line.text,
      id: old.id,
      mine: line.mine,
      type: line.type,
      state: state,
      errorReason: state == '发送失败' || state == '未确认'
          ? (line.errorReason.isNotEmpty ? line.errorReason : old.errorReason)
          : '',
      serverId: line.serverId.isEmpty ? old.serverId : line.serverId,
      imageBytes: old.imageBytes ?? line.imageBytes,
      timestamp: line.timestamp > 0 ? line.timestamp : old.timestamp,
    );
  }
  final lines = byId.values.toList()
    ..sort((a, b) {
      final time = a.timestamp.compareTo(b.timestamp);
      return time != 0 ? time : a.id.compareTo(b.id);
    });
  return lines.length > 1000 ? lines.sublist(lines.length - 1000) : lines;
}

class MobileChatHistory {
  MobileChatHistory(this.owner, Iterable<MobilePortalContact> contacts)
    : people = Map.unmodifiable({
        for (final contact in contacts) contact.userId: contact,
      });

  final String owner;
  final Map<String, MobilePortalContact> people;
  final _changes = StreamController<String>.broadcast();
  Stream<String> get changes => _changes.stream;
  final _messages = <String, List<MobileChatLine>>{};
  final _unread = <String, int>{};
  final drafts = <String, String>{};

  List<String> get recent => _messages.keys.toList().reversed.toList();
  List<MobileChatLine> lines(String? peer) => _messages[peer] ?? const [];
  int unread(String peer) => _unread[peer] ?? 0;
  int get unreadCount => _unread.values.fold(0, (a, b) => a + b);

  void add(String peer, MobileChatLine line, {bool read = false}) {
    if (!people.containsKey(peer)) {
      throw const MobileMessagesRequestException('找不到联系人');
    }
    final previous = lines(peer);
    final next = [...previous, line];
    if (next.length > 1000) next.removeAt(0);
    _messages.remove(peer);
    _messages[peer] = List.unmodifiable(next);
    if (!line.mine && !read) _unread[peer] = unread(peer) + 1;
    _changes.add(peer);
  }

  void markRead(String peer) {
    if (_unread.remove(peer) != null) _changes.add(peer);
  }
}

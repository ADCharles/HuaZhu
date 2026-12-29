import 'dart:typed_data';

class MobileMessageImage {
  const MobileMessageImage({required this.name, required this.bytes});
  final String name;
  final Uint8List bytes;
}

class MobileMessage {
  const MobileMessage({
    required this.id,
    required this.title,
    required this.body,
    required this.preview,
    this.sender = '',
    this.signatureTime = '',
    this.timestamp = 0,
    this.read = false,
    this.cancelled = false,
    this.authoritative = false,
    this.sent = false,
    this.recipient = '',
    this.recipientIds = const [],
    this.messageType = 0,
    this.appId = '',
    this.appName = '',
    this.richHtml = '',
    this.richStyle = '',
    this.imageUrls = const [],
    this.images = const [],
  });

  final String id;
  final String title;
  final String body;
  final String preview;
  final String sender;
  final String signatureTime;
  final int timestamp;
  final bool read;
  final bool cancelled;
  final bool authoritative;
  final bool sent;
  final String recipient;
  final List<String> recipientIds;
  final int messageType;
  final String appId;
  final String appName;
  final String richHtml;
  final String richStyle;
  final List<String> imageUrls;
  final List<MobileMessageImage> images;

  MobileMessage copyWith({
    String? id,
    String? title,
    String? body,
    String? preview,
    String? sender,
    String? signatureTime,
    int? timestamp,
    bool? read,
    bool? cancelled,
    bool? authoritative,
    bool? sent,
    String? recipient,
    List<String>? recipientIds,
    int? messageType,
    String? appId,
    String? appName,
    String? richHtml,
    String? richStyle,
    List<String>? imageUrls,
    List<MobileMessageImage>? images,
  }) {
    return MobileMessage(
      id: id ?? this.id,
      title: title ?? this.title,
      body: body ?? this.body,
      preview: preview ?? this.preview,
      sender: sender ?? this.sender,
      signatureTime: signatureTime ?? this.signatureTime,
      timestamp: timestamp ?? this.timestamp,
      read: read ?? this.read,
      cancelled: cancelled ?? this.cancelled,
      authoritative: authoritative ?? this.authoritative,
      sent: sent ?? this.sent,
      recipient: recipient ?? this.recipient,
      recipientIds: recipientIds ?? this.recipientIds,
      messageType: messageType ?? this.messageType,
      appId: appId ?? this.appId,
      appName: appName ?? this.appName,
      richHtml: richHtml ?? this.richHtml,
      richStyle: richStyle ?? this.richStyle,
      imageUrls: imageUrls ?? this.imageUrls,
      images: images ?? this.images,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'title': title,
    'body': body,
    'preview': preview,
    'sender': sender,
    'signatureTime': signatureTime,
    'timestamp': timestamp,
    'read': read,
    'cancelled': cancelled,
    'authoritative': authoritative,
    'sent': sent,
    'recipient': recipient,
    'recipientIds': recipientIds,
    'messageType': messageType,
    'appId': appId,
    'appName': appName,
    'richHtml': richHtml,
    'richStyle': richStyle,
    'imageUrls': imageUrls,
  };

  factory MobileMessage.fromJson(Object? value) {
    if (value is! Map) throw const FormatException('消息格式无效');
    final id = value['id']?.toString().trim() ?? '';
    if (id.isEmpty) throw const FormatException('消息缺少编号');
    return MobileMessage(
      id: id,
      title: value['title']?.toString() ?? '消息',
      body: value['body']?.toString() ?? '',
      preview: value['preview']?.toString() ?? '',
      sender: value['sender']?.toString() ?? '',
      signatureTime: value['signatureTime']?.toString() ?? '',
      timestamp: _int(value['timestamp']),
      read: value['read'] == true,
      cancelled: value['cancelled'] == true,
      authoritative: value['authoritative'] == true,
      sent: value['sent'] == true,
      recipient: value['recipient']?.toString() ?? '',
      recipientIds: value['recipientIds'] is List
          ? (value['recipientIds'] as List).map((id) => id.toString()).toList()
          : const [],
      messageType: _int(value['messageType']),
      appId: value['appId']?.toString() ?? '',
      appName: value['appName']?.toString() ?? '',
      richHtml: value['richHtml']?.toString() ?? '',
      richStyle: value['richStyle']?.toString() ?? '',
      imageUrls: value['imageUrls'] is List
          ? (value['imageUrls'] as List).map((e) => e.toString()).toList()
          : const [],
    );
  }
}

class MobileMessagesResult {
  const MobileMessagesResult({
    this.messages = const <MobileMessage>[],
    this.updatedAt,
    this.cached = false,
  });

  final List<MobileMessage> messages;
  final DateTime? updatedAt;
  final bool cached;

  int get unreadCount =>
      messages.where((message) => !message.sent && !message.read).length;

  MobileMessagesResult copyWith({
    List<MobileMessage>? messages,
    DateTime? updatedAt,
    bool? cached,
  }) {
    return MobileMessagesResult(
      messages: messages ?? this.messages,
      updatedAt: updatedAt ?? this.updatedAt,
      cached: cached ?? this.cached,
    );
  }
}

class MobilePortalContact {
  const MobilePortalContact({
    required this.userId,
    required this.name,
    this.jid = '',
    this.organization = '',
    this.phone = '',
    this.avatarUrl = '',
    this.details = const {},
  });

  final String userId;
  final String name;
  final String jid;
  final String organization;
  final String phone;
  final String avatarUrl;
  final Map<String, String> details;
}

class MobilePortalOrganization {
  const MobilePortalOrganization({required this.id, required this.name});
  final String id;
  final String name;
}

class MobilePortalDirectory {
  const MobilePortalDirectory({
    this.contacts = const [],
    this.organizations = const [],
  });
  final List<MobilePortalContact> contacts;
  final List<MobilePortalOrganization> organizations;
}

class MobileMessagesRequestException implements Exception {
  const MobileMessagesRequestException(
    this.message, {
    this.code = 'MOBILE_MESSAGES_FAILED',
  });

  final String message;
  final String code;

  @override
  String toString() => message;
}

int _int(Object? value) {
  if (value is int) return value;
  if (value is num) return value.toInt();
  return int.tryParse(value?.toString() ?? '') ?? 0;
}

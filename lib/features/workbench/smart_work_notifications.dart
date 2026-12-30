class SmartWorkNotificationGroup {
  const SmartWorkNotificationGroup({
    required this.modular,
    required this.sendUid,
    required this.latest,
    required this.unreadCount,
  });

  final int modular;
  final int sendUid;
  final String latest;
  final int unreadCount;

  String get title => switch (modular) {
    6 => '系统通知',
    1 => '工作日程',
    2 => '日常事务',
    3 => '调查测试',
    4 => '考勤打卡',
    5 => '心理咨询',
    8 => '预警消息',
    _ => '用户消息',
  };

  static const standardModules = [6, 1, 2, 3, 4, 5, 8];

  factory SmartWorkNotificationGroup.fromJson(Map<String, dynamic> json) =>
      SmartWorkNotificationGroup(
        modular: _integer(json['modular']),
        sendUid: _integer(json['senduid']),
        latest: json['content']?.toString() ?? '',
        unreadCount: _integer(json['notreadcount']),
      );
}

class SmartWorkNotification {
  const SmartWorkNotification({
    required this.content,
    required this.sentAt,
    required this.href,
    required this.sender,
  });

  final String content;
  final String sentAt;
  final String href;
  final String sender;

  factory SmartWorkNotification.fromJson(Map<String, dynamic> json) =>
      SmartWorkNotification(
        content: json['content']?.toString() ?? '',
        sentAt: json['sendtime']?.toString() ?? '',
        href: json['href']?.toString() ?? '',
        sender: json['name']?.toString() ?? '',
      );

  Uri? get link {
    final source = href.trim();
    if (source.isEmpty) return null;
    final uri = Uri.tryParse(source);
    if (uri == null) return null;
    if (uri.hasScheme) {
      return uri.scheme == 'https' ? uri : null;
    }
    if (source.startsWith('/pages/')) {
      return Uri.parse('https://campus.invalid/apph5$source');
    }
    if (source.startsWith('/sample/ccbf122279')) {
      return Uri.parse('https://campus.invalid$source');
    }
    return null;
  }
}

class SmartWorkNotificationPageResult {
  const SmartWorkNotificationPageResult({
    required this.items,
    required this.total,
  });

  final List<SmartWorkNotification> items;
  final int total;
}

int _integer(Object? value) => int.tryParse(value?.toString() ?? '') ?? 0;

class SmartWorkNotificationCache {
  final _groups = _NotificationRead<List<SmartWorkNotificationGroup>>();
  final _first = <(int, int), _NotificationRead<SmartWorkNotificationPageResult>>{};
  int? _unread;

  void updateCount(int count) {
    if (_unread != null && count != _unread) {
      _groups.invalidate();
      if (count > _unread!) _first.clear();
    }
    _unread = count;
  }

  Future<List<SmartWorkNotificationGroup>> readGroups(
    Duration lifetime,
    Future<List<SmartWorkNotificationGroup>> Function() fetch,
  ) => _groups.read(lifetime, fetch, onChange: (old, next) {
    for (final item in next) {
      final previous = old.where((g) =>
          g.modular == item.modular && g.sendUid == item.sendUid).firstOrNull;
      if (previous == null || previous.latest != item.latest ||
          previous.unreadCount < item.unreadCount) {
        _first.remove((item.modular, item.sendUid));
      }
    }
  });

  Future<SmartWorkNotificationPageResult> readFirst(
    int modular,
    int sendUid,
    Duration lifetime,
    Future<SmartWorkNotificationPageResult> Function() fetch,
  ) => _first.putIfAbsent((modular, sendUid), () => _NotificationRead())
      .read(lifetime, fetch);

  void invalidateGroups() => _groups.invalidate();
}

class _NotificationRead<T extends Object> {
  T? _value;
  DateTime? _at;
  Future<T>? _pending;

  void invalidate() {
    _at = null;
    _pending = null;
  }

  Future<T> read(Duration lifetime, Future<T> Function() fetch, {
    void Function(T, T)? onChange,
  }) {
    final value = _value;
    final age = _at == null ? null : DateTime.now().difference(_at!);
    if (value != null && age != null && !age.isNegative && age < lifetime) {
      return Future.value(value);
    }
    late final Future<T> task;
    return _pending ??= task = fetch().then((next) {
      if (identical(_pending, task)) {
        if (value != null) onChange?.call(value, next);
        _value = next;
        _at = DateTime.now();
      }
      return next;
    }).whenComplete(() {
      if (identical(_pending, task)) _pending = null;
    });
  }
}

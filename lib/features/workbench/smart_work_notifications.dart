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
}

class SmartWorkNotificationPageResult {
  const SmartWorkNotificationPageResult({
    required this.items,
    required this.total,
  });

  final List<SmartWorkNotification> items;
  final int total;
}

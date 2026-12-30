part of 'app_shell.dart';

extension _AppShellAiPrivacy on _AppShellState {
  Future<Map<String, String>> _readAiPrivacyFields() async {
    final snapshot = await _runtime.readSmartWorkCached();
    final fields = <String, String>{};
    var index = 0;
    void collect(Object? value, String section) {
      if (value is Map) {
        final label = value['label'];
        final field = value['value'];
        if (label is String && field is String && field.trim().isNotEmpty) {
          if (const {'sport', 'scholarships', 'evaluation'}.contains(section) &&
              !RegExp(r'姓名|学号|身份|家庭|联系|电话|地址|住址|户籍|邮箱').hasMatch(label)) {
            return;
          }
          fields['$section:${index++}:$label'] = field;
        }
        for (final item in value.values) {
          if (item is Map || item is List) collect(item, section);
        }
      } else if (value is List) {
        for (final item in value) collect(item, section);
      }
    }

    final directory = AiCachedBusinessData.smartWork(snapshot, {'limit': 100});
    for (final section in (directory['sections'] as List).cast<Map>()) {
      final id = section['id'] as String;
      final data = AiCachedBusinessData.smartWork(snapshot, {
        'section': id,
        'limit': 100,
      });
      collect(data, id);
    }
    for (final member
        in snapshot.studentProfile?.dormitoryMembers ??
            const <SmartWorkDormitoryMember>[]) {
      fields['dormitory:${index++}:姓名'] = member.name;
    }
    return fields;
  }
}

import 'ai_business_capabilities.dart';
import 'tool_names.dart';

String? _browserLabel(Object? action) => switch (action) {
  'list' || 'tabs' => '查看网页标签',
  'open' || 'navigate' => '打开网页',
  'read' || 'snapshot' => '读取网页',
  'scroll' => '滚动网页',
  'click' => '点击网页控件',
  'fill' || 'fill_form' => '填写网页表单',
  'type' => '输入网页内容',
  'press' || 'press_key' => '发送按键',
  'select' || 'select_option' => '选择网页选项',
  'activate' => '切换网页标签',
  'back' || 'navigate_back' => '返回上一页',
  'close' => '关闭网页标签',
  'screenshot' || 'take_screenshot' => '截取网页',
  'wait_for' => '等待网页内容',
  'find' => '查找网页内容',
  'upload' || 'file_upload' => '上传文件',
  'reconnect' => '重新连接网页',
  'disconnect' => '断开网页连接',
  'detach' => '在独立窗口打开网页',
  'installRuntime' => '准备浏览器环境',
  'connectPrivate' => '连接隐私网页',
  'keep' => '保留网页标签',
  _ => null,
};

String? _sourceTitle(String source) => switch (source) {
  'scores' => '成绩',
  'electricity' => '电费',
  'notices' => '通知',
  'browser' || 'page.browser' => '网页标签',
  'physics' => '物理实验',
  _ => AiBusinessCapabilities.sources[source]?['title'] as String?,
};

// Historical entries may only have a target. Never use arbitrary arguments as UI text.
String aiChatToolLabel(
  String tool,
  String? target, {
  String? actionTitle,
  Object? browserAction,
}) {
  if (tool.startsWith('browser_')) {
    return _browserLabel(tool.substring(8)) ?? aiToolLabel(tool);
  }
  switch (aiCanonicalToolName(tool)) {
    case 'playwright_browser':
      return _browserLabel(browserAction) ?? aiToolLabel(tool);
    case 'get_data':
      if (target == null) break;
      final parts = target.split(' / ');
      final source = parts.first;
      if (source == 'academic_tools' && parts.length == 2) {
        final section = switch (parts.last) {
          'teacher_schedule' => '教师课表',
          'teacher_assign' => '教师授课任务',
          'class_task' => '班级课表与教学任务',
          'workbooks' => '学生手册',
          'credits' => '学分统计',
          _ => null,
        };
        if (section != null) return '获取$section';
      }
      if (source == 'browser' || source == 'page.browser') return '查看网页标签';
      final title = _sourceTitle(source);
      if (title != null) return '获取$title';
    case 'invoke_action':
      if (target == null) break;
      if (target.startsWith('browser.')) {
        if (target == 'browser.select') return '切换网页标签';
        return _browserLabel(target.substring(8)) ?? actionTitle ?? '操作浏览器';
      }
      if (target == 'enhancements.online_learning') return '打开学习通网页版';
      if (actionTitle != null && actionTitle.isNotEmpty) {
        return target.endsWith('.open') && !actionTitle.startsWith('打开')
            ? '打开$actionTitle'
            : actionTitle;
      }
      final parts = target.split('.');
      final title = _sourceTitle(parts.first);
      if (title != null && parts.length == 2) {
        switch (parts.last) {
          case 'open':
            return '打开$title';
          case 'refresh' || 'fetch':
            return '获取$title';
          case 'query' || 'search':
            return '查询$title';
        }
      }
      final known = aiToolLabel(
        target.startsWith('academic.') ? target.substring(9) : target,
      );
      if (known != '处理请求') return known;
  }
  return aiToolLabel(tool);
}

String? aiChatFailureMessage(Map data) {
  final error = data['error'];
  final message = error is Map ? error['message'] : error;
  for (final detail in [message, data['message']]) {
    if (detail is String && detail.trim().isNotEmpty) return detail;
  }
  return null;
}

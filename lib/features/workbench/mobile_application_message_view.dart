import 'package:huazhu/widgets/ecjtu_text_context_menu.dart';
import 'package:flutter/material.dart';
import 'package:html/parser.dart' as html;
import 'mobile_messages_models.dart';

List<MobileMessage> mobileApplicationMessages(
  List<MobileMessage> messages,
  String appId,
) =>
    messages
        .where((m) => !m.sent && m.messageType == 2 && m.appId == appId)
        .toList()
      ..sort((a, b) => b.timestamp.compareTo(a.timestamp));

class MobileApplicationMessageBody extends StatefulWidget {
  const MobileApplicationMessageBody({
    super.key,
    required this.message,
    required this.onOpenLink,
  });
  final MobileMessage message;
  final ValueChanged<Uri>? onOpenLink;
  @override
  State<MobileApplicationMessageBody> createState() =>
      _MobileApplicationMessageBodyState();
}

class _MobileApplicationMessageBodyState
    extends State<MobileApplicationMessageBody> {
  Uri? _link(String value) {
    final link = Uri.tryParse(value);
    if (link == null || link.hasScheme || link.hasAuthority ||
        !link.path.startsWith('/') || link.path.startsWith('//')) {
      return null;
    }
    return link;
  }

  @override
  Widget build(BuildContext context) {
    final message = widget.message;
    if (message.richHtml.isEmpty) {
      return SelectableText(
        message.body,
        style: const TextStyle(fontSize: 16, height: 1.6),

        contextMenuBuilder: buildEcjtuPlatformTextContextMenu,
      );
    }
    final document = html.parse(message.richHtml);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SelectableText(
          document.body?.text ?? '',
          style: const TextStyle(fontSize: 16, height: 1.6),

          contextMenuBuilder: buildEcjtuPlatformTextContextMenu,
        ),
        for (final anchor in document.querySelectorAll('a[href]'))
          if (_link(anchor.attributes['href']!) != null)
            TextButton(
              onPressed: widget.onOpenLink == null
                  ? null
                  : () => widget.onOpenLink!(
                      _link(anchor.attributes['href']!)!,
                    ),
              child: Text(
                anchor.text.trim().isEmpty ? '查看详情' : anchor.text.trim(),
              ),
            ),
      ],
    );
  }
}

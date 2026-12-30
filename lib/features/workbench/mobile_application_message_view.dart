import '../../data/campus_data.dart';
import 'package:huazhu/widgets/ecjtu_text_context_menu.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:html/parser.dart' as html;
import '../web/web_view_runtime.dart';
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
  double _height = 320;
  static final _base = Uri.parse(CampusData.messageBase);
  Uri? _link(String value) {
    final url = _base.resolve(value);
    return {'http', 'https'}.contains(url.scheme) &&
            url.host.isNotEmpty &&
            url.userInfo.isEmpty
        ? url
        : null;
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
    if (defaultTargetPlatform != TargetPlatform.windows ||
        WebViewRuntime.environment == null) {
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
    return SizedBox(
      height: _height,
      child: InAppWebView(
        key: ValueKey(message.id),
        webViewEnvironment: WebViewRuntime.environment,
        initialData: InAppWebViewInitialData(
          data: '${message.richStyle}${message.richHtml}',
          baseUrl: WebUri.uri(_base),
          mimeType: 'text/html',
          encoding: 'utf-8',
        ),
        initialSettings: InAppWebViewSettings(
          useShouldOverrideUrlLoading: true,
          transparentBackground: true,
          javaScriptCanOpenWindowsAutomatically: false,
          supportMultipleWindows: true,
          supportZoom: false,
        ),
        onWebViewCreated: (controller) {
          controller.addJavaScriptHandler(
            handlerName: 'bodyHeight',
            callback: (args) {
              final height = args.isEmpty
                  ? null
                  : double.tryParse(args.first.toString());
              if (mounted && height != null && height.isFinite) {
                final next = (height + 16).clamp(120.0, 1600.0);
                if ((next - _height).abs() > 2) setState(() => _height = next);
              }
              return null;
            },
          );
        },
        onLoadStop: (controller, _) async {
          await controller.evaluateJavascript(
            source: '''
          (() => {
            const style = document.createElement('style');
            style.textContent = 'html,body{min-height:0!important;height:auto!important;margin-bottom:0!important} img{max-width:100%;height:auto}';
            document.head.appendChild(style);
            const report = () => window.flutter_inappwebview.callHandler('bodyHeight', document.body.getBoundingClientRect().height);
            new ResizeObserver(report).observe(document.body); report();
          })();''',
          );
        },
        shouldOverrideUrlLoading: (_, action) async {
          final raw = action.request.url?.toString() ?? '';
          if (raw == 'about:blank' || raw == _base.toString()) {
            return NavigationActionPolicy.ALLOW;
          }
          final target = _link(raw);
          if (target != null && action.isForMainFrame) {
            widget.onOpenLink?.call(target);
          }
          return NavigationActionPolicy.CANCEL;
        },
        onCreateWindow: (_, action) async {
          final raw = action.request.url?.toString();
          final target = raw == null ? null : _link(raw);
          if (target != null) widget.onOpenLink?.call(target);
          return false;
        },
      ),
    );
  }
}

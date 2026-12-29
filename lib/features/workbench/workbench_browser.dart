import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../data/demo_accounts.dart';
import 'workbench_browser_frame.dart';
import 'notices_calendar_body.dart';
import 'smart_work_widgets.dart';

class WorkbenchBrowser extends StatefulWidget {
  const WorkbenchBrowser({
    super.key,
    required this.index,
    required this.onBack,
  });
  final int index;
  final VoidCallback onBack;
  @override
  State<WorkbenchBrowser> createState() => WorkbenchBrowserState();
}

class WorkbenchBrowserState extends State<WorkbenchBrowser> {
  final _history = <String?>[null];
  int _cursor = 0;
  int _revision = 0;
  void back() {
    if (_cursor > 0) {
      setState(() => _cursor--);
    } else {
      widget.onBack();
    }
  }

  void _open(String id) {
    setState(() {
      _history.removeRange(_cursor + 1, _history.length);
      _history.add(id);
      _cursor++;
    });
  }

  @override
  Widget build(BuildContext context) {
    final id = _history[_cursor];
    final list = DemoAccounts.notices(widget.index).items;
    final item = id == null
        ? null
        : DemoAccounts.noticeDetail(widget.index, id);
    final address = 'demo:notice/${id ?? ""}';
    return MobileBrowserFrame(
      title: item?.title ?? '浏览器',
      address: address,
      onClose: widget.onBack,
      onPrevious: _cursor > 0 ? back : null,
      onNext: _cursor + 1 < _history.length
          ? () => setState(() => _cursor++)
          : null,
      onReload: () => setState(() => _revision++),
      onStop: null,
      onChat: null,
      onCopy: () => Clipboard.setData(ClipboardData(text: address)),
      child: WorkbenchSubpageColumn(
        key: ValueKey((id, _revision)),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (item == null) ...[
              SmartWorkPageHeader(
                title: '通知',
                onBack: widget.onBack,
                backTitle: '返回工作台',
              ),
              SizedBox(height: workbenchHeaderGap(context)),
              SmartWorkTileGrid(
                itemCount: list.length,
                itemBuilder: (context, i, compact) => SmartWorkMenuTile(
                  title: list[i].title,
                  compact: compact,
                  icon: 'smart_work_notification.svg',
                  onPressed: () => _open(list[i].id),
                ),
              ),
            ] else ...[
              SmartWorkPageHeader(
                title: item.title,
                onBack: back,
                backTitle: '返回通知',
              ),
              SizedBox(height: workbenchHeaderGap(context)),
              NoticeBody(content: item.content),
            ],
          ],
        ),
      ),
    );
  }
}

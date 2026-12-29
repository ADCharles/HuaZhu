import '../../app/remote_features.dart';
import '../../widgets/feature_unavailable.dart';
import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show ScrollCacheExtent;

import '../../data/app_models.dart';
import '../../theme/ecjtu_theme.dart';
import '../../widgets/ecjtu_back_gesture.dart' show EcjtuNavigationActivity;
import '../../widgets/ecjtu_page.dart' show EcjtuPageSlivers;
import 'smart_work_widgets.dart';

class MobileApplicationsPage extends StatefulWidget {
  const MobileApplicationsPage({
    super.key,
    required this.loadApplications,
    required this.offline,
    this.refreshRevision = 0,
    this.initialApplications,
    required this.onBack,
    required this.onOpen,
    this.campus = false,
  });

  final Future<List<MobileApplication>> Function({bool offline})
  loadApplications;
  final bool offline;
  final int refreshRevision;
  final List<MobileApplication>? initialApplications;
  final VoidCallback onBack;
  final ValueChanged<MobileApplication> onOpen;
  final bool campus;

  @override
  State<MobileApplicationsPage> createState() => _MobileApplicationsPageState();
}

class _MobileApplicationsPageState extends State<MobileApplicationsPage> {
  Future<List<MobileApplication>>? _applicationsFuture;
  bool _active = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncVisibility();
  }

  void _syncVisibility({bool reload = false}) {
    final active =
        TickerMode.valuesOf(context).enabled &&
        EcjtuNavigationActivity.of(context);
    if (active && (!_active || reload)) {
      _applicationsFuture = _loadApplications();
    }
    _active = active;
  }

  @override
  void didUpdateWidget(covariant MobileApplicationsPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.offline != widget.offline ||
        oldWidget.campus != widget.campus ||
        oldWidget.refreshRevision != widget.refreshRevision) {
      _syncVisibility(reload: true);
    }
  }

  void _retry() {
    setState(() => _applicationsFuture = _loadApplications());
  }

  Future<List<MobileApplication>> _loadApplications() {
    return widget.loadApplications(offline: widget.offline);
  }

  final _scroll = ScrollController();
  List<MobileApplication>? _displayed;
  List<Widget> _groups = const [];
  ({bool campus, bool compact})? _layout;

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  List<Widget> _sections(
    AsyncSnapshot<List<MobileApplication>> snapshot,
    String title,
    bool compact,
  ) {
    if (snapshot.connectionState != ConnectionState.done && !snapshot.hasData) {
      return [SmartWorkLoading(message: '正在读取$title')];
    }
    if (snapshot.hasError) {
      return [
        _DirectoryError(
          title: title,
          detail: snapshot.error.toString().replaceFirst('Bad state: ', ''),
          onRetry: _retry,
        ),
      ];
    }
    final applications = snapshot.data ?? const <MobileApplication>[];
    if (applications.isEmpty) return const [_DirectoryEmpty()];
    // Browser progress can rebuild the enclosing pane while the directory
    // stays mounted. Reuse its rows, but dispatch through the latest callback.
    final layout = (campus: widget.campus, compact: compact);
    if (_layout == layout && listEquals(_displayed, applications)) {
      return _groups;
    }
    final groups = widget.campus
        ? _campusGroups(applications)
        : MobileApplicationOrdering.groups(applications).map(
            (key, value) => MapEntry(
              MobileApplicationOrdering.categoryLabels[key] ?? '其他应用',
              value,
            ),
          );
    _layout = layout;
    _displayed = List.of(applications, growable: false);
    return _groups = [
      for (final entry in groups.entries)
        Padding(
          padding: EdgeInsets.only(
            top: entry.key == groups.keys.first ? 0 : (compact ? 12 : 18),
          ),
          child: _ApplicationGroup(
            category: entry.key,
            applications: entry.value,
            onOpen: (app) => widget.onOpen(app),
          ),
        ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final compact = EcjtuMetrics.isCompact(MediaQuery.sizeOf(context));
    final mobile = workbenchPhoneLayout(context);
    final title = widget.campus ? '交大应用' : '移动应用';
    final header = SmartWorkPageHeader(
      title: title,
      backTitle: '返回工作台',
      onBack: widget.onBack,
    );
    final gap = SizedBox(
      height: mobile
          ? (compact ? 14 : 18)
          : EcjtuMetrics.pageHeaderGapFor(context),
    );
    return FutureBuilder<List<MobileApplication>>(
      future: _applicationsFuture,
      initialData: widget.initialApplications,
      builder: (context, snapshot) {
        final sections = _sections(snapshot, title, compact);
        final advisory = FeatureAdvisory(
          widget.campus
              ? RemoteFeature.campusApplications
              : RemoteFeature.mobileApplications,
        );
        if (mobile) {
          return EcjtuPageSlivers(
            controller: _scroll,
            contentFrameMaxWidth: 1580,
            scrollCacheExtent: const ScrollCacheExtent.viewport(1),
            slivers: [
              SliverToBoxAdapter(
                child: Align(alignment: Alignment.topLeft, child: header),
              ),
              SliverToBoxAdapter(child: gap),
              SliverToBoxAdapter(child: advisory),
              SliverList.list(children: sections),
            ],
          );
        }
        return WorkbenchSubpageColumn(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [header, gap, advisory, ...sections],
          ),
        );
      },
    );
  }

  Map<String, List<MobileApplication>> _campusGroups(
    List<MobileApplication> applications,
  ) {
    final groups = <String, List<MobileApplication>>{};
    for (final application in applications) {
      final name = application.source == 'campus-hall'
          ? '服务大厅'
          : switch (application.category) {
              'office' => '办公应用',
              'study' => '教学应用',
              _ => '其他应用',
            };
      groups.putIfAbsent(name, () => []).add(application);
    }
    return groups;
  }
}

class _ApplicationGroup extends StatelessWidget {
  const _ApplicationGroup({
    required this.category,
    required this.applications,
    required this.onOpen,
  });

  final String category;
  final List<MobileApplication> applications;
  final ValueChanged<MobileApplication> onOpen;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SmartWorkCategoryHeading(category),
        const SizedBox(height: 10),
        SmartWorkTileGrid(
          itemCount: applications.length,
          titleAt: (index) => applications[index].name,
          itemBuilder: (context, index, compact) {
            final application = applications[index];
            return _ApplicationCard(
              application: application,
              compact: compact,
              onPressed: () => onOpen(application),
            );
          },
        ),
      ],
    );
  }
}

class _ApplicationCard extends StatelessWidget {
  const _ApplicationCard({
    required this.application,
    required this.compact,
    required this.onPressed,
  });

  final MobileApplication application;
  final bool compact;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return SmartWorkMenuTile(
      title: application.name,
      icon: mobileApplicationIcon(application),
      compact: compact,
      onPressed: onPressed,
    );
  }
}

String mobileApplicationIcon(MobileApplication application) {
  final text = '${application.name} ${application.category}'.toLowerCase();
  if (RegExp(r'邮箱|通知|办公|mail|notice|office').hasMatch(text)) {
    return 'smart_work_clipboard.svg';
  }
  if (RegExp(r'成绩|教务|教学|课程|考试|study|education').hasMatch(text)) {
    return 'smart_work_graduation.svg';
  }
  if (RegExp(r'科研|论文|项目|research').hasMatch(text)) {
    return 'smart_work_book.svg';
  }
  if (RegExp(r'门禁|校园卡|生活|导航|life').hasMatch(text)) {
    return 'smart_work_wallet.svg';
  }
  if (RegExp(r'系统|服务|业务|business|social').hasMatch(text)) {
    return 'smart_work_id_card.svg';
  }
  return 'smart_work_status.svg';
}

class _DirectoryError extends StatelessWidget {
  const _DirectoryError({
    required this.title,
    required this.detail,
    required this.onRetry,
  });

  final String title;
  final String detail;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: dark ? const Color(0xFF241B1B) : const Color(0xFFFCF9F7),
        border: Border(
          top: BorderSide(
            color: dark ? const Color(0xFF68443D) : const Color(0xFFD5E4EF),
          ),
          right: BorderSide(
            color: dark ? const Color(0xFF68443D) : const Color(0xFFD5E4EF),
          ),
          bottom: BorderSide(
            color: dark ? const Color(0xFF68443D) : const Color(0xFFD5E4EF),
          ),
          left: BorderSide(
            color: dark ? const Color(0xFFD4866D) : const Color(0xFFC56D54),
            width: 3,
          ),
        ),
        borderRadius: BorderRadius.circular(7),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '无法读取$title',
            style: TextStyle(
              color: dark ? const Color(0xFFF1D8CF) : const Color(0xFF4A3029),
              fontSize: EcjtuMetrics.fontBodyFor(size),
              fontWeight: FontWeight.w700,
            ),
          ),
          if (detail.isNotEmpty) ...[
            const SizedBox(height: 7),
            Text(
              detail,
              style: TextStyle(
                color: dark ? const Color(0xFFD9C4BD) : const Color(0xFF50677A),
                fontSize: EcjtuMetrics.fontCaptionFor(size),
                height: 1.55,
              ),
            ),
          ],
          const SizedBox(height: 8),
          TextButton(
            onPressed: onRetry,
            style: ButtonStyle(
              minimumSize: const WidgetStatePropertyAll(Size(0, 34)),
              padding: const WidgetStatePropertyAll(
                EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              ),
              foregroundColor: WidgetStatePropertyAll(
                EcjtuColors.textFrom(
                  context,
                  dark ? const Color(0xFFB7D9ED) : const Color(0xFF275B7A),
                ),
              ),
              backgroundColor: WidgetStateProperty.resolveWith<Color?>(
                (states) => states.contains(WidgetState.hovered)
                    ? (EcjtuColors.surfaceFrom(
                        context,
                        dark
                            ? const Color(0xFF1B334A)
                            : const Color(0xFFE4F1F8),
                      ))
                    : (EcjtuColors.surfaceFrom(
                        context,
                        dark
                            ? const Color(0xFF14263A)
                            : const Color(0xFFF2F8FC),
                      )),
              ),
              side: WidgetStateProperty.resolveWith<BorderSide?>(
                (states) => BorderSide(
                  color: states.contains(WidgetState.hovered)
                      ? (dark
                            ? const Color(0xFF6797B4)
                            : const Color(0xFF6B9FBC))
                      : (dark
                            ? const Color(0xFF426B83)
                            : const Color(0xFFA9C9DC)),
                ),
              ),
              shape: const WidgetStatePropertyAll(
                RoundedRectangleBorder(
                  borderRadius: BorderRadius.all(Radius.circular(6)),
                ),
              ),
              textStyle: WidgetStatePropertyAll(
                Theme.of(context).textTheme.labelLarge!.copyWith(
                  fontSize: EcjtuMetrics.fontSmallFor(size),
                  fontWeight: FontWeight.w600,
                  height: 1,
                ),
              ),
              overlayColor: const WidgetStatePropertyAll(Colors.transparent),
            ),
            child: const Text('重新读取'),
          ),
        ],
      ),
    );
  }
}

class _DirectoryEmpty extends StatelessWidget {
  const _DirectoryEmpty();

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final size = MediaQuery.sizeOf(context);
    return Text(
      '暂未获取到可用的校内应用',
      style: TextStyle(
        color: EcjtuColors.mutedFrom(
          context,
          dark ? const Color(0xFF9EACC3) : const Color(0xFF667B8E),
        ),
        fontSize: EcjtuMetrics.fontCaptionFor(size),
        height: 1.5,
      ),
    );
  }
}

class MobileApplicationOrdering {
  const MobileApplicationOrdering._();

  static const categoryOrder = <String>[
    'study',
    'office',
    'research',
    'life',
    'social',
    'business',
    'other',
  ];

  static const categoryLabels = <String, String>{
    'study': '教学',
    'office': '办公',
    'research': '科研',
    'life': '生活',
    'social': '校园服务',
    'business': '业务系统',
    'other': '其他应用',
  };

  static List<MobileApplication> sort(Iterable<MobileApplication> values) {
    final result = values.toList(growable: true);
    result.sort(compare);
    return result;
  }

  static int compare(MobileApplication left, MobileApplication right) {
    final rank = _specialRank(left.name) - _specialRank(right.name);
    if (rank != 0) return rank;
    final sort = right.sort.compareTo(left.sort);
    if (sort != 0) return sort;
    final name = left.name.compareTo(right.name);
    return name != 0 ? name : left.id.compareTo(right.id);
  }

  static Map<String, List<MobileApplication>> groups(
    Iterable<MobileApplication> values,
  ) {
    final grouped = <String, List<MobileApplication>>{};
    for (final application in values) {
      final category = categoryLabels.containsKey(application.category)
          ? application.category
          : 'other';
      grouped
          .putIfAbsent(category, () => <MobileApplication>[])
          .add(application);
    }
    final result = <String, List<MobileApplication>>{};
    for (final category in categoryOrder) {
      final items = grouped[category];
      if (items == null || items.isEmpty) continue;
      result[category] = sort(items);
    }
    return result;
  }

  static int _specialRank(String name) {
    if (name == '选课系统1') return 0;
    if (name == '选课系统2') return 1;
    return 2;
  }
}

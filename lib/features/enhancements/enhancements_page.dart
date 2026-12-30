import '../../app/remote_features.dart';
import '../../widgets/feature_unavailable.dart';
import '../../app/business_access.dart';
import 'package:huazhu/widgets/ecjtu_feedback.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../data/service_contract.dart';
import '../../theme/ecjtu_theme.dart';
import '../../widgets/ecjtu_widgets.dart';
import '../../widgets/ecjtu_mobile_shell.dart';
import '../electricity/electricity_models.dart';
import '../electricity/electricity_page.dart';
import '../workbench/smart_work_widgets.dart';
import 'enhancement_models.dart';
import 'enhancement_widgets.dart';
import 'campus_network_client.dart';
import 'campus_network_page.dart';

typedef LeaveTemplateLoader = Future<List<QuickLeaveTemplate>> Function();
typedef LeaveTemplateSaver =
    Future<void> Function(List<QuickLeaveTemplate> templates);

enum EnhancementsPageView { menu, leave, electricity, campusNetwork, teachingEvaluation }

Future<bool> confirmQuickStudentEvaluation(BuildContext context) async =>
    await showEcjtuDialog<bool>(
      context: context,
      builder: (context) => EcjtuDialog(
        title: const Text('学生互评'),
        content: const Text(
          '所有学生一键 95 分\n\n如果班干部要单独评分，请单独评分。\n\n互评页将提供“仅选择 95 分”和“快速 95 分并提交”两个选项。',
        ),
        actions: [
          EcjtuDialogAction(
            label: '取消',
            onPressed: () => Navigator.pop(context, false),
          ),
          EcjtuDialogAction(
            label: '我已知晓并前往',
            onPressed: () => Navigator.pop(context, true),
          ),
        ],
      ),
    ) ??
    false;

class EnhancementsPage extends StatefulWidget {
  const EnhancementsPage({
    super.key,
    this.defaultAccount = '',
    this.defaultPassword = '',
    required this.onBack,
    this.onShortcutBack,
    this.loadIdentity,
    required this.loadTemplates,
    required this.saveTemplates,
    required this.electricityAvailable,
    required this.campusNetworkClient,
    this.onOpenCampusPortal,
    this.electricityController,
    this.electricityAccountId = '',
    required this.loadElectricity,
    required this.createElectricityPayment,
    required this.loadElectricityPaymentStatus,
    required this.readElectricityCustomAmounts,
    required this.saveElectricityCustomAmounts,
    required this.readElectricityPending,
    required this.saveElectricityPending,
    required this.clearElectricityPending,
    this.onOpenUrl,
    this.onOpenLeavePage,
    this.teachingEvaluationBuilder,
    this.onOpenCounselorEvaluation,
    this.onOpenEvaluationPage,
    this.onOpenOnlineLearning,
    this.onNavigationChanged,
    this.demoMode = false,
    required this.initialView,
    this.initialDraft,
    this.draftRevision = 0,
    this.onDraftChanged,
    this.adaptiveMobileNavigation = false,
  });

  /// 首次使用校园网登录时预填的智慧交大账号与密码。
  final String defaultAccount;
  final String defaultPassword;

  /// 回退身份：当前登录的智慧交大账号与密码（租用账号场景）。
  final Future<({String account, String password})?> Function()? loadIdentity;

  final VoidCallback onBack;
  final bool Function()? onShortcutBack;
  final LeaveTemplateLoader loadTemplates;
  final LeaveTemplateSaver saveTemplates;
  final bool electricityAvailable;
  final CampusNetworkClient campusNetworkClient;
  final Future<void> Function(Map<String, String> payload)? onOpenCampusPortal;
  final ElectricityPageController? electricityController;
  final String electricityAccountId;
  final ElectricityStateLoader loadElectricity;
  final ElectricityPaymentCreator createElectricityPayment;
  final ElectricityPaymentStatusLoader loadElectricityPaymentStatus;
  final Future<List<String>> Function() readElectricityCustomAmounts;
  final Future<void> Function(List<String> amounts)
  saveElectricityCustomAmounts;
  final Future<ElectricityPendingPayment?> Function() readElectricityPending;
  final Future<void> Function(ElectricityPendingPayment payment)
  saveElectricityPending;
  final Future<void> Function() clearElectricityPending;
  final Future<void> Function(Uri url)? onOpenUrl;
  final Future<void> Function(QuickLeaveDraft draft)? onOpenLeavePage;
  final Widget Function(VoidCallback onBack)? teachingEvaluationBuilder;
  final Future<void> Function()? onOpenCounselorEvaluation;
  final Future<void> Function()? onOpenEvaluationPage;
  final Future<void> Function()? onOpenOnlineLearning;
  final EnhancementsPageView initialView;
  final QuickLeaveDraft? initialDraft;
  final ValueChanged<QuickLeaveDraft>? onDraftChanged;
  final int draftRevision;
  final ValueChanged<EnhancementsPageView>? onNavigationChanged;
  final bool demoMode;
  final bool adaptiveMobileNavigation;

  @override
  State<EnhancementsPage> createState() => _EnhancementsPageState();
}

class _EnhancementsPageState extends State<EnhancementsPage> {
  EnhancementsPageView _view = EnhancementsPageView.menu;
  QuickLeaveDraft _draft = QuickLeaveDraft.initial();
  List<QuickLeaveTemplate> _templates = const [];
  bool _templatesLoaded = false;
  bool _savingTemplate = false;
  bool _openingOfficial = false;
  int _endOffsetHours = 1;
  int _endOffsetMinutes = 0;
  int _startOffsetMonths = 0;
  int _startOffsetDays = 1;
  int _startTimeOffsetHours = 1;
  int _startTimeOffsetMinutes = 0;
  int _endOffsetMonths = 0;
  int _endOffsetDays = 1;
  int _campusOffsetMonths = 0;
  int _campusOffsetDays = 1;
  int _leaveCampusOffsetMonths = 0;
  int _leaveCampusOffsetDays = 1;

  @override
  void initState() {
    super.initState();
    _view = widget.initialView;
    _draft = widget.initialDraft ?? _draft;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _view == EnhancementsPageView.leave) {
        widget.onDraftChanged?.call(_draft);
      }
    });
    _loadOffsetPreferences();
    _loadTemplates();
  }

  Future<void> _loadOffsetPreferences() async {
    final preferences = await SharedPreferences.getInstance();
    if (!mounted) return;
    setState(() {
      _startOffsetMonths = preferences.getInt('leave_start_months') ?? 0;
      _startOffsetDays = preferences.getInt('leave_start_days') ?? 1;
      _endOffsetMonths = preferences.getInt('leave_end_months') ?? 0;
      _endOffsetDays = preferences.getInt('leave_end_days') ?? 1;
    });
  }

  void _saveOffset(String key, int value, VoidCallback update) {
    setState(update);
    SharedPreferences.getInstance().then((preferences) {
      return preferences.setInt(key, value);
    });
  }

  @override
  void didUpdateWidget(covariant EnhancementsPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.draftRevision != widget.draftRevision &&
        widget.initialDraft != null) {
      _draft = widget.initialDraft!;
    }
    if (oldWidget.initialView != widget.initialView &&
        _view != widget.initialView) {
      _view = widget.initialView;
    }
  }

  @override
  Widget build(BuildContext context) {
    final key = ValueKey<String>(_view.name);
    if (widget.adaptiveMobileNavigation) {
      return EcjtuMobileDirectoryDetail(
        onDirectoryBack: widget.onBack,
        directoryIdentity: EnhancementsPageView.menu,
        directory: _buildMenu(),
        business: _view == EnhancementsPageView.menu
            ? const SizedBox.shrink()
            : SmartWorkPageSwitcher(pageKey: key, child: _buildView()),
        showBusiness: _view != EnhancementsPageView.menu,
        onBusinessBack: _goMenu,
      );
    }
    return SmartWorkPageSwitcher(pageKey: key, child: _buildView());
  }

  Widget _buildView() {
    switch (_view) {
      case EnhancementsPageView.menu:
        return _buildMenu();
      case EnhancementsPageView.teachingEvaluation:
        return widget.teachingEvaluationBuilder?.call(_goMenu) ?? _buildMenu();
      case EnhancementsPageView.leave:
        return _buildLeave();
      case EnhancementsPageView.electricity:
        return ElectricityPage(
          controller: widget.electricityController,
          accountId: widget.electricityAccountId,
          onBack: _goMenu,
          loadState: widget.loadElectricity,
          createPayment: widget.createElectricityPayment,
          loadPaymentStatus: widget.loadElectricityPaymentStatus,
          readCustomAmounts: widget.readElectricityCustomAmounts,
          saveCustomAmounts: widget.saveElectricityCustomAmounts,
          readPending: widget.readElectricityPending,
          savePending: widget.saveElectricityPending,
          clearPending: widget.clearElectricityPending,
          demoMode: widget.demoMode,
        );
      case EnhancementsPageView.campusNetwork:
        return CampusNetworkPage(
          onBack: _goMenu,
          client: widget.campusNetworkClient,
          defaultAccount: widget.defaultAccount,
          defaultPassword: widget.defaultPassword,
          loadIdentity: widget.loadIdentity,
          onOpenPortal: widget.onOpenCampusPortal,
        );
    }
  }

  Widget _buildMenu() {
    final tiles = <({String title, String icon, VoidCallback onPressed})>[
      if (widget.teachingEvaluationBuilder != null)
        (
          title: '快速评教',
          icon: 'smart_work_clipboard.svg',
          onPressed: () {
            setState(() => _view = EnhancementsPageView.teachingEvaluation);
            _notifyNavigation();
          },
        ),
      if (widget.onOpenCounselorEvaluation != null)
        (
          title: '快速辅导员评价',
          icon: 'smart_work_enhance.svg',
          onPressed: widget.onOpenCounselorEvaluation!,
        ),
      (
        title: '快速学生互评',
        icon: 'smart_work_enhance.svg',
        onPressed: _openEvaluation,
      ),
      (
        title: '快速请假',
        icon: 'smart_work_clipboard.svg',
        onPressed: () {
          setState(() {
            _draft = _draft.startDate.isEmpty
                ? QuickLeaveDraft.initial()
                : _draft;
            _view = EnhancementsPageView.leave;
          });
          widget.onDraftChanged?.call(_draft);
          _notifyNavigation();
        },
      ),
      if (widget.electricityAvailable)
        (
          title: '电费充值',
          icon: 'smart_work_wallet.svg',
          onPressed: () {
            setState(() => _view = EnhancementsPageView.electricity);
            _notifyNavigation();
          },
        ),
      (
        title: '校园网登录',
        icon: 'smart_work_lock.svg',
        onPressed: () {
          setState(() => _view = EnhancementsPageView.campusNetwork);
          _notifyNavigation();
        },
      ),
      (
        title: '学习通网页版',
        icon: 'smart_work_book.svg',
        onPressed: _openOnlineLearning,
      ),
    ];
    return WorkbenchSubpageColumn(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SmartWorkPageHeader(
            title: '增强插件',
            backTitle: '返回工作台',
            onBack: widget.onBack,
          ),
          SizedBox(height: EcjtuMetrics.pageHeaderGapFor(context)),
          FeatureAdvisory(RemoteFeature.enhancements, related: [
            for (final tile in tiles)
              if (BusinessAccess.pluginFeature(tile.title) case final feature?) feature,
          ]),
          SmartWorkTileGrid(
            itemCount: tiles.length,
            itemBuilder: (context, index, compact) {
              final tile = tiles[index];
              return SmartWorkMenuTile(
                title: tile.title,
                icon: tile.icon,
                compact: compact,
                onPressed: () {
                  if (BusinessAccess.plugin(tile.title)) {
                    tile.onPressed();
                  } else {
                    final feature = BusinessAccess.pluginFeature(tile.title);
                    showEcjtuFeedback(context, RemoteFeatures.current.description(feature ?? RemoteFeature.enhancements));
                  }
                },
              );
            },
          ),
        ],
      ),
    );
  }

  Future<void> _openOnlineLearning() async {
    await widget.onOpenOnlineLearning?.call();
  }

  Widget _buildLeave() {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final compact = EcjtuMetrics.isCompact(MediaQuery.sizeOf(context));
    final sectionGap = compact ? 14.0 : 18.0;
    return WorkbenchSubpageColumn(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SmartWorkPageHeader(
            title: '快速请假',
            backTitle: '返回工作台',
            onBack: _goMenu,
          ),
          SizedBox(height: sectionGap),
          const FeatureAdvisory(RemoteFeature.quickLeave),
          _leaveForm(dark),
          SizedBox(height: sectionGap),
          _templateSection(dark),
        ],
      ),
    );
  }

  Widget _leaveForm(bool dark) {
    final campusAway = _draft.campusStatus != '在校';
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: EcjtuColors.surfaceFrom(
          context,
          dark ? const Color(0xFF101D31) : EcjtuColors.smartWorkSurface,
        ),
        border: Border.all(
          color: EcjtuColors.borderFrom(
            context,
            dark ? const Color(0xFF31546B) : EcjtuColors.smartWorkBorder,
          ),
        ),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          LayoutBuilder(
            builder: (context, constraints) {
              final columns = constraints.maxWidth < 280
                  ? 1
                  : constraints.maxWidth < 560
                  ? 2
                  : 3;
              return _grid(constraints.maxWidth, columns, [
                EnhancementFieldLabel(
                  label: '请假类型',
                  child: EnhancementSelect(
                    value: _draft.leaveType,
                    items: const ['事假', '病假', '丧假', '其他'],
                    onChanged: (value) =>
                        _change(_draft.copyWith(leaveType: value)),
                  ),
                ),
                if (columns == 2) ...[
                  EnhancementFieldLabel(
                    label: '是否离校',
                    child: EnhancementSelect(
                      value: _draft.campusStatus,
                      items: const ['在校', '离校不离昌', '离校离昌'],
                      onChanged: (value) =>
                          _change(_draft.copyWith(campusStatus: value)),
                    ),
                  ),
                  EnhancementFieldLabel(
                    label: '请假审批',
                    child: EnhancementSelect(
                      value: _draft.approval,
                      items: const [
                        '请假：一天以内',
                        '请假：一至两天',
                        '请假：两天以上至十四天',
                        '请假：十五天以上',
                      ],
                      onChanged: (value) =>
                          _change(_draft.copyWith(approval: value)),
                    ),
                  ),
                ] else ...[
                  EnhancementFieldLabel(
                    label: '请假审批',
                    child: EnhancementSelect(
                      value: _draft.approval,
                      items: const [
                        '请假：一天以内',
                        '请假：一至两天',
                        '请假：两天以上至十四天',
                        '请假：十五天以上',
                      ],
                      onChanged: (value) =>
                          _change(_draft.copyWith(approval: value)),
                    ),
                  ),
                  EnhancementFieldLabel(
                    label: '是否离校',
                    child: EnhancementSelect(
                      value: _draft.campusStatus,
                      items: const ['在校', '离校不离昌', '离校离昌'],
                      onChanged: (value) =>
                          _change(_draft.copyWith(campusStatus: value)),
                    ),
                  ),
                ],
              ], lastFullWidth: columns == 2);
            },
          ),
          const SizedBox(height: 10),
          LayoutBuilder(
            builder: (context, constraints) {
              final columns = constraints.maxWidth < 520 ? 1 : 2;
              return _grid(constraints.maxWidth, columns, [
                EnhancementFieldLabel(
                  label: '开始日期',
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      EnhancementDateButton(
                        value: _draft.startDate,
                        label: '开始日期',
                        onPressed: (context) =>
                            _pickDate(context, isStart: true),
                      ),
                      EnhancementOffsetControl(
                        firstValue: _startOffsetMonths,
                        firstItems: List<int>.generate(13, (index) => index),
                        firstUnit: '月',
                        secondValue: _startOffsetDays,
                        secondItems: List<int>.generate(32, (index) => index),
                        secondUnit: '天',
                        onFirstChanged: (value) => _saveOffset(
                          'leave_start_months',
                          value,
                          () => _startOffsetMonths = value,
                        ),
                        onSecondChanged: (value) => _saveOffset(
                          'leave_start_days',
                          value,
                          () => _startOffsetDays = value,
                        ),
                        onApply: _applyStartOffset,
                      ),
                    ],
                  ),
                ),
                EnhancementFieldLabel(
                  label: '开始时间',
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      EnhancementDateButton(
                        value: _draft.startTime,
                        label: '开始时间',
                        onPressed: (context) =>
                            _pickTime(context, isStart: true),
                      ),
                      EnhancementOffsetControl(
                        firstValue: _startTimeOffsetHours,
                        firstItems: List<int>.generate(24, (index) => index),
                        firstUnit: '时',
                        secondValue: _startTimeOffsetMinutes,
                        secondItems: List<int>.generate(60, (index) => index),
                        secondUnit: '分',
                        onFirstChanged: (value) =>
                            setState(() => _startTimeOffsetHours = value),
                        onSecondChanged: (value) =>
                            setState(() => _startTimeOffsetMinutes = value),
                        onApply: _applyStartTimeOffset,
                      ),
                    ],
                  ),
                ),
                EnhancementFieldLabel(
                  label: '结束日期',
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      EnhancementDateButton(
                        value: _draft.endDate,
                        label: '结束日期',
                        onPressed: (context) =>
                            _pickDate(context, isStart: false),
                      ),
                      EnhancementOffsetControl(
                        firstValue: _endOffsetMonths,
                        firstItems: List<int>.generate(13, (index) => index),
                        firstUnit: '月',
                        secondValue: _endOffsetDays,
                        secondItems: List<int>.generate(32, (index) => index),
                        secondUnit: '天',
                        onFirstChanged: (value) => _saveOffset(
                          'leave_end_months',
                          value,
                          () => _endOffsetMonths = value,
                        ),
                        onSecondChanged: (value) => _saveOffset(
                          'leave_end_days',
                          value,
                          () => _endOffsetDays = value,
                        ),
                        onApply: _applyEndOffset,
                      ),
                    ],
                  ),
                ),
                EnhancementFieldLabel(
                  label: '结束时间',
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      EnhancementDateButton(
                        value: _draft.endTime,
                        label: '结束时间',
                        onPressed: (context) =>
                            _pickTime(context, isStart: false),
                      ),
                      EnhancementOffsetControl(
                        firstValue: _endOffsetHours,
                        firstItems: List<int>.generate(24, (index) => index),
                        firstUnit: '时',
                        secondValue: _endOffsetMinutes,
                        secondItems: List<int>.generate(60, (index) => index),
                        secondUnit: '分',
                        onFirstChanged: (value) =>
                            setState(() => _endOffsetHours = value),
                        onSecondChanged: (value) =>
                            setState(() => _endOffsetMinutes = value),
                        onApply: _applyEndTimeOffset,
                      ),
                    ],
                  ),
                ),
              ]);
            },
          ),
          if (campusAway) ...[
            const SizedBox(height: 10),
            LayoutBuilder(
              builder: (context, constraints) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _grid(
                      constraints.maxWidth,
                      constraints.maxWidth < 280
                          ? 1
                          : constraints.maxWidth < 560
                          ? 2
                          : 3,
                      [
                        EnhancementFieldLabel(
                          label: '目的地',
                          child: EnhancementInput(
                            value: _draft.destination,
                            onChanged: (value) =>
                                _change(_draft.copyWith(destination: value)),
                          ),
                        ),
                        EnhancementFieldLabel(
                          label: '紧急联系人',
                          child: EnhancementInput(
                            value: _draft.emergencyContact,
                            onChanged: (value) => _change(
                              _draft.copyWith(emergencyContact: value),
                            ),
                          ),
                        ),
                        EnhancementFieldLabel(
                          label: '联系方式',
                          child: EnhancementInput(
                            value: _draft.contact,
                            keyboardType: TextInputType.phone,
                            onChanged: (value) =>
                                _change(_draft.copyWith(contact: value)),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    _grid(
                      constraints.maxWidth,
                      constraints.maxWidth < 520 ? 1 : 2,
                      [
                        // Leave/return dates sit together on one row; each keeps
                        // its own "+" offset control.
                        EnhancementFieldLabel(
                          label: '离校日期',
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              EnhancementDateButton(
                                value: _draft.leaveCampusDate,
                                label: '离校日期',
                                onPressed: (context) =>
                                    _pickDate(context, isCampusLeave: true),
                              ),
                              EnhancementOffsetControl(
                                firstValue: _leaveCampusOffsetMonths,
                                firstItems: List<int>.generate(
                                  13,
                                  (index) => index,
                                ),
                                firstUnit: '月',
                                secondValue: _leaveCampusOffsetDays,
                                secondItems: List<int>.generate(
                                  32,
                                  (index) => index,
                                ),
                                secondUnit: '天',
                                onFirstChanged: (value) => setState(
                                  () => _leaveCampusOffsetMonths = value,
                                ),
                                onSecondChanged: (value) => setState(
                                  () => _leaveCampusOffsetDays = value,
                                ),
                                onApply: _applyLeaveCampusOffset,
                              ),
                            ],
                          ),
                        ),
                        EnhancementFieldLabel(
                          label: '返校日期',
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              EnhancementDateButton(
                                value: _draft.returnSchoolDate,
                                label: '返校日期',
                                onPressed: (context) =>
                                    _pickDate(context, isCampusReturn: true),
                              ),
                              EnhancementOffsetControl(
                                firstValue: _campusOffsetMonths,
                                firstItems: List<int>.generate(
                                  13,
                                  (index) => index,
                                ),
                                firstUnit: '月',
                                secondValue: _campusOffsetDays,
                                secondItems: List<int>.generate(
                                  32,
                                  (index) => index,
                                ),
                                secondUnit: '天',
                                onFirstChanged: (value) =>
                                    setState(() => _campusOffsetMonths = value),
                                onSecondChanged: (value) =>
                                    setState(() => _campusOffsetDays = value),
                                onApply: _applyCampusOffset,
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ],
                );
              },
            ),
          ],
          EnhancementFieldLabel(
            label: '请假事由',
            child: EnhancementInput(
              value: _draft.reason,
              maxLines: 4,
              hintText: '请输入请假事由',
              onChanged: (value) => _change(_draft.copyWith(reason: value)),
            ),
          ),
          const SizedBox(height: 12),
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(
                child: EnhancementInput(
                  value: _draft.templateName,
                  hintText: '模板名称（可选）',
                  onChanged: (value) =>
                      _change(_draft.copyWith(templateName: value)),
                ),
              ),
              const SizedBox(width: 8),
              TextButton(
                onPressed: _savingTemplate || !_templatesLoaded
                    ? null
                    : _saveTemplate,
                style: _secondaryButtonStyle(dark),
                child: Text(_savingTemplate ? '正在保存' : '保存模板'),
              ),
            ],
          ),
          const SizedBox(height: 8),
          SizedBox(
            width: double.infinity,
            child: TextButton(
              onPressed: _openingOfficial ? null : _openOfficialLeave,
              style: _primaryButtonStyle(dark),
              child: Text(_openingOfficial ? '正在打开' : '打开官网请假页'),
            ),
          ),
        ],
      ),
    );
  }

  Widget _templateSection(bool dark) {
    final size = MediaQuery.sizeOf(context);
    final fontFamily = Theme.of(context).textTheme.bodyMedium?.fontFamily;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: EcjtuColors.surfaceFrom(
          context,
          dark ? const Color(0xFF101D31) : EcjtuColors.smartWorkSurface,
        ),
        border: Border.all(
          color: EcjtuColors.borderFrom(
            context,
            dark ? const Color(0xFF31546B) : EcjtuColors.smartWorkBorder,
          ),
        ),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '已保存模板',
            style: TextStyle(
              fontFamily: fontFamily,
              color: EcjtuColors.textFrom(
                context,
                dark
                    ? const Color(0xFFE1EDFF)
                    : EcjtuColors.smartWorkStrongText,
              ),
              fontSize: EcjtuMetrics.fontBodyFor(size),
              fontWeight: FontWeight.w700,
              height: 1.3,
            ),
          ),
          const SizedBox(height: 12),
          if (!_templatesLoaded)
            Text(
              '正在读取模板',
              style: TextStyle(
                fontFamily: fontFamily,
                color: EcjtuColors.mutedFrom(
                  context,
                  dark
                      ? EcjtuColors.darkTextSecondary
                      : const Color(0xFF667B8E),
                ),
                fontSize: EcjtuMetrics.fontCaptionFor(size),
              ),
            )
          else if (_templates.isEmpty)
            Text(
              '暂无模板',
              style: TextStyle(
                fontFamily: fontFamily,
                color: EcjtuColors.mutedFrom(
                  context,
                  dark
                      ? EcjtuColors.darkTextSecondary
                      : const Color(0xFF667B8E),
                ),
                fontSize: EcjtuMetrics.fontCaptionFor(size),
              ),
            )
          else
            for (final template in _templates) ...[
              EnhancementTemplateRow(
                name: template.name,
                detail: _templateDetail(template),
                onUse: () => _change(template.toDraft()),
                onDelete: () => _deleteTemplate(template),
              ),
              if (template != _templates.last) const SizedBox(height: 9),
            ],
        ],
      ),
    );
  }

  Widget _grid(
    double width,
    int columns,
    List<Widget> children, {
    bool lastFullWidth = false,
  }) {
    if (columns == 1) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var index = 0; index < children.length; index++) ...[
            children[index],
            if (index < children.length - 1) const SizedBox(height: 10),
          ],
        ],
      );
    }
    return Wrap(
      spacing: 10,
      runSpacing: 10,
      children: [
        for (var index = 0; index < children.length; index++)
          SizedBox(
            width: lastFullWidth && index == children.length - 1
                ? width
                : (width - 10 * (columns - 1)) / columns,
            child: children[index],
          ),
      ],
    );
  }

  ButtonStyle _primaryButtonStyle(bool dark) {
    final size = MediaQuery.sizeOf(context);
    return OutlinedButton.styleFrom(
      foregroundColor: EcjtuColors.textFrom(
        context,
        dark ? const Color(0xFF9ACDF0) : const Color(0xFF075B95),
      ),
      backgroundColor: EcjtuColors.surfaceFrom(
        context,
        dark ? const Color(0xFF12263A) : const Color(0xFFEEF7FC),
      ),
      side: BorderSide(
        color: EcjtuColors.borderFrom(
          context,
          dark ? const Color(0xFF315D7E) : const Color(0xFF7EAFD0),
        ),
      ),
      minimumSize: const Size(0, 38),
      padding: const EdgeInsets.symmetric(horizontal: 14),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
      textStyle: Theme.of(context).textTheme.labelLarge?.copyWith(
        fontSize: EcjtuMetrics.fontSmallFor(size),
        fontWeight: FontWeight.w700,
      ),
    );
  }

  /// 与设置页紧凑按钮（_SettingsCompactButton）完全一致的次要样式。
  ButtonStyle _secondaryButtonStyle(bool dark) {
    final size = MediaQuery.sizeOf(context);
    return OutlinedButton.styleFrom(
      foregroundColor: EcjtuColors.textFor(context),
      minimumSize: const Size(0, 34),
      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
      side: BorderSide(color: EcjtuColors.borderFor(context)),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
      textStyle: EcjtuTheme.buttonTextStyle(
        fontSize: EcjtuMetrics.fontCaptionFor(size),
        fontWeight: FontWeight.w400,
      ),
    );
  }

  void _change(QuickLeaveDraft next) {
    setState(() => _draft = next);
    widget.onDraftChanged?.call(next);
  }

  void _goMenu() {
    if (widget.onShortcutBack?.call() == true) return;
    setState(() => _view = EnhancementsPageView.menu);
    _notifyNavigation();
  }

  void _notifyNavigation() => widget.onNavigationChanged?.call(_view);

  Future<void> _loadTemplates() async {
    final templates = await widget.loadTemplates();
    if (!mounted) return;
    setState(() {
      _templates = templates;
      _templatesLoaded = true;
    });
  }

  Future<void> _openEvaluation() async {
    final accepted = await confirmQuickStudentEvaluation(context);
    if (!accepted) return;
    if (widget.onOpenEvaluationPage != null) {
      await widget.onOpenEvaluationPage!();
    } else if (widget.onOpenUrl != null) {
      await widget.onOpenUrl!(EcjtuEndpoints.smartWorkMutualEvaluation);
    }
  }

  Future<void> _openOfficialLeave() async {
    final error = _validationError();
    if (error != null) {
      await _showMessage('无法打开请假申请', error);
      return;
    }
    if (widget.onOpenLeavePage == null && widget.onOpenUrl == null) return;
    setState(() => _openingOfficial = true);
    try {
      if (widget.onOpenLeavePage != null) {
        await widget.onOpenLeavePage!(_draft);
      } else {
        await widget.onOpenUrl!(EcjtuEndpoints.smartWorkLeave);
      }
    } catch (error) {
      if (mounted) await _showMessage('快速请假打开失败', error.toString());
    } finally {
      if (mounted) setState(() => _openingOfficial = false);
    }
  }

  Future<void> _saveTemplate() async {
    final error = _validationError();
    if (error != null) {
      await _showMessage('无法保存模板', error);
      return;
    }
    final name = _draft.templateName.trim().isEmpty
        ? '请假模板 ${_templates.length + 1}'
        : _draft.templateName.trim();
    final next = [
      _draft.toTemplate(name),
      ..._templates,
    ].take(20).toList(growable: false);
    setState(() => _savingTemplate = true);
    try {
      await widget.saveTemplates(next);
      if (!mounted) return;
      setState(() {
        _templates = next;
        _draft = _draft.copyWith(templateName: '');
      });
      widget.onDraftChanged?.call(_draft);
      showEcjtuFeedback(context, '模板已保存');
    } finally {
      if (mounted) setState(() => _savingTemplate = false);
    }
  }

  Future<void> _deleteTemplate(QuickLeaveTemplate template) async {
    final confirmed = await _confirm(
      title: '删除保存模板',
      message: '确定删除「${template.name}」吗？',
      accept: '删除',
    );
    if (!confirmed) return;
    final next = _templates
        .where((item) => item != template)
        .toList(growable: false);
    await widget.saveTemplates(next);
    if (mounted) setState(() => _templates = next);
  }

  Future<void> _pickDate(
    BuildContext pickerContext, {
    bool isStart = false,
    bool isCampusLeave = false,
    bool isCampusReturn = false,
  }) async {
    final value = isCampusLeave
        ? _draft.leaveCampusDate
        : isCampusReturn
        ? _draft.returnSchoolDate
        : isStart
        ? _draft.startDate
        : _draft.endDate;
    final initial = DateTime.tryParse(value) ?? DateTime.now();
    final picked = await showEcjtuDatePicker(
      context: pickerContext,
      initialDate: initial,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
    );
    if (picked == null || !mounted) return;
    final formatted = _dateText(picked);
    if (isCampusLeave) {
      _change(_draft.copyWith(leaveCampusDate: formatted));
    } else if (isCampusReturn) {
      _change(_draft.copyWith(returnSchoolDate: formatted));
    } else if (isStart) {
      _change(_draft.copyWith(startDate: formatted));
    } else {
      _change(_draft.copyWith(endDate: formatted));
    }
  }

  Future<void> _pickTime(
    BuildContext pickerContext, {
    required bool isStart,
  }) async {
    final value = isStart ? _draft.startTime : _draft.endTime;
    final parts = value.split(':');
    final initial = parts.length == 2
        ? TimeOfDay(
            hour: int.tryParse(parts[0])?.clamp(0, 23) ?? 9,
            minute: int.tryParse(parts[1])?.clamp(0, 59) ?? 0,
          )
        : const TimeOfDay(hour: 9, minute: 0);
    final picked = await showEcjtuTimePicker(
      context: pickerContext,
      initialTime: initial,
    );
    if (picked == null || !mounted) return;
    final formatted =
        '${picked.hour.toString().padLeft(2, '0')}:${picked.minute.toString().padLeft(2, '0')}';
    _change(
      _draft.copyWith(
        startTime: isStart ? formatted : null,
        endTime: isStart ? null : formatted,
      ),
    );
  }

  void _applyStartOffset() {
    // Each click appends the selected months/days onto the *current* start
    // date (and its bound start time is kept).
    final start = _parseDateTime(_draft.startDate, _draft.startTime);
    if (start == null) return;
    final monthIndex = start.month - 1 + _startOffsetMonths;
    final targetYear = start.year + monthIndex ~/ 12;
    final targetMonth = monthIndex % 12 + 1;
    final targetDay = start.day.clamp(
      1,
      DateTime(targetYear, targetMonth + 1, 0).day,
    );
    final result = DateTime(
      targetYear,
      targetMonth,
      targetDay,
      start.hour,
      start.minute,
    ).add(Duration(days: _startOffsetDays));
    _change(
      _draft.copyWith(
        startDate: _dateText(result),
        startTime: _timeText(result),
      ),
    );
  }

  void _applyStartTimeOffset() {
    // Each click appends the selected hours/minutes onto the *current*
    // start time (day rolls over automatically via DateTime).
    var start = _parseDateTime(_draft.startDate, _draft.startTime);
    if (start == null) return;
    final next = start.add(
      Duration(hours: _startTimeOffsetHours, minutes: _startTimeOffsetMinutes),
    );
    _change(
      _draft.copyWith(startDate: _dateText(next), startTime: _timeText(next)),
    );
  }

  void _applyEndOffset() {
    var end = _parseDateTime(_draft.endDate, _draft.endTime);
    if (end == null) {
      end = _parseDateTime(_draft.startDate, _draft.startTime);
    }
    if (end == null) return;
    final monthIndex = end.month - 1 + _endOffsetMonths;
    final targetYear = end.year + monthIndex ~/ 12;
    final targetMonth = monthIndex % 12 + 1;
    final targetDay = end.day.clamp(
      1,
      DateTime(targetYear, targetMonth + 1, 0).day,
    );
    final next = DateTime(
      targetYear,
      targetMonth,
      targetDay,
      end.hour,
      end.minute,
    ).add(Duration(days: _endOffsetDays));
    _change(_draft.copyWith(endDate: _dateText(next)));
  }

  void _applyEndTimeOffset() {
    final end =
        _parseDateTime(_draft.endDate, _draft.endTime) ??
        _parseDateTime(_draft.startDate, _draft.startTime);
    if (end == null) return;
    final next = end.add(
      Duration(hours: _endOffsetHours, minutes: _endOffsetMinutes),
    );
    _change(
      _draft.copyWith(endDate: _dateText(next), endTime: _timeText(next)),
    );
  }

  void _applyCampusOffset() {
    // Same accumulate-on-click semantics: each click adds the selected
    // months/days onto the *current* return date.
    var current = DateTime.tryParse(_draft.returnSchoolDate);
    if (current == null) {
      current = DateTime.tryParse(
        _draft.leaveCampusDate.isEmpty
            ? _draft.startDate
            : _draft.leaveCampusDate,
      );
    }
    if (current == null) return;
    final monthIndex = current.month - 1 + _campusOffsetMonths;
    final targetYear = current.year + monthIndex ~/ 12;
    final targetMonth = monthIndex % 12 + 1;
    final targetDay = current.day.clamp(
      1,
      DateTime(targetYear, targetMonth + 1, 0).day,
    );
    final result = DateTime(
      targetYear,
      targetMonth,
      targetDay,
    ).add(Duration(days: _campusOffsetDays));
    _change(_draft.copyWith(returnSchoolDate: _dateText(result)));
  }

  void _applyLeaveCampusOffset() {
    // Each click appends the selected months/days onto the *current*
    // leave-campus date.
    var current = DateTime.tryParse(_draft.leaveCampusDate);
    if (current == null) {
      current = DateTime.tryParse(_draft.startDate);
    }
    if (current == null) return;
    final monthIndex = current.month - 1 + _leaveCampusOffsetMonths;
    final targetYear = current.year + monthIndex ~/ 12;
    final targetMonth = monthIndex % 12 + 1;
    final targetDay = current.day.clamp(
      1,
      DateTime(targetYear, targetMonth + 1, 0).day,
    );
    final result = DateTime(
      targetYear,
      targetMonth,
      targetDay,
    ).add(Duration(days: _leaveCampusOffsetDays));
    _change(_draft.copyWith(leaveCampusDate: _dateText(result)));
  }

  String _timeText(DateTime value) =>
      '${value.hour.toString().padLeft(2, '0')}:'
      '${value.minute.toString().padLeft(2, '0')}';

  String? _validationError({bool requireFutureStart = true}) =>
      validateQuickLeaveDraft(_draft, requireFutureStart: requireFutureStart);

  DateTime? _parseDateTime(String date, String time) {
    final match = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$').firstMatch(date);
    final timeMatch = RegExp(r'^(\d{2}):(\d{2})$').firstMatch(time);
    if (match == null || timeMatch == null) return null;
    final values = [
      int.parse(match.group(1)!),
      int.parse(match.group(2)!),
      int.parse(match.group(3)!),
      int.parse(timeMatch.group(1)!),
      int.parse(timeMatch.group(2)!),
    ];
    final result = DateTime(
      values[0],
      values[1],
      values[2],
      values[3],
      values[4],
    );
    return result.year == values[0] &&
            result.month == values[1] &&
            result.day == values[2] &&
            result.hour == values[3] &&
            result.minute == values[4]
        ? result
        : null;
  }

  String _templateDetail(QuickLeaveTemplate template) {
    return '${template.leaveType} · ${template.startTime} — ${template.endTime} · ${template.reason}';
  }

  String _dateText(DateTime value) {
    return '${value.year.toString().padLeft(4, '0')}-'
        '${value.month.toString().padLeft(2, '0')}-'
        '${value.day.toString().padLeft(2, '0')}';
  }

  Future<bool> _confirm({
    required String title,
    required String message,
    required String accept,
  }) async {
    return await showEcjtuDialog<bool>(
          context: context,
          builder: (context) => EcjtuDialog(
            title: Text(title),
            content: Text(message),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('取消'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(context, true),
                child: Text(accept),
              ),
            ],
          ),
        ) ??
        false;
  }

  Future<void> _showMessage(String title, String message) async {
    if (!mounted) return;
    await showEcjtuDialog<void>(
      context: context,
      builder: (context) => EcjtuDialog(
        title: Text(title),
        content: Text(message),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('确定'),
          ),
        ],
      ),
    );
  }
}

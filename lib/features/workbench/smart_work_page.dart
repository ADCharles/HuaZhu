import '../../data/campus_data.dart';
import '../../app/remote_features.dart';
import '../../app/business_updates.dart';
import '../../widgets/feature_unavailable.dart';
import '../../app/business_access.dart';
import '../../widgets/ios_glass.dart';
import '../../platform/ios_platform.dart';
import 'package:huazhu/widgets/ecjtu_feedback.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart' as liquid;
import '../../platform/native_document_save.dart';
import '../../widgets/ecjtu_swipe_back.dart';
import '../../widgets/ecjtu_back_gesture.dart' show EcjtuNavigationActivity;
import 'dart:async';
import 'dart:io';
import 'dart:typed_data';
import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show ScrollCacheExtent;

import '../../data/demo_mode_data.dart';
import '../../theme/ecjtu_theme.dart';
import '../../widgets/ecjtu_widgets.dart';
import '../../widgets/ecjtu_desktop_navigation_scope.dart';
import '../../widgets/ecjtu_mobile_shell.dart';
import 'smart_work_models.dart';
import 'smart_work_widgets.dart';
import 'smart_work_notifications.dart';

typedef SmartWorkPersonalLoader =
    Future<SmartWorkPersonalLoadResult> Function({bool refresh, bool force});
typedef SmartWorkCachedLoader = Future<SmartWorkPersonalSnapshot> Function();
typedef SmartWorkGenericLoader =
    Future<SmartWorkGenericRecords> Function({
      required String name,
      String url,
      String source,
    });
typedef SmartWorkServiceMenuLoader =
    Future<List<SmartWorkServiceMenuItem>> Function();
typedef SmartWorkPersonalMenuLoader =
    Future<List<SmartWorkPersonalMenuItem>> Function();
typedef SmartWorkUrlOpener = Future<void> Function(Uri url, {String? title});
typedef SmartWorkNotificationPageLoader =
    Future<SmartWorkNotificationPageResult> Function({
      required int modular,
      required int sendUid,
      required int page,
      required int total,
    });
typedef SmartWorkNotificationReadMarker =
    Future<void> Function({required int modular, required int sendUid});

const _applicationItems = <String>{
  '学科竞赛',
  '体育竞赛',
  '文艺竞赛',
  '论文专著',
  '文艺作品',
  '专利发明',
  '课题项目',
  '媒体文章',
  '技能证书',
  '社会实践',
  '社会工作',
};

class SmartWorkGenericTarget {
  const SmartWorkGenericTarget({required this.name, required this.url});

  final String name;
  final String url;
}

class _SmartWorkNotificationRow extends StatelessWidget {
  const _SmartWorkNotificationRow({
    required this.item,
    required this.first,
    required this.onPressed,
  });

  final SmartWorkNotification item;
  final bool first;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final size = MediaQuery.sizeOf(context);
    final compact = EcjtuMetrics.isCompact(size);
    final sentAt = item.sentAt.replaceFirst('T', ' ');
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onPressed,
        hoverColor: EcjtuColors.hoverFrom(
          context,
          (dark ? const Color(0xFF172B42) : const Color(0xFFEEF6FB)),
        ),
        child: Container(
          width: double.infinity,
          constraints: const BoxConstraints(minHeight: 72),
          padding: const EdgeInsets.fromLTRB(17, 11, 14, 11),
          decoration: BoxDecoration(
            border: Border(
              top: first
                  ? BorderSide.none
                  : BorderSide(
                      color: EcjtuColors.borderFrom(
                        context,
                        (dark
                            ? const Color(0xFF2C4058)
                            : const Color(0xFFDCE7EF)),
                      ),
                    ),
            ),
          ),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      item.content,
                      style: TextStyle(
                        color: EcjtuColors.textFrom(
                          context,
                          (dark
                              ? const Color(0xFFE5EEFB)
                              : const Color(0xFF263E53)),
                        ),
                        fontSize: !EcjtuMetrics.phoneLayout(context)
                            ? 16
                            : (compact ? 13 : EcjtuMetrics.fontSmallFor(size)),
                        fontWeight: FontWeight.w600,
                        height: 1.42,
                      ),
                    ),
                    if (item.sender.isNotEmpty) ...[
                      const SizedBox(height: 5),
                      Text(
                        item.sender,
                        style: TextStyle(
                          color: EcjtuColors.mutedFrom(
                            context,
                            (dark
                                ? const Color(0xFF9EACC3)
                                : const Color(0xFF72899B)),
                          ),
                          fontSize: compact
                              ? 11
                              : EcjtuMetrics.fontCaptionFor(size),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 18),
              Text(
                sentAt.length >= 16 ? sentAt.substring(0, 16) : sentAt,
                textAlign: TextAlign.right,
                style: TextStyle(
                  color: EcjtuColors.mutedFrom(
                    context,
                    (dark ? const Color(0xFF9EACC3) : const Color(0xFF72899B)),
                  ),
                  fontSize: compact ? 11 : EcjtuMetrics.fontCaptionFor(size),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

enum SmartWorkPageView {
  module,
  serviceMenu,
  notifications,
  menu,
  profile,
  family,
  dormitory,
  changes,
  sport,
  scholarships,
  evaluation,
  enrollment,
  generic,
}

class SmartWorkPage extends StatefulWidget {
  const SmartWorkPage({
    super.key,
    required this.studentId,
    required this.loadPersonal,
    this.loadPersonalSection,
    required this.readCached,
    this.serviceMenuFresh,
    this.personalMenuFresh,
    required this.loadGeneric,
    required this.loadServiceMenu,
    required this.loadPersonalMenu,
    required this.loadUnreadCount,
    required this.loadNotificationGroups,
    required this.loadNotificationPage,
    required this.markNotificationGroupRead,
    required this.onBack,
    this.onShortcutBack,
    this.authenticated = false,
    this.authenticating = false,
    this.readHasSavedPassword,
    this.onManageAccounts,
    this.onLogin,
    this.onOpenUrl,
    this.onDownloadEnrollment,
    this.onOpenCertificate,
    this.initialGeneric,
    this.initialView = SmartWorkPageView.module,
    this.onNavigationChanged,
    this.offline = false,
    this.demoMode = false,
    this.localDemoAccount = false,
    this.adaptiveMobileNavigation = false,
  });

  final String studentId;
  final SmartWorkPersonalLoader loadPersonal;
  final Future<SmartWorkPersonalLoadResult> Function(String section)?
  loadPersonalSection;
  final SmartWorkCachedLoader readCached;
  final bool Function()? serviceMenuFresh;
  final bool Function()? personalMenuFresh;
  final SmartWorkGenericLoader loadGeneric;
  final SmartWorkServiceMenuLoader loadServiceMenu;
  final SmartWorkPersonalMenuLoader loadPersonalMenu;
  final Future<int> Function() loadUnreadCount;
  final Future<List<SmartWorkNotificationGroup>> Function()
  loadNotificationGroups;
  final SmartWorkNotificationPageLoader loadNotificationPage;
  final SmartWorkNotificationReadMarker markNotificationGroupRead;
  final VoidCallback onBack;
  final bool Function()? onShortcutBack;
  final bool authenticated;
  final bool authenticating;
  final Future<bool> Function()? readHasSavedPassword;
  final VoidCallback? onManageAccounts;
  final Future<void> Function()? onLogin;
  final SmartWorkUrlOpener? onOpenUrl;
  final Future<({String fileName, Uint8List bytes})> Function()?
  onDownloadEnrollment;
  final Future<void> Function(Uri url)? onOpenCertificate;
  final SmartWorkGenericTarget? initialGeneric;
  final SmartWorkPageView initialView;
  final ValueChanged<SmartWorkPageView>? onNavigationChanged;
  final bool offline;
  final bool demoMode;
  final bool localDemoAccount;
  final bool adaptiveMobileNavigation;

  @override
  State<SmartWorkPage> createState() => SmartWorkPageState();
}

class _PersonalMenuTarget {
  const _PersonalMenuTarget({
    required this.name,
    this.url = '',
    this.section,
    this.syntheticSection = false,
  });

  final String name;
  final String url;
  final SmartWorkPageView? section;
  final bool syntheticSection;
}

class SmartWorkPageState extends State<SmartWorkPage> {
  SmartWorkPersonalSnapshot _snapshot = const SmartWorkPersonalSnapshot();
  SmartWorkPageView _view = SmartWorkPageView.module;
  SmartWorkPageView _directoryView = SmartWorkPageView.module;
  Widget? _retainedBusiness;
  _PersonalMenuTarget? _selectedGeneric;
  SmartWorkGenericRecords? _genericRecords;
  List<Widget> _serviceSections = const [];
  List<SmartWorkServiceMenuItem>? _serviceItems;
  ({List<Widget> sections, bool compact, Widget sliver})? _serviceSliver;
  bool _serviceMenuLoading = false;
  String? _serviceMenuError;
  bool _personalRefreshing = false;
  bool _loading = true;
  bool _genericLoading = false;
  bool _identityVisible = false;
  bool _familyVisible = false;
  String? _error;
  String? _genericError;
  List<String> _failures = const <String>[];
  String _loginError = '';
  bool _enrollmentDownloading = false;
  void _showMessage(String message) {
    if (!mounted) return;
    showEcjtuFeedback(context, message);
  }

  int _loadGeneration = 0;
  int _genericGeneration = 0;
  bool? _active;
  bool? _hasSavedPassword;
  bool _loginBusy = false;
  int _unreadCount = 0;
  bool _unreadInitialized = false;
  Timer? _notificationPoll;
  List<SmartWorkNotificationGroup> _notificationGroups = const [];
  SmartWorkNotificationGroup? _selectedNotificationGroup;
  List<SmartWorkNotification> _notifications = const [];
  final Map<String, List<SmartWorkNotification>> _notificationPages = {};
  final Map<String, int> _notificationTotals = {};
  final Map<String, int> _notificationNextPages = {};
  final _firstPages = <String, SmartWorkNotificationPageResult>{};
  int _groupGeneration = 0;
  int _unreadGeneration = 0;
  int _notificationGeneration = 0;
  bool _notificationsLoading = false;
  bool _notificationPaginationScheduled = false;
  String? _notificationsError;

  @override
  void initState() {
    super.initState();
    _view = widget.initialView;
    if (_view == SmartWorkPageView.generic && widget.initialGeneric != null) {
      _selectedGeneric = _PersonalMenuTarget(
        name: widget.initialGeneric!.name,
        url: widget.initialGeneric!.url,
      );
      _genericLoading = true;
    }
    _loadAccountState();
    _startNotificationPolling();
    _loadPersonal();
    if (_selectedGeneric != null) {
      unawaited(_loadGeneric(_selectedGeneric!));
    }
    if (_view == SmartWorkPageView.serviceMenu) {
      unawaited(_loadServiceMenu());
    }
    if (_view == SmartWorkPageView.notifications) {
      _notificationsLoading = true;
      unawaited(_loadNotificationGroups());
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final visible = EcjtuNavigationActivity.of(context);
    if (visible && _active == false) {
      final revision = _requestRevision;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _requestRevision == revision) refreshCurrentView();
      });
    }
    _active = visible;
  }

  Object get _requestRevision => (
    _view, _loadGeneration, _serviceMenuGeneration, _genericGeneration,
    _groupGeneration, _notificationGeneration,
  );

  void refreshCurrentView({bool personalSynced = false}) {
    if (_active != true || widget.offline) return;
    _openingSnapshot = null;
    if (_view == SmartWorkPageView.notifications) {
      unawaited(_reloadNotifications());
    } else if (_view == SmartWorkPageView.serviceMenu) {
      unawaited(_loadServiceMenu());
    } else if (_view == SmartWorkPageView.generic && _selectedGeneric != null) {
      unawaited(_loadGeneric(_selectedGeneric!));
    } else if (_view == SmartWorkPageView.menu || _personalViewTitle != null) {
      unawaited(_loadPersonal(cachedOnly: personalSynced));
    }
  }

  @override
  void didUpdateWidget(covariant SmartWorkPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    final accountChanged =
        oldWidget.studentId != widget.studentId ||
        oldWidget.demoMode != widget.demoMode;
    final offlineChanged = oldWidget.offline != widget.offline;
    if (accountChanged || offlineChanged) {
      ++_serviceMenuGeneration;
      ++_genericGeneration;
      ++_unreadGeneration;
      ++_groupGeneration;
      ++_notificationGeneration;
      _notificationsLoading = false;
    }
    if (accountChanged ||
        offlineChanged ||
        oldWidget.localDemoAccount != widget.localDemoAccount ||
        oldWidget.readCached != widget.readCached) {
      _openingSnapshot = null;
    }
    final initialGenericChanged =
        oldWidget.initialGeneric?.name != widget.initialGeneric?.name ||
        oldWidget.initialGeneric?.url != widget.initialGeneric?.url;
    if (!accountChanged && (oldWidget.initialView != widget.initialView ||
            initialGenericChanged) &&
        (initialGenericChanged || _view != widget.initialView)) {
      _view = widget.initialView;
      if (_view == SmartWorkPageView.serviceMenu &&
          !offlineChanged &&
          !accountChanged) {
        unawaited(_loadServiceMenu());
      }
      if (_view == SmartWorkPageView.notifications && !offlineChanged) {
        _selectedNotificationGroup = null;
        unawaited(_loadNotificationGroups());
      }
      _selectedGeneric =
          widget.initialView == SmartWorkPageView.generic &&
              widget.initialGeneric != null
          ? _PersonalMenuTarget(
              name: widget.initialGeneric!.name,
              url: widget.initialGeneric!.url,
            )
          : null;
      _genericRecords = null;
      _genericError = null;
      _genericLoading = _selectedGeneric != null;
      if (_selectedGeneric != null && !offlineChanged) unawaited(_loadGeneric(_selectedGeneric!));
      if (oldWidget.studentId == widget.studentId &&
          oldWidget.demoMode == widget.demoMode &&
          oldWidget.offline == widget.offline &&
          (_personalViewTitle != null || _view == SmartWorkPageView.menu)) {
        unawaited(_loadPersonal());
      }
    }
    if (offlineChanged && !accountChanged) {
      _startNotificationPolling();
      if (!widget.offline && _view == SmartWorkPageView.notifications) {
        unawaited(_reloadNotifications());
      }
      if (_view == SmartWorkPageView.serviceMenu && !accountChanged) {
        unawaited(_loadServiceMenu());
      }
      if (_selectedGeneric != null) {
        _genericLoading = true;
        _genericError = null;
        unawaited(_loadGeneric(_selectedGeneric!));
      }
      unawaited(_loadPersonal());
    }
    if (!oldWidget.authenticated &&
        widget.authenticated &&
        oldWidget.studentId == widget.studentId &&
        _view == SmartWorkPageView.menu) {
      unawaited(_loadPersonal());
    }
    if (!accountChanged) {
      return;
    }
    ++_notificationGeneration;
    _snapshot = const SmartWorkPersonalSnapshot();
    _serviceItems = null;
    _serviceSections = const [];
    _serviceSliver = null;
    _serviceMenuLoading = false;
    _serviceMenuError = null;
    _unreadCount = 0;
    _unreadInitialized = false;
    _notificationGroups = const [];
    _selectedNotificationGroup = null;
    _notifications = const [];
    _notificationPages.clear();
    _firstPages.clear();
    _notificationsError = null;
    _notificationTotals.clear();
    _notificationNextPages.clear();
    _startNotificationPolling();
    _view = widget.initialView;
    _retainedBusiness = null;
    final target = widget.initialGeneric;
    _selectedGeneric = _view == SmartWorkPageView.generic && target != null
        ? _PersonalMenuTarget(name: target.name, url: target.url)
        : null;
    _genericLoading = _selectedGeneric != null;
    if (_selectedGeneric != null) unawaited(_loadGeneric(_selectedGeneric!));
    _genericRecords = null;
    _genericError = null;
    _hasSavedPassword = null;
    _loginError = '';
    _loadAccountState();
    _loadPersonal();
    if (_view == SmartWorkPageView.serviceMenu) {
      unawaited(_loadServiceMenu());
    }
    if (_view == SmartWorkPageView.notifications) {
      _notificationsLoading = true;
      unawaited(_loadNotificationGroups());
    }
  }

  final _serviceScroll = ScrollController();
  final _notificationScroll = ScrollController();

  @override
  void dispose() {
    _serviceScroll.dispose();
    _notificationScroll.dispose();
    _notificationPoll?.cancel();
    super.dispose();
  }

  void _startNotificationPolling() {
    _notificationPoll?.cancel();
    if (widget.studentId.isEmpty || widget.offline || widget.demoMode) return;
    unawaited(_refreshUnreadCount());
    _notificationPoll = Timer.periodic(
      const Duration(minutes: 1),
      (_) => unawaited(_refreshUnreadCount()),
    );
  }

  Future<void> _refreshUnreadCount() async {
    if (!BusinessAccess.notifications) return;
    final studentId = widget.studentId;
    final generation = ++_unreadGeneration;
    try {
      final count = await widget.loadUnreadCount();
      if (!BusinessAccess.notifications) return;
      if (!mounted || widget.studentId != studentId || generation != _unreadGeneration) return;
      final isNew = _unreadInitialized && count > _unreadCount;
      if (_unreadInitialized && count == _unreadCount) return;
      setState(() {
        _unreadCount = count;
        _unreadInitialized = true;
      });
      if (isNew && _active == true && _view == SmartWorkPageView.notifications) {
        unawaited(_reloadNotifications());
      }
      if (isNew &&
          (Platform.isAndroid || Platform.isIOS) &&
          ModalRoute.of(context)?.isCurrent == true) {
        final navigator = Navigator.of(context, rootNavigator: true);
        final open = IosPlatform.usesSystemGlass
            ? await showIosGlassAlert(context, title: '学工通知',
                message: '有 $count 条未读通知', cancel: '稍后查看', action: '查看')
            : await liquid.GlassDialog.show<bool>(
          context: context,
          title: '学工通知',
          message: '有 $count 条未读通知',
          barrierDismissible: true,
          actions: [
            liquid.GlassDialogAction(label: '稍后查看', onPressed: () => navigator.pop(false)),
            liquid.GlassDialogAction(label: '查看', isPrimary: true, onPressed: () => navigator.pop(true)),
          ],
        );
        if (mounted && open == true && widget.studentId == studentId) _openNotifications();
      }
    } catch (_) {
      // Keep the last known count while the session or network is unavailable.
    }
  }

  @override
  Widget build(BuildContext context) => EcjtuSwipeBack(
    onBack: back,
    navigationIdentity: (
      _view,
      _selectedGeneric?.name,
      _selectedNotificationGroup,
    ),
    useParentMotion: _view == SmartWorkPageView.module,
    child: _buildPage(context),
  );

  void back() {
    if (_view == SmartWorkPageView.module) {
      widget.onBack();
    } else if (_view == SmartWorkPageView.notifications) {
      if (_selectedNotificationGroup == null) {
        _goModule();
      } else {
        _closeNotificationGroup();
      }
    } else if (_view == SmartWorkPageView.menu ||
        _view == SmartWorkPageView.serviceMenu) {
      _goModule();
    } else {
      _goMenu();
    }
  }

  void _directoryBack() {
    if (_directoryView == SmartWorkPageView.module) {
      widget.onBack();
    } else {
      _goModule();
    }
  }

  void _closeNotificationGroup() {
    ++_notificationGeneration;
    setState(() {
      _selectedNotificationGroup = null;
      _notificationsLoading = false;
      _notificationsError = null;
    });
    unawaited(_loadNotificationGroups());
  }

  Widget _buildPage(BuildContext context) {
    final key = ValueKey<String>(
      '${_view.name}:${_selectedGeneric?.name ?? ''}',
    );
    if (!widget.adaptiveMobileNavigation) {
      return SmartWorkPageSwitcher(pageKey: key, child: _buildView());
    }
    final directory =
        {
          SmartWorkPageView.module,
          SmartWorkPageView.menu,
          SmartWorkPageView.serviceMenu,
        }.contains(_view) ||
        (_view == SmartWorkPageView.notifications &&
            _selectedNotificationGroup == null);
    if (directory) {
      _directoryView = _view;
    } else {
      _retainedBusiness = _buildView();
    }
    return EcjtuMobileDirectoryDetail(
      onDirectoryBack: _directoryBack,
      directoryIdentity: _directoryView,
      directory: SmartWorkPageSwitcher(
        pageKey: ValueKey('directory:${_directoryView.name}'),
        navigationDepth: _directoryView == SmartWorkPageView.module ? 0 : 1,
        onBack: _directoryBack,
        child: switch (_directoryView) {
          SmartWorkPageView.menu => _buildMenu(),
          SmartWorkPageView.serviceMenu => _buildServiceMenu(),
          SmartWorkPageView.notifications => _buildNotifications(
            directoryOnly: true,
          ),
          _ => _buildModule(),
        },
      ),
      business: _retainedBusiness ?? const SizedBox.shrink(),
      showBusiness: !directory,
      onBusinessBack: back,
    );
  }

  String? get _personalViewTitle => switch (_view) {
    SmartWorkPageView.profile => '学籍信息',
    SmartWorkPageView.family => '家庭信息',
    SmartWorkPageView.dormitory => '宿舍信息',
    SmartWorkPageView.changes => '学籍异动',
    SmartWorkPageView.sport => '体测成绩',
    SmartWorkPageView.scholarships => '我的奖学金',
    SmartWorkPageView.evaluation => '综测信息',
    _ => null,
  };

  bool get _hasCurrentSection {
    final profile = _snapshot.studentProfile;
    return switch (_view) {
      SmartWorkPageView.family => _snapshot.profileSectionUpdatedAt.containsKey('family') ||
          profile?.familyMembers.isNotEmpty == true,
      SmartWorkPageView.dormitory => _snapshot.profileSectionUpdatedAt.containsKey('dormitory') ||
          profile?.dormitoryMembers.isNotEmpty == true,
      SmartWorkPageView.changes => _snapshot.profileSectionUpdatedAt.containsKey('changes') ||
          profile?.enrollmentChanges.isNotEmpty == true,
      SmartWorkPageView.profile => profile != null,
      SmartWorkPageView.sport => _snapshot.sportUpdatedAt != null || _snapshot.sportGrades.isNotEmpty,
      SmartWorkPageView.scholarships => _snapshot.scholarshipUpdatedAt != null || _snapshot.scholarships.isNotEmpty,
      SmartWorkPageView.evaluation => _snapshot.evaluationUpdatedAt != null || _snapshot.evaluations.isNotEmpty,
      _ => false,
    };
  }

  Widget _buildView() {
    final personalTitle = _personalViewTitle;
    if (personalTitle != null && (_loading || _personalRefreshing)) {
      return _page(
        title: personalTitle,
        backTitle: '返回学工信息',
        onBack: _goMenu,
        children: [SmartWorkLoading(message: '正在读取$personalTitle')],
      );
    }
    final sectionError = switch (_view) {
      SmartWorkPageView.family =>
        _snapshot.studentProfile?.sectionErrors['family'],
      SmartWorkPageView.dormitory =>
        _snapshot.studentProfile?.sectionErrors['dormitory'],
      SmartWorkPageView.changes =>
        _snapshot.studentProfile?.sectionErrors['changes'],
      _ => null,
    };
    final personalError =
        _error ??
        (sectionError?.isNotEmpty == true ? sectionError : null) ??
        (personalTitle == null
            ? null
            : _failureFor(
                _view == SmartWorkPageView.scholarships ? '奖学金' : personalTitle,
              ));
    if (personalTitle != null && personalError != null && !_hasCurrentSection) {
      return _page(
        title: personalTitle,
        backTitle: '返回学工信息',
        onBack: _goMenu,
        children: [SmartWorkLoading(message: personalError)],
      );
    }
    switch (_view) {
      case SmartWorkPageView.module:
        return _buildModule();
      case SmartWorkPageView.serviceMenu:
        return _buildServiceMenu();
      case SmartWorkPageView.notifications:
        return _buildNotifications();
      case SmartWorkPageView.menu:
        return _buildMenu();
      case SmartWorkPageView.profile:
        return _buildProfile();
      case SmartWorkPageView.family:
        return _buildFamily();
      case SmartWorkPageView.dormitory:
        return _buildDormitory();
      case SmartWorkPageView.changes:
        return _buildChanges();
      case SmartWorkPageView.sport:
        return _buildSport();
      case SmartWorkPageView.scholarships:
        return _buildScholarships();
      case SmartWorkPageView.evaluation:
        return _buildEvaluation();
      case SmartWorkPageView.enrollment:
        return _buildEnrollment();
      case SmartWorkPageView.generic:
        return _buildGeneric();
    }
  }

  Widget _buildModule() {
    return _page(
      title: '智慧学工',
      backTitle: '返回工作台',
      onBack: widget.onBack,
      children: [
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ConstrainedBox(
              constraints: BoxConstraints(
                maxWidth: workbenchEntryMaxWidth(context),
              ),
              child: EcjtuEntryCard(
                icon: 'smart_work_grid.svg',
                title: '学工服务',
                detail: EcjtuMetrics.phoneLayout(context) ? '' : '查看原版智慧学工全部服务',
                onPressed: _entry(RemoteFeature.smartWorkServices, _openServiceMenu),
              ),
            ),
            SizedBox(height: workbenchEntryGap(context)),
            ConstrainedBox(
              constraints: BoxConstraints(
                maxWidth: workbenchEntryMaxWidth(context),
              ),
              child: EcjtuEntryCard(
                icon: 'smart_work_id_card.svg',
                title: '学工信息',
                detail: EcjtuMetrics.phoneLayout(context) ? '' : '体测、综测与学籍信息',
                onPressed: _entry(RemoteFeature.smartWorkInfo, _openPersonal),
              ),
            ),
            SizedBox(height: workbenchEntryGap(context)),
            ConstrainedBox(
              constraints: BoxConstraints(
                maxWidth: workbenchEntryMaxWidth(context),
              ),
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  EcjtuEntryCard(
                    icon: 'smart_work_notification.svg',
                    title: '学工通知',
                    detail: EcjtuMetrics.phoneLayout(context)
                        ? ''
                        : '查看学工消息与审批通知',
                    onPressed: _entry(RemoteFeature.smartWorkNotifications, _openNotifications),
                  ),
                  if (_unreadCount > 0)
                    Positioned(
                      top: 3,
                      right: 4,
                      child: SmartWorkUnreadBadge(count: _unreadCount),
                    ),
                ],
              ),
            ),
          ],
        ),
        Align(
          alignment: Alignment.topLeft,
          child: SmartWorkSessionStatus(
            authenticated: widget.authenticated,
            pending: _loginBusy || widget.authenticating,
            title: _sessionTitle,
            detail: _sessionDetail,
            actionLabel: _sessionActionLabel,
            onAction: _sessionAction,
          ),
        ),
      ],
    );
  }

  void _openNotifications() {
    if (!BusinessAccess.notifications) return;
    ++_notificationGeneration;
    setState(() {
      _view = SmartWorkPageView.notifications;
      _selectedNotificationGroup = null;
      _notificationsError = null;
      _notificationsLoading = _notificationGroups.isEmpty;
    });
    _notifyNavigation();
    unawaited(_loadNotificationGroups());
  }

  Future<void> _reloadNotifications() async {
    final generation = ++_notificationGeneration;
    _notificationsLoading = false;
    await _loadNotificationGroups();
    if (!mounted || generation != _notificationGeneration ||
        _view != SmartWorkPageView.notifications || _selectedNotificationGroup == null) return;
    await _loadNextNotificationPage(restart: true);
  }

  Future<void> _loadNotificationGroups() async {
    final generation = ++_groupGeneration;
    if (widget.offline) {
      if (mounted) setState(() => _notificationsLoading = false);
      return;
    }
    final studentId = widget.studentId;
    try {
      final groups = await widget.loadNotificationGroups();
      if (!mounted ||
          widget.studentId != studentId ||
          _view != SmartWorkPageView.notifications ||
          generation != _groupGeneration) {
        return;
      }
      setState(() {
        _notificationGroups = groups;
        if (_selectedNotificationGroup == null) {
          _notificationsLoading = false;
          _notificationsError = null;
        }
      });
    } catch (error) {
      if (!mounted ||
          widget.studentId != studentId ||
          generation != _groupGeneration ||
          _selectedNotificationGroup != null ||
          _view != SmartWorkPageView.notifications) {
        return;
      }
      setState(() {
        _notificationsLoading = false;
        _notificationsError = error.toString();
      });
    }
  }

  String _notificationGroupKey(SmartWorkNotificationGroup group) =>
      '${group.modular}:${group.sendUid}';

  void _selectNotificationGroup(String key) {
    if (_selectedNotificationGroup case final selected?) {
      if (_notificationGroupKey(selected) == key && _notificationsError == null) return;
    }
    ++_notificationGeneration;
    final group = key.isEmpty
        ? null
        : _notificationGroups
              .where((item) => _notificationGroupKey(item) == key)
              .firstOrNull;
    setState(() {
      _selectedNotificationGroup = group;
      _notifications = group == null
          ? const []
          : (_notificationPages[key] ?? const []);
      _notificationsLoading = false;
      _notificationsError = null;
    });
    if (group != null) unawaited(_loadNextNotificationPage(restart: true));
    if (!widget.offline && group != null && group.unreadCount > 0) {
      unawaited(_markNotificationGroupRead(group));
    }
  }

  Future<void> _markNotificationGroupRead(
    SmartWorkNotificationGroup group,
  ) async {
    final studentId = widget.studentId;
    final generation = _groupGeneration;
    try {
      await widget.markNotificationGroupRead(
        modular: group.modular,
        sendUid: group.sendUid,
      );
      if (!mounted || widget.studentId != studentId || widget.offline) return;
      await _refreshUnreadCount();
      if (mounted && widget.studentId == studentId && generation == _groupGeneration) {
        setState(() {
          _notificationGroups = [
            for (final item in _notificationGroups)
              item.modular == group.modular && item.sendUid == group.sendUid
                  ? SmartWorkNotificationGroup(
                      modular: item.modular,
                      sendUid: item.sendUid,
                      latest: item.latest,
                      unreadCount: 0,
                    )
                  : item,
          ];
        });
      }
    } catch (_) {}
  }

  void _scheduleNotificationPage(ScrollMetrics metrics) {
    if (metrics.axis != Axis.vertical ||
        metrics.extentAfter >= 180 ||
        _notificationPaginationScheduled ||
        _notificationsLoading ||
        _notificationsError != null ||
        !_notificationHasMore) {
      return;
    }
    final group = _selectedNotificationGroup;
    _notificationPaginationScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _notificationPaginationScheduled = false;
      if (!mounted ||
          _view != SmartWorkPageView.notifications ||
          _selectedNotificationGroup != group ||
          _notificationsLoading ||
          _notificationsError != null ||
          !TickerMode.valuesOf(context).enabled) {
        return;
      }
      unawaited(_loadNextNotificationPage());
    });
  }

  Future<void> _loadNextNotificationPage({bool restart = false}) async {
    if (_notificationsLoading ||
        widget.offline ||
        _selectedNotificationGroup == null) {
      return;
    }
    final generation = _notificationGeneration;
    final activeGroups = [_selectedNotificationGroup!];
    final pending = activeGroups.where((group) {
      if (restart) return true;
      final key = _notificationGroupKey(group);
      final total = _notificationTotals[key];
      return total == null || (_notificationPages[key]?.length ?? 0) < total;
    }).toList();
    if (pending.isEmpty) return;
    final studentId = widget.studentId;
    final selectedGroup = _selectedNotificationGroup;
    setState(() {
      _notificationsLoading = true;
      _notificationsError = null;
    });
    try {
      final results = await Future.wait(
        pending.map((group) {
          final key = _notificationGroupKey(group);
          return widget.loadNotificationPage(
            modular: group.modular,
            sendUid: group.sendUid,
            page: restart ? 1 : _notificationNextPages[key] ?? 1,
            total: restart ? 0 : _notificationTotals[key] ?? 0,
          );
        }),
      );
      if (!mounted ||
          widget.studentId != studentId ||
          _selectedNotificationGroup != selectedGroup ||
          generation != _notificationGeneration) {
        return;
      }
      setState(() {
        for (var index = 0; index < pending.length; index++) {
          final key = _notificationGroupKey(pending[index]);
          if (restart && identical(_firstPages[key], results[index])) continue;
          if (restart) _firstPages[key] = results[index];
          final items = [
            if (!restart) ...?_notificationPages[key],
            ...results[index].items,
          ];
          _notificationPages[key] = items;
          _notificationTotals[key] = results[index].items.isEmpty
              ? items.length
              : results[index].total;
          _notificationNextPages[key] = restart ? 2 : (_notificationNextPages[key] ?? 1) + 1;
        }
        _notifications = [
          for (final group in activeGroups)
            ...?_notificationPages[_notificationGroupKey(group)],
        ]..sort((a, b) => b.sentAt.compareTo(a.sentAt));
        _notificationsLoading = false;
      });
    } catch (error) {
      if (!mounted ||
          widget.studentId != studentId ||
          generation != _notificationGeneration) {
        return;
      }
      setState(() {
        _notificationsLoading = false;
        _notificationsError = error.toString();
      });
    }
  }

  bool get _notificationHasMore {
    final groups = _selectedNotificationGroup == null
        ? const <SmartWorkNotificationGroup>[]
        : [_selectedNotificationGroup!];
    return groups.any((group) {
      final key = _notificationGroupKey(group);
      final total = _notificationTotals[key];
      return total == null || (_notificationPages[key]?.length ?? 0) < total;
    });
  }

  Widget _buildNotifications({bool directoryOnly = false}) {
    final selected = directoryOnly ? null : _selectedNotificationGroup;
    if (selected == null) {
      return _page(
        title: '学工通知',
        backTitle: '返回智慧学工',
        onBack: _goModule,
        children: [
          if (_notificationsLoading)
            const SmartWorkLoading(message: '正在读取学工通知'),
          if (_notificationsError != null)
            SmartWorkInlineMessage(message: _notificationsError!, error: true),
          if (_notificationGroups.isNotEmpty)
            LayoutBuilder(
              builder: (context, constraints) {
                final gap = workbenchEntryGap(context);
                final availableWidth = constraints.maxWidth;
                final columns = ((availableWidth + gap) / (280 + gap))
                    .floor()
                    .clamp(1, 3);
                final cardWidth =
                    ((availableWidth - gap * (columns - 1)) / columns).clamp(
                      0.0,
                      workbenchEntryMaxWidth(context),
                    );
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    for (
                      var start = 0;
                      start < _notificationGroups.length;
                      start += columns
                    ) ...[
                      if (start > 0) SizedBox(height: gap),
                      IntrinsicHeight(
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            for (
                              var offset = 0;
                              offset < columns &&
                                  start + offset < _notificationGroups.length;
                              offset++
                            ) ...[
                              if (offset > 0) SizedBox(width: gap),
                              SizedBox(
                                width: cardWidth,
                                child: _notificationGroupCard(
                                  _notificationGroups[start + offset],
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ],
                  ],
                );
              },
            ),
        ],
      );
    }
    final lazy = workbenchPhoneLayout(context);
    return NotificationListener<ScrollMetricsNotification>(
      onNotification: (notification) {
        if (notification.depth == 0) {
          _scheduleNotificationPage(notification.metrics);
        }
        return false;
      },
      child: NotificationListener<ScrollNotification>(
        onNotification: (notification) {
          if (notification.depth == 0) {
            _scheduleNotificationPage(notification.metrics);
          }
          return false;
        },
        child: _page(
          title: selected.title,
          backTitle: '返回学工通知',
          onBack: _closeNotificationGroup,
          lazyNotifications: lazy,
          children: [
            if (_notificationsError != null)
              SmartWorkInlineMessage(
                message: _notificationsError!,
                error: true,
              ),
            if (_notifications.isNotEmpty) _notificationList(lazy: lazy),
            if (_notificationsLoading)
              const SmartWorkLoading(message: '正在读取学工通知'),
            if ((_notificationTotals.containsKey(_notificationGroupKey(selected)) ||
                (!_notificationsLoading && _notificationsError == null)) &&
                _notifications.isEmpty)
              SmartWorkPersonalNote(message: BusinessUpdates.layout('学工通知').empty ?? '暂无通知'),
            if (!_notificationsLoading && _notificationHasMore)
              TextButton(
                onPressed: () => unawaited(_loadNextNotificationPage()),
                child: const Text('加载更多'),
              ),
          ],
        ),
      ),
    );
  }

  Widget _notificationList({required bool lazy}) {
    final items = _notifications;
    final dark = Theme.of(context).brightness == Brightness.dark;
    const radius = Radius.circular(8);
    final decoration = BoxDecoration(
      color: dark ? EcjtuColors.surfaceFor(context) : const Color(0xFFF9FBFD),
      border: Border.all(
        color: EcjtuColors.borderFrom(
          context,
          dark ? const Color(0xFF2C4058) : const Color(0xFFD5E4EF),
        ),
      ),
      borderRadius: const BorderRadius.all(radius),
    );
    Widget row(int index) {
      final item = items[index];
      return _SmartWorkNotificationRow(
        item: item,
        first: index == 0,
        onPressed: item.link == null || widget.onOpenUrl == null
            ? null
            : () => widget.onOpenUrl!(item.link!, title: '学工通知'),
      );
    }

    if (!lazy) {
      return Container(
        width: double.infinity,
        decoration: decoration,
        clipBehavior: Clip.antiAlias,
        child: Column(children: List.generate(items.length, row)),
      );
    }
    return DecoratedSliver(
      decoration: decoration,
      sliver: SliverList.builder(
        itemCount: items.length,
        itemBuilder: (context, index) {
          final first = index == 0;
          final last = index == items.length - 1;
          // Keep the last row's ink and focus when another page is appended.
          return ClipRRect(
            clipBehavior: first || last ? Clip.antiAlias : Clip.none,
            borderRadius: BorderRadius.vertical(
              top: first ? radius : Radius.zero,
              bottom: last ? radius : Radius.zero,
            ),
            child: Padding(
              padding: EdgeInsets.fromLTRB(1, first ? 1 : 0, 1, last ? 1 : 0),
              child: row(index),
            ),
          );
        },
      ),
    );
  }

  Widget _notificationGroupCard(SmartWorkNotificationGroup group) {
    final icon = switch (group.modular) {
      1 => 'smart_work_calendar.svg',
      2 => 'smart_work_clipboard.svg',
      3 => 'smart_work_list.svg',
      4 => 'smart_work_status.svg',
      5 => 'smart_work_heart.svg',
      8 => 'smart_work_alert.svg',
      _ => 'smart_work_notification.svg',
    };
    return Stack(
      fit: StackFit.expand,
      children: [
        EcjtuEntryCard(
          icon: icon,
          title: group.title,
          fixedPreview: true,
          detail: group.latest.trim().isEmpty ? '暂无消息' : group.latest.trim(),
          onPressed: () =>
              _selectNotificationGroup(_notificationGroupKey(group)),
        ),
        if (group.unreadCount > 0)
          Positioned(
            top: 5,
            right: 7,
            child: SmartWorkUnreadBadge(count: group.unreadCount),
          ),
      ],
    );
  }

  // Keep category widgets stable across browser and navigation rebuilds.
  // Their layout still responds to theme, viewport and text scaling changes.
  List<Widget> _groupServices(List<SmartWorkServiceMenuItem> items) {
    final groups = <String, List<SmartWorkServiceMenuItem>>{};
    for (final item in items) {
      final category = switch (item.category.trim()) {
        '' => '其他功能',
        '功能列表' => '学工服务',
        final name => name,
      };
      groups
          .putIfAbsent(category, () => <SmartWorkServiceMenuItem>[])
          .add(item);
    }
    return [
      for (final entry in groups.entries)
        SmartWorkTileGrid(
          heading: Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: SmartWorkCategoryHeading(entry.key),
          ),
          itemCount: entry.value.length,
          titleAt: (index) => entry.value[index].name,
          itemBuilder: (context, index, compact) {
            final item = entry.value[index];
            return SmartWorkMenuTile(
              title: item.name,
              icon: _serviceIconFor(item),
              compact: compact,
              onPressed: () => _openService(item),
            );
          },
        ),
    ];
  }

  Widget _serviceList(List<Widget> sections, bool compact) {
    if (_serviceMenuLoading || _serviceSections.isEmpty) {
      return SliverList.list(children: sections);
    }
    if (_serviceMenuError != null) return SmartWorkTileGrid.sliverList(sections);
    final cached = _serviceSliver;
    if (cached != null &&
        cached.sections == _serviceSections &&
        cached.compact == compact) {
      return cached.sliver;
    }
    final list = SmartWorkTileGrid.sliverList(sections);
    _serviceSliver = (sections: _serviceSections, compact: compact, sliver: list);
    return list;
  }

  Widget _buildServiceMenu() {
    return _page(
      title: '学工服务',
      sectionScroll: _serviceScroll,
      backTitle: '返回智慧学工',
      onBack: _goModule,
      children: [
        if (_serviceMenuLoading)
          const SmartWorkLoading(message: '正在读取学工服务')
        else ...[
          if (_serviceMenuError != null)
            SmartWorkInlineMessage(message: _serviceMenuError!, error: true),
          ..._serviceSections,
        ],
      ],
    );
  }

  Widget _buildMenu() {
    final reading =
        widget.authenticated &&
        _view == SmartWorkPageView.menu &&
        _personalRefreshing;
    final targets = reading ? const <_PersonalMenuTarget>[] : _menuTargets();
    final hasSnapshot = _hasSnapshot;
    return _page(
      title: '学工信息',
      backTitle: '返回智慧学工',
      onBack: _goModule,
      children: [
        // Not signed in: never surface a sync failure panel. The note below
        // already explains the state, and an error banner here is what made
        // the page look broken before the user had signed in at all.
        if (!widget.authenticated) ...[
          const SmartWorkPersonalNote(message: '你当前未登录，将显示本地缓存信息'),
          if (_loading && !hasSnapshot)
            const SmartWorkLoading(message: '正在读取本地缓存'),
          if (!_loading && targets.isEmpty && !hasSnapshot)
            const SmartWorkPersonalNote(message: '暂无已保存的学工信息'),
        ] else ...[
          if (_error != null)
            SmartWorkInlineMessage(message: _error!, error: true),
          if (_failures.isNotEmpty && hasSnapshot)
            SmartWorkLoading(message: _failures.join('\n')),
          if (reading) const SmartWorkLoading(message: '正在读取学工信息'),
          if (!reading && !_loading && targets.isEmpty && _error == null)
            const SmartWorkPersonalNote(message: '暂无已保存的学工信息'),
        ],
        if (targets.isNotEmpty)
          SmartWorkTileGrid(
            itemCount: targets.length,
            itemBuilder: (context, index, compact) {
              final target = targets[index];
              return SmartWorkMenuTile(
                title: target.name,
                selected:
                    widget.adaptiveMobileNavigation &&
                    (_view == target.section ||
                        (_view == SmartWorkPageView.generic &&
                            _selectedGeneric?.name == target.name)),
                icon: _personalIconFor(target),
                compact: compact,
                onPressed: () {
                  if (_view == SmartWorkPageView.menu && _personalRefreshing) return;
                  _openTarget(target);
                },
              );
            },
          ),
        if (!reading) SmartWorkUpdatedLabel(updatedAt: _snapshot.menuUpdatedAt),
      ],
    );
  }

  Widget _buildProfile() {
    final profile = _snapshot.studentProfile;
    final profileError = _error ?? _failureFor('学籍信息');
    final officialUrl = _snapshot.menuItems
        .where((item) => item.name == '学籍信息')
        .map((item) => item.url.trim())
        .firstWhere((url) => url.isNotEmpty, orElse: () => '');
    final avatarSource = profile == null
        ? ''
        : (profile.avatar.trim().isNotEmpty
              ? profile.avatar.trim()
              : profile.avatarUrl.trim());
    return _page(
      title: '学籍信息',
      backTitle: '返回学工信息',
      onBack: _goMenu,
      children: [
        if (_loading && profile == null)
          const SmartWorkLoading(message: '正在同步学籍信息'),
        if (profileError != null)
          SmartWorkLoading(message: profileError),
        if (profile == null &&
            !_loading &&
            _error == null &&
            profileError == null)
          SmartWorkPersonalNote(
            message: widget.authenticated ? '暂无可同步的学籍信息' : '当前没有本地缓存的学籍信息',
          ),
        if (profile != null) ...[
          SmartWorkProfileCard(
            profile: profile,
            identityVisible: _identityVisible,
            onToggleIdentity: () =>
                setState(() => _identityVisible = !_identityVisible),
            onAvatarPressed: avatarSource.isEmpty
                ? null
                : () => _showAvatar(avatarSource),
          ),
          if (widget.authenticated &&
              !_personalRefreshing &&
              profileError == null &&
              officialUrl.isNotEmpty)
            _openOfficialButton('前往官网修改', officialUrl),
          SmartWorkUpdatedLabel(updatedAt: _snapshot.studentUpdatedAt),
        ],
      ],
    );
  }

  Widget _buildFamily() {
    final profile = _snapshot.studentProfile;
    final error = _error ?? profile?.sectionErrors['family'] ?? '';
    final rows =
        profile?.familyMembers
            .map(
              (member) => <String>[
                _familyValue(member.name),
                member.relation,
                _familyValue(member.birthday),
                _familyValue(member.age),
                _familyValue(member.phone),
                _familyValue(member.workplace),
              ],
            )
            .toList(growable: false) ??
        const <List<String>>[];
    return _page(
      title: '家庭信息',
      backTitle: '返回学工信息',
      onBack: _goMenu,
      children: [
        if (_loading && profile == null)
          const SmartWorkLoading(message: '正在同步学籍信息'),
        if (error.isNotEmpty && profile == null)
          SmartWorkLoading(message: error),
        if (profile == null && !_loading)
          SmartWorkPersonalNote(
            message: widget.authenticated ? '暂无可同步的学籍信息' : '当前没有本地缓存的学籍信息',
          ),
        if (profile != null) ...[
          if (error.isNotEmpty) SmartWorkLoading(message: error),
          SmartWorkStudentSection(
            title: '家庭信息',
            action: SmartWorkVisibilityButton(
              visible: _familyVisible,
              onPressed: () => setState(() => _familyVisible = !_familyVisible),
              label: '家庭信息',
            ),
            child: _recordTable('家庭信息',
              columns: const ['姓名', '关系', '出生日期', '年龄', '联系方式', '工作单位'],
              rows: rows,
              emptyLabel: '暂无家庭信息',
              studentTable: true,
              embedded: true,
            ),
          ),
          SmartWorkUpdatedLabel(updatedAt: _snapshot.profileSectionUpdatedAt['family']),
        ],
      ],
    );
  }

  Widget _buildDormitory() {
    final profile = _snapshot.studentProfile;
    final error = _error ?? profile?.sectionErrors['dormitory'] ?? '';
    final members =
        profile?.dormitoryMembers ?? const <SmartWorkDormitoryMember>[];
    return _page(
      title: '宿舍信息',
      backTitle: '返回学工信息',
      onBack: _goMenu,
      children: [
        if (error.isNotEmpty) SmartWorkLoading(message: error),
        if (profile == null)
          SmartWorkPersonalNote(
            message: widget.authenticated ? '暂无宿舍信息' : '当前没有本地缓存的宿舍信息',
          )
        else ...[
          SmartWorkStudentSection(
            title: '宿舍成员',
            subtitle: profile.dormitoryLabel.isNotEmpty
                ? '宿舍：${profile.dormitoryLabel}'
                : '',
            child: members.isEmpty
                ? const SmartWorkPersonalNote(message: '暂无宿舍成员信息')
                : SmartWorkDormitoryGrid(members: members),
          ),
          SmartWorkUpdatedLabel(updatedAt: _snapshot.profileSectionUpdatedAt['dormitory']),
        ],
      ],
    );
  }

  Widget _buildChanges() {
    final profile = _snapshot.studentProfile;
    final error = _error ?? profile?.sectionErrors['changes'] ?? '';
    final rows =
        profile?.enrollmentChanges
            .map(
              (record) => <String>[
                _pick(record, const ['异动操作', 'operation', 'operate', 'action']),
                _pick(record, const ['类型', 'type', 'changeType']),
                _pick(record, const [
                  '原专业班级',
                  'oldClass',
                  'beforeClass',
                  'oldbjname',
                ]),
                _pick(record, const [
                  '新专业班级',
                  'newClass',
                  'afterClass',
                  'newbjname',
                ]),
                _pick(record, const [
                  '异动时间',
                  'changeTime',
                  'createtime',
                  'updatetime',
                ]),
                _pick(record, const ['原因', 'reason', 'remark', 'beizhu']),
              ],
            )
            .toList(growable: false) ??
        const <List<String>>[];
    return _page(
      title: '学籍异动',
      backTitle: '返回学工信息',
      onBack: _goMenu,
      children: [
        if (_loading && profile == null)
          const SmartWorkLoading(message: '正在同步学籍信息'),
        if (error.isNotEmpty && profile == null)
          SmartWorkLoading(message: error),
        if (profile == null && !_loading)
          SmartWorkPersonalNote(
            message: widget.authenticated ? '暂无可同步的学籍信息' : '当前没有本地缓存的学籍信息',
          ),
        if (profile != null) ...[
          if (error.isNotEmpty) SmartWorkLoading(message: error),
          SmartWorkStudentSection(
            title: '学籍异动',
            child: _recordTable('学籍异动',
              columns: const ['异动操作', '类型', '原专业班级', '新专业班级', '异动时间', '原因'],
              rows: rows,
              emptyLabel: '暂无学籍异动记录',
              studentTable: true,
              embedded: true,
            ),
          ),
          SmartWorkUpdatedLabel(updatedAt: _snapshot.profileSectionUpdatedAt['changes']),
        ],
      ],
    );
  }

  Widget _buildSport() {
    final sportError = _error ?? _failureFor('体测成绩');
    return _page(
      title: '体测成绩',
      backTitle: '返回学工信息',
      onBack: _goMenu,
      children: [
        if (_loading && _snapshot.sportGrades.isEmpty)
          const SmartWorkLoading(message: '正在同步体测成绩'),
        if (sportError != null)
          SmartWorkLoading(message: sportError),
        if (_snapshot.sportGrades.isEmpty && !_loading)
          SmartWorkPersonalNote(
            message: widget.authenticated ? '已同步，暂无体测成绩' : '当前没有本地缓存的体测成绩',
          ),
        for (final grade in _snapshot.sportGrades)
          SmartWorkSportCard(grade: grade),
        SmartWorkUpdatedLabel(updatedAt: _snapshot.sportUpdatedAt),
      ],
    );
  }

  Widget _buildEnrollment() {
    return _page(
      title: '入学登记表',
      backTitle: '返回学工信息',
      onBack: _goMenu,
      children: [
        SmartWorkPersonalNote(message: '入学登记表为 Word 文档，点击下方按钮确认后下载保存。'),
        Align(
          alignment: Alignment.centerLeft,
          child: Padding(
            padding: const EdgeInsets.only(top: 14),
            child: TextButton(
              onPressed: _enrollmentDownloading ? null : _downloadEnrollment,
              style: TextButton.styleFrom(
                backgroundColor: EcjtuColors.surfaceFrom(
                  context,
                  Theme.of(context).brightness == Brightness.dark
                      ? const Color(0xFF12263A)
                      : const Color(0xFFF5FBFF),
                ),
                foregroundColor: EcjtuColors.textFrom(
                  context,
                  Theme.of(context).brightness == Brightness.dark
                      ? const Color(0xFF9ACDF0)
                      : const Color(0xFF176795),
                ),
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 9,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(6),
                ),
              ),
              child: Text(_enrollmentDownloading ? '正在准备下载' : '下载入学登记表'),
            ),
          ),
        ),
      ],
    );
  }

  Future<void> _downloadEnrollment() async {
    if (_enrollmentDownloading) return;
    final download = widget.onDownloadEnrollment;
    if (download == null) return;
    final confirmed = await showEcjtuDialog<bool>(
      context: context,
      builder: (dialogContext) => EcjtuDialog(
        title: const Text('下载入学登记表'),
        content: const Text('将下载 Word 文档（.docx）到本机，是否继续？'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('下载'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() => _enrollmentDownloading = true);
    try {
      // 先取内容与官方文件名（含姓名学号），再用它作为保存对话框的建议名。
      final file = await download();
      if (file.bytes.length < 4 ||
          file.bytes[0] != 0x50 ||
          file.bytes[1] != 0x4B) {
        throw const FormatException('下载内容不是有效的 Word 文档');
      }
      if (!mounted) return;
      final path = await saveNativeDocument(
        file.bytes,
        file.fileName,
        mimeType:
            'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
        acceptedTypeGroups: const [
          XTypeGroup(label: 'Word', extensions: ['docx']),
        ],
      );
      if (path != null && mounted) _showMessage('入学登记表已保存到 $path');
    } catch (error, stackTrace) {
      debugPrint('入学登记表下载失败：${error.runtimeType}');
      debugPrintStack(stackTrace: stackTrace);
      if (mounted) {
        _showMessage(error.toString().replaceFirst('Bad state: ', '').trim());
      }
    } finally {
      if (mounted) setState(() => _enrollmentDownloading = false);
    }
  }

  Widget _buildEvaluation() {
    final evaluationError = _error ?? _failureFor('综测信息');
    return _page(
      title: '综测信息',
      backTitle: '返回学工信息',
      onBack: _goMenu,
      children: [
        if (_loading && _snapshot.evaluations.isEmpty)
          const SmartWorkLoading(message: '正在同步综测信息'),
        if (evaluationError != null)
          SmartWorkLoading(message: evaluationError),
        if (_snapshot.evaluations.isEmpty && !_loading)
          SmartWorkPersonalNote(
            message: widget.authenticated ? '已同步，暂无综测信息' : '当前没有本地缓存的综测信息',
          ),
        for (final evaluation in _snapshot.evaluations)
          SmartWorkEvaluationCard(evaluation: evaluation),
        SmartWorkUpdatedLabel(updatedAt: _snapshot.evaluationUpdatedAt),
      ],
    );
  }

  Widget _buildScholarships() {
    final scholarshipError = _error ?? _failureFor('奖学金');
    final rows = _snapshot.scholarships
        .map((record) => <String>[record.term, record.name, record.courseScore])
        .toList(growable: false);
    return _page(
      title: '我的奖学金',
      backTitle: '返回学工信息',
      onBack: _goMenu,
      children: [
        if (_loading && _snapshot.scholarships.isEmpty)
          const SmartWorkLoading(message: '正在读取奖学金信息'),
        if (scholarshipError != null)
          SmartWorkLoading(message: scholarshipError),
        if (_snapshot.scholarships.isEmpty && !_loading)
          SmartWorkPersonalNote(message: BusinessUpdates.layout('我的奖学金').empty ?? '暂无奖学金信息'),
        if (_snapshot.scholarships.isNotEmpty)
          _recordTable('我的奖学金',
            columns: const ['学年学期', '奖学金', '课程成绩'],
            rows: rows,
            emptyLabel: '暂无奖学金信息',
          ),
        SmartWorkUpdatedLabel(updatedAt: _snapshot.scholarshipUpdatedAt),
      ],
    );
  }

  Widget _recordTable(
    String page, {
    required List<String> columns,
    required List<List<String>> rows,
    required String emptyLabel,
    bool studentTable = false,
    bool embedded = false,
  }) {
    final layout = BusinessUpdates.layout(page);
    final view = layout.table(columns, rows);
    if (rows.isEmpty && layout.empty != null) {
      return SmartWorkGenericEmpty(message: layout.empty!);
    }
    return SmartWorkRecordTable(
      columns: view.columns,
      rows: view.rows,
      emptyLabel: layout.empty ?? emptyLabel,
      studentTable: layout.compact ?? studentTable,
      embedded: embedded,
    );
  }

  Widget _buildGeneric() {
    final target = _selectedGeneric;
    final name = target?.name ?? _genericRecords?.name ?? '个人记录';
    final records = _genericRecords;
    final rawRows = records?.records ?? const <Map<String, String>>[];
    if (name == '我的奖状') {
      return _buildHonor(name, target, records, rawRows);
    }
    final columns = rawRows.isEmpty
        ? _genericColumns(name)
        : rawRows.expand((row) => row.keys).toSet().toList(growable: false);
    final rows = rawRows
        .map((record) => columns.map((column) => record[column] ?? '').toList())
        .toList(growable: false);
    return _page(
      title: name,
      backTitle: '返回学工信息',
      onBack: _goMenu,
      children: [
        if (_genericLoading && records == null)
          SmartWorkLoading(message: '正在读取$name'),
        if (_genericError != null) SmartWorkLoading(message: _genericError!),
        if (records != null || (!_genericLoading && _genericError == null))
          _recordTable(name,
            columns: columns,
            rows: rows,
            emptyLabel: '暂无$name',
          ),
        if (!_genericLoading &&
            _genericError == null &&
            records != null &&
            _applicationItems.contains(name) &&
            target?.url.isNotEmpty == true)
          _openOfficialButton('+ $name申报', target!.url),
        SmartWorkUpdatedLabel(updatedAt: records?.updatedAt),
      ],
    );
  }

  Widget _buildHonor(
    String name,
    _PersonalMenuTarget? target,
    SmartWorkGenericRecords? records,
    List<Map<String, String>> rawRows,
  ) {
    return _page(
      title: name,
      backTitle: '返回学工信息',
      onBack: _goMenu,
      children: [
        if (_genericLoading && records == null)
          const SmartWorkLoading(message: '正在读取奖状'),
        if (_genericError != null) SmartWorkLoading(message: _genericError!),
        if (rawRows.isEmpty && (records != null || (!_genericLoading && _genericError == null)))
          SmartWorkGenericEmpty(message: BusinessUpdates.layout(name).empty ?? '暂无奖状'),
        for (var index = 0; index < rawRows.length; index++)
          _HonorCertificate(
            record: rawRows[index],
            url: _certificateUrl(rawRows[index]),
            onOpenUrl: widget.onOpenUrl,
            onOpenCertificate: widget.onOpenCertificate,
          ),
        if (!_genericLoading &&
            _genericError == null &&
            records?.source == 'award-management' &&
            target?.url.isNotEmpty == true)
          _openOfficialButton('前往官网奖状管理', target!.url),
        SmartWorkUpdatedLabel(updatedAt: records?.updatedAt),
      ],
    );
  }

  Widget _page({
    required String title,
    required String backTitle,
    required VoidCallback onBack,
    required List<Widget> children,
    ScrollController? sectionScroll,
    bool lazyNotifications = false,
  }) {
    final compact = EcjtuMetrics.isCompact(MediaQuery.sizeOf(context));
    final header = SmartWorkPageHeader(
      title: BusinessUpdates.layout(title).title ?? title,
      backTitle: backTitle,
      onBack: onBack,
    );
    final gap = SizedBox(height: EcjtuMetrics.pageHeaderGapFor(context));
    final sections = _withSpacing(children, compact ? 14 : 18);
    final advisory = FeatureAdvisory(switch(_view) {
      SmartWorkPageView.module => RemoteFeature.smartWork,
      SmartWorkPageView.notifications => RemoteFeature.smartWorkNotifications,
      SmartWorkPageView.serviceMenu => RemoteFeature.smartWorkServices,
      _ => RemoteFeature.smartWorkInfo,
    });
    if (lazyNotifications) {
      return EcjtuPageSlivers(
        key: ValueKey(title),
        controller: _notificationScroll,
        contentFrameMaxWidth: 1580,
        slivers: [
          for (final section in [header, gap, advisory, ...sections])
            if (section is DecoratedSliver)
              section
            else
              SliverToBoxAdapter(
                child: Align(alignment: Alignment.topLeft, child: section),
              ),
        ],
      );
    }
    if (sectionScroll != null && workbenchPhoneLayout(context)) {
      final slivers = [
        SliverToBoxAdapter(
          child: Align(alignment: Alignment.topLeft, child: header),
        ),
        SliverToBoxAdapter(child: gap),
        SliverToBoxAdapter(child:advisory),
        _serviceList(sections, compact),
      ];
      return LayoutBuilder(
        key: ValueKey(title),
        builder: (context, constraints) {
          final size = constraints.biggest;
          final metrics = EcjtuMetrics.columnForContext(context, size);
          // SliverPadding adds its leading inset to the list's cache origin.
          return EcjtuPageSlivers(
            controller: sectionScroll,
            scrollCacheExtent: ScrollCacheExtent.pixels(
              size.height + metrics.topPadding,
            ),
            contentFrameMaxWidth: 1580,
            slivers: slivers,
          );
        },
      );
    }
    return WorkbenchSubpageColumn(
      key: ValueKey(title),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [header, gap, advisory, ...sections],
      ),
    );
  }

  List<Widget> _withSpacing(List<Widget> children, double gap) {
    final visible = children.where((child) => child is! SizedBox).toList();
    final result = <Widget>[];
    for (var index = 0; index < visible.length; index++) {
      if (index > 0) result.add(SizedBox(height: gap));
      result.add(visible[index]);
    }
    return result;
  }

  void _openTarget(_PersonalMenuTarget target) {
    if (target.section == _view ||
        (_view == SmartWorkPageView.generic && _selectedGeneric?.name == target.name &&
            _selectedGeneric?.url == target.url && _genericError == null)) return;
    if (target.section == SmartWorkPageView.enrollment) {
      unawaited(_downloadEnrollment());
      return;
    }
    if (target.section != null) {
      setState(() {
        _view = target.section!;
        _selectedGeneric = null;
        _genericError = null;
      });
      _notifyNavigation();
      unawaited(_loadPersonal());
      return;
    }
    setState(() {
      _view = SmartWorkPageView.generic;
      _selectedGeneric = target;
      _genericRecords = null;
      _genericError = null;
      _genericLoading = true;
    });
    _notifyNavigation();
    _loadGeneric(target);
  }

  Future<void> _showAvatar(String source) async {
    if (!mounted || source.trim().isEmpty) return;
    await showDialog<void>(
      context: context,
      useRootNavigator: !EcjtuPaneDialogScope.contains(context),
      barrierColor: const Color(0xB8081625),
      builder: (_) => SmartWorkAvatarDialog(source: source),
    );
  }

  VoidCallback _entry(RemoteFeature feature, VoidCallback open) => () {
    if (BusinessAccess.allows(feature)) {
      open();
    } else {
      showEcjtuFeedback(context, RemoteFeatures.current.description(feature));
    }
  };

  void _openPersonal() {
    if (BusinessAccess.info) _goMenu();
  }

  void _openServiceMenu() {
    if (!BusinessAccess.services) return;
    setState(() => _view = SmartWorkPageView.serviceMenu);
    _notifyNavigation();
    unawaited(_loadServiceMenu());
  }

  int _serviceMenuGeneration = 0;
  Future<SmartWorkPersonalSnapshot>? _openingSnapshot;

  // The directory and the personal pane can open in the same update. Only
  // share a pending read, so later entries see cache writes and invalidations.
  Future<SmartWorkPersonalSnapshot> _readOpeningSnapshot() {
    final pending = _openingSnapshot;
    if (pending != null) return pending;
    final read = widget.readCached();
    _openingSnapshot = read;
    return read.whenComplete(() {
      if (identical(_openingSnapshot, read)) _openingSnapshot = null;
    });
  }

  void _applyServiceMenu(List<SmartWorkServiceMenuItem> items) {
    if (identical(items, _serviceItems)) return;
    _serviceItems = items;
    _serviceSections = _groupServices(items);
  }

  Future<void> _loadServiceMenu() async {
    final generation = ++_serviceMenuGeneration;
    final studentId = widget.studentId;
    final loadServiceMenu = widget.loadServiceMenu;
    final offline = widget.offline;
    List<SmartWorkServiceMenuItem>? fallback;
    bool current() =>
        mounted &&
        generation == _serviceMenuGeneration &&
        widget.studentId == studentId;

    setState(() {
      _serviceMenuLoading = !offline && widget.serviceMenuFresh?.call() != true;
      _serviceMenuError = null;
    });
    try {
      final cached = await _readOpeningSnapshot();
      if (!current()) return;
      final fresh = offline ||
          (cached.serviceMenu.isNotEmpty && widget.serviceMenuFresh?.call() == true);
      fallback = cached.serviceMenu;
      if (!fresh && !_serviceMenuLoading) {
        setState(() => _serviceMenuLoading = true);
      }
      final items = fresh ? cached.serviceMenu : await loadServiceMenu();
      if (!current()) return;
      setState(() {
        _applyServiceMenu(items);
        _serviceMenuLoading = false;
      });
    } catch (error) {
      if (!current()) return;
      setState(() {
        if (fallback != null) _applyServiceMenu(fallback);
        _serviceMenuLoading = false;
        _serviceMenuError = error.toString().replaceFirst('Bad state: ', '');
      });
    }
  }

  void _openService(SmartWorkServiceMenuItem item) {
    if (_serviceMenuLoading || _serviceItems?.contains(item) != true) return;
    if (widget.localDemoAccount) {
      final target = _menuTargets()
          .where((target) => target.name == item.name)
          .firstOrNull;
      _openTarget(
        target ?? _PersonalMenuTarget(name: item.name, url: item.url),
      );
      return;
    }
    final callback = widget.onOpenUrl;
    if (callback == null) return;
    final url = Uri.tryParse(item.url);
    if (url == null) return;
    callback(url, title: item.name);
  }

  Future<void> _loadGeneric(_PersonalMenuTarget target) async {
    final studentId = widget.studentId;
    final generation = ++_genericGeneration;
    final source = target.name == '我的奖状' ? 'award-management' : '';
    bool current() => mounted && widget.studentId == studentId &&
        generation == _genericGeneration && identical(_selectedGeneric, target);
    try {
      final snapshot = await _readOpeningSnapshot();
      if (!current()) return;
      final cached = (widget.demoMode && !widget.localDemoAccount
          ? DemoModeData.smartWork(snapshot) : snapshot).genericRecords[target.name];
      setState(() {
        _genericRecords = cached != null && cached.source == source &&
            (cached.url == target.url || cached.url.isEmpty) ? cached : null;
        _genericLoading = !widget.offline;
        _genericError = null;
      });
      if (widget.offline) return;
      final records = await widget.loadGeneric(
        name: target.name,
        url: target.url,
        source: source,
      );
      if (!current()) return;
      setState(() {
        final displayed = widget.demoMode && !widget.localDemoAccount
            ? DemoModeData.genericRecords(records)
            : records;
        _genericRecords = displayed;
        _snapshot = _snapshot.copyWith(
          genericRecords: <String, SmartWorkGenericRecords>{
            ..._snapshot.genericRecords,
            target.name: displayed,
          },
        );
        _genericLoading = false;
        _genericError = null;
      });
    } catch (error) {
      if (!current()) return;
      setState(() {
        _genericLoading = false;
        _genericError = error.toString().replaceFirst('Bad state: ', '');
      });
    }
  }

  void _goMenu() {
    if (_view != SmartWorkPageView.module && widget.onShortcutBack?.call() == true) return;
    if (_view == SmartWorkPageView.menu) return;
    setState(() {
      _view = SmartWorkPageView.menu;
      _selectedGeneric = null;
      _genericRecords = null;
      _genericError = null;
      _genericLoading = false;
    });
    _notifyNavigation();
    unawaited(_loadPersonal());
  }

  void _goModule() {
    if (EcjtuDesktopNavigationScope.secondaryOf(context)) {
      _goMenu();
      return;
    }
    ++_notificationGeneration;
    setState(() {
      _view = SmartWorkPageView.module;
      _notificationsLoading = false;
      _selectedGeneric = null;
      _genericRecords = null;
      _genericError = null;
      _genericLoading = false;
    });
    _notifyNavigation();
  }

  void _notifyNavigation() => widget.onNavigationChanged?.call(_view);

  Future<void> _loadPersonal({bool cachedOnly = false}) async {
    final generation = ++_loadGeneration;
    final requestedView = _view;
    SmartWorkPersonalSnapshot? fallback;
    setState(() {
      _personalRefreshing = requestedView == SmartWorkPageView.menu
          ? widget.authenticated &&
                !widget.offline &&
                widget.personalMenuFresh?.call() != true
          : _personalViewTitle != null;
      _error = null;
      _failures = const <String>[];
      if (!_hasSnapshot) _loading = true;
    });
    try {
      final cached = await _readOpeningSnapshot();
      if (!mounted || generation != _loadGeneration) return;
      final displayCached = widget.demoMode && !widget.localDemoAccount
          ? DemoModeData.smartWork(cached)
          : cached;
      fallback = displayCached;
      final fetchMenu = requestedView == SmartWorkPageView.menu &&
          !widget.offline && !cachedOnly && widget.authenticated &&
          (cached.menuItems.isEmpty || widget.personalMenuFresh?.call() != true);
      setState(() {
        _snapshot = displayCached;
        _loading = false;
        if (requestedView == SmartWorkPageView.menu) {
          _personalRefreshing = fetchMenu;
        } else if (widget.offline || cachedOnly) {
          _personalRefreshing = false;
        }
      });
      if (widget.offline || cachedOnly) return;
      if (_personalViewTitle == null) {
        if (requestedView == SmartWorkPageView.menu) {
          if (fetchMenu) {
            final items = await widget.loadPersonalMenu();
            if (!mounted || generation != _loadGeneration) return;
            final cachedMenu = await widget.readCached();
            if (!mounted || generation != _loadGeneration) return;
            final snapshot = _snapshot.copyWith(
              menuItems: items,
              menuUpdatedAt: cachedMenu.menuUpdatedAt,
            );
            setState(() {
              _snapshot = widget.demoMode && !widget.localDemoAccount
                  ? DemoModeData.smartWork(snapshot)
                  : snapshot;
            });
          }
          setState(() => _personalRefreshing = false);
        }
        return;
      }
      final section = switch (requestedView) {
        SmartWorkPageView.profile => 'profile',
        SmartWorkPageView.sport => 'sport',
        SmartWorkPageView.evaluation => 'evaluation',
        SmartWorkPageView.family => 'family',
        SmartWorkPageView.dormitory => 'dormitory',
        SmartWorkPageView.changes => 'changes',
        SmartWorkPageView.scholarships => 'scholarships',
        _ => '',
      };
      final result = section.isNotEmpty && widget.loadPersonalSection != null
          ? await widget.loadPersonalSection!(section)
          : await widget.loadPersonal(refresh: true);
      if (!mounted || generation != _loadGeneration) return;
      final displaySnapshot = widget.demoMode && !widget.localDemoAccount
          ? DemoModeData.smartWork(result.snapshot)
          : result.snapshot;
      setState(() {
        _snapshot = displaySnapshot;
        _loading = false;
        _personalRefreshing = false;
        _failures = result.failures;
        _error = result.failures.isNotEmpty
            ? result.failures.join('\n')
            : null;
      });
    } catch (error) {
      if (!mounted || generation != _loadGeneration) return;
      setState(() {
        if (fallback != null && _containsData(fallback)) _snapshot = fallback;
        _loading = false;
        _personalRefreshing = false;
        _error = error.toString().replaceFirst('Bad state: ', '');
      });
    }
  }

  Future<void> _loadAccountState() async {
    final loader = widget.readHasSavedPassword;
    final studentId = widget.studentId;
    if (loader == null || widget.studentId.trim().isEmpty) {
      if (mounted) setState(() => _hasSavedPassword = false);
      return;
    }
    try {
      final value = await loader();
      if (mounted && widget.studentId == studentId) setState(() => _hasSavedPassword = value);
    } catch (_) {
      if (mounted && widget.studentId == studentId) setState(() => _hasSavedPassword = false);
    }
  }

  String? get _sessionTitle {
    if (widget.authenticated) return '智慧学工会话可用';
    if (_loginBusy || widget.authenticating) return '正在登录';
    if (_hasSavedPassword == false) return '尚未登录';
    if (_hasSavedPassword == true) return '未登录';
    return '未确认登录状态';
  }

  String? get _sessionDetail {
    if (widget.authenticated || _loginBusy || widget.authenticating) return '';
    if (_loginError.isNotEmpty) return _loginError;
    if (_hasSavedPassword == false) return '当前账号没有保存智慧交大密码';
    if (_hasSavedPassword == true) return '可使用已保存的智慧交大密码登录';
    return '可先查看本地保存的学工信息，有网络后可重新登录';
  }

  String? get _sessionActionLabel {
    if (widget.authenticated || _loginBusy || widget.authenticating)
      return null;
    if (_hasSavedPassword == false) return '账户管理';
    if (_hasSavedPassword == true) return '重新登录智慧学工';
    return null;
  }

  VoidCallback? get _sessionAction {
    if (widget.authenticated || _loginBusy || widget.authenticating)
      return null;
    if (_hasSavedPassword == false) return widget.onManageAccounts;
    if (_hasSavedPassword == true) return _loginSmartWork;
    return null;
  }

  Future<void> _loginSmartWork() async {
    final login = widget.onLogin;
    if (login == null || _loginBusy) return;
    setState(() {
      _loginBusy = true;
      _loginError = '';
    });
    try {
      await login();
      await _loadPersonal();
    } catch (error) {
      if (mounted) {
        setState(
          () => _loginError = error.toString().replaceFirst('Bad state: ', ''),
        );
      }
    } finally {
      if (mounted) setState(() => _loginBusy = false);
    }
  }

  List<_PersonalMenuTarget> _menuTargets() {
    final items = _snapshot.menuItems
        .where(
          (item) =>
              item.name != '家庭信息' && item.name != '宿舍成员' && item.name != '学籍异动',
        )
        .map(
          (item) => _PersonalMenuTarget(
            name: item.name,
            url: item.url,
            section: switch (item.name) {
              '学籍信息' => SmartWorkPageView.profile,
              '体测成绩' => SmartWorkPageView.sport,
              '综测信息' => SmartWorkPageView.evaluation,
              '我的奖学金' => SmartWorkPageView.scholarships,
              _ => null,
            },
          ),
        )
        .toList();
    if (items.isEmpty) return items;
    final studentIndex = items.indexWhere((item) => item.name == '学籍信息');
    if (studentIndex >= 0) {
      items.insert(
        studentIndex + 1,
        const _PersonalMenuTarget(
          name: '学籍异动',
          section: SmartWorkPageView.changes,
          syntheticSection: true,
        ),
      );
    }
    items.addAll(const [
      _PersonalMenuTarget(
        name: '家庭信息',
        section: SmartWorkPageView.family,
        syntheticSection: true,
      ),
      _PersonalMenuTarget(
        name: '宿舍成员',
        section: SmartWorkPageView.dormitory,
        syntheticSection: true,
      ),
      _PersonalMenuTarget(
        name: '入学登记表',
        section: SmartWorkPageView.enrollment,
        syntheticSection: true,
      ),
    ]);
    return items;
  }

  String _familyValue(String value) {
    final text = value.trim();
    if (_familyVisible || text.isEmpty || text == '-') return text;
    if (text.length == 1) return '*';
    final stars = (text.length - 1).clamp(2, 4);
    return '${text.substring(0, 1)}${'*' * stars}';
  }

  Widget _openOfficialButton(String label, String value) {
    if (widget.localDemoAccount || widget.onOpenUrl == null)
      return const SizedBox.shrink();
    final size = MediaQuery.sizeOf(context);
    return Align(
      alignment: Alignment.centerLeft,
      child: TextButton(
        onPressed: () => widget.onOpenUrl!(Uri.parse(value), title: label),
        style: TextButton.styleFrom(
          foregroundColor: EcjtuColors.textFrom(
            context,
            Theme.of(context).brightness == Brightness.dark
                ? const Color(0xFF9ACDF0)
                : const Color(0xFF176795),
          ),
          backgroundColor: EcjtuColors.surfaceFrom(
            context,
            Theme.of(context).brightness == Brightness.dark
                ? const Color(0xFF12263A)
                : const Color(0xFFF5FBFF),
          ),
          minimumSize: const Size(0, 36),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(6),
            side: BorderSide(
              color: EcjtuColors.borderFrom(
                context,
                Theme.of(context).brightness == Brightness.dark
                    ? const Color(0xFF315D7E)
                    : const Color(0xFFA8C9E1),
              ),
            ),
          ),
          textStyle: EcjtuTheme.buttonTextStyle(
            fontSize: EcjtuMetrics.fontSmallFor(size),
            fontWeight: FontWeight.w600,
            height: 1,
          ),
        ),
        child: Text(label),
      ),
    );
  }

  String? _certificateUrl(Map<String, String> record) {
    final path = _pick(record, const [
      'downloadpath',
      'downloadPath',
      'pdfUrl',
      'fileUrl',
    ]);
    if (path.isEmpty ||
        (widget.onOpenUrl == null && widget.onOpenCertificate == null)) {
      return null;
    }
    return path.startsWith('http')
        ? path
        : 'https://${CampusData.studentHost}/${path.startsWith('/') ? path.substring(1) : path}';
  }

  String _personalIconFor(_PersonalMenuTarget target) {
    if (!target.syntheticSection) return 'smart_work_id_card.svg';
    final category = target.section?.name ?? '学工信息';
    final text = '${target.name} $category ${target.url}'.toLowerCase();
    if (text.contains('功能列表') || text.contains('学工服务'))
      return 'smart_work_grid.svg';
    if (text.contains('个人信息') || text.contains('学工信息'))
      return 'smart_work_id_card.svg';
    if (text.contains('学籍')) return 'smart_work_graduation.svg';
    if (text.contains('体测')) return 'smart_work_heart.svg';
    if (text.contains('综测')) return 'smart_work_chart.svg';
    if (text.contains('荣誉') || text.contains('奖状')) {
      return 'smart_work_trophy.svg';
    }
    if (text.contains('处分')) return 'smart_work_alert.svg';
    if (text.contains('奖学金') || text.contains('竞赛')) {
      return 'smart_work_medal.svg';
    }
    if (RegExp(r'互评|增强|工具|evaluation|enhance|tool').hasMatch(text)) {
      return 'smart_work_enhance.svg';
    }
    if (RegExp(r'请假|审批|申请|离校|审核|approval|leave').hasMatch(text)) {
      return 'smart_work_clipboard.svg';
    }
    if (RegExp(r'日历|课程|课表|考试|安排|calendar|schedule|exam').hasMatch(text)) {
      return 'smart_work_calendar.svg';
    }
    if (RegExp(r'查询|搜索|检索|query|search').hasMatch(text)) {
      return 'smart_work_search.svg';
    }
    if (RegExp(r'缴费|奖助|资助|财务|银行卡|wallet|payment').hasMatch(text)) {
      return 'smart_work_wallet.svg';
    }
    if (RegExp(r'证明|认证|已完成|资格|badge|certificate').hasMatch(text)) {
      return 'smart_work_badge.svg';
    }
    if (RegExp(r'学生服务|用户|联系人|人员|社团|user|contact').hasMatch(text)) {
      return 'smart_work_users.svg';
    }
    return 'smart_work_book.svg';
  }

  String _serviceIconFor(SmartWorkServiceMenuItem item) {
    final text = '${item.name} ${item.category} ${item.url}'.toLowerCase();
    if (text.contains('学籍')) return 'smart_work_graduation.svg';
    if (text.contains('体测')) return 'smart_work_heart.svg';
    if (text.contains('综测')) return 'smart_work_chart.svg';
    if (text.contains('荣誉') || text.contains('奖状')) {
      return 'smart_work_trophy.svg';
    }
    if (text.contains('处分')) return 'smart_work_alert.svg';
    if (text.contains('奖学金') || text.contains('竞赛')) {
      return 'smart_work_medal.svg';
    }
    if (RegExp(r'互评|增强|工具|evaluation|enhance|tool').hasMatch(text)) {
      return 'smart_work_enhance.svg';
    }
    if (RegExp(r'请假|审批|申请|离校|审核|approval|leave').hasMatch(text)) {
      return 'smart_work_clipboard.svg';
    }
    if (RegExp(r'日历|课程|课表|考试|安排|calendar|schedule|exam').hasMatch(text)) {
      return 'smart_work_calendar.svg';
    }
    if (RegExp(r'查询|搜索|检索|query|search').hasMatch(text)) {
      return 'smart_work_search.svg';
    }
    if (RegExp(r'缴费|奖助|资助|财务|银行卡|wallet|payment').hasMatch(text)) {
      return 'smart_work_wallet.svg';
    }
    if (RegExp(r'证明|认证|已完成|资格|badge|certificate').hasMatch(text)) {
      return 'smart_work_badge.svg';
    }
    if (RegExp(r'学生服务|用户|联系人|人员|社团|user|contact').hasMatch(text)) {
      return 'smart_work_users.svg';
    }
    if (text.contains('功能列表') || text.contains('学工服务'))
      return 'smart_work_grid.svg';
    if (text.contains('个人信息') || text.contains('学工信息'))
      return 'smart_work_id_card.svg';
    return 'smart_work_book.svg';
  }

  List<String> _genericColumns(String name) {
    if (name == '社会工作') return const ['工作名称', '审核状态'];
    if (name == '我的处分') return const ['处分种类', '状态'];
    return const ['项目名称', '审核状态'];
  }

  String _pick(Map<String, String> record, List<String> keys) {
    for (final key in keys) {
      final value = record[key]?.trim() ?? '';
      if (value.isNotEmpty) return value;
    }
    return '';
  }

  String? _failureFor(String label) {
    for (final failure in _failures) {
      if (failure.startsWith('$label：')) return failure;
    }
    return null;
  }

  bool get _hasSnapshot => _containsData(_snapshot);

  bool _containsData(SmartWorkPersonalSnapshot value) {
    return value.menuItems.isNotEmpty ||
        value.studentProfile != null ||
        value.sportUpdatedAt != null ||
        value.scholarshipUpdatedAt != null ||
        value.evaluationUpdatedAt != null ||
        value.sportGrades.isNotEmpty ||
        value.scholarships.isNotEmpty ||
        value.evaluations.isNotEmpty ||
        value.genericRecords.isNotEmpty;
  }
}

class _HonorCertificate extends StatelessWidget {
  const _HonorCertificate({
    required this.record,
    this.url,
    this.onOpenUrl,
    this.onOpenCertificate,
  });

  final Map<String, String> record;
  final String? url;
  final SmartWorkUrlOpener? onOpenUrl;
  final Future<void> Function(Uri url)? onOpenCertificate;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final size = MediaQuery.sizeOf(context);
    final year = _pick(record, const [
      '学年',
      '学年学期',
      'academicyear',
      'xnxq',
      'schoolYear',
      'year',
    ]);
    final honor = _pick(record, const [
      '荣誉名称',
      '获奖名称',
      '奖项名称',
      'awardname',
      'awardName',
      'honorName',
      'name',
      'title',
    ]);
    final recipient = _pick(record, const ['姓名', '学生姓名', 'xm', 'studentName']);
    final awardYear = _pick(record, const ['awardyear']);
    final awardMonth = _pick(record, const ['awardmonth']);
    final issuedAt = awardYear.isNotEmpty
        ? '$awardYear年${awardMonth.isEmpty ? '' : '$awardMonth月'}'
        : _pick(record, const [
            '颁发日期',
            '获奖日期',
            '日期',
            'issueDate',
            'awardDate',
            'createTime',
          ]);
    return Container(
      width: double.infinity,
      constraints: const BoxConstraints(minHeight: 176),
      padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 22),
      decoration: BoxDecoration(
        color: dark ? const Color(0xFF2A2730) : const Color(0xFFFFFDFA),
        border: Border.all(
          color: dark ? const Color(0xFF6A5A42) : const Color(0xFFE5DCC6),
        ),
        borderRadius: BorderRadius.circular(7),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Center(
            child: Text(
              BusinessUpdates.layout('我的奖状').certificateTitle ?? '荣誉证书',
              style: TextStyle(
                color: dark ? const Color(0xFFFFC66D) : const Color(0xFFD89225),
                fontFamily: EcjtuMetrics.phoneLayout(context)
                    ? 'LXGWWenKai'
                    : 'KaiTi',
                fontSize: 24,
                fontWeight: FontWeight.w700,
                height: 1.2,
              ),
            ),
          ),
          if (recipient.isNotEmpty) ...[
            const SizedBox(height: 10),
            Text(
              '$recipient 同学：',
              style: TextStyle(
                color: EcjtuColors.textFrom(
                  context,
                  dark ? const Color(0xFFE1EDFF) : const Color(0xFF253B4D),
                ),
                fontSize: EcjtuMetrics.fontBodyFor(size),
                height: 1.5,
              ),
            ),
          ],
          const SizedBox(height: 8),
          Text.rich(
            TextSpan(
              text: year.isEmpty ? '荣获 ' : '荣获 $year ',
              style: TextStyle(
                color: EcjtuColors.textFrom(
                  context,
                  dark ? const Color(0xFFE1EDFF) : const Color(0xFF253B4D),
                ),
                fontSize: EcjtuMetrics.fontBodyFor(size),
                height: 1.55,
              ),
              children: [
                TextSpan(
                  text: honor.isEmpty ? '荣誉信息' : honor,
                  style: TextStyle(
                    color: dark
                        ? const Color(0xFFFFC66D)
                        : const Color(0xFFC9811D),
                    fontSize: EcjtuMetrics.fontLabelFor(size),
                    fontFamily: EcjtuMetrics.phoneLayout(context)
                        ? 'LXGWWenKai'
                        : 'KaiTi',
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 4),
          Text(
            '特发此证，以资鼓励',
            style: TextStyle(
              color: EcjtuColors.textFrom(
                context,
                dark ? const Color(0xFFE1EDFF) : const Color(0xFF253B4D),
              ),
              fontSize: EcjtuMetrics.fontBodyFor(size),
              height: 1.55,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            '华东交通大学${issuedAt.isEmpty ? '' : issuedAt}',
            style: TextStyle(
              color: EcjtuColors.mutedFrom(
                context,
                dark ? const Color(0xFF91A7BA) : const Color(0xFF8193A3),
              ),
              fontSize: EcjtuMetrics.fontCaptionFor(size),
              height: 1.4,
            ),
          ),
          if (url != null &&
              (onOpenCertificate != null || onOpenUrl != null)) ...[
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton(
                onPressed: () {
                  final target = Uri.parse(url!);
                  if (onOpenCertificate != null) {
                    onOpenCertificate!(target);
                  } else {
                    onOpenUrl!(target);
                  }
                },
                style: TextButton.styleFrom(
                  textStyle: EcjtuTheme.buttonTextStyle(
                    fontSize: EcjtuMetrics.fontCaptionFor(size),
                    fontWeight: FontWeight.w600,
                    height: 1.2,
                  ),
                ),
                child: const Text('查看证书'),
              ),
            ),
          ] else
            Text(
              '学校未上传证书信息',
              style: TextStyle(
                color: dark ? const Color(0xFFFFC66D) : const Color(0xFFA26F2D),
                fontSize: EcjtuMetrics.fontCaptionFor(size),
              ),
            ),
        ],
      ),
    );
  }
}

String _pick(Map<String, String> record, List<String> keys) {
  for (final key in keys) {
    final value = record[key]?.trim() ?? '';
    if (value.isNotEmpty) return value;
  }
  return '';
}

import '../../app/business_updates.dart';
import '../../app/remote_features.dart';
import '../../widgets/feature_unavailable.dart';
import 'package:huazhu/widgets/ecjtu_feedback.dart';
import '../../widgets/ecjtu_back_gesture.dart';
import '../../widgets/ecjtu_swipe_back.dart';
import '../../widgets/ecjtu_mobile_workspace.dart';
import '../../widgets/ecjtu_mobile_shell.dart';
import '../../widgets/ecjtu_ios_search_navigation.dart';
import '../../widgets/ecjtu_search_reveal.dart';
import 'package:huazhu/widgets/ecjtu_text_field.dart';
import '../../platform/native_document_save.dart';
import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../data/demo_accounts.dart';
import '../../data/demo_mode_data.dart';
import '../../data/app_models.dart';
import '../settings/settings_models.dart';
import '../../theme/ecjtu_theme.dart';
import '../../widgets/ecjtu_widgets.dart';
import '../../widgets/ecjtu_desktop_navigation_scope.dart';
import '../../widgets/ecjtu_text_context_menu.dart';
import 'notices_calendar_body.dart';
import 'notice_attachment_preview.dart';
import 'notice_print.dart';
import 'notices_calendar_client.dart';
import 'notices_calendar_models.dart';
import 'school_calendar_pdf_viewer.dart';
import 'smart_work_widgets.dart';
import 'workbench_page.dart';
import 'workbench_search_page.dart';

typedef NoticesLoader =
    Future<NoticePage> Function({
      bool force,
      int page,
      bool offline,
      String keyword,
      String category,
    });
typedef NoticeCategoriesLoader = Future<List<NoticeCategory>> Function();
typedef NoticeDetailLoader = Future<NoticeDetail> Function(String id);
typedef NoticeAssetLoader = Future<Uint8List> Function(Uri url);
typedef SchoolCalendarsLoader =
    Future<SchoolCalendarCatalog> Function({bool force, String year});
typedef SchoolCalendarFileLoader =
    Future<SchoolCalendarFile> Function(String year);

class NoticesCalendarPage extends StatefulWidget {
  const NoticesCalendarPage({
    super.key,
    required this.visible,
    required this.authMode,
    required this.pageMode,
    required this.offline,
    required this.loadNotices,
    this.studentId,
    this.isNoticeCurrent,
    this.isCalendarCurrent,
    this.loadNoticeCategories,
    required this.loadNoticeDetail,
    required this.loadNoticeAsset,
    this.previewSource,
    this.loadNoticeItem,
    this.loadPortalNoticeAsset,
    required this.loadSchoolCalendars,
    required this.loadSchoolCalendarFile,
    required this.onBack,
    this.onOpenLink,
    this.initialNoticeId,
    this.onInitialNoticeConsumed,
    this.initialCalendarOpen = false,
    this.navigationRevision = 0,
    this.initialNoticeFromCalendar = false,
    this.onReturnToCalendar,
    this.onNavigationChanged,
    this.demoMode = false,
  });

  final NoticeCategoriesLoader? loadNoticeCategories;

  final bool visible;
  final AuthMode? authMode;
  final NoticePageMode pageMode;
  final bool offline;
  final NoticesLoader loadNotices;
  final String? studentId;
  final bool Function(NoticePage page)? isNoticeCurrent;
  final bool Function(SchoolCalendarCatalog, SchoolCalendarFile)? isCalendarCurrent;
  final NoticeDetailLoader loadNoticeDetail;
  final NoticeAssetLoader loadNoticeAsset;
  final NoticePreviewSource? Function(NoticeAttachment)? previewSource;
  final Future<NoticeDetail> Function(NoticeItem item)? loadNoticeItem;
  final NoticeAssetLoader? loadPortalNoticeAsset;
  final SchoolCalendarsLoader loadSchoolCalendars;
  final SchoolCalendarFileLoader loadSchoolCalendarFile;
  final VoidCallback onBack;
  final ValueChanged<Uri>? onOpenLink;
  final String? initialNoticeId;
  final VoidCallback? onInitialNoticeConsumed;
  final bool initialCalendarOpen;
  final int navigationRevision;
  final bool initialNoticeFromCalendar;
  final VoidCallback? onReturnToCalendar;
  final ValueChanged<bool>? onNavigationChanged;
  final bool demoMode;

  @override
  State<NoticesCalendarPage> createState() => NoticesCalendarPageState();
}

class NoticesCalendarPageState extends State<NoticesCalendarPage> {
  bool get _localOnly => widget.offline && !DemoAccounts.contains(widget.studentId);

  bool _calendarOpen = false;
  late bool _noticeFromCalendar;
  final _noticeItems = <NoticeItem>[];
  final _noticePageItems = <NoticeItem>[];
  int? _loadingNoticePage;
  bool get _noticeLoading => _loadingNoticePage != null;
  bool _active = false;
  bool _activationScheduled = false;
  NoticePage? _visibleSnapshot;
  int _categoryGeneration = 0;
  bool _noticeLoadingMore = false;
  bool _noticeHasMore = false;
  int _noticePage = 0;
  int _noticeTotalCount = 0;
  String? _noticeError;
  int? _failedPage;
  NoticeDetail? _noticeDetail;
  bool _printingNotice = false;
  var _downloads = <Uri>{};
  bool _noticeDetailLoading = false;
  String? _noticeDetailError;
  SchoolCalendarCatalog? _calendarCatalog;
  SchoolCalendarFile? _calendarPdf;
  bool _calendarLoading = false;
  bool _calendarPdfLoading = false;
  String? _calendarError;
  String? _calendarPdfError;
  String _noticeKeyword = '';
  String _noticeCategory = '';
  final _searchController = TextEditingController();
  final _searchFocus = FocusNode();
  Timer? _searchDebounce;
  final _pageJumpController = TextEditingController();
  final _pageJumpFocus = FocusNode();
  final _noticeTopKey = GlobalKey();
  final _noticeListScroll = ScrollController();
  final _noticeDetailScroll = ScrollController();
  final _titlesAtTop = ValueNotifier(true);
  bool _paginationScheduled = false;
  int _noticePageSize = 0;
  bool _searchOpen = false;
  List<NoticeCategory> _noticeCategories = const <NoticeCategory>[];
  String _calendarYear = '';
  int _requestGeneration = 0;
  int _detailRequestGeneration = 0;
  int _calendarRequestGeneration = 0;
  String _consumedInitialNoticeId = '';

  @override
  void initState() {
    super.initState();
    RemoteFeatures.current.addListener(_featuresChanged);
    _noticeListScroll.addListener(_scheduleNextNoticePage);
    _noticeListScroll.addListener(_updateTitlePosition);
    _noticeDetailScroll.addListener(_updateTitlePosition);
    _calendarOpen = widget.initialCalendarOpen;
    _noticeFromCalendar = widget.initialNoticeFromCalendar;
    if (widget.visible) _scheduleInitialNotice();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    TickerMode.valuesOf(context);
    final active = EcjtuNavigationActivity.of(context);
    final entered = active && !_active;
    _active = active;
    if (entered) _scheduleActivation();
    _scheduleNextNoticePage();
  }

  // Retained pages keep their last widget while another destination is active.
  // Coalesce navigation changes and inherited activity into one read.
  void _scheduleActivation() {
    if (_activationScheduled) return;
    _activationScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _activationScheduled = false;
      if (!mounted || !_active || !widget.visible) return;
      if (_calendarOpen) {
        if (!_calendarLoading && !_calendarPdfLoading && !_calendarCurrent) {
          unawaited(_loadCalendars());
        }
        return;
      }
      if (_noticeFromCalendar || widget.initialNoticeFromCalendar) return;
      if (_showingNoticeDetail) return;
      _checkNoticeList();
    });
  }

  bool refreshVisibleNotices() {
    if (!mounted || !_active || !widget.visible || _calendarOpen ||
        _showingNoticeDetail || widget.offline) return false;
    _checkNoticeList(force: true);
    return true;
  }

  int get _noticeRefreshPage =>
      widget.pageMode == NoticePageMode.pages && _noticePage > 0 ? _noticePage : 1;

  bool _canReuseNoticeList({bool paging = false}) {
    final snapshot = _visibleSnapshot;
    if (snapshot == null || snapshot.page != _noticeRefreshPage) return false;
    if (widget.offline) return true;
    if (snapshot.stale) return false;
    // Filtered results belong to the current query only, outside the list cache.
    if (_noticeKeyword.isNotEmpty || _noticeCategory.isNotEmpty) return paging;
    return widget.isNoticeCurrent?.call(snapshot) ?? paging;
  }

  bool get _calendarCurrent {
    final catalog = _calendarCatalog;
    final pdf = _calendarPdf;
    return catalog != null &&
        pdf != null &&
        catalog.selectedYear == _calendarYear &&
        pdf.academicYear == _calendarYear &&
        (widget.offline || widget.isCalendarCurrent?.call(catalog, pdf) != false);
  }

  void _checkNoticeList({bool force = false}) {
    if (widget.authMode != AuthMode.mobile && widget.authMode != AuthMode.cas &&
        !widget.demoMode) return;
    if (!force && (_noticeLoading || _noticeLoadingMore)) return;
    if (!force && _canReuseNoticeList()) {
      _scheduleNextNoticePage();
      return;
    }
    if (!widget.offline) unawaited(_loadNoticeCategories());
    unawaited(_loadNotices(force: force, page: _noticeRefreshPage));
  }

  void clearCachedContent(String studentId) {
    if (!mounted || widget.studentId?.trim() != studentId.trim()) return;
    setState(_resetContent);
    if (_active && widget.visible) _scheduleActivation();
  }

  void _resetContent() {
    // A late completion must only release the URL in its original account.
    _downloads = <Uri>{};
    ++_requestGeneration;
    ++_detailRequestGeneration;
    ++_calendarRequestGeneration;
    _searchDebounce?.cancel();
    _searchController.clear();
    _noticeKeyword = '';
    _noticeCategory = '';
    _visibleSnapshot = null;
    ++_categoryGeneration;
    _noticeCategories = const <NoticeCategory>[];
    _calendarOpen = widget.initialCalendarOpen;
    _noticeFromCalendar = widget.initialNoticeFromCalendar;
    _noticeItems.clear();
    _noticePageItems.clear();
    _loadingNoticePage = null;
    _noticeLoadingMore = false;
    _noticePage = 0;
    _noticeTotalCount = 0;
    _noticeHasMore = false;
    _noticeError = null;
    _failedPage = null;
    _noticeDetail = null;
    _noticeDetailLoading = false;
    _noticeDetailError = null;
    _calendarCatalog = null;
    _calendarPdf = null;
    _calendarLoading = false;
    _calendarPdfLoading = false;
    _calendarError = null;
    _calendarPdfError = null;
    _calendarYear = '';
    _consumedInitialNoticeId = '';
    _noticePageSize = 0;
    _pageJumpController.clear();
  }

  @override
  void didUpdateWidget(covariant NoticesCalendarPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.pageMode != widget.pageMode) {
      ++_requestGeneration;
      _loadingNoticePage = null;
      _noticeLoadingMore = false;
      _scheduleActivation();
    }
    if (!oldWidget.visible && widget.visible) {
      _scheduleActivation();
      _scheduleInitialNotice();
    }
    if (oldWidget.initialNoticeId != widget.initialNoticeId) {
      _scheduleInitialNotice();
    }
    final accountChanged = oldWidget.studentId != widget.studentId ||
        oldWidget.authMode != widget.authMode ||
        oldWidget.demoMode != widget.demoMode;
    if (accountChanged || oldWidget.offline != widget.offline) {
      final year = _calendarYear;
      _resetContent();
      if (!accountChanged) _calendarYear = year;
      if (widget.visible) {
        _scheduleInitialNotice();
        _scheduleActivation();
      }
    }
    if (!_noticeFromCalendar &&
        (widget.initialNoticeId?.trim().isEmpty ?? true) &&
        (oldWidget.navigationRevision != widget.navigationRevision ||
            oldWidget.initialCalendarOpen != widget.initialCalendarOpen)) {
      ++_detailRequestGeneration;
      _noticeDetail = null;
      _noticeDetailLoading = false;
      _noticeDetailError = null;
      _noticeFromCalendar = false;
      _calendarOpen = widget.initialCalendarOpen;
      _scheduleActivation();
    }
  }

  void _featuresChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    RemoteFeatures.current.removeListener(_featuresChanged);
    _searchDebounce?.cancel();
    _noticeListScroll.dispose();
    _noticeDetailScroll.dispose();
    _titlesAtTop.dispose();
    _searchController.dispose();
    _searchFocus.dispose();
    _pageJumpController.dispose();
    _pageJumpFocus.dispose();
    super.dispose();
  }

  void _scheduleInitialNotice() {
    final id = widget.initialNoticeId?.trim() ?? '';
    if (id.isEmpty) {
      _consumedInitialNoticeId = '';
      return;
    }
    if (!widget.visible || id == _consumedInitialNoticeId) return;
    _consumedInitialNoticeId = id;
    final generation = ++_detailRequestGeneration;
    final fromCalendar = widget.initialNoticeFromCalendar;
    _noticeFromCalendar = fromCalendar;
    _calendarOpen = false;
    _noticeDetail = null;
    _noticeDetailError = null;
    _noticeDetailLoading = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || generation != _detailRequestGeneration ||
          !widget.visible || widget.initialNoticeId?.trim() != id) {
        return;
      }
      widget.onInitialNoticeConsumed?.call();
      unawaited(_openNotice(id, fromCalendar: fromCalendar));
    });
  }

  @override
  Widget build(BuildContext context) => EcjtuSwipeBack(
    onBack: back,
    navigationIdentity: (
      _calendarOpen,
      _showingNoticeDetail,
      _noticeFromCalendar,
    ),
    // The list owns its phone/portrait edges. A split workspace keeps its
    // retained notification panel and does not use a whole-window back gesture.
    useParentMotion: !EcjtuMobileWorkspace.usesSplitNavigation(context),
    child: _buildPage(context),
  );

  void _updateTitlePosition() {
    bool atTop(ScrollController controller) {
      for (final position in controller.positions) {
        if (position.hasPixels && position.pixels != 0) return false;
      }
      return true;
    }

    _titlesAtTop.value = atTop(_noticeListScroll) && atTop(_noticeDetailScroll);
  }

  String get _noticeTitle => BusinessUpdates.layout('通知').title ?? '通知';

  String _noticeBackLabel(bool detail) => detail
      ? (_noticeFromCalendar ? '返回日历' : '返回通知列表')
      : '返回工作台';

  Widget _buildPage(BuildContext context) {
    if ((Theme.of(context).platform == TargetPlatform.iOS ||
            Theme.of(context).platform == TargetPlatform.android) &&
        !_calendarOpen &&
        !_noticeFromCalendar) {
      final detail = _showingNoticeDetail;
      final pages = EcjtuMobileDirectoryDetail(
        directory: _buildScrollablePage(detail: false),
        business: detail
            ? _buildScrollablePage(detail: true)
            : const SizedBox.shrink(),
        showBusiness: detail,
        onBusinessBack: _closeNoticeDetail,
      );
      return LayoutBuilder(
        builder: (context, bounds) {
          final single = !EcjtuMobileWorkspace.usesSplitNavigation(context) &&
              !EcjtuMobileWorkspace.splits(context, bounds.maxWidth);
          final metrics = EcjtuMetrics.columnForContext(context, bounds.biggest);
          // Only the title row is common. Filters and search belong to the
          // list, and each viewport must still scroll its own header away.
          return ValueListenableBuilder<bool>(
            valueListenable: _titlesAtTop,
            child: pages,
            builder: (context, atTop, child) {
              final shared = single && atTop;
              return Stack(
                fit: StackFit.expand,
                children: [
                  _NoticeTitleScope(shared: shared, child: child!),
                  if (shared)
                    Positioned(
                      top: metrics.topPadding,
                      left: metrics.horizontalPadding,
                      right: metrics.horizontalPadding +
                          (bounds.maxWidth >= 1000 ? 8 : 0),
                      child: IgnorePointer(
                        ignoring: MobileBackSlot.of(context) != null,
                        child: SmartWorkPageHeader(
                          title: _noticeTitle,
                          backTitle: _noticeBackLabel(detail),
                          onBack: back,
                        ),
                      ),
                    ),
                ],
              );
            },
          );
        },
      );
    }
    if (_calendarOpen && !_showingNoticeDetail) {
      return LayoutBuilder(
        builder: (context, constraints) {
          if (!constraints.hasBoundedHeight) return _buildScrollablePage();
          final metrics = EcjtuMetrics.columnForContext(
            context,
            Size(constraints.maxWidth, constraints.maxHeight),
          );
          return Padding(
            padding: EdgeInsets.fromLTRB(
              metrics.horizontalPadding,
              metrics.topPadding,
              metrics.horizontalPadding +
                  (constraints.maxWidth >= 1000 ? 8 : 0),
              metrics.bottomPadding,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _buildHeader(),
                const SizedBox(height: 18),
                const FeatureAdvisory(RemoteFeature.schoolCalendar,bounded:true),
                Expanded(child: _buildCalendar(fillHeight: true)),
              ],
            ),
          );
        },
      );
    }
    return _buildScrollablePage();
  }

  Widget _buildScrollablePage({bool? detail}) {
    final showingDetail = detail ?? _showingNoticeDetail;
    if (!showingDetail &&
        !_calendarOpen &&
        (Theme.of(context).platform == TargetPlatform.iOS ||
            Theme.of(context).platform == TargetPlatform.android)) {
      return _buildLazyNoticePage();
    }
    return NotificationListener<ScrollMetricsNotification>(
      onNotification: (_) {
        _updateTitlePosition();
        if (!showingDetail) _scheduleNextNoticePage();
        return false;
      },
      child: WorkbenchSubpageColumn(
        key: ValueKey(
          showingDetail ? 'notice-detail-scroll' : 'notice-list-scroll',
        ),
        controller: showingDetail ? _noticeDetailScroll : _noticeListScroll,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            KeyedSubtree(
              key: showingDetail ? null : _noticeTopKey,
              child: _buildHeader(detail: showingDetail),
            ),
            const SizedBox(height: 18),
            FeatureAdvisory(_calendarOpen && !showingDetail ? RemoteFeature.schoolCalendar : RemoteFeature.notices,
                related: showingDetail ? const [RemoteFeature.noticePdf, RemoteFeature.noticeAttachments] : const []),
            _buildNoticeSearch(showingDetail: showingDetail),
            showingDetail
                ? _buildNoticeDetail()
                : _calendarOpen
                ? _buildCalendar()
                : _buildNotices(),
          ],
        ),
      ),
    );
  }

  Widget _buildNoticeSearch({bool showingDetail = false}) => EcjtuSearchReveal(
    visible: _searchOpen && !showingDetail && !_calendarOpen,
    focusNode: _searchFocus,
    child: Padding(
      padding: const EdgeInsets.only(bottom: 18),
      child: EcjtuIosSearchNavigation.supported
          ? EcjtuIosSearchNavigation(
              title: '搜索通知标题',
              query: _searchController.text,
              expanded: true,
              active: _searchOpen && !showingDetail && !_calendarOpen,
              onActiveChanged: (active) {
                if (mounted && _searchOpen != active) {
                  setState(() => _searchOpen = active);
                }
              },
              onQueryChanged: (value) {
                _searchController.text = value;
                _scheduleNoticeSearch(value);
              },
              onSubmitted: _submitNoticeSearch,
            )
          : _noticeSearchField(),
    ),
  );

  Widget _buildLazyNoticePage() {
    final items = _visibleNoticeItems;
    final colors = _noticeListDecoration(context);
    return NotificationListener<ScrollMetricsNotification>(
      onNotification: (_) {
        _updateTitlePosition();
        _scheduleNextNoticePage();
        return false;
      },
      child: EcjtuPageSlivers(
        key: const ValueKey('notice-list-scroll'),
        controller: _noticeListScroll,
        contentFrameMaxWidth: 1580,
        slivers: [
          SliverToBoxAdapter(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                KeyedSubtree(
                  key: _noticeTopKey,
                  child: _buildHeader(detail: false),
                ),
                const SizedBox(height: 18),
                const FeatureAdvisory(RemoteFeature.notices),
                _buildNoticeSearch(),
              ],
            ),
          ),
          if (_noticeError != null && items.isNotEmpty &&
              (!_noticeHasMore || widget.pageMode == NoticePageMode.pages))
            SliverToBoxAdapter(child: _refreshError()),
          if (items.isEmpty)
            SliverToBoxAdapter(child: _buildNotices())
          else ...[
            DecoratedSliver(
              decoration: colors,
              sliver: SliverPadding(
                padding: const EdgeInsets.all(1),
                sliver: SliverList.builder(
                  itemCount: items.length,
                  itemBuilder: (context, index) => _NoticeRow(
                    key: ValueKey(items[index].id),
                    item: items[index],
                    first: index == 0,
                    onPressed: () => unawaited(
                      _openNotice(items[index].id, item: items[index]),
                    ),
                  ),
                ),
              ),
            ),
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.only(top: 14),
                child: _noticeLoading
                    ? _noticePageProgress()
                    : widget.pageMode == NoticePageMode.pages
                    ? _buildNoticePager()
                    : _buildNoticeLoadMore(MediaQuery.sizeOf(context)),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildHeader({bool? detail}) {
    final showingDetail = detail ?? _showingNoticeDetail;
    final fromCalendar = _noticeFromCalendar;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final secondary = EcjtuDesktopNavigationScope.secondaryOf(context);
    if (_calendarOpen) {
      return EcjtuSubpageTitle(
        title: BusinessUpdates.layout('校历').title ?? '校历',
        backTitle: '返回工作台',
        onBack: widget.onBack,
      );
    }
    final backLabel = _noticeBackLabel(showingDetail);
    Widget stackedHeader(BuildContext headerContext, double width) => Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (_NoticeTitleScope.sharedOf(headerContext))
          SizedBox(height: EcjtuMetrics.pageHeaderHeightFor(headerContext))
        else
          SmartWorkPageHeader(
            title: _noticeTitle,
            backTitle: backLabel,
            onBack: showingDetail ? _closeNoticeDetail : widget.onBack,
          ),
        if (!showingDetail) ...[
          SizedBox(height: EcjtuMetrics.phoneLayout(context) ? 12 : 18),
          Row(
            children: [
              ...[
                SizedBox(
                  width: EcjtuMetrics.phoneLayout(context)
                      ? math.min(180, width * .50)
                      : 148,
                  child: EcjtuSelectBox<String>(
                    compactMenu: true,
                    value:
                        _noticeCategories.any(
                          (item) => item.id == _noticeCategory,
                        )
                        ? _noticeCategory
                        : '',
                    items: ['', ..._noticeCategories.map((item) => item.id)],
                    labelBuilder: (id) => id.isEmpty
                        ? '全部分类'
                        : _noticeCategories
                              .firstWhere((item) => item.id == id)
                              .name,
                    onChanged: _changeNoticeCategory,
                  ),
                ),
                const SizedBox(width: 10),
              ],
              const Spacer(),
              WorkbenchSearchButton(
                tooltip: '搜索通知',
                active: _searchOpen,
                onPressed: () {
                  if (_searchOpen) {
                    _closeNoticeSearch();
                  } else {
                    setState(() => _searchOpen = true);
                    WidgetsBinding.instance.addPostFrameCallback((_) {
                      if (mounted && !EcjtuIosSearchNavigation.supported)
                        _searchFocus.requestFocus();
                    });
                  }
                },
              ),
            ],
          ),
        ],
      ],
    );
    final controls = Wrap(
      spacing: 10,
      runSpacing: 10,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        if (!showingDetail) ...[
          ...[
            SizedBox(
              width: 148,
              child: EcjtuSelectBox<String>(
                compactMenu: true,
                value:
                    _noticeCategories.any((item) => item.id == _noticeCategory)
                    ? _noticeCategory
                    : '',
                items: ['', ..._noticeCategories.map((item) => item.id)],
                labelBuilder: (id) => id.isEmpty
                    ? '全部分类'
                    : _noticeCategories
                          .firstWhere((item) => item.id == id)
                          .name,
                onChanged: _changeNoticeCategory,
              ),
            ),
          ],
          WorkbenchSearchButton(
            tooltip: '搜索通知',
            active: _searchOpen,
            onPressed: () {
              if (_searchOpen) {
                _closeNoticeSearch();
              } else {
                setState(() => _searchOpen = true);
                WidgetsBinding.instance.addPostFrameCallback((_) {
                  if (mounted && !EcjtuIosSearchNavigation.supported)
                    _searchFocus.requestFocus();
                });
              }
            },
          ),
        ],
        if (!secondary || showingDetail)
          _HeaderButton(
            label: backLabel,
            dark: dark,
            onPressed: showingDetail ? _closeNoticeDetail : widget.onBack,
          ),
      ],
    );
    final header = LayoutBuilder(
      builder: (context, box) {
        if (!showingDetail ||
            EcjtuMetrics.phoneLayout(context) ||
            box.maxWidth < 1000 * MediaQuery.textScalerOf(context).scale(1)) {
          return stackedHeader(context, box.maxWidth);
        }
        return SizedBox(
          height: EcjtuMetrics.pageHeaderHeightFor(context),
          child: EcjtuSectionTitle(
            _noticeTitle,
            lineHeight: 1.15,
            action: controls,
          ),
        );
      },
    );
    // Calendar previews have no parent list in the directory beside them.
    // Keep their real return destination reachable in the detail header.
    return showingDetail && fromCalendar
        ? EcjtuVisibleDirectoryScope(visible: false, child: header)
        : header;
  }

  void _closeNoticeSearch() {
    _searchDebounce?.cancel();
    _searchController.clear();
    setState(() => _searchOpen = false);
    if (_noticeKeyword.isNotEmpty) {
      unawaited(_loadNotices(keyword: '', page: 1));
    }
  }

  Widget _noticeSearchField() => WorkbenchSearchField(
    controller: _searchController,
    focusNode: _searchFocus,
    hintText: '搜索通知标题',
    onChanged: _scheduleNoticeSearch,
    onSubmitted: _submitNoticeSearch,
  );

  void _changeNoticeCategory(String category) {
    if (category != _noticeCategory) {
      unawaited(_loadNotices(category: category));
    }
  }

  void _submitNoticeSearch(String value) {
    _searchDebounce?.cancel();
    final keyword = value.trim();
    if (keyword == _noticeKeyword &&
        _noticeRefreshPage == 1 && _canReuseNoticeList()) return;
    unawaited(_loadNotices(keyword: keyword));
  }

  void _scheduleNoticeSearch(String value) {
    _searchDebounce?.cancel();
    final keyword = value.trim();
    _searchDebounce = Timer(const Duration(milliseconds: 450), () {
      if (mounted && keyword != _noticeKeyword) {
        unawaited(_loadNotices(keyword: keyword));
      }
    });
  }

  bool get _showingNoticeDetail =>
      _noticeDetail != null ||
      _noticeDetailLoading ||
      _noticeDetailError != null;

  // Activation starts the read after this frame. Keep the previous result
  // available for failure recovery, but out of both list renderers.
  bool get _waitingForNotices {
    if (_noticeLoadingMore) return false;
    if (_noticeLoading) {
      return widget.pageMode != NoticePageMode.pages ||
          _loadingNoticePage == _noticePage ||
          !_canReuseNoticeList(paging: true);
    }
    return _activationScheduled && _active && widget.visible &&
        !_showingNoticeDetail && !_noticeFromCalendar &&
        !widget.initialNoticeFromCalendar && !_canReuseNoticeList();
  }

  List<NoticeItem> get _visibleNoticeItems {
    if (_waitingForNotices) return const <NoticeItem>[];
    return widget.pageMode == NoticePageMode.pages ? _noticePageItems : _noticeItems;
  }

  Widget _refreshError() => _NoticeStateCard(
    title: '暂时无法读取通知',
    detail: _noticeError!,
    actionLabel: '重新读取',
    onPressed: () => _loadNotices(force: true, page: _failedPage ?? 1),
  );

  Widget _buildNotices() {
    final size = MediaQuery.sizeOf(context);
    if (widget.authMode != AuthMode.mobile && widget.authMode != AuthMode.cas) {
      return const _NoticeStateCard(title: '当前登录系统暂不提供通知');
    }
    final visibleItems = _visibleNoticeItems;
    final items = [...visibleItems];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (items.isEmpty &&
            (_waitingForNotices || _noticeLoading ||
                (_noticePage == 0 && _noticeError == null)))
          const SmartWorkLoading(message: '正在读取通知')
        else if (_noticeError != null && items.isEmpty)
          _refreshError()
        else if (items.isEmpty)
          SmartWorkLoading(message: BusinessUpdates.layout('通知').empty ?? '该分类下暂无通知')
        else if (items.isNotEmpty) ...[
          if (_noticeError != null &&
              (!_noticeHasMore || widget.pageMode == NoticePageMode.pages)) _refreshError(),
          RepaintBoundary(
            child: _NoticeList(
              items: items,
              onPressed: (item) => unawaited(_openNotice(item.id, item: item)),
            ),
          ),
        ],
        const SizedBox(height: 14),
        if (_noticeLoading && items.isNotEmpty)
          _noticePageProgress()
        else if (items.isNotEmpty && widget.pageMode == NoticePageMode.pages)
          _buildNoticePager()
        else if (!_noticeLoading && items.isNotEmpty)
          _buildNoticeLoadMore(size),
      ],
    );
  }

  Widget _noticePageProgress() => const Center(
    child: SizedBox.square(
      dimension: 20,
      child: CircularProgressIndicator(strokeWidth: 2),
    ),
  );

  Widget _buildNoticeLoadMore(Size size) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        if (_noticeLoadingMore) _noticePageProgress(),
        if (_noticeHasMore && _noticeError != null)
          TextButton(
            onPressed: () => _loadNotices(force: true, page: _failedPage ?? _noticePage + 1),
            child: const Text('重新读取'),
          ),
        if (!_noticeHasMore && _noticeTotalCount > 0)
          Text(
            '已显示全部通知',
            style: TextStyle(
              color: EcjtuColors.mutedFor(context),
              fontSize: EcjtuMetrics.fontCaptionFor(size),
            ),
          ),
      ],
    );
  }

  Widget _buildNoticePager() {
    final currentPage = _noticePage < 1 ? 1 : _noticePage;
    // 智慧交大链路每页 10 条，移动华交每页 20 条，按实际 pageSize 计算。
    final pageSize = _noticePageSize > 0 ? _noticePageSize : 20;
    final totalPages = _noticeTotalCount > 0
        ? (_noticeTotalCount + pageSize - 1) ~/ pageSize
        : (_noticeHasMore ? currentPage + 1 : currentPage);
    final pageCount = math.max(currentPage, totalPages);
    final pageStart = math.max(1, math.min(currentPage - 2, pageCount - 4));
    final pageEnd = math.min(pageCount, pageStart + 4);
    final buttons = <Widget>[
      _NoticePagerButton(
        label: '上一页',
        enabled: currentPage > 1 && !_noticeLoading,
        onPressed: () => _loadNotices(page: currentPage - 1),
      ),
      for (var page = pageStart; page <= pageEnd; page++)
        _NoticePagerButton(
          label: '$page',
          selected: page == currentPage,
          enabled: page != currentPage && !_noticeLoading,
          onPressed: () => _loadNotices(page: page),
        ),
      if (pageEnd < pageCount - 1) const Text('…'),
      if (pageEnd < pageCount)
        _NoticePagerButton(
          label: '$pageCount',
          enabled: !_noticeLoading,
          onPressed: () => _loadNotices(page: pageCount),
        ),
      _NoticePagerButton(
        label: '下一页',
        enabled: _noticeHasMore && !_noticeLoading,
        onPressed: () => _loadNotices(page: currentPage + 1),
      ),
      const Text('前往'),

      SizedBox(
        width: 36,
        height: 30,
        child: EcjtuTextField(
          contextMenuBuilder: buildEcjtuPlatformTextContextMenu,
          controller: _pageJumpController,
          focusNode: _pageJumpFocus,
          keyboardType: TextInputType.number,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          textAlign: TextAlign.center,
          textAlignVertical: TextAlignVertical.center,
          enabled: !_noticeLoading && pageCount > 1,
          style: TextStyle(
            fontFamily: Theme.of(context).textTheme.bodyMedium?.fontFamily,
            fontFamilyFallback: Theme.of(
              context,
            ).textTheme.bodyMedium?.fontFamilyFallback,
            fontSize: 13,
            fontWeight: FontWeight.w600,
          ),
          decoration: InputDecoration(
            isDense: true,
            isCollapsed: true,
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 2,
              vertical: 2,
            ),
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(6)),
          ),
          onSubmitted: (_) => _jumpToNoticePage(pageCount),
        ),
      ),
      const Text('页'),

      _NoticePagerButton(
        label: '确定',
        enabled: !_noticeLoading && pageCount > 1,
        onPressed: () => _jumpToNoticePage(pageCount),
      ),
    ];
    return Center(
      child: Wrap(
        alignment: WrapAlignment.center,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 6,
        runSpacing: 6,
        children: buttons,
      ),
    );
  }

  void _jumpToNoticePage(int pageCount) {
    final input = _pageJumpController.text.trim();
    final target = input.isEmpty ? 1 : int.tryParse(input);
    if (target == null || target < 1 || target > pageCount) {
      _pageJumpFocus.requestFocus();
      return;
    }
    _pageJumpController.clear();
    _pageJumpFocus.unfocus();
    if (target != _noticePage) unawaited(_loadNotices(page: target));
  }

  Widget _buildNoticeDetail() {
    final detail = _noticeDetail;
    if (_noticeDetailLoading) {
      return const SmartWorkLoading(message: '正在读取通知详情');
    }
    if (_noticeDetailError != null || detail == null) {
      return _NoticeStateCard(
        title: '暂时无法读取通知详情',
        detail: _noticeDetailError ?? '通知详情不存在',
        actionLabel: _noticeFromCalendar ? '返回日历' : '返回通知列表',
        onPressed: _closeNoticeDetail,
      );
    }
    final attachments = detail.attachments;
    final size = MediaQuery.sizeOf(context);
    final compact = EcjtuMetrics.isCompact(size);
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: double.infinity,
          padding: compact
              ? const EdgeInsets.all(16)
              : const EdgeInsets.fromLTRB(22, 20, 22, 30),
          decoration: BoxDecoration(
            color: dark
                ? EcjtuColors.surfaceFor(context)
                : const Color(0xFFF8FBFD),
            border: Border.all(
              color: EcjtuColors.borderFrom(
                context,
                dark ? const Color(0xFF2C4058) : const Color(0xFFD5E4EF),
              ),
            ),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                detail.title,
                style: TextStyle(
                  color: EcjtuColors.textFrom(
                    context,
                    (dark ? const Color(0xFFE5EEFB) : const Color(0xFF263E53)),
                  ),
                  fontSize: EcjtuMetrics.fontBodyFor(size),
                  fontWeight: FontWeight.w700,
                  height: 1.45,
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      [detail.issuer, detail.time]
                          .where((value) => value.isNotEmpty)
                          .join(' · '),
                      style: TextStyle(
                        color: EcjtuColors.mutedFrom(
                          context,
                          dark ? const Color(0xFF9EACC3) : const Color(0xFF8193A3),
                        ),
                        fontSize: EcjtuMetrics.fontCaptionFor(size),
                        height: 1.4,
                      ),
                    ),
                  ),
                  if (RemoteFeatures.pdf) ...[
                    const SizedBox(width: 8),
                    _HeaderButton(
                      label: _printingNotice ? '正在生成…' : '打印为 PDF',
                      dark: dark,
                      onPressed: _printingNotice ? null : () => _printNotice(detail),
                    ),
                  ],
                ],
              ),
              const SizedBox(height: 12),
              NoticeBody(
                key: ObjectKey(detail),
                content: detail.content,
                baseUrl: detail.contentBaseUrl,
                loadAsset: _assetLoader(detail.source),
                onTapUrl: (href) async {
                  // Let the HTML renderer scroll to anchors within this notice.
                  if (href.startsWith('#') || href.startsWith('${detail.contentBaseUrl ?? ''}#')) {
                    return false;
                  }
                  final file = NoticesCalendarClient.inlineAttachment(detail, href);
                  if (file != null) {
                    if (_canPreview(file)) {
                      await _previewAttachment(file, detail.source);
                    } else {
                      await _downloadNoticeAsset(file, _assetLoader(detail.source));
                    }
                  } else {
                    final url = noticeWebLink(href, base: detail.contentBaseUrl);
                    if (url != null) widget.onOpenLink?.call(url);
                  }
                  return true;
                },
              ),
              if (RemoteFeatures.attachments && attachments.isNotEmpty) ...[
                const SizedBox(height: 16),
                Text(
                  '附件',
                  style: TextStyle(
                    color: EcjtuColors.mutedFrom(
                      context,
                      dark ? const Color(0xFF9EACC3) : const Color(0xFF8193A3),
                    ),
                    fontSize: EcjtuMetrics.fontCaptionFor(size),
                    fontWeight: FontWeight.w700,
                    height: 1.4,
                  ),
                ),
                const SizedBox(height: 7),
                for (final attachment in attachments)
                  _AttachmentRow(
                    attachment: attachment,
                    onPreview: !_canPreview(attachment)
                        ? null
                        : () => _previewAttachment(attachment, detail.source),
                    onDownload: _downloads.contains(attachment.url)
                        ? null
                        : () => _downloadNoticeAsset(
                      attachment,
                      _assetLoader(detail.source),
                    ),
                  ),
              ],
            ],
          ),
        ),
      ],
    );
  }

  Widget _calendarLoadingContent(String message) => Align(
    alignment: Alignment.topCenter,
    child: Padding(
      padding: const EdgeInsets.only(top: 12, bottom: 24),
      child: SmartWorkLoadingText(
        message: message,
        textAlign: TextAlign.center,
      ),
    ),
  );

  Widget _calendarLoadingBlock(String message, {required bool fillHeight}) {
    final content = _calendarLoadingContent(message);
    if (fillHeight) return Expanded(child: content);
    return SizedBox(
      height: EcjtuMetrics.isCompact(MediaQuery.sizeOf(context)) ? 620 : 820,
      child: content,
    );
  }

  Widget _calendarViewer(SchoolCalendarFile pdf, bool compact) {
    final viewer = SchoolCalendarPdfViewer(
      key: ObjectKey(pdf),
      pdf: pdf,
      compact: compact,
    );
    return workbenchPhoneLayout(context)
        ? RepaintBoundary(child: viewer)
        : viewer;
  }

  Widget _buildCalendar({bool fillHeight = false}) {
    final catalog = _calendarCatalog;
    final changingYear = catalog != null && catalog.selectedYear != _calendarYear;
    if ((_calendarLoading && !changingYear) ||
        (_activationScheduled && _active && widget.visible &&
            !_calendarLoading && !_calendarPdfLoading && !_calendarCurrent)) {
      return _calendarLoadingContent('正在读取校历');
    }
    if (_calendarError != null && catalog == null) {
      return _NoticeStateCard(
        title: '暂时无法读取校历',
        detail: _calendarError!,
        actionLabel: '重新读取',
        onPressed: _calendarLoading ? null : () => _loadCalendars(force: true),
      );
    }
    if (catalog == null || catalog.entries.isEmpty) {
      return _NoticeStateCard(title: BusinessUpdates.layout('校历').empty ?? '暂无校历');
    }
    final selected = changingYear ? null : catalog.selected;
    final pdf = _calendarLoading || _calendarPdfLoading || changingYear
        ? null
        : _calendarPdf;
    final selectedIndex = catalog.entries.indexWhere(
      (entry) => entry.academicYear == _calendarYear,
    );
    final displayIndex = selectedIndex < 0 ? 0 : selectedIndex;
    final size = MediaQuery.sizeOf(context);
    final compact = EcjtuMetrics.isCompact(size);
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            SizedBox(
              width: EcjtuMetrics.phoneLayout(context)
                  ? math.min(180, size.width * .50)
                  : 148,
              child: EcjtuSelectBox<String>(
                compactMenu: true,
                value: _calendarYear.isEmpty
                    ? catalog.entries.first.academicYear
                    : _calendarYear,
                items: [
                  for (final entry in catalog.entries) entry.academicYear,
                ],
                labelBuilder: (value) {
                  final index = catalog.entries.indexWhere(
                    (entry) => entry.academicYear == value,
                  );
                  return widget.demoMode
                      ? DemoModeData.schoolCalendarYear(
                          value,
                          index < 0 ? 0 : index,
                        )
                      : '$value学年';
                },
                onChanged: (value) {
                  if (value != _calendarYear) {
                    unawaited(_loadCalendars(year: value));
                  }
                },
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),
        if (selected != null)
          Row(
            children: [
              Expanded(
                child: Text(
                  widget.demoMode
                      ? DemoModeData.schoolCalendarTitle(displayIndex)
                      : selected.displayTitle,
                  style: TextStyle(
                    color: EcjtuColors.textFrom(
                      context,
                      (dark
                          ? const Color(0xFFE5EEFB)
                          : const Color(0xFF263E53)),
                    ),
                    fontSize: EcjtuMetrics.fontBodyFor(size),
                    fontWeight: FontWeight.w700,
                    height: 1.35,
                  ),
                ),
              ),
              if (selected.fileUrl != null &&
                  selected.fileExtension == 'pdf') ...[
                const SizedBox(width: 12),
                _CalendarDownloadButton(
                  loading: _calendarPdfLoading,
                  extension: pdf?.extension ?? selected.fileExtension,
                  onPressed: _calendarPdfLoading
                      ? null
                      : () => unawaited(_downloadCalendar()),
                ),
              ],
            ],
          ),
        const SizedBox(height: 14),
        if (_calendarLoading)
          _calendarLoadingBlock('正在读取校历', fillHeight: fillHeight)
        else if (_calendarError != null && pdf == null)
          _NoticeStateCard(
            title: '暂时无法读取校历',
            detail: _calendarError!,
            actionLabel: '重新读取',
            onPressed: () => _loadCalendars(force: true),
          )
        else if (_calendarPdfError != null && pdf == null)
          _NoticeStateCard(
            title: '暂时无法读取校历文件',
            detail: _calendarPdfError!,
            actionLabel: '重新读取',
            onPressed: _calendarPdfLoading
                ? null
                : () => selected?.fileExtension == 'pdf'
                      ? _loadCalendarPdf()
                      : _downloadCalendar(),
          )
        else if (_calendarPdfLoading && pdf == null)
          _calendarLoadingBlock('正在准备校历', fillHeight: fillHeight)
        else if (pdf != null && !pdf.isPdf)
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const _NoticeStateCard(
                title: '该学年校历为表格文件',
                detail: '点击下载后可用表格软件查看',
              ),
              const SizedBox(height: 12),
              _CalendarDownloadButton(
                loading: _calendarPdfLoading,
                extension: pdf.extension,
                onPressed: _calendarPdfLoading
                    ? null
                    : () => unawaited(_downloadCalendar()),
              ),
            ],
          )
        else if (pdf == null)
          _calendarLoadingBlock('正在准备校历', fillHeight: fillHeight)
        else if (fillHeight)
          Expanded(child: _calendarViewer(pdf, compact))
        else
          SizedBox(
            height: EcjtuMetrics.isCompact(MediaQuery.sizeOf(context))
                ? 620
                : 820,
            child: _calendarViewer(pdf, compact),
          ),
      ],
    );
  }

  Future<void> _loadNoticeCategories() async {
    final loader = widget.loadNoticeCategories;
    if (loader == null || widget.offline) return;
    final generation = ++_categoryGeneration;
    try {
      final categories = await loader();
      if (mounted && generation == _categoryGeneration &&
          !identical(categories, _noticeCategories)) {
        setState(() => _noticeCategories = categories);
      }
    } catch (_) {}
  }

  void _scheduleNextNoticePage() {
    if (_paginationScheduled || !mounted) return;
    _paginationScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _paginationScheduled = false;
      if (!mounted || !_active || !widget.visible || _activationScheduled ||
          _calendarOpen ||
          widget.pageMode != NoticePageMode.scroll ||
          !_noticeHasMore ||
          _noticeLoading ||
          _noticeLoadingMore ||
          _noticeError != null ||
          !_noticeListScroll.hasClients ||
          !TickerMode.valuesOf(context).enabled) {
        return;
      }
      final position = _noticeListScroll.position;
      if (position.hasContentDimensions && position.extentAfter < 240) {
        unawaited(_loadNotices(page: _noticePage + 1));
      }
    });
  }

  Future<void> _loadNotices({
    bool force = false,
    int page = 1,
    String? keyword,
    String? category,
  }) async {
    final activeKeyword = keyword ?? _noticeKeyword;
    final activeCategory = category ?? _noticeCategory;
    final filterChanged =
        activeKeyword != _noticeKeyword || activeCategory != _noticeCategory;
    if (!force && !filterChanged && (_noticeLoading || _noticeLoadingMore)) {
      return;
    }
    final loadingMore =
        page > 1 &&
        widget.pageMode == NoticePageMode.scroll &&
        activeKeyword == _noticeKeyword &&
        activeCategory == _noticeCategory;
    final generation = ++_requestGeneration;
    setState(() {
      _loadingNoticePage = loadingMore ? null : page;
      _noticeLoadingMore = loadingMore;
      _failedPage = null;
      _noticeError = null;
      if (filterChanged) {
        _noticeKeyword = activeKeyword;
        _noticeCategory = activeCategory;
        _visibleSnapshot = null;
        _noticeItems.clear();
        _noticePageItems.clear();
        _noticeHasMore = false;
        _noticePage = _noticePageSize = _noticeTotalCount = 0;
      }
    });
    try {
      final result = await widget.loadNotices(
        force: force,
        page: page,
        offline: widget.offline,
        keyword: activeKeyword,
        category: activeCategory,
      );
      if (!mounted || generation != _requestGeneration) return;
      final first = _visibleSnapshot;
      if (loadingMore && first != null &&
          !NoticesCalendarClient.sameNoticeList(first, result)) {
        _noticeLoadingMore = false;
        await _loadNotices();
        return;
      }
      final display = widget.demoMode ? DemoModeData.notices(result) : result;
      final previousPage = _noticePage;
      if (page == 1 || widget.pageMode == NoticePageMode.pages) {
        _visibleSnapshot = result;
      }
      setState(() {
        // 搜索/分类变化时只展示新结果，不与旧列表合并。
        if (page <= 1 || widget.pageMode == NoticePageMode.pages || filterChanged) {
          _noticeItems
            ..clear()
            ..addAll(display.items);
        } else {
          final known = {for (final item in _noticeItems) item.id: item};
          for (final item in display.items) {
            known[item.id] = item;
          }
          _noticeItems
            ..clear()
            ..addAll(known.values);
        }
        _noticePageItems
          ..clear()
          ..addAll(display.items);
        _noticeItems.sort(_compareNoticeItems);
        _noticePageItems.sort(_compareNoticeItems);
        _noticePage = display.page;
        _noticePageSize = display.pageSize;
        _noticeTotalCount = display.totalCount;
        _noticeHasMore = display.hasMore;
        _loadingNoticePage = null;
        _noticeLoadingMore = false;
        if (display.stale && !widget.offline) {
          _noticeError = '正在显示上次读取的通知';
          _failedPage = page;
        }
      });
      _scheduleNextNoticePage();
      if (widget.pageMode == NoticePageMode.pages &&
          previousPage > 0 &&
          display.page != previousPage) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          final top = _noticeTopKey.currentContext;
          if (mounted && generation == _requestGeneration && top != null) {
            Scrollable.ensureVisible(
              top,
              alignment: 0,
              duration: const Duration(milliseconds: 220),
              curve: Curves.easeOutCubic,
            );
          }
        });
      }
    } catch (error) {
      if (!mounted || generation != _requestGeneration) return;
      setState(() {
        _loadingNoticePage = null;
        _noticeLoadingMore = false;
        _failedPage = page;
        _noticeError = _errorText(error, '通知读取失败');
      });
    }
  }

  Future<void> _openNotice(
    String id, {
    bool fromCalendar = false,
    NoticeItem? item,
  }) async {
    FocusManager.instance.primaryFocus?.unfocus(
      disposition: UnfocusDisposition.scope,
    );
    final generation = ++_detailRequestGeneration;
    setState(() {
      _noticeFromCalendar = fromCalendar;
      _calendarOpen = false;
      _noticeDetail = null;
      _noticeDetailError = null;
      _noticeDetailLoading = true;
    });
    widget.onNavigationChanged?.call(false);
    try {
      final loadItem = widget.loadNoticeItem;
      final detail = _localOnly
          ? await NoticesCalendarClient.readLocalNotice(
              widget.studentId, widget.authMode, id,
            )
          : item != null && loadItem != null
          ? await loadItem(item)
          : await widget.loadNoticeDetail(id);
      if (!mounted || generation != _detailRequestGeneration) return;
      setState(() {
        _noticeDetail = widget.demoMode
            ? DemoModeData.noticeDetail(detail)
            : detail;
        _noticeDetailLoading = false;
      });
    } catch (error) {
      if (!mounted || generation != _detailRequestGeneration) return;
      setState(() {
        _noticeDetailLoading = false;
        _noticeDetailError = _errorText(error, '通知详情读取失败');
      });
    }
  }

  void back() {
    if (_showingNoticeDetail) {
      _closeNoticeDetail();
    } else {
      widget.onBack();
    }
  }

  void _closeNoticeDetail() {
    final returnToCalendar = _noticeFromCalendar
        ? widget.onReturnToCalendar
        : null;
    ++_detailRequestGeneration;
    setState(() {
      _noticeFromCalendar = false;
      _noticeDetail = null;
      _noticeDetailLoading = false;
      _noticeDetailError = null;
    });
    if (returnToCalendar != null) {
      returnToCalendar();
    } else {
      _scheduleActivation();
    }
  }

  Future<void> _loadCalendars({bool force = false, String year = ''}) async {
    final requestedYear = year.trim().isEmpty
        ? _calendarYear.trim()
        : year.trim();
    final generation = ++_calendarRequestGeneration;
    setState(() {
      _calendarLoading = true;
      _calendarPdfLoading = false;
      _calendarError = null;
      _calendarPdfError = null;
      if (requestedYear.isNotEmpty && requestedYear != _calendarYear) {
        _calendarYear = requestedYear;
        _calendarPdf = null;
      }
    });
    try {
      final catalog = _localOnly
          ? await NoticesCalendarClient.readLocalCalendars(requestedYear)
          : await widget.loadSchoolCalendars(force: force, year: requestedYear);
      if (!mounted || generation != _calendarRequestGeneration) return;
      setState(() {
        _calendarCatalog = catalog;
        _calendarYear = catalog.selectedYear;
        if (_calendarPdf?.academicYear != _calendarYear) _calendarPdf = null;
        _calendarLoading = false;
      });
      if (_localOnly || catalog.selected?.fileUrl != null) {
        await _loadCalendarPdf(generation: generation, force: force);
      } else {
        setState(() {
          _calendarPdf = null;
          _calendarPdfError = '该学年暂未提供校历文件';
        });
      }
    } catch (error) {
      if (!mounted || generation != _calendarRequestGeneration) return;
      setState(() {
        _calendarLoading = false;
        _calendarError = _errorText(error, '校历读取失败');
      });
    }
  }

  Future<void> _loadCalendarPdf({int? generation, bool force = false}) async {
    final catalog = _calendarCatalog;
    final year = _calendarYear.isEmpty
        ? catalog?.selectedYear ?? ''
        : _calendarYear;
    if (year.isEmpty) return;
    final requestGeneration = generation ?? ++_calendarRequestGeneration;
    setState(() {
      _calendarPdfLoading = true;
      _calendarPdfError = null;
    });
    try {
      final load = widget.loadSchoolCalendarFile;
      final pdf = _localOnly
          ? await NoticesCalendarClient.readLocalCalendarFile(year)
          : force && load is Future<SchoolCalendarFile> Function(String, {bool force})
          ? await load(year, force: true)
          : await load(year);
      if (!mounted || requestGeneration != _calendarRequestGeneration) return;
      if (pdf.academicYear != year) {
        throw const NoticesCalendarRequestException('校历文件学年不匹配');
      }
      setState(() {
        _calendarPdf = pdf;
        _calendarPdfLoading = false;
      });
    } catch (error) {
      if (!mounted || requestGeneration != _calendarRequestGeneration) return;
      setState(() {
        _calendarPdfLoading = false;
        _calendarPdfError = _errorText(error, '校历文件读取失败');
      });
    }
  }

  Future<void> _downloadCalendar() async {
    if (_calendarLoading || _calendarPdfLoading) return;
    if (_calendarPdf == null) {
      final pending = _loadCalendarPdf();
      final generation = _calendarRequestGeneration;
      await pending;
      if (!mounted || generation != _calendarRequestGeneration) return;
    }
    final file = _calendarPdf;
    if (file == null || file.academicYear != _calendarYear) return;
    await _saveBytes(file.bytes, file.fileName, '校历已下载');
  }

  NoticeAssetLoader _assetLoader(NoticeSource source) {
    if (_localOnly) {
      final studentId = widget.studentId;
      final mode = widget.authMode;
      return (url) => NoticesCalendarClient.readLocalAsset(studentId, mode, source, url);
    }
    return (source == NoticeSource.portal ? widget.loadPortalNoticeAsset : null) ??
        widget.loadNoticeAsset;
  }

  Future<void> _printNotice(NoticeDetail detail) async {
    if (!RemoteFeatures.pdf || _printingNotice) return;
    setState(() => _printingNotice = true);
    try {
      final pdf = await printNoticePdf(detail, _assetLoader(detail.source));
      if (!mounted || !RemoteFeatures.pdf || _noticeDetail != detail) return;
      await _saveBytes(pdf, '${detail.title}.pdf', 'PDF 已导出');
    } catch (error) {
      if (mounted && _noticeDetail == detail) {
        _showMessage(error is NoticesCalendarRequestException
            ? error.message
            : '无法生成 PDF，请检查通知内容和图片后重试');
      }
    } finally {
      if (mounted) setState(() => _printingNotice = false);
    }
  }

  bool _canPreview(NoticeAttachment file) => canPreviewAttachment(
    file,
    canConvert: !_localOnly && widget.previewSource?.call(file) != null,
  );

  Future<void> _previewAttachment(NoticeAttachment file, NoticeSource source) {
    final load = _assetLoader(source);
    final owner = _downloads;
    bool current() => mounted && identical(owner, _downloads);
    Future<void> download(NoticeAssetLoader read) async {
      if (current()) await _downloadNoticeAsset(file, read);
    }

    return showNoticeAttachmentPreview(
      context, file,
      load: (url) async {
        if (!current()) throw StateError('账户已变更');
        final bytes = await NoticesCalendarClient.readAttachment(() => load(url));
        if (!current()) throw StateError('账户已变更');
        return bytes;
      },
      source: _localOnly ? null : widget.previewSource?.call(file),
      download: (bytes) => download((_) async => bytes),
      downloadOriginal: () => download(load),
    );
  }

  Future<void> _downloadNoticeAsset(
    NoticeAttachment attachment,
    NoticeAssetLoader loadAsset,
  ) async {
    final owner = _downloads;
    if (!mounted || !RemoteFeatures.attachments || !owner.add(attachment.url)) {
      return;
    }
    bool current() => mounted && identical(owner, _downloads);
    setState(() {});
    try {
      final bytes = await NoticesCalendarClient.readAttachment(
        () => loadAsset(attachment.url),
      );
      if (current() && RemoteFeatures.attachments) {
        await _saveBytes(bytes, attachment.name, '附件已下载', current: current);
      }
    } catch (error) {
      if (current()) {
        _showMessage(error is NoticesCalendarRequestException
            ? error.message
            : '文件下载失败，请重试');
      }
    } finally {
      owner.remove(attachment.url);
      if (current()) setState(() {});
    }
  }

  String _noticeFileName(String raw) {
    var name = raw.replaceAll(RegExp(r'[/\\:*?"<>|\x00-\x1f]'), '_')
        .trim().replaceFirst(RegExp(r'[. ]+$'), '');
    if (name.isEmpty) return '通知附件';
    if (RegExp(r'^(?:con|prn|aux|nul|com\d|lpt\d)(?:\.|$)', caseSensitive: false).hasMatch(name)) {
      name = '_$name';
    }
    final ext = RegExp(r'\.[a-zA-Z0-9]{1,12}$').firstMatch(name)?[0] ?? '';
    final stem = name.substring(0, name.length - ext.length);
    return '${String.fromCharCodes(stem.runes.take(78))}$ext';
  }

  Future<void> _saveBytes(
    Uint8List bytes,
    String fileName,
    String success, {
    bool Function()? current,
  }) async {
    try {
      final saved = await saveNativeDocument(
        bytes,
        _noticeFileName(fileName),
      );
      if (saved != null && saved.isNotEmpty && current?.call() != false) {
        _showMessage(success);
      }
    } catch (error) {
      if (current?.call() != false) _showMessage(_errorText(error, '保存失败'));
    }
  }

  void _showMessage(String message) {
    if (!mounted) return;
    showEcjtuFeedback(context, message);
  }

  String _errorText(Object error, String fallback) {
    final text = error.toString().replaceFirst('Bad state: ', '').trim();
    return text.isEmpty ? fallback : text;
  }
}

class _NoticeTitleScope extends InheritedWidget {
  const _NoticeTitleScope({required this.shared, required super.child});

  final bool shared;

  static bool sharedOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_NoticeTitleScope>()?.shared ??
      false;

  @override
  bool updateShouldNotify(_NoticeTitleScope oldWidget) =>
      shared != oldWidget.shared;
}

class _HeaderButton extends StatelessWidget {
  const _HeaderButton({
    required this.label,
    required this.dark,
    required this.onPressed,
  });

  final String label;
  final bool dark;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    if (EcjtuVisibleDirectoryScope.hidesReturn(context, label)) {
      return const SizedBox.shrink();
    }
    final size = MediaQuery.sizeOf(context);
    final compact = EcjtuMetrics.isCompact(size);
    return TextButton(
      onPressed: onPressed,
      style: TextButton.styleFrom(
        foregroundColor: EcjtuColors.textFrom(
          context,
          dark
              ? EcjtuColors.darkSmartWorkSecondaryText
              : EcjtuColors.smartWorkSecondaryText,
        ),
        backgroundColor: EcjtuColors.surfaceFrom(
          context,
          dark
              ? EcjtuColors.darkSmartWorkSecondarySurface
              : EcjtuColors.smartWorkSecondarySurface,
        ),
        minimumSize: const Size(0, 34),
        maximumSize: const Size(double.infinity, 34),
        padding: EdgeInsets.symmetric(
          horizontal: compact ? 8 : 11,
          vertical: compact ? 5 : 6,
        ),
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(6),
          side: BorderSide(
            color: EcjtuColors.borderFrom(
              context,
              dark
                  ? EcjtuColors.darkSmartWorkSecondaryBorder
                  : EcjtuColors.smartWorkSecondaryBorder,
            ),
          ),
        ),
        textStyle: Theme.of(context).textTheme.labelLarge?.copyWith(
          fontSize: EcjtuMetrics.fontSmallFor(size),
          fontWeight: FontWeight.w600,
          height: 1,
        ),
      ),
      child: Text(label),
    );
  }
}

BoxDecoration _noticeListDecoration(BuildContext context) {
  final dark = Theme.of(context).brightness == Brightness.dark;
  return BoxDecoration(
    color: dark ? EcjtuColors.surfaceFor(context) : const Color(0xFFF9FBFD),
    border: Border.all(
      color: EcjtuColors.borderFrom(
        context,
        dark ? const Color(0xFF2C4058) : const Color(0xFFD5E4EF),
      ),
    ),
    borderRadius: BorderRadius.circular(8),
  );
}

class _NoticeList extends StatelessWidget {
  const _NoticeList({required this.items, required this.onPressed});

  final List<NoticeItem> items;
  final ValueChanged<NoticeItem> onPressed;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      decoration: _noticeListDecoration(context),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          for (var index = 0; index < items.length; index++)
            _NoticeRow(
              item: items[index],
              first: index == 0,
              onPressed: () => onPressed(items[index]),
            ),
        ],
      ),
    );
  }
}

class _NoticeRow extends StatelessWidget {
  const _NoticeRow({
    super.key,
    required this.item,
    required this.first,
    required this.onPressed,
  });

  final NoticeItem item;
  final bool first;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final size = MediaQuery.sizeOf(context);
    final compact = EcjtuMetrics.isCompact(size);
    final desktop = !EcjtuMetrics.phoneLayout(context);
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onPressed,
        hoverColor: Colors.transparent,
        highlightColor: Colors.transparent,
        splashColor: Colors.transparent,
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
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                item.title,
                style: TextStyle(
                  color: EcjtuColors.textFrom(
                    context,
                    (dark ? const Color(0xFFE5EEFB) : const Color(0xFF263E53)),
                  ),
                  fontSize: desktop
                      ? 16
                      : (compact ? 13 : EcjtuMetrics.fontSmallFor(size)),
                  fontWeight: FontWeight.w600,
                  height: 1.42,
                ),
              ),
              const SizedBox(height: 5),
              LayoutBuilder(
                builder: (context, constraints) {
                  final metadataStyle = TextStyle(
                    color: EcjtuColors.mutedFrom(
                      context,
                      dark ? const Color(0xFF9EACC3) : const Color(0xFF72899B),
                    ),
                    fontSize: desktop
                        ? 14
                        : (compact ? 11 : EcjtuMetrics.fontCaptionFor(size)),
                    height: 1.4,
                  );
                  final issuer = Text(item.issuer, style: metadataStyle);
                  final timestamp = Text(
                    _formatTimestamp(item.timestamp),
                    textAlign: TextAlign.right,
                    style: metadataStyle,
                  );
                  if (constraints.maxWidth < 420) {
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [issuer, const SizedBox(height: 4), timestamp],
                    );
                  }
                  return Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(child: issuer),
                      const SizedBox(width: 8),
                      timestamp,
                    ],
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _NoticePagerButton extends StatelessWidget {
  const _NoticePagerButton({
    required this.label,
    required this.enabled,
    required this.onPressed,
    this.selected = false,
  });

  final String label;
  final bool enabled;
  final bool selected;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final accent = dark ? const Color(0xFF77BCEB) : const Color(0xFF287FD0);
    return OutlinedButton(
      onPressed: enabled ? onPressed : null,
      style: OutlinedButton.styleFrom(
        foregroundColor: selected
            ? (EcjtuColors.textFrom(
                context,
                dark ? const Color(0xFFE1EDFF) : Colors.white,
              ))
            : (EcjtuColors.textFrom(
                context,
                dark ? const Color(0xFFD9EBFF) : const Color(0xFF275B7A),
              )),
        disabledForegroundColor: selected
            ? (EcjtuColors.textFrom(
                context,
                dark ? const Color(0xFFE1EDFF) : Colors.white,
              ))
            : (dark ? const Color(0xFF72849A) : const Color(0xFF98A6B3)),
        backgroundColor: selected
            ? accent
            : (EcjtuColors.surfaceFrom(
                context,
                dark ? const Color(0xFF16263D) : Colors.white,
              )),
        minimumSize: const Size(0, 30),
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
        side: BorderSide(
          color: selected
              ? accent
              : (dark ? const Color(0xFF5B83AD) : const Color(0xFF6D9FBD)),
        ),
        textStyle: TextStyle(
          fontFamily: Theme.of(context).textTheme.bodyMedium?.fontFamily,
          fontFamilyFallback: Theme.of(
            context,
          ).textTheme.bodyMedium?.fontFamilyFallback,
          fontSize: 13,
          fontWeight: FontWeight.w700,
          height: 1.2,
        ),
      ),
      child: Text(label),
    );
  }
}

class _NoticeStateCard extends StatelessWidget {
  const _NoticeStateCard({
    required this.title,
    this.detail = '',
    this.actionLabel,
    this.onPressed,
  });

  final String title;
  final String detail;
  final String? actionLabel;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final size = MediaQuery.sizeOf(context);
    final compact = EcjtuMetrics.isCompact(size);
    final quiet = detail.isEmpty && actionLabel == null;
    final verticalPadding = quiet ? (compact ? 32.0 : 76.0) : 28.0;
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: 16, vertical: verticalPadding),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            title,
            textAlign: TextAlign.center,
            style: TextStyle(
              color: quiet
                  ? (dark ? const Color(0xFF99AAB8) : const Color(0xFFAAA59B))
                  : (EcjtuColors.textFrom(
                      context,
                      (dark
                          ? const Color(0xFFE5EEFB)
                          : const Color(0xFF263E53)),
                    )),
              fontSize: quiet
                  ? EcjtuMetrics.fontLabelFor(size)
                  : EcjtuMetrics.fontBodyFor(size),
              fontWeight: quiet ? FontWeight.w400 : FontWeight.w600,
              height: quiet ? 1 : 1.45,
            ),
          ),
          if (detail.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              detail,
              textAlign: TextAlign.center,
              style: TextStyle(
                color: EcjtuColors.mutedFrom(
                  context,
                  dark ? const Color(0xFF9EACC3) : const Color(0xFF667085),
                ),
                fontSize: EcjtuMetrics.fontCaptionFor(size),
                height: 1.45,
              ),
            ),
          ],
          if (actionLabel != null && onPressed != null) ...[
            const SizedBox(height: 8),
            _HeaderButton(
              label: actionLabel!,
              dark: dark,
              onPressed: onPressed,
            ),
          ],
        ],
      ),
    );
  }
}

class _AttachmentRow extends StatelessWidget {
  const _AttachmentRow({required this.attachment, required this.onDownload, required this.onPreview});
  final VoidCallback? onPreview;

  final NoticeAttachment attachment;
  final VoidCallback? onDownload;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final size = MediaQuery.sizeOf(context);
    return Container(
      padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
      decoration: BoxDecoration(
        border: Border(
          top: BorderSide(
            color: EcjtuColors.borderFrom(
              context,
              dark ? const Color(0xFF2C4058) : const Color(0xFFD5E4EF),
            ),
          ),
        ),
      ),
      child: LayoutBuilder(builder: (context, constraints) {
        final file = Text(
          attachment.name,
          style: TextStyle(
            color: EcjtuColors.textFor(context),
            fontSize: EcjtuMetrics.fontCaptionFor(size),
            height: 1.45,
          ),
        );
        Widget action(String label, VoidCallback? handler) => OutlinedButton(
          onPressed: handler,
            style: OutlinedButton.styleFrom(
              foregroundColor: EcjtuColors.textFrom(
                context,
                dark ? const Color(0xFFD9EBFF) : const Color(0xFF275B7A),
              ),
              backgroundColor: EcjtuColors.surfaceFrom(
                context,
                dark ? const Color(0xFF16263D) : Colors.white,
              ),
              minimumSize: const Size(56, 32),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(6),
              ),
              side: BorderSide(
                color: dark ? const Color(0xFF5B83AD) : const Color(0xFF6D9FBD),
              ),
              textStyle: Theme.of(context).textTheme.labelLarge?.copyWith(
                fontSize: EcjtuMetrics.fontCaptionFor(size),
                fontWeight: FontWeight.w600,
                height: 1.2,
              ),
            ),

          child: Text(label),
        );
        final controls = Wrap(
          alignment: WrapAlignment.end,
          spacing: 8,
          runSpacing: 6,
          children: [
            if (onPreview != null) action('预览', onDownload == null ? null : onPreview),
            action(onDownload == null ? '下载中…' : '下载', onDownload),
          ],
        );
        if (onPreview != null && constraints.maxWidth < 480 * MediaQuery.textScalerOf(context).scale(1)) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [file, const SizedBox(height: 8), controls],
          );
        }
        return Row(children: [Expanded(child: file), const SizedBox(width: 8), controls]);
      }),
    );
  }
}

class _CalendarDownloadButton extends StatelessWidget {
  const _CalendarDownloadButton({
    required this.loading,
    required this.extension,
    this.onPressed,
  });

  final bool loading;
  final String extension;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final size = MediaQuery.sizeOf(context);
    return OutlinedButton(
      onPressed: onPressed,
      style: OutlinedButton.styleFrom(
        foregroundColor: EcjtuColors.textFrom(
          context,
          dark ? const Color(0xFFD9EBFF) : const Color(0xFF275B7A),
        ),
        backgroundColor: EcjtuColors.surfaceFrom(
          context,
          dark ? const Color(0xFF16263D) : Colors.white,
        ),
        minimumSize: const Size(0, 32),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(7)),
        side: BorderSide(
          color: dark ? const Color(0xFF5B83AD) : const Color(0xFF6D9FBD),
        ),
        textStyle: Theme.of(context).textTheme.labelLarge?.copyWith(
          fontSize: EcjtuMetrics.fontCaptionFor(size),
          fontWeight: FontWeight.w700,
          height: 1.2,
        ),
      ),
      child: Text(loading ? '正在准备文件' : '下载 ${extension.toUpperCase()}'),
    );
  }
}

int _compareNoticeItems(NoticeItem left, NoticeItem right) {
  final top = (right.isTop ? 1 : 0).compareTo(left.isTop ? 1 : 0);
  if (top != 0) return top;
  final time = (right.timestamp ?? 0).compareTo(left.timestamp ?? 0);
  if (time != 0) return time;
  return right.id.compareTo(left.id);
}

String _formatTimestamp(int? timestamp) {
  if (timestamp == null || timestamp <= 0) return '';
  final date = DateTime.fromMillisecondsSinceEpoch(timestamp).toLocal();
  String two(int value) => value.toString().padLeft(2, '0');
  return '${date.year}-${two(date.month)}-${two(date.day)} ${two(date.hour)}:${two(date.minute)}';
}

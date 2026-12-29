import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/cupertino.dart'
    show CupertinoIcons, CupertinoSheetRoute;
import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show ScrollCacheExtent;
import 'package:liquid_glass_widgets/kyant_backdrop.dart';

import '../../app/app_edition.dart';
import '../../data/app_models.dart';
import '../../platform/ios_platform.dart';
import '../../platform/native_document_save.dart';
import '../../platform/windows_close.dart';
import '../../theme/display_font_picker.dart';
import '../../theme/ecjtu_theme.dart';
import '../../theme/ecjtu_control_palette.dart';
import '../../theme/ecjtu_desktop_tokens.dart';
import '../../theme/ecjtu_glass.dart';
import '../../widgets/ecjtu_desktop_navigation_scope.dart';
import '../../widgets/ecjtu_flat_rectangle.dart';
import 'package:huazhu/widgets/ecjtu_feedback.dart';
import '../../widgets/ecjtu_mobile_shell.dart';
import '../../widgets/ecjtu_navigation_motion.dart';
import '../../widgets/ecjtu_search_reveal.dart';
import 'package:huazhu/widgets/ecjtu_text_field.dart';
import '../../widgets/ecjtu_widgets.dart';
import '../../widgets/ios_glass.dart';
import '../../widgets/mobile_account_drawer.dart';
import '../../widgets/mobile_chrome_button.dart';
import '../../widgets/mobile_glass_search.dart';
import '../../widgets/mobile_sheet.dart' show createMobileSheetScrollController;
import '../../widgets/mobile_sheet_header.dart';
import '../../widgets/personal_space.dart';
import '../arrangement/score_models.dart';
import '../workbench/mobile_message_controls.dart';
import 'open_source_notices_page.dart';
import 'product_information.dart';
import 'settings_models.dart';
import 'settings_rows.dart';
import 'settings_sync_status.dart';

enum SettingsSection {
  profile,
  calendar,
  appearance,
  accounts,
  accountList,
  data,
  cache,
  components,
  aiConnection,
  calendarFallback,
  about,
  openSource,
}

enum _SettingsField {
  themeMode(SettingsSection.appearance, '外观模式'),
  colorStyle(SettingsSection.appearance, '界面配色'),
  fontFamily(SettingsSection.appearance, '界面字体'),
  fontSize(SettingsSection.appearance, '字体大小'),
  headerAccount(SettingsSection.appearance, '首页账户信息'),
  backToTop(SettingsSection.appearance, '回到顶部按钮'),
  academicRefresh(SettingsSection.data, '自动获取教务数据'),
  studentRefresh(SettingsSection.data, '自动获取学工数据'),
  syncControls(SettingsSection.data, '显示同步情况'),
  category(SettingsSection.cache, '缓存项目'),
  duration(SettingsSection.cache, '缓存时长'),
  calendarDays(SettingsSection.cache, '日历缓存范围'),
  persistent(SettingsSection.cache, '缓存跨启动保留'),
  calendar(SettingsSection.calendar, '日历'),
  manualWeek(SettingsSection.calendar, '手动教学周'),
  selects(SettingsSection.components, '下拉框样式'),
  search(SettingsSection.components, '搜索框样式'),
  slide(SettingsSection.components, '页面滑入动画'),
  swipeBack(SettingsSection.components, '滑动返回'),
  schedule(SettingsSection.components, '课表显示'),
  noticePreview(SettingsSection.components, '通知展示'),
  noticeMode(SettingsSection.components, '通知浏览方式');

  const _SettingsField(this.section, this.title);
  final SettingsSection section;
  final String title;
}

class SettingsPage extends StatefulWidget {
  const SettingsPage({
    super.key,
    required this.settings,
    required this.onSettingsChanged,
    this.syncItems = const <SettingsSyncItem>[],
    this.account,
    this.scoreSnapshot = const ScoreSnapshot(),
    this.onCalendarSourceChanged,
    this.onManageAccounts,
    this.onExportScores,
    this.onClearCache,
    this.onRefreshHistoricalData,
    this.aiConnectionContent,
    this.onExportDiary,
    this.onImportDiary,
    this.focusSection,
    this.focusSectionRequest = 0,
    this.accountManagement,
    this.visible = true,
    this.onSectionBack,
    this.mobileHome = false,
    this.onSelectSection,
  });

  final bool visible;
  final VoidCallback? onSectionBack;
  final bool mobileHome;
  final ValueChanged<SettingsSection>? onSelectSection;
  final Widget? accountManagement;
  final SettingsSection? focusSection;
  final int focusSectionRequest;
  final AppSettings settings;
  final ValueChanged<AppSettings> onSettingsChanged;
  final List<SettingsSyncItem> syncItems;
  final AccountIdentity? account;
  final ScoreSnapshot scoreSnapshot;
  final Future<CalendarSource?> Function(CalendarSource source)?
  onCalendarSourceChanged;
  final VoidCallback? onManageAccounts;
  final Future<String?> Function()? onExportScores;
  final Future<int> Function()? onClearCache;
  final Future<void> Function()? onRefreshHistoricalData;
  final Widget? aiConnectionContent;
  final Future<String> Function()? onExportDiary;
  final Future<String> Function()? onImportDiary;

  @override
  State<SettingsPage> createState() => SettingsPageState();
}

class SettingsPageState extends State<SettingsPage> {
  final _sectionKeys = <SettingsSection, GlobalKey>{};
  final _editors = <ChangeNotifier>[];

  T _own<T extends ChangeNotifier>(T editor) {
    _editors.add(editor);
    return editor;
  }

  late AppSettings _settings = widget.settings;
  bool _actionInProgress = false;
  bool _searchSettings = false;
  late final _settingsSearchController = _own(TextEditingController());
  late final _settingsSearchFocus = _own(FocusNode());
  final _settingsQuery = ValueNotifier<String>('');
  final _directorySearching = ValueNotifier<bool>(false);
  final _sheetScrolls = <SettingsSection?, ScrollController>{};
  bool _changingSection = false;

  ScrollController _sheetScrollFor(SettingsSection? section) =>
      _sheetScrolls.putIfAbsent(
        section,
        () => _own(createMobileSheetScrollController(context)),
      );
  final _sheetHeaders = <(String, bool, bool), Widget>{};
  final _directoryCells = <(SettingsSection, String, bool), EcjtuMobileCell>{};
  final _controlRows = <_SettingsField, (Object?, SettingsRow)>{};
  _SheetSettingsList? _sheetAppearance;
  Widget? _sheetDirectory;
  final _directoryLists = <bool, Widget>{};
  Widget? _directorySummary;
  Record? _summaryInputs;
  Record? _directoryInputs;
  Widget? _sheetAbout;
  Record? _aboutInputs;
  int _selectedCacheCategory = 0;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sheetAppearance = null;
    _sheetDirectory = null;
    _directorySummary = null;
    _sheetAbout = null;
    _controlRows.clear();
  }

  @override
  void didUpdateWidget(covariant SettingsPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.focusSectionRequest != widget.focusSectionRequest ||
        oldWidget.focusSection != widget.focusSection) {
      _focusSection();
    }
    if ((oldWidget.aiConnectionContent == null) !=
            (widget.aiConnectionContent == null) ||
        (oldWidget.account == null) != (widget.account == null)) {
      _directoryLists.clear();
    }
    if ((oldWidget.onCalendarSourceChanged == null) !=
        (widget.onCalendarSourceChanged == null)) {
      _controlRows.remove(_SettingsField.calendar);
      _directorySummary = null;
    }
    if (oldWidget.settings != widget.settings ||
        oldWidget.account?.studentId != widget.account?.studentId) {
      _settings = widget.settings;
    }
  }

  @override
  void initState() {
    super.initState();
    _focusSection();
  }

  void _focusSection() {
    if (widget.mobileHome || widget.focusSection == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (EcjtuDesktopNavigationScope.secondaryOf(context)) return;
      if (widget.mobileHome || EcjtuGlass.of(context).mobile) return;
      final target = _sectionKeys[widget.focusSection]?.currentContext;
      if (target != null) {
        unawaited(
          Scrollable.ensureVisible(
            target,
            alignment: .05,
            duration: const Duration(milliseconds: 220),
          ),
        );
      }
    });
  }

  @override
  void dispose() {
    _directorySearching.dispose();
    _settingsQuery.dispose();
    for (final editor in _editors) {
      editor.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!_sheet) return _body(context);
    final sheet = Builder(builder: _buildSheet);
    return Builder(
      builder: (context) {
        final media = MediaQuery.of(context);
        return MediaQuery(
          data: media.copyWith(
            textScaler: TextScaler.linear(
              media.textScaler.scale(1) * _settings.fullPageFontScale / 100,
            ),
          ),
          child: sheet,
        );
      },
    );
  }

  Widget _buildSheet(BuildContext context) {
    final body = _body(context);
    final home = widget.mobileHome;
    final searching = home && _searchSettings;
    final title = home
        ? '设置'
        : _title(widget.focusSection ?? SettingsSection.data);
    return PopScope(
      canPop: !searching,
      onPopInvokedWithResult: (popped, _) {
        if (!popped && searching && _searchSettings) _toggleSearch();
      },
      child: MobileSheetViewport(
        header: _sheetHeaders.putIfAbsent(
          (title, home, searching),
          () => RepaintBoundary(
            child: MobileSheetHeader(
              close: home,
              title: title,
              onBack: () => _changeSection(widget.onSectionBack),
              editorActive: searching,
              editor: home
                  ? MobileGlassSearch(
                      controller: _settingsSearchController,
                      focusNode: _settingsSearchFocus,
                      autofocus: true,
                      inScene: true,
                      placeholder: '搜索设置',
                      onChanged: _onSheetQueryChanged,
                    )
                  : null,
              trailing: home
                  ? Builder(
                      builder: (context) => _searchAction(context, searching),
                    )
                  : null,
            ),
          ),
        ),
        content: NotificationListener<ScrollStartNotification>(
          onNotification: (event) {
            if (searching &&
                event.dragDetails != null &&
                event.metrics.axis == Axis.vertical &&
                _settingsSearchFocus.hasFocus) {
              _settingsSearchFocus.unfocus();
            }
            return false;
          },
          child: body,
        ),
      ),
    );
  }

  Widget _searchAction(BuildContext context, bool searching) {
    final button = MobileChromeButton(
      icon: MobileSheetHeader.searchSymbol(
        context,
        active: searching,
        size: 22,
        milliseconds: searching ? 250 : 190,
        label: searching ? '关闭搜索' : '搜索设置',
      ),
      onTap: () {
        if (mounted &&
            widget.mobileHome &&
            !_changingSection &&
            searching == _searchSettings &&
            ModalRoute.isCurrentOf(context) != false) {
          _toggleSearch();
        }
      },
    );
    if (IosPlatform.usesSystemGlass) return button;
    return TweenAnimationBuilder<double>(
      duration: Duration(
        milliseconds: MediaQuery.disableAnimationsOf(context)
            ? 0
            : (searching ? 250 : 190),
      ),
      tween: Tween(end: searching ? 1.0 : 0.0),
      builder: (_, t, child) => Transform.scale(
        scale: PaneGlassPulse.scaleAt(searching ? t : 1 - t),
        child: BackdropSampling(
          paused: (t > 0 && t < 1) || BackdropSampling.pausedOf(context),
          child: child!,
        ),
      ),
      child: button,
    );
  }

  bool get _sheet =>
      widget.onSectionBack != null &&
      CupertinoSheetRoute.hasParentSheet(context);

  void _changeSection(VoidCallback? change) {
    if (!mounted || change == null || _changingSection) return;
    if (!_sheet) {
      change();
      return;
    }
    if (ModalRoute.isCurrentOf(context) == false) return;
    // Two taps can reach the old header before the Navigator rebuilds.
    _changingSection = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _changingSection = false;
    });
    if (_searchSettings) _settingsSearchFocus.unfocus();
    change();
  }

  void _resetDirectoryScroll() {
    final scroll = _sheetScrolls[null];
    if (scroll == null || scroll.positions.length != 1) return;
    final position = scroll.position;
    if (position.hasContentDimensions &&
        position.pixels != position.minScrollExtent) {
      position.jumpTo(position.minScrollExtent);
    }
  }

  void _onSheetQueryChanged(String value) {
    if (!mounted || !_searchSettings || !widget.mobileHome) return;
    final query = value.trim().toLowerCase();
    if (query == _settingsQuery.value) return;
    _resetDirectoryScroll();
    _settingsQuery.value = query;
  }

  void _toggleSearch() {
    _resetDirectoryScroll();
    setState(() {
      _searchSettings = !_searchSettings;
      _directorySearching.value = _searchSettings;
      if (!_searchSettings) {
        _settingsSearchFocus.unfocus();
        _settingsSearchController.clear();
        _settingsQuery.value = '';
      }
    });
  }

  String _title(SettingsSection section) => switch (section) {
    SettingsSection.calendar => '日历设置',
    SettingsSection.appearance => '显示模式',
    SettingsSection.accounts => '账号管理',
    SettingsSection.accountList => '已添加账户',
    SettingsSection.profile =>
      _settings.experimentalMultiAccount ? '个人信息' : '账号管理',
    SettingsSection.data => '数据管理',
    SettingsSection.cache => '缓存管理',
    SettingsSection.components => '组件管理',
    SettingsSection.aiConnection => 'AI 连接',
    SettingsSection.calendarFallback => '日历备用系统',
    SettingsSection.about => '关于',
    SettingsSection.openSource => '开源软件声明',
  };
  Widget _body(BuildContext context) => EcjtuPageEntrance(
    identity: widget.mobileHome
        ? 'settings-directory'
        : widget.focusSection ?? SettingsSection.data,
    enabled:
        EcjtuGlass.of(context).mobile &&
        !EcjtuMobileWorkspace.usesSplitNavigation(context),
    onBack: widget.onSectionBack,
    depth: widget.mobileHome
        ? 0
        : widget.focusSection == SettingsSection.openSource
        ? 2
        : 1,
    child: _buildSettings(context),
  );

  Widget _phoneHeading(
    String title, {
    VoidCallback? search,
    String backLabel = '返回设置',
  }) {
    final ink = MobileChromeButton.ink(context);
    final back = widget.onSectionBack;
    return Row(
      children: [
        if (back != null)
          MobileChromeButton(
            icon: Icon(
              widget.mobileHome
                  ? CupertinoIcons.xmark
                  : CupertinoIcons.chevron_left,
              semanticLabel: widget.mobileHome ? "关闭设置" : backLabel,
              color: ink,
              size: 21,
            ),
            onTap: back,
          )
        else
          const SizedBox(width: 44),
        Expanded(
          child: Text(
            title,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 21,
              fontWeight: FontWeight.w600,
              color: EcjtuGlass.of(context).text,
            ),
          ),
        ),
        if (search != null)
          MobileChromeButton(
            icon: Icon(
              CupertinoIcons.search,
              semanticLabel: '搜索设置',
              color: ink,
              size: 23,
            ),
            onTap: search,
          )
        else
          const SizedBox(width: 44),
      ],
    );
  }

  Widget _buildSettings(BuildContext context) {
    if (EcjtuGlass.of(context).mobile && widget.mobileHome) {
      if (!_sheet) return _buildMobileHome(_settingsQuery.value);
      // The nested navigator keeps the directory mounted underneath details.
      final reduced = MediaQuery.disableAnimationsOf(context);
      final summaryInputs = (
        widget.account,
        widget.scoreSnapshot.className,
        widget.scoreSnapshot.enrollmentStatus,
        _settings.calendarSource,
      );
      if (_directorySummary == null || _summaryInputs != summaryInputs) {
        _summaryInputs = summaryInputs;
        _directorySummary = Column(children: _directoryHeader());
      }
      final inputs = (
        _directorySummary,
        _settings.experimentalMultiAccount,
        reduced,
        widget.aiConnectionContent != null,
        widget.account != null,
        ifSearching: _searchSettings ? _selectedCacheCategory : null,
      );
      if (_directoryInputs == inputs && _sheetDirectory != null) {
        return _sheetDirectory!;
      }
      const searchHeight = 56.0;
      List<Widget>? previousCells;
      Widget? results;
      final directory = _SheetSettingsList(
        controller: _sheetScrollFor(null),
        before: TweenAnimationBuilder<double>(
          tween: Tween(end: _searchSettings ? 1.0 : 0.0),
          duration: reduced
              ? Duration.zero
              : Duration(milliseconds: _searchSettings ? 250 : 190),
          curve: MobileSheetHeader.searchCurve,
          builder: (_, t, child) => Padding(
            padding: EdgeInsets.only(top: searchHeight * t),
            child: ClipRect(
              child: Align(
                alignment: Alignment.bottomCenter,
                heightFactor: 1 - t,
                child: child,
              ),
            ),
          ),
          child: ExcludeSemantics(
            excluding: _searchSettings,
            child: IgnorePointer(
              ignoring: _searchSettings,
              child: RepaintBoundary(child: _directorySummary!),
            ),
          ),
        ),
        directory: ValueListenableBuilder<String>(
          valueListenable: _settingsQuery,
          child: Column(children: _directoryFooter()),
          builder: (_, query, footer) {
            if (query.isEmpty) {
              return _directoryLists.putIfAbsent(
                _settings.experimentalMultiAccount,
                () => _SheetSettingsList._rows(
                  _directoryRows(''),
                  footer: ValueListenableBuilder<bool>(
                    valueListenable: _directorySearching,
                    builder: (_, _, _) => Column(children: _directoryFooter()),
                  ),
                ),
              );
            }
            final cells = _directoryRows(query);
            if (results == null || !listEquals(previousCells, cells)) {
              previousCells = cells;
              results = _SheetSettingsList._rows(cells, footer: footer);
            }
            return results!;
          },
        ),
      );
      _directoryInputs = inputs;
      _sheetDirectory = directory;
      return directory;
    }
    if (EcjtuDesktopNavigationScope.secondaryOf(context) ||
        widget.focusSection != null) {
      final section = widget.focusSection ?? SettingsSection.data;
      final title = _title(section);
      if (_sheet && EcjtuMetrics.phoneLayout(context)) {
        if (section == SettingsSection.about) {
          final inputs = (
            Theme.of(context),
            MediaQuery.sizeOf(context),
            MediaQuery.textScalerOf(context),
            Directionality.of(context),
          );
          if (_sheetAbout != null && _aboutInputs == inputs) {
            return _sheetAbout!;
          }
          _aboutInputs = inputs;
        }
        final rows = switch (section) {
          SettingsSection.data => _buildDataSettings().children,
          SettingsSection.appearance => _buildDisplaySettings().children,
          SettingsSection.components => _buildComponentSettings().children,
          SettingsSection.about => [
            ..._aboutLinks(),
            const SizedBox(height: 16),
            for (final item in const _AboutContent().items(context))
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: item,
              ),
            const SizedBox(height: 16),
          ],
          _ => null,
        };
        if (rows != null) {
          if (section == SettingsSection.appearance) {
            final cached = _sheetAppearance;
            if (cached != null && listEquals(cached.rows, rows)) return cached;
          }
          final data = section == SettingsSection.data;
          final list = _SheetSettingsList(
            key: ValueKey('settings-focus-$section'),
            controller: _sheetScrollFor(section),
            rows: rows,
            before: data && widget.syncItems.isNotEmpty
                ? Padding(
                    padding: const EdgeInsets.only(bottom: 16),
                    child: _SettingsSyncList(items: widget.syncItems),
                  )
                : null,
          );
          if (section == SettingsSection.appearance) _sheetAppearance = list;
          if (section == SettingsSection.about) _sheetAbout = list;
          return list;
        }
      }
      final body = switch (section) {
        SettingsSection.calendar => Column(
          children: [
            _SettingsPanel(child: _buildCalendarSettings()),
            const SizedBox(height: 20),
            _SettingsPanel(child: _buildCalendarFallbackSettings()),
          ],
        ),
        SettingsSection.appearance => _buildDisplaySettings(),
        SettingsSection.profile || SettingsSection.accounts => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (widget.account != null) ...[
              _buildStudentInformation(),
              const SizedBox(height: 16),
            ],
            if (widget.onManageAccounts != null ||
                widget.accountManagement != null)
              _SettingsPanel(child: _buildAccountSettings()),
          ],
        ),
        SettingsSection.accountList =>
          widget.accountManagement ??
              (widget.account != null
                  ? _buildStudentInformation()
                  : _buildAccountSettings()),
        SettingsSection.data => Column(
          children: [
            if (widget.syncItems.isNotEmpty) ...[
              _SettingsSyncList(items: widget.syncItems),
              const SizedBox(height: 16),
            ],
            _SettingsPanel(child: _buildDataSettings()),
          ],
        ),
        SettingsSection.cache => _buildCacheSettings(),
        SettingsSection.components => _buildComponentSettings(),
        SettingsSection.aiConnection =>
          widget.aiConnectionContent ?? const SizedBox.shrink(),
        SettingsSection.calendarFallback => _buildCalendarFallbackSettings(),
        SettingsSection.about =>
          EcjtuMetrics.phoneLayout(context)
              ? Column(children: [..._aboutLinks(), _buildAboutSummary()])
              : _buildAboutSummary(),
        SettingsSection.openSource =>
          !widget.visible
              ? const SizedBox.shrink()
              : _sheet
              ? const OpenSourceNoticesContent(embedded: true)
              : const OpenSourceNoticesContent(),
      };
      if (section == SettingsSection.openSource) {
        final aboutChild = EcjtuMetrics.phoneLayout(context);
        final metrics = EcjtuMetrics.columnForContext(
          context,
          MediaQuery.sizeOf(context),
        );
        return Padding(
          padding: EdgeInsets.fromLTRB(
            metrics.horizontalPadding,
            _sheet ? 0 : metrics.topPadding,
            metrics.horizontalPadding,
            0,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (!_sheet)
                SizedBox(
                  height: EcjtuMetrics.pageHeaderHeightFor(context),
                  child: EcjtuMetrics.phoneLayout(context)
                      ? _phoneHeading(
                          title,
                          backLabel: aboutChild ? '返回关于' : '返回设置',
                        )
                      : EcjtuSectionTitle(
                          title,
                          action: widget.onSectionBack == null
                              ? null
                              : EcjtuVisibleDirectoryScope(
                                  visible: false,
                                  child: EcjtuBackAction(
                                    label: aboutChild ? '返回关于' : '返回设置',
                                    onPressed: widget.onSectionBack,
                                  ),
                                ),
                        ),
                ),
              if (!_sheet)
                SizedBox(height: EcjtuMetrics.pageHeaderGapFor(context)),
              Expanded(child: body),
            ],
          ),
        );
      }
      return Align(
        alignment: Alignment.topLeft,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1080),
          child: EcjtuPageColumn(
            controller: _sheet ? _sheetScrollFor(section) : null,
            topPadding: _sheet ? MobileSheetViewport.inset : null,
            key: ValueKey('settings-focus-$section'),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (!_sheet)
                  SizedBox(
                    height: EcjtuMetrics.pageHeaderHeightFor(context),
                    child: EcjtuMetrics.phoneLayout(context)
                        ? _phoneHeading(title)
                        : EcjtuSectionTitle(
                            title,
                            action: widget.onSectionBack == null
                                ? null
                                : EcjtuBackAction(
                                    label: '返回设置',
                                    onPressed: widget.onSectionBack,
                                  ),
                          ),
                  ),
                if (!_sheet)
                  SizedBox(height: EcjtuMetrics.pageHeaderGapFor(context)),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 1040),
                  child: _section(
                    section,
                    section == SettingsSection.data ||
                            section == SettingsSection.calendar ||
                            section == SettingsSection.accounts ||
                            section == SettingsSection.profile ||
                            section == SettingsSection.openSource
                        ? body
                        : _SettingsPanel(child: body),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }
    return EcjtuPageColumn(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 840),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (widget.account != null) ...[
              _buildStudentInformation(),
              const SizedBox(height: 14),
            ],
            _SettingsSyncList(items: widget.syncItems),
            _section(
              SettingsSection.calendar,
              _SettingsPanel(child: _buildCalendarSettings()),
            ),
            const SizedBox(height: 14),
            _SettingsPanel(
              child: Column(
                children: [
                  _section(
                    SettingsSection.appearance,
                    _SettingsGroup(
                      title: '显示模式',
                      child: Builder(builder: (_) => _buildDisplaySettings()),
                    ),
                  ),
                  if (widget.onManageAccounts != null ||
                      widget.accountManagement != null)
                    _section(
                      SettingsSection.accounts,
                      _SettingsGroup(
                        title: '账号管理',
                        child: Builder(builder: (_) => _buildAccountSettings()),
                      ),
                    ),
                  _section(
                    SettingsSection.data,
                    _SettingsGroup(
                      title: '数据管理',
                      child: Builder(builder: (_) => _buildDataSettings()),
                    ),
                  ),
                  _section(
                    SettingsSection.cache,
                    _SettingsGroup(
                      title: '缓存管理',
                      child: Builder(builder: (_) => _buildCacheSettings()),
                    ),
                  ),
                  _section(
                    SettingsSection.components,
                    _SettingsGroup(
                      title: '组件管理',
                      child: Builder(builder: (_) => _buildComponentSettings()),
                    ),
                  ),
                  _section(
                    SettingsSection.calendarFallback,
                    _SettingsGroup(
                      title: '日历备用系统',
                      child: Builder(
                        builder: (_) => _buildCalendarFallbackSettings(),
                      ),
                    ),
                  ),
                  if (widget.aiConnectionContent case final content?)
                    _section(
                      SettingsSection.aiConnection,
                      _SettingsGroup(title: 'AI 连接', child: content),
                    ),
                  _section(
                    SettingsSection.about,
                    _SettingsGroup(
                      title: '关于',
                      showBottomBorder: false,
                      child: Builder(builder: (_) => _buildAboutSettings()),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  bool _showField(_SettingsField field) => switch (field) {
    _SettingsField.backToTop => EcjtuMetrics.phoneLayout(context),
    _SettingsField.calendarDays => _selectedCacheCategory == 0,
    _ => true,
  };

  List<Widget> _directoryHeader() => [
    if (widget.account != null) ...[
      _buildStudentInformation(),
      const SizedBox(height: 14),
    ],
    _SettingsPanel(child: _buildCalendarSettings()),
    const SizedBox(height: 20),
  ];

  List<Widget> _directoryRows(String query) {
    final entries = <(SettingsSection, String)>[
      (SettingsSection.data, '数据管理'),
      if (widget.account != null && !_settings.experimentalMultiAccount)
        (SettingsSection.profile, '账号管理'),
      (SettingsSection.calendar, '日历设置'),
      (SettingsSection.appearance, '显示模式'),
      (SettingsSection.cache, '缓存管理'),
      (SettingsSection.components, '组件管理'),
      if (widget.account != null && _settings.experimentalMultiAccount)
        (SettingsSection.accounts, '账号管理'),
      (SettingsSection.about, '关于'),
      if (query.isNotEmpty) ...[
        (SettingsSection.openSource, '开源软件声明'),
        for (final field in _SettingsField.values)
          if (field.section != SettingsSection.components && _showField(field))
            (field.section, field.title),
      ],
    ];
    final visible = <(SettingsSection, String)>[
      for (final entry in entries)
        if (query.isEmpty || entry.$2.toLowerCase().contains(query)) entry,
      if (widget.aiConnectionContent != null &&
          (query.isEmpty || 'ai 连接 mcp skill'.contains(query)))
        (SettingsSection.aiConnection, 'AI 连接'),
    ];
    return <Widget>[
      for (final (index, (section, label)) in visible.indexed)
        _directoryCell(section, label, index + 1 < visible.length),
    ];
  }

  List<Widget> _directoryFooter() => [
    const SizedBox(height: 12),
    if (!_searchSettings)
      Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          child: Text(
            '版本号：${AppEdition.displayVersionLabel}',
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: EcjtuGlass.of(context).muted,
            ),
          ),
        ),
      ),
  ];

  Widget _buildMobileHome(String search) {
    final query = search.trim().toLowerCase();
    final cells = _directoryRows(query);
    final footer = _directoryFooter();
    return EcjtuPageColumn(
      key: ValueKey(_searchSettings),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          EcjtuSearchLayout(
            visible: _searchSettings,
            query: search,
            placeholder: '搜索设置',
            onActiveChanged: (active) => setState(() {
              _searchSettings = active;
            }),
            onQueryChanged: (value) =>
                setState(() => _settingsQuery.value = value),
            focusNode: _settingsSearchFocus,
            heading: SizedBox(
              height: EcjtuMetrics.pageHeaderHeightFor(context),
              child: EcjtuMetrics.phoneLayout(context)
                  ? _phoneHeading('设置', backLabel: '返回', search: _toggleSearch)
                  : EcjtuSectionTitle(
                      '设置',
                      action: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (widget.onSectionBack != null &&
                              EcjtuMetrics.phoneLayout(context))
                            EcjtuVisibleDirectoryScope(
                              visible: false,
                              child: EcjtuBackAction(
                                label: '返回',
                                onPressed: widget.onSectionBack,
                              ),
                            ),
                          EcjtuSearchAction(
                            label: '搜索设置',
                            active: _searchSettings,
                            onPressed: () => setState(() {
                              _searchSettings = !_searchSettings;
                              if (!_searchSettings) {
                                _settingsQuery.value = '';
                                _settingsSearchController.clear();
                              }
                            }),
                          ),
                        ],
                      ),
                    ),
            ),
            field: EcjtuMetrics.phoneLayout(context)
                ? MobileGlassSearch(
                    placeholder: '搜索设置',
                    controller: _settingsSearchController,
                    focusNode: _settingsSearchFocus,
                    onChanged: (value) =>
                        setState(() => _settingsQuery.value = value),
                  )
                : SizedBox(
                    height: 44,
                    child: EcjtuTextField(
                      controller: _settingsSearchController,
                      focusNode: _settingsSearchFocus,
                      textInputAction: TextInputAction.search,
                      decoration: const InputDecoration(
                        hintText: '搜索设置',
                        prefixIcon: Icon(Icons.search_rounded),
                      ),
                      onChanged: (value) =>
                          setState(() => _settingsQuery.value = value),
                    ),
                  ),
          ),
          SizedBox(height: EcjtuMetrics.pageHeaderGapFor(context)),
          if (!_searchSettings && query.isEmpty) ..._directoryHeader(),
          ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: Column(children: cells),
          ),
          ...footer,
        ],
      ),
    );
  }

  EcjtuMobileCell _directoryCell(
    SettingsSection section,
    String label,
    bool showBottomBorder,
  ) => _directoryCells.putIfAbsent(
    (section, label, showBottomBorder),
    () => EcjtuMobileCell(
      label: label,
      onTap: () {
        if (!mounted || !widget.mobileHome) return;
        _changeSection(() => widget.onSelectSection?.call(section));
      },
      showBottomBorder: showBottomBorder,
    ),
  );

  Widget _section(SettingsSection section, Widget child) => KeyedSubtree(
    key: _sectionKeys.putIfAbsent(section, GlobalKey.new),
    child: child,
  );

  Widget _buildStudentInformation() {
    final account = widget.account!;
    final scores = widget.scoreSnapshot;
    final className = account.className.isNotEmpty
        ? account.className
        : scores.className;
    final enrollmentStatus = account.enrollmentStatus.isNotEmpty
        ? account.enrollmentStatus
        : scores.enrollmentStatus;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final strong = EcjtuColors.textFrom(
      context,
      dark ? EcjtuColors.darkTextPrimary : EcjtuColors.smartWorkStrongText,
    );
    final muted = EcjtuColors.mutedFor(context);
    final compact =
        EcjtuMetrics.phoneLayout(context) ||
        EcjtuMetrics.isCompact(MediaQuery.sizeOf(context));
    return Container(
      key: const ValueKey('student-information'),
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: dark ? EcjtuColors.surfaceFor(context) : const Color(0xFFF3F9FD),
        border: Border.all(
          color: dark
              ? EcjtuColors.borderFor(context)
              : const Color(0xFFB9D8ED),
        ),
        borderRadius: BorderRadius.circular(_sheet ? 18 : 8),
      ),
      child: Row(
        children: [
          if (EcjtuMetrics.phoneLayout(context)) ...[
            LocalStudentAvatar(account, edit: true),
            const SizedBox(width: 12),
          ],
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  account.studentName,
                  style: TextStyle(
                    fontSize: compact ? 15 : 18,
                    fontWeight: FontWeight.w700,
                    color: strong,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  className.isEmpty ? '—' : className,
                  style: TextStyle(fontSize: compact ? 13 : 15, color: muted),
                ),
                const SizedBox(height: 4),
                Text(
                  account.studentId,
                  style: TextStyle(fontSize: compact ? 13 : 15, color: muted),
                ),
              ],
            ),
          ),
          SizedBox(width: compact ? 12 : 16),
          ConstrainedBox(
            constraints: BoxConstraints(maxWidth: compact ? 82 : 260),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  '学籍状态',
                  style: TextStyle(fontSize: compact ? 12 : 14, color: muted),
                ),
                const SizedBox(height: 4),
                Text(
                  enrollmentStatus.isEmpty ? '—' : enrollmentStatus,
                  textAlign: TextAlign.right,
                  style: TextStyle(
                    fontSize: compact ? 14 : 16,
                    fontWeight: FontWeight.w700,
                    color: strong,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // Only for controls whose callbacks read the live page state. The row's
  // own inherited dependencies still handle font, width and theme changes.
  SettingsRow _controlRow<T>(
    _SettingsField field,
    T value, {
    required Widget Function(T) trailing,
    String? detail,
    bool nested = true,
    bool showBottomBorder = true,
    double? minHeight,
  }) {
    final title = field.title;
    final inputs = (value, title, detail, nested, showBottomBorder, minHeight);
    final cached = _controlRows[field];
    if (cached != null && cached.$1 == inputs) return cached.$2;
    final row = SettingsRow(
      title: title,
      detail: detail,
      nested: nested,
      showBottomBorder: showBottomBorder,
      minHeight: minHeight,
      trailing: trailing(value),
    );
    _controlRows[field] = (inputs, row);
    return row;
  }

  SettingsRow _switchRow(
    _SettingsField field,
    bool value, {
    required ValueChanged<bool> onChanged,
    String? detail,
    bool nested = true,
    bool showBottomBorder = true,
  }) => _controlRow(
    field,
    value,
    detail: detail,
    nested: nested,
    showBottomBorder: showBottomBorder,
    trailing: (current) => SettingsSwitch(value: current, onChanged: onChanged),
  );

  Widget _buildCalendarSettings() {
    return Column(
      children: [
        _controlRow(
          _SettingsField.calendar,
          _settings.calendarSource,
          nested: false,
          showBottomBorder: false,
          detail: '打开后显示日历，课程安排按所选来源读取',
          minHeight: 76,
          trailing: (current) => _SettingsSegmented<CalendarSource>(
            value: current,
            selectionStyle: _SettingsSegmentSelection.raised,
            options: [
              for (final source in CalendarSource.values)
                _SettingsOption(source, source.displayName),
            ],
            optimistic: widget.onCalendarSourceChanged == null,
            onChanged: (value) => unawaited(_selectCalendarSource(value)),
          ),
        ),
      ],
    );
  }

  Future<void> _selectDisplayFont() async {
    final account = widget.account?.studentId;
    final presets = AppFontFamilyDetails.presets;
    final selected = await showDisplayFontPicker(
      context: context,
      current: _settings.currentDisplayFont,
      presets: presets,
    );
    if (!mounted ||
        account != widget.account?.studentId ||
        selected == null ||
        selected == _settings.currentDisplayFont) {
      return;
    }
    _update(
      presets.contains(selected)
          ? _settings.copyWith(
              fontFamily: AppFontFamilyDetails.fromStorage(
                selected.storageValue,
              ),
            )
          : _settings.copyWith(displayFont: selected),
    );
  }

  Column _buildDisplaySettings() {
    final mobile = EcjtuMetrics.phoneLayout(context);
    return Column(
      children: [
        _controlRow(
          _SettingsField.themeMode,
          _settings.themeMode,
          trailing: (current) => _SettingsSegmented<AppThemeMode>(
            value: current,
            options: [
              for (final mode in AppThemeMode.values)
                _SettingsOption(mode, mode.displayName),
            ],
            onChanged: (value) => _update(_settings.copyWith(themeMode: value)),
          ),
        ),
        _controlRow(
          _SettingsField.colorStyle,
          _settings.desktopColorStyle,
          trailing: (current) => _SettingsSegmented<DesktopColorStyle>(
            value: current,
            options: [
              for (final style in DesktopColorStyle.values)
                _SettingsOption(style, style.displayName),
            ],
            onChanged: (value) =>
                _update(_settings.copyWith(desktopColorStyle: value)),
          ),
        ),
        _controlRow(
          _SettingsField.fontFamily,
          _settings.currentDisplayFont,
          trailing: (current) => SizedBox(
            width: mobile ? 150 : 180,
            child: EcjtuDialogAction(
              label: current.label,
              minimumSize: Size(0, mobile ? 44 : 40),
              content: Text(
                current.label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              onPressed: _selectDisplayFont,
            ),
          ),
        ),
        _controlRow(
          _SettingsField.fontSize,
          _settings.fullPageFontScale,
          detail: '调整不同页面的文字大小',
          trailing: (current) => _FontScaleControls(
            fullPage: current,
            onFullPageChanged: (value) =>
                _update(_settings.copyWith(fullPageFontScale: value)),
          ),
        ),
        _switchRow(
          _SettingsField.headerAccount,
          mobile
              ? _settings.showMobileHeaderAccount
              : _settings.showDesktopHeaderAccount,
          nested: false,
          showBottomBorder: mobile,
          onChanged: (value) => _update(
            mobile
                ? _settings.copyWith(showMobileHeaderAccount: value)
                : _settings.copyWith(showDesktopHeaderAccount: value),
          ),
        ),
        if (_showField(_SettingsField.backToTop))
          _switchRow(
            _SettingsField.backToTop,
            _settings.showBackToTop,
            nested: false,
            showBottomBorder: false,
            onChanged: (value) =>
                _update(_settings.copyWith(showBackToTop: value)),
          ),
      ],
    );
  }

  Widget _buildAccountSettings() {
    final manage = widget.onManageAccounts;
    if (manage == null && widget.accountManagement != null) {
      return widget.accountManagement!;
    }
    return Column(
      children: [
        if (manage != null)
          _SettingsActionRow(
            title: _settings.experimentalMultiAccount ? '管理所有账户' : '管理账户',
            onTap: widget.onManageAccounts,
            showChevron: true,
            showBottomBorder: false,
          ),
      ],
    );
  }

  Widget _buildCacheSettings() {
    final labels = const [
      '日历',
      '智慧学工',
      '移动应用',
      '教务工具',
      '课程安排',
      '考试安排',
      '实验安排',
      '成绩',
      '培养方案',
      '通知',
    ];
    final features = const [
      '',
      '',
      '',
      '',
      'schedule',
      'exams',
      'experiments',
      'scores',
      'curriculum',
      'notices',
    ];
    final feature = features[_selectedCacheCategory];
    // Older preferences inherit their values from these two categories.
    // Capture only the untouched siblings when changing the parent value.
    Iterable<String> inherited(int category) =>
        category == 1 ? const ['notices'] : features.getRange(4, 9);
    final minutes = switch (_selectedCacheCategory) {
      1 => _settings.smartWorkCacheMinutes,
      2 => _settings.mobileAppsCacheMinutes,
      3 => _settings.academicCacheMinutes,
      9 => _settings.noticeCacheMinutes,
      >= 4 => _settings.cacheMinutesFor(feature),
      _ => _settings.calendarCacheMinutes,
    };
    final persistent = switch (_selectedCacheCategory) {
      1 => _settings.smartWorkCachePersistent,
      2 => _settings.mobileAppsCachePersistent,
      3 => _settings.academicCachePersistent,
      9 => _settings.noticeCachePersistent,
      >= 4 => _settings.cachePersistentFor(feature),
      _ => _settings.calendarCachePersistent,
    };
    return Column(
      children: [
        _controlRow(
          _SettingsField.category,
          _selectedCacheCategory,
          trailing: (current) => SizedBox(
            width: 150,
            child: EcjtuSelectBox<int>(
              compactMenu: true,
              value: current,
              items: List.generate(labels.length, (index) => index),
              labelBuilder: (value) => labels[value],
              onChanged: (value) =>
                  setState(() => _selectedCacheCategory = value),
            ),
          ),
        ),
        _controlRow(
          _SettingsField.duration,
          (category: _selectedCacheCategory, minutes: minutes),
          detail: '在这段时间内优先使用已缓存的数据',
          trailing: (current) => _CacheDurationControl(
            value: current.minutes,
            onChanged: (value) => _update(switch (_selectedCacheCategory) {
              1 || 3 => _settings.copyWith(
                smartWorkCacheMinutes: _selectedCacheCategory == 1
                    ? value
                    : null,
                academicCacheMinutes: _selectedCacheCategory == 3
                    ? value
                    : null,
                academicFeatureCacheMinutes: {
                  for (final name in inherited(_selectedCacheCategory))
                    name: _settings.cacheMinutesFor(name),
                  ..._settings.academicFeatureCacheMinutes,
                },
              ),
              2 => _settings.copyWith(mobileAppsCacheMinutes: value),
              >= 4 => _settings.copyWith(
                academicFeatureCacheMinutes: {
                  ..._settings.academicFeatureCacheMinutes,
                  feature: value,
                },
              ),
              _ => _settings.copyWith(calendarCacheMinutes: value),
            }),
          ),
        ),
        if (_showField(_SettingsField.calendarDays))
          _controlRow(
            _SettingsField.calendarDays,
            _settings.calendarCacheDays,
            trailing: (current) => SizedBox(
              width: 160,
              child: EcjtuSelectBox<int>(
                compactMenu: true,
                value: current,
                items: {0, 1, 3, 5, 7, 14, 30, 60, 90, current}.toList()
                  ..sort(),
                labelBuilder: (value) => value == 0 ? '仅今天' : '前后各 $value 天',
                onChanged: (value) =>
                    _update(_settings.copyWith(calendarCacheDays: value)),
              ),
            ),
          ),
        _controlRow(
          _SettingsField.persistent,
          (
            category: _selectedCacheCategory,
            enabled: minutes > 0,
            persistent: persistent,
          ),
          showBottomBorder: false,
          detail: '开启后，重启应用仍可使用有效期内的缓存',
          trailing: (current) => SettingsSwitch(
            value: current.persistent && current.enabled,
            onChanged: current.enabled
                ? (value) => _update(switch (_selectedCacheCategory) {
                    1 || 3 => _settings.copyWith(
                      smartWorkCachePersistent: _selectedCacheCategory == 1
                          ? value
                          : null,
                      academicCachePersistent: _selectedCacheCategory == 3
                          ? value
                          : null,
                      academicFeatureCachePersistent: {
                        for (final name in inherited(_selectedCacheCategory))
                          name: _settings.cachePersistentFor(name),
                        ..._settings.academicFeatureCachePersistent,
                      },
                    ),
                    2 => _settings.copyWith(mobileAppsCachePersistent: value),
                    >= 4 => _settings.copyWith(
                      academicFeatureCachePersistent: {
                        ..._settings.academicFeatureCachePersistent,
                        feature: value,
                      },
                    ),
                    _ => _settings.copyWith(calendarCachePersistent: value),
                  })
                : null,
          ),
        ),
      ],
    );
  }

  Column _buildDataSettings() {
    return Column(
      children: [
        _switchRow(
          _SettingsField.academicRefresh,
          _settings.autoRefresh,
          detail: '切换账户时自动读取教务数据',
          onChanged: _changeAutoRefresh,
        ),
        _switchRow(
          _SettingsField.studentRefresh,
          _settings.autoSmartWorkRefresh,
          detail: '切换账户时自动读取学工数据',
          onChanged: (value) =>
              _update(_settings.copyWith(autoSmartWorkRefresh: value)),
        ),
        _switchRow(
          _SettingsField.syncControls,
          _settings.showDataSyncControls,
          detail: '在标题栏显示获取时间和刷新按钮',
          onChanged: (value) =>
              _update(_settings.copyWith(showDataSyncControls: value)),
        ),
        if (EcjtuGlass.of(context).mobile && widget.account != null)
          _RecentUsageSettings(
            key: ValueKey(widget.account!.studentId),
            account: widget.account!.studentId,
          ),
        if (widget.onRefreshHistoricalData != null)
          _SettingsActionRow(
            title: '重新获取全部数据',
            onTap: _actionInProgress ? null : _confirmRefreshHistoricalData,
          ),
        if (widget.onExportScores != null)
          _SettingsActionRow(
            title: '导出成绩',
            trailingText: 'CSV',
            onTap: _actionInProgress ? null : _exportScores,
          ),
        if (widget.onExportDiary case final backup?)
          _SettingsActionRow(
            title: '备份日记',
            trailingText: '导出',
            onTap: _actionInProgress ? null : () => _runAction(backup),
          ),
        if (widget.onImportDiary case final restore?)
          _SettingsActionRow(
            title: '恢复日记',
            trailingText: '导入',
            onTap: _actionInProgress ? null : () => _runAction(restore),
          ),
        if (widget.onClearCache != null)
          _SettingsActionRow(
            title: '清除缓存',
            onTap: _actionInProgress ? null : _clearCache,
            showBottomBorder: false,
          ),
      ],
    );
  }

  Future<void> _confirmRefreshHistoricalData() async {
    final refresh = widget.onRefreshHistoricalData;
    if (refresh == null) return;
    final confirmed = await showEcjtuDialog<bool>(
      context: context,
      builder: (dialogContext) => EcjtuDialog(
        title: const Text('重新获取全部数据'),
        content: const Text('将重新读取当前账户的本地数据。'),
        actions: [
          EcjtuDialogAction(
            label: '取消',
            onPressed: () => Navigator.pop(dialogContext),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('确定'),
          ),
        ],
      ),
    );
    if (!mounted || confirmed != true) return;
    await _runAction(() async {
      await refresh();
      return '数据已刷新';
    });
  }

  void _changeAutoRefresh(bool value) {
    _update(
      _settings.copyWith(
        autoRefresh: value,
        offlineModeAutoRefreshMigrated: true,
      ),
    );
  }

  Column _buildComponentSettings() {
    final platform = Theme.of(context).platform;
    final mobile =
        platform == TargetPlatform.iOS || platform == TargetPlatform.android;
    return Column(
      children: [
        if (platform == TargetPlatform.iOS) ...[
          _controlRow(
            _SettingsField.selects,
            _settings.iosNativeSelects,
            trailing: (current) => _SettingsSegmented<bool>(
              value: current,
              options: const [
                _SettingsOption(false, '软件自带'),
                _SettingsOption(true, '系统'),
              ],
              onChanged: (value) =>
                  _update(_settings.copyWith(iosNativeSelects: value)),
            ),
          ),
          _controlRow(
            _SettingsField.search,
            _settings.iosNativeSearch ?? EcjtuTextField.usesSystemSearch,
            trailing: (current) => _SettingsSegmented<bool>(
              value: current,
              options: const [
                _SettingsOption(false, '软件自带'),
                _SettingsOption(true, '系统'),
              ],
              onChanged: (value) =>
                  _update(_settings.copyWith(iosNativeSearch: value)),
            ),
          ),
        ],
        if (mobile) ...[
          _switchRow(
            _SettingsField.slide,
            _settings.iosPageSlideAnimation,
            onChanged: (value) =>
                _update(_settings.copyWith(iosPageSlideAnimation: value)),
          ),
          _switchRow(
            _SettingsField.swipeBack,
            _settings.iosSwipeBack,
            onChanged: (value) =>
                _update(_settings.copyWith(iosSwipeBack: value)),
          ),
        ],
        _SettingsGroup(
          title: communicationBetaTitle,
          child: MobileMessageSettingsContent(
            settings: _settings,
            onChanged: _update,
          ),
        ),
        if (_settings.hideMessagesEntry)
          SettingsRow(
            title: '通讯入口',
            detail: '在标题栏显示通讯入口',
            nested: true,
            trailing: SettingsSwitch(
              value: false,
              onChanged: (value) =>
                  _update(_settings.copyWith(hideMessagesEntry: !value)),
            ),
          ),
        if (platform == TargetPlatform.windows)
          SettingsRow(
            title: '关闭窗口时',
            detail: '选择最小化到托盘或退出应用',
            nested: true,
            trailing: EcjtuDialogAction(
              onPressed: () => WindowsClose.choose(settings: true),
              label: '更改',
            ),
          ),
        _controlRow(
          _SettingsField.schedule,
          _settings.showAllScheduleViews,
          trailing: (current) => _SettingsSegmented<bool>(
            value: current,
            options: [
              const _SettingsOption(true, '全部显示'),
              _SettingsOption(
                false,
                platform == TargetPlatform.android ||
                        (platform == TargetPlatform.iOS &&
                            !IosPlatform.info.isPad)
                    ? '日程表'
                    : '窗口适应',
              ),
            ],
            onChanged: (value) =>
                _update(_settings.copyWith(showAllScheduleViews: value)),
          ),
        ),
        _switchRow(
          _SettingsField.noticePreview,
          _settings.showNoticePreview,
          detail: '在日历页面下方显示最新通知预览',
          onChanged: (value) =>
              _update(_settings.copyWith(showNoticePreview: value)),
        ),
        _controlRow(
          _SettingsField.noticeMode,
          _settings.noticePageMode,
          showBottomBorder: false,
          detail: '选择通知列表的加载方式',
          trailing: (current) => _SettingsSegmented<NoticePageMode>(
            value: current,
            options: [
              for (final mode in NoticePageMode.values)
                _SettingsOption(mode, mode.displayName),
            ],
            onChanged: (value) =>
                _update(_settings.copyWith(noticePageMode: value)),
          ),
        ),
      ],
    );
  }

  Widget _buildCalendarFallbackSettings() {
    final terms = _termOptions;
    final selectedTerm = terms.contains(_settings.manualSemester)
        ? _settings.manualSemester
        : terms.first;
    return Column(
      children: [
        SettingsRow(
          title: _SettingsField.manualWeek.title,
          showBottomBorder: _settings.manualCalendarFallback,
          detail: '启用后按所选教学周显示已保存的课程表与考试',
          nested: true,
          trailing: SettingsSwitch(
            value: _settings.manualCalendarFallback,
            onChanged: (value) => _update(
              _settings.copyWith(
                manualCalendarFallback: value,
                localExamFallback: value,
                manualSemester: value && _settings.manualSemester.isEmpty
                    ? selectedTerm
                    : null,
              ),
            ),
          ),
        ),
        if (_settings.manualCalendarFallback)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
            child: _ManualWeekControls(
              semester: selectedTerm,
              week: _settings.manualWeek,
              weekDay: _settings.manualWeekDay,
              terms: terms,
              onSemesterChanged: (value) =>
                  _update(_settings.copyWith(manualSemester: value)),
              onWeekChanged: (value) =>
                  _update(_settings.copyWith(manualWeek: value)),
              onWeekDayChanged: (value) =>
                  _update(_settings.copyWith(manualWeekDay: value)),
              onSave: () => _showMessage('日历设置已保存'),
            ),
          ),
      ],
    );
  }

  Widget _buildAboutSettings() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 16),
      child: Column(
        spacing: 8,
        children: [
          _AboutSettingsActionRow(
            title: '关于${AppEdition.displayName}',
            showChevron: true,
            onTap: _showAbout,
          ),
          _AboutSettingsActionRow(
            title: '开源软件声明',
            showChevron: true,
            onTap: _showOpenSourceNotices,
          ),
          if (widget.onClearCache != null)
            _AboutSettingsActionRow(
              title: '清除缓存',
              showChevron: true,
              onTap: _actionInProgress ? null : _clearCache,
            ),
          _AboutSettingsActionRow(
            title: '版本号',
            trailingText: AppEdition.displayVersionLabel,
          ),
        ],
      ),
    );
  }

  List<Widget> _aboutLinks() => [
    EcjtuMobileCell(
      label: '开源软件声明',
      showBottomBorder: true,
      onTap: () {
        if (mounted && widget.focusSection == SettingsSection.about) {
          _changeSection(_showOpenSourceNotices);
        }
      },
    ),
  ];

  Widget _buildAboutSummary() => Padding(
    padding: const EdgeInsets.all(16),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [const _AboutContent()],
    ),
  );
  List<String> get _termOptions {
    final terms = widget.scoreSnapshot.terms;
    if (terms.isNotEmpty) {
      return [
        ...terms,
        if (_settings.manualSemester.isNotEmpty &&
            !terms.contains(_settings.manualSemester))
          _settings.manualSemester,
      ];
    }
    final now = DateTime.now();
    final current = now.month >= 9
        ? '${now.year}.1'
        : now.month >= 2
        ? '${now.year}.2'
        : '${now.year - 1}.1';
    final year = int.tryParse(current.substring(0, 4)) ?? now.year;
    final previous = current.endsWith('.1') ? '$year.2' : '${year - 1}.1';
    return [current, previous];
  }

  void _update(AppSettings settings) {
    setState(() => _settings = settings);
    final account = widget.account?.studentId;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted &&
          identical(_settings, settings) &&
          account == widget.account?.studentId) {
        widget.onSettingsChanged(settings);
      }
    });
  }

  Future<void> _selectCalendarSource(CalendarSource source) async {
    if (_actionInProgress || source == _settings.calendarSource) return;
    final account = widget.account?.studentId;
    final callback = widget.onCalendarSourceChanged;
    if (callback == null) {
      _update(
        _settings.copyWith(
          calendarSource: source,
          calendarSourceExplicit: true,
          calendarSourceMigrated: true,
        ),
      );
      return;
    }
    setState(() => _actionInProgress = true);
    try {
      final resolved = await callback(source);
      if (!mounted || resolved == null || widget.account?.studentId != account) {
        return;
      }
      _update(
        _settings.copyWith(
          calendarSource: resolved,
          calendarSourceExplicit: resolved == source,
          calendarSourceMigrated: true,
        ),
      );
    } catch (_) {
      if (mounted) _showMessage('日历来源切换失败');
    } finally {
      if (mounted) setState(() => _actionInProgress = false);
    }
  }

  Future<void> _exportScores() async {
    final callback = widget.onExportScores;
    if (callback == null) return;
    await _runAction(() async {
      final csv = await callback();
      if (csv == null || csv.isEmpty) return '暂无可导出的成绩';
      final path = await saveNativeDocument(
        Uint8List.fromList(utf8.encode(csv)),
        'huazhu-scores.csv',
        mimeType: 'text/csv',
      );
      if (path == null) return '';
      return '成绩已导出';
    });
  }

  Future<void> _clearCache() async {
    final callback = widget.onClearCache;
    if (callback == null) return;
    final confirmed = await showEcjtuDialog<bool>(
      context: context,
      builder: (context) => EcjtuDialog(
        title: const Text('清除缓存'),
        content: const Text('将清除本机页面缓存，保留账户设置和日记。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('清除'),
          ),
        ],
      ),
    );
    if (!mounted || confirmed != true) return;
    await _runAction(() async {
      final count = await callback();
      return count == 0 ? '没有可清除的缓存' : '已清除 $count 项缓存';
    });
  }

  Future<void> _runAction(Future<String> Function() action) async {
    if (_actionInProgress) return;
    setState(() => _actionInProgress = true);
    try {
      final message = await action();
      if (mounted && message.isNotEmpty) _showMessage(message);
    } catch (_) {
      if (mounted) _showMessage('操作失败，请稍后再试。');
    } finally {
      if (mounted) setState(() => _actionInProgress = false);
    }
  }

  Future<void> _showAbout() async {
    await _showSettingsDialog<void>(builder: (_) => const _AboutDialog());
  }

  Future<void> _showOpenSourceNotices() {
    if (widget.onSelectSection case final select?) {
      select(SettingsSection.openSource);
      return Future.value();
    }
    final size = MediaQuery.sizeOf(context);
    return _showSettingsDialog<void>(
      builder: (context) => EcjtuDialog(
        title: const Text('开源软件声明'),
        scrollContent: false,
        maxWidth: 840,
        content: SizedBox(
          height: (size.height - 180).clamp(320.0, 680.0),
          child: const OpenSourceNoticesContent(),
        ),
        actions: [
          EcjtuDialogAction(
            onPressed: () => Navigator.of(context).pop(),
            label: '知道了',
          ),
        ],
      ),
    );
  }

  Future<T?> _showSettingsDialog<T>({required WidgetBuilder builder}) {
    return showEcjtuDialog<T>(context: context, builder: builder);
  }

  void _showMessage(String message) {
    showEcjtuFeedback(context, message);
  }
}

BoxDecoration _settingsFrame(
  BuildContext context, {
  required Color color,
  required double radius,
  Color? outline,
}) {
  if (outline == null) {
    return EcjtuFlatRectangle(color: color, radius: radius);
  }
  return BoxDecoration(
    color: color,
    border: Border.all(color: outline),
    borderRadius: BorderRadius.circular(radius),
  );
}

class _SettingsSyncList extends StatefulWidget {
  const _SettingsSyncList({required this.items});

  final List<SettingsSyncItem> items;

  @override
  State<_SettingsSyncList> createState() => _SettingsSyncListState();
}

class _SettingsSyncListState extends State<_SettingsSyncList> {
  Widget? _table;

  @override
  void didUpdateWidget(_SettingsSyncList oldWidget) {
    super.didUpdateWidget(oldWidget);
    final previous = oldWidget.items;
    final items = widget.items;
    if (identical(previous, items)) return;
    if (previous.length != items.length) {
      _table = null;
      return;
    }
    for (var i = 0; i < items.length; i++) {
      final a = previous[i];
      final b = items[i];
      if (a.label != b.label ||
          a.state != b.state ||
          a.syncedAt != b.syncedAt ||
          (a.onPressed == null) != (b.onPressed == null)) {
        _table = null;
        return;
      }
    }
  }

  @override
  Widget build(BuildContext context) =>
      _table ??= Builder(builder: _buildTable);

  Widget _buildTable(BuildContext context) {
    final items = widget.items;
    if (items.isEmpty) return const SizedBox.shrink();
    final border = EcjtuColors.borderFor(context);
    final surface = EcjtuColors.surfaceFor(context);
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 24),
      clipBehavior: Clip.antiAlias,
      decoration: _settingsFrame(
        context,
        color: surface,
        outline: border,
        radius: 7,
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final compact = EcjtuMetrics.isCompact(MediaQuery.sizeOf(context));
          final columns = (
            compact: compact,
            status: compact ? constraints.maxWidth * .27 : 110.0,
            time: compact ? constraints.maxWidth * .33 : 130.0,
          );
          final table = Column(
            children: [
              _SettingsSyncHeader(columns),
              for (final (index, item) in items.indexed)
                _SettingsSyncRow(
                  item,
                  columns,
                  showBottomBorder: index + 1 < items.length,
                  onTap: item.onPressed == null
                      ? null
                      : () => widget.items[index].onPressed?.call(),
                ),
            ],
          );
          if (!items.any((item) => item.onPressed != null)) return table;
          return Material(color: Colors.transparent, child: table);
        },
      ),
    );
  }
}

typedef _SyncColumns = ({bool compact, double status, double time});

class _SettingsSyncHeader extends StatelessWidget {
  const _SettingsSyncHeader(this.columns);
  final _SyncColumns columns;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final compact = columns.compact;
    final headerColor = EcjtuColors.mutedFor(context);
    final desktop = !EcjtuMetrics.phoneLayout(context);
    final headerFontSize = desktop
        ? EcjtuDesktopType.description
        : compact
        ? 12.0
        : 15.0;
    return _SettingsSyncGrid(
      columns: columns,
      padding: const EdgeInsets.symmetric(horizontal: 16),
      minHeight: desktop
          ? 34
          : compact
          ? 38
          : 42,
      background:
          EcjtuControlPalette.maybeOf(context)?.subtle ??
          (dark ? const Color(0x0B61ADFF) : const Color(0x080475CC)),
      children: [
        Text(
          '数据项目',
          style: TextStyle(
            color: headerColor,
            fontSize: headerFontSize,
            fontWeight: FontWeight.w600,
          ),
        ),
        Text(
          '同步状态',
          textAlign: TextAlign.center,
          style: TextStyle(
            color: headerColor,
            fontSize: headerFontSize,
            fontWeight: FontWeight.w600,
          ),
        ),
        Text(
          '同步时间',
          textAlign: TextAlign.center,
          style: TextStyle(
            color: headerColor,
            fontSize: headerFontSize,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );
  }
}

class _SettingsSyncRow extends StatelessWidget {
  const _SettingsSyncRow(
    this.item,
    this.columns, {
    required this.showBottomBorder,
    required this.onTap,
  });

  final bool showBottomBorder;
  final VoidCallback? onTap;
  final _SyncColumns columns;
  final SettingsSyncItem item;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final compact = columns.compact;
    final size = MediaQuery.sizeOf(context);
    final ink = EcjtuColors.textFor(context);
    final muted = EcjtuColors.mutedFor(context);
    final stateColor = switch (item.state) {
      SettingsSyncState.success =>
        dark ? const Color(0xFF65D6A3) : const Color(0xFF067647),
      SettingsSyncState.pending =>
        dark ? const Color(0xFFF3C969) : const Color(0xFFB7791F),
      SettingsSyncState.partial =>
        dark ? const Color(0xFFF3C969) : const Color(0xFFB7791F),
      SettingsSyncState.error =>
        dark ? const Color(0xFFFF9B91) : const Color(0xFFB42318),
      SettingsSyncState.idle => muted,
    };
    final desktop = !EcjtuMetrics.phoneLayout(context);
    return _SettingsSyncGrid(
      columns: columns,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      minHeight: desktop
          ? 48
          : compact
          ? 54
          : 58,
      showBottomBorder: showBottomBorder,
      onTap: onTap,
      children: [
        Text(
          item.label,
          softWrap: true,
          style: TextStyle(
            color: ink,
            fontSize: EcjtuMetrics.fontLabelFor(size),
            fontWeight: FontWeight.w600,
          ),
        ),
        Text(
          _syncStateLabel(item.state),
          textAlign: TextAlign.center,
          softWrap: true,
          style: TextStyle(
            color: stateColor,
            fontSize: desktop
                ? EcjtuDesktopType.description
                : compact
                ? 12
                : 15,
            fontWeight: FontWeight.w600,
          ),
        ),
        Text(
          _syncTimeLabel(item.syncedAt),
          textAlign: TextAlign.center,
          softWrap: true,
          style: TextStyle(
            color: muted,
            fontSize: desktop
                ? EcjtuDesktopType.description
                : compact
                ? 11
                : 14,
          ),
        ),
      ],
    );
  }

  String _syncStateLabel(SettingsSyncState state) => switch (state) {
    SettingsSyncState.success => '已同步',
    SettingsSyncState.pending => '同步中',
    SettingsSyncState.partial => '部分',
    SettingsSyncState.error => '失败',
    SettingsSyncState.idle => '未同步',
  };

  String _syncTimeLabel(DateTime? value) {
    if (value == null) return '未同步';
    final local = value.toLocal();
    final month = local.month.toString().padLeft(2, '0');
    final day = local.day.toString().padLeft(2, '0');
    final hour = local.hour.toString().padLeft(2, '0');
    final minute = local.minute.toString().padLeft(2, '0');
    return '${local.year}.$month.$day $hour:$minute';
  }
}

class _SettingsSyncGrid extends StatelessWidget {
  const _SettingsSyncGrid({
    required this.columns,
    required this.padding,
    required this.minHeight,
    required this.children,
    this.background,
    this.showBottomBorder = true,
    this.onTap,
  });

  final _SyncColumns columns;
  final EdgeInsets padding;
  final double minHeight;
  final Color? background;
  final bool showBottomBorder;
  final List<Widget> children;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final row = ConstrainedBox(
      constraints: BoxConstraints(minHeight: minHeight),
      child: Padding(
        padding: padding,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Expanded(child: children[0]),
            SizedBox(width: columns.status, child: children[1]),
            SizedBox(width: columns.time, child: children[2]),
          ],
        ),
      ),
    );
    final content = Container(
      decoration: BoxDecoration(
        color: background,
        border: SettingsRow.separator(
          EcjtuColors.borderFor(context),
          visible: showBottomBorder,
        ),
      ),
      child: row,
    );
    if (onTap == null) return content;
    return InkWell(onTap: onTap, child: content);
  }
}

class _SheetSettingsList extends StatelessWidget {
  const _SheetSettingsList({
    super.key,
    required this.controller,
    this.rows = const [],
    this.before,
    this.directory,
  });

  final ScrollController controller;
  final List<Widget> rows;
  final Widget? before, directory;

  static Widget _rows(
    List<Widget> rows, {
    int start = 0,
    int? end,
    Widget? footer,
  }) {
    const radius = Radius.circular(18);
    Widget item(int index) {
      final row = rows[index];
      Widget child = row is SettingsRow ? row : RepaintBoundary(child: row);
      if (index == 0 || index == rows.length - 1) {
        child = ClipRRect(
          clipBehavior: Clip.antiAlias,
          borderRadius: BorderRadius.vertical(
            top: index == 0 ? radius : Radius.zero,
            bottom: index == rows.length - 1 ? radius : Radius.zero,
          ),
          child: child,
        );
      }
      return KeepAlive(keepAlive: true, child: child);
    }

    final count = (end ?? rows.length) - start;
    return SliverList.builder(
      addAutomaticKeepAlives: false,
      addRepaintBoundaries: false,
      addSemanticIndexes: false,
      itemCount: count + (footer == null ? 0 : 1),
      itemBuilder: (_, index) => index < count
          ? item(start + index)
          : KeepAlive(keepAlive: true, child: footer!),
    );
  }

  Widget _group(BuildContext context) {
    // PersonalSpace reconciles account history on entry, even below the fold.
    final recent = rows.indexWhere((row) => row is _RecentUsageSettings);
    final list = recent < 0
        ? _rows(rows)
        : SliverMainAxisGroup(
            slivers: [
              _rows(rows, end: recent),
              SliverToBoxAdapter(child: rows[recent]),
              _rows(rows, start: recent + 1),
            ],
          );
    return DecoratedSliver(
      decoration: EcjtuFlatRectangle(
        color: EcjtuColors.surfaceFor(context),
        radius: 18,
      ),
      sliver: list,
    );
  }

  @override
  Widget build(BuildContext context) {
    final metrics = EcjtuMetrics.columnForContext(
      context,
      MediaQuery.sizeOf(context),
    );
    final viewport = EcjtuPageSlivers(
      controller: controller,
      contentFrameMaxWidth: directory == null ? 1040 : double.infinity,
      scrollCacheExtent: const ScrollCacheExtent.pixels(72),
      slivers: [
        SliverToBoxAdapter(
          child: Padding(
            padding: EdgeInsets.only(
              top: MobileSheetViewport.inset - metrics.topPadding,
            ),
            child: before == null ? null : RepaintBoundary(child: before),
          ),
        ),
        if (directory != null)
          directory!
        else if (rows.isNotEmpty)
          _group(context),
      ],
    );
    if (directory != null) return viewport;
    return Align(
      alignment: Alignment.topLeft,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 1080),
        child: viewport,
      ),
    );
  }
}

class _SettingsPanel extends StatelessWidget {
  const _SettingsPanel({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final sheet = CupertinoSheetRoute.hasParentSheet(context);
    return Container(
      width: double.infinity,
      clipBehavior: Clip.antiAlias,
      decoration: _settingsFrame(
        context,
        color: EcjtuColors.surfaceFor(context),
        outline: sheet ? null : EcjtuColors.borderFor(context),
        radius: sheet ? 18 : 7,
      ),
      child: child,
    );
  }
}

class _SettingsGroup extends StatefulWidget {
  const _SettingsGroup({
    required this.title,
    required this.child,
    this.showBottomBorder = true,
  });

  final bool showBottomBorder;

  final String title;
  final Widget child;

  @override
  State<_SettingsGroup> createState() => _SettingsGroupState();
}

class _SettingsGroupState extends State<_SettingsGroup> {
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final divider = EcjtuColors.borderFor(context);
    final surface = EcjtuColors.surfaceFor(context);
    final drawBorder =
        widget.showBottomBorder &&
        !(_expanded && widget.child is MobileMessageSettingsContent);
    return Container(
      decoration: BoxDecoration(
        border: SettingsRow.separator(divider, visible: drawBorder),
      ),
      child: Column(
        children: [
          InkWell(
            onTap: () => setState(() => _expanded = !_expanded),
            child: SizedBox(
              height: 58,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        widget.title,
                        style: TextStyle(
                          color: dark
                              ? EcjtuColors.darkTextPrimary
                              : const Color(0xFF344054),
                          fontSize: EcjtuMetrics.fontLabelFor(
                            MediaQuery.sizeOf(context),
                          ),
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    RotatedBox(
                      quarterTurns: _expanded ? 2 : 0,
                      child: EcjtuChevronGlyph(
                        size: 8,
                        color: EcjtuColors.mutedFor(context),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          _expanded
              ? Container(
                  width: double.infinity,
                  decoration: BoxDecoration(
                    color: surface,
                    border: Border(top: BorderSide(color: divider)),
                  ),
                  child: widget.child,
                )
              : const SizedBox.shrink(),
        ],
      ),
    );
  }
}

class _AboutSettingsActionRow extends StatefulWidget {
  const _AboutSettingsActionRow({
    required this.title,
    this.trailingText,
    this.showChevron = false,
    this.onTap,
  });

  final String title;
  final String? trailingText;
  final bool showChevron;
  final VoidCallback? onTap;

  @override
  State<_AboutSettingsActionRow> createState() =>
      _AboutSettingsActionRowState();
}

class _AboutSettingsActionRowState extends State<_AboutSettingsActionRow> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final palette = EcjtuControlPalette.maybeOf(context);
    final border =
        palette?.border ??
        (_hovered
            ? (dark ? const Color(0xFF5085A3) : const Color(0xFF8DB7D0))
            : (EcjtuColors.borderFrom(
                context,
                dark ? const Color(0xFF2F4864) : EcjtuColors.border,
              )));
    final background = _hovered
        ? (EcjtuColors.hoverFrom(
            context,
            (dark ? const Color(0xFF172B42) : const Color(0xFFEEF7FC)),
          ))
        : EcjtuColors.surfaceFor(context);
    final muted = EcjtuColors.mutedFor(context);
    final trailing = widget.showChevron
        ? Text(
            '›',
            style: TextStyle(
              color: muted,
              fontSize: 18,
              fontWeight: FontWeight.w400,
              height: 1,
            ),
          )
        : widget.trailingText == null
        ? null
        : Text(
            widget.trailingText!,
            style: TextStyle(
              color: muted,
              fontSize: palette == null
                  ? 12
                  : EcjtuMetrics.fontCaptionFor(MediaQuery.sizeOf(context)),
              fontWeight: FontWeight.w500,
            ),
          );
    final content = AnimatedContainer(
      duration: const Duration(milliseconds: 90),
      width: double.infinity,
      constraints: BoxConstraints(
        minHeight: widget.trailingText == null ? 58 : 44,
      ),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
      decoration: _settingsFrame(
        context,
        color: background,
        outline: border,
        radius: CupertinoSheetRoute.hasParentSheet(context) ? 22 : 8,
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(
              widget.title,
              style: TextStyle(
                color: EcjtuColors.textFor(context),
                fontSize: palette == null
                    ? 14
                    : EcjtuMetrics.fontBodyFor(MediaQuery.sizeOf(context)),
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
          if (trailing != null) ...[const SizedBox(width: 12), trailing],
        ],
      ),
    );
    return MouseRegion(
      cursor: widget.onTap == null
          ? MouseCursor.defer
          : SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: widget.onTap,
          borderRadius: BorderRadius.circular(
            CupertinoSheetRoute.hasParentSheet(context) ? 22 : 8,
          ),
          child: content,
        ),
      ),
    );
  }
}

class _SettingsActionRow extends StatelessWidget {
  const _SettingsActionRow({
    required this.title,
    this.trailingText,
    this.showChevron = false,
    this.onTap,
    this.showBottomBorder = true,
  });

  final bool showBottomBorder;
  final String title;
  final String? trailingText;
  final bool showChevron;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final titleColor = EcjtuColors.textFor(context);
    final trailingColor = EcjtuColors.mutedFor(context);
    final trailing = showChevron
        ? Text(
            '›',
            style: TextStyle(
              color: trailingColor,
              fontSize: 20,
              fontWeight: FontWeight.w400,
              height: 1,
            ),
          )
        : trailingText == null
        ? null
        : Text(
            trailingText!,
            style: TextStyle(
              color: trailingColor,
              fontSize: 12,
              fontWeight: FontWeight.w400,
            ),
          );
    final content = Container(
      width: double.infinity,
      constraints: const BoxConstraints(minHeight: 48),
      padding: const EdgeInsets.symmetric(horizontal: 16),
      decoration: BoxDecoration(
        border: SettingsRow.separator(
          EcjtuColors.borderFor(context),
          visible: showBottomBorder,
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(
            child: SettingsCopy(
              title: title,
              titleColor: titleColor,
              titleFontSize: 14,
              titleWeight: FontWeight.w500,
              nested: true,
            ),
          ),
          if (trailing != null) ...[const SizedBox(width: 12), trailing],
        ],
      ),
    );
    if (onTap == null) return content;
    return Material(
      color: Colors.transparent,
      child: InkWell(onTap: onTap, child: content),
    );
  }
}

class _SettingsOption<T> {
  const _SettingsOption(this.value, this.label);

  final T value;
  final String label;
}

enum _SettingsSegmentSelection { filled, raised }

class _SettingsSegmented<T> extends StatefulWidget
    implements SettingsControlSize {
  const _SettingsSegmented({
    required this.value,
    required this.options,
    required this.onChanged,
    this.selectionStyle = _SettingsSegmentSelection.filled,
    this.optimistic = true,
  });

  final T value;
  final List<_SettingsOption<T>> options;
  final ValueChanged<T> onChanged;
  final _SettingsSegmentSelection selectionStyle;
  final bool optimistic;

  @override
  double minimumWidth(BuildContext context) {
    // With unbounded width, each label occupies one line and the paragraph
    // width is the widest label.
    final widest = TextPainter.computeWidth(
      text: TextSpan(
        text: options.map((option) => option.label).join('\n'),
        style: TextStyle(
          fontFamily: Theme.of(context).textTheme.bodyMedium?.fontFamily,
          fontSize: EcjtuMetrics.fontLabelFor(MediaQuery.sizeOf(context)),
          fontWeight: FontWeight.w600,
        ),
      ),
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
    );
    return (widest + 26) * options.length + 3 * (options.length - 1) + 8;
  }

  @override
  State<_SettingsSegmented<T>> createState() => _SettingsSegmentedState<T>();
}

class _SettingsSegmentedState<T> extends State<_SettingsSegmented<T>> {
  late T _value = widget.value;

  @override
  void didUpdateWidget(covariant _SettingsSegmented<T> oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.value != oldWidget.value && widget.value != _value) {
      _value = widget.value;
    }
  }

  void _select(T value) {
    if (value == _value) {
      return;
    }
    if (!widget.optimistic) {
      widget.onChanged(value);
      return;
    }
    setState(() => _value = value);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) widget.onChanged(value);
    });
  }

  @override
  Widget build(BuildContext context) => EcjtuSlidingSegments(
    items: [for (final option in widget.options) option.label],
    selectedIndex: widget.options.indexWhere(
      (option) => option.value == _value,
    ),
    height: 42,
    fontSize: EcjtuMetrics.fontLabelFor(MediaQuery.sizeOf(context)),
    onChanged: (index) => _select(widget.options[index].value),
  );
}

class _CacheDurationControl extends StatelessWidget {
  const _CacheDurationControl({required this.value, required this.onChanged});

  static final _hours = List.generate(24, (index) => index, growable: false);
  static final _minutes = List.generate(60, (index) => index, growable: false);

  final int value;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    final total = value.clamp(0, 23 * 60 + 59).toInt();
    final hours = total ~/ 60;
    final minutes = total % 60;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(
          width: 88,
          child: EcjtuSelectBox<int>(
            compactMenu: true,
            value: hours,
            items: _hours,
            labelBuilder: (item) => '$item 时',
            onChanged: (item) =>
                onChanged((item * 60 + minutes).clamp(0, 23 * 60 + 59).toInt()),
          ),
        ),
        const SizedBox(width: 6),
        SizedBox(
          width: 88,
          child: EcjtuSelectBox<int>(
            compactMenu: true,
            value: minutes,
            items: _minutes,
            labelBuilder: (item) => '$item 分',
            onChanged: (item) => onChanged(hours * 60 + item),
          ),
        ),
      ],
    );
  }
}

class _FontScaleControls extends StatelessWidget {
  const _FontScaleControls({
    required this.fullPage,
    required this.onFullPageChanged,
  });

  final int fullPage;
  final ValueChanged<int> onFullPageChanged;

  @override
  Widget build(BuildContext context) {
    return _FontScaleRow(
      label: '界面',
      value: fullPage,
      onChanged: onFullPageChanged,
    );
  }
}

class _FontScaleRow extends StatefulWidget {
  const _FontScaleRow({
    required this.label,
    required this.value,
    required this.onChanged,
  });

  final String label;
  final int value;
  final ValueChanged<int> onChanged;

  @override
  State<_FontScaleRow> createState() => _FontScaleRowState();
}

class _FontScaleRowState extends State<_FontScaleRow> {
  int? _draft;
  bool _dragging = false;
  bool _previewScheduled = false;
  int? _glassPointer;
  Offset _downPosition = Offset.zero;
  double _downFraction = 0, _fractionPerPixel = 0;
  double? _glassFraction;
  Timer? _pagePreview;
  final _sliderFocus = FocusNode();
  final _trackKey = GlobalKey();
  double _trackLeft = 0, _trackWidth = 1;

  @override
  void dispose() {
    if (_dragging) EcjtuFontScaleDrag.active = false;
    _pagePreview?.cancel();
    _sliderFocus.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(covariant _FontScaleRow oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_dragging && oldWidget.value != widget.value) _draft = null;
  }

  void _pressGlass(PointerDownEvent event) {
    if (_glassPointer != null || event.buttons != 1) return;
    final box = _trackKey.currentContext?.findRenderObject();
    if (box is! RenderBox || box.size.width <= 0) return;
    final left = box.localToGlobal(Offset.zero).dx;
    final width = box.localToGlobal(Offset(box.size.width, 0)).dx - left;
    if (width <= 0) return;
    final rtl = Directionality.of(context) == TextDirection.rtl;
    final x = (event.position.dx - left) / width;
    final hit = rtl ? 1 - x : x;
    final current = ((_draft ?? widget.value) - 90) / 40;
    final center = box.size.width < 20
        ? .5
        : current.clamp(10 / box.size.width, 1 - 10 / box.size.width);
    _glassPointer = event.pointer;
    _downPosition = event.position;
    _fractionPerPixel = (rtl ? -1 : 1) / width;
    _downFraction = (hit - center).abs() * box.size.width <= 20
        ? current
        : hit.clamp(0.0, 1.0);
    setState(() => _glassFraction = _downFraction);
  }

  void _moveGlass(PointerMoveEvent event) {
    if (event.pointer != _glassPointer) return;
    final delta = event.position - _downPosition;
    if (!_dragging && delta.dy.abs() > delta.dx.abs()) return;
    final next = (_downFraction + delta.dx * _fractionPerPixel).clamp(0.0, 1.0);
    if (_glassFraction == next) return;
    setState(() => _glassFraction = next);
    if (_dragging) _schedulePagePreview();
  }

  void _schedulePagePreview() {
    // Scaling the shell also resizes platform textures. Keep it off the pointer path.
    _pagePreview ??= Timer(const Duration(milliseconds: 100), () {
      _pagePreview = null;
      if (!_dragging || _glassFraction == null) return;
      final value = (90 + 40 * _glassFraction!).round();
      if (value != widget.value) widget.onChanged(value);
    });
  }

  void _endGlass({required bool commit}) {
    if (_glassPointer == null) return;
    _pagePreview?.cancel();
    _pagePreview = null;
    final value = (90 + 40 * _glassFraction!).round();
    final accepted = _dragging || commit;
    if (_dragging) EcjtuFontScaleDrag.active = false;
    setState(() {
      _glassPointer = null;
      _glassFraction = null;
      _dragging = false;
      if (accepted) _draft = value;
    });
    if (accepted) {
      _sliderFocus.requestFocus();
      widget.onChanged(value);
    }
  }

  Widget _glassTrack(Widget child) => Listener(
    key: _trackKey,
    behavior: HitTestBehavior.opaque,
    onPointerDown: _pressGlass,
    onPointerMove: _moveGlass,
    onPointerUp: (event) {
      if (event.pointer == _glassPointer) _endGlass(commit: true);
    },
    onPointerCancel: (event) {
      if (event.pointer == _glassPointer) _endGlass(commit: false);
    },
    child: GestureDetector(
      behavior: HitTestBehavior.opaque,
      onHorizontalDragStart: (_) {
        if (_glassPointer == null) return;
        _dragging = true;
        EcjtuFontScaleDrag.active = true;
        _sliderFocus.requestFocus();
        _schedulePagePreview();
      },
      onHorizontalDragCancel: () => _endGlass(commit: false),
      child: child,
    ),
  );

  void _preview(int value) {
    if ((_draft ?? widget.value) == value) return;
    _draft = value;
    if (_previewScheduled) return;
    _previewScheduled = true;
    WidgetsBinding.instance.scheduleFrameCallback((_) {
      _previewScheduled = false;
      if (!mounted) return;
      setState(() {});
      widget.onChanged(_draft ?? widget.value);
    });
  }

  void _start(DragStartDetails details) {
    final box = _trackKey.currentContext?.findRenderObject();
    if (box is! RenderBox) return;
    // Capture the track in screen coordinates once. Rescaling the page during
    // preview must not change this gesture's coordinate system.
    final nativeTrack =
        NativeBackdrop.enabled &&
        Theme.of(context).platform == TargetPlatform.android &&
        !MediaQuery.disableAnimationsOf(context) &&
        !MediaQuery.highContrastOf(context);
    final inset = nativeTrack ? 0.0 : 30.0;
    final left = box.localToGlobal(Offset(inset, 0)).dx;
    final right = box.localToGlobal(Offset(box.size.width - inset, 0)).dx;
    _trackLeft = left;
    _trackWidth = (right - left).clamp(1.0, double.infinity);
    _dragging = true;
    EcjtuFontScaleDrag.active = true;
    _sliderFocus.requestFocus();
    _move(details.globalPosition.dx);
  }

  void _move(double screenX) {
    _preview(
      (90 + 40 * ((screenX - _trackLeft) / _trackWidth).clamp(0.0, 1.0))
          .round(),
    );
  }

  void _finish() {
    if (!_dragging) return;
    _dragging = false;
    EcjtuFontScaleDrag.active = false;
    widget.onChanged(_draft ?? widget.value);
  }

  @override
  Widget build(BuildContext context) {
    final glass =
        EcjtuMetrics.phoneLayout(context) &&
        !IosPlatform.usesNativeTabs &&
        !MediaQuery.highContrastOf(context);
    final host =
        glass &&
        NativeBackdrop.enabled &&
        Theme.of(context).platform == TargetPlatform.android &&
        !MediaQuery.disableAnimationsOf(context);
    final fraction = _glassFraction ?? ((_draft ?? widget.value) - 90) / 40;
    final value = (90 + 40 * fraction).round();
    Widget track(Widget child) => host
        ? _glassTrack(child)
        : GestureDetector(
            key: _trackKey,
            behavior: HitTestBehavior.opaque,
            onHorizontalDragStart: _start,
            onHorizontalDragUpdate: (details) =>
                _move(details.globalPosition.dx),
            onHorizontalDragEnd: (_) => _finish(),
            onHorizontalDragCancel: _finish,
            onTapUp: (details) {
              _start(DragStartDetails(globalPosition: details.globalPosition));
              _finish();
            },
            child: child,
          );
    return Row(
      children: [
        if (!EcjtuMetrics.phoneLayout(context))
          SizedBox(
            width: 58,
            child: Text(
              widget.label,
              style: TextStyle(
                color: EcjtuColors.mutedFor(context),
                fontSize: 13,
              ),
            ),
          ),
        Expanded(
          child: IosPlatform.usesSystemGlass
              ? IosFontSlider(
                  label: widget.label,
                  value: value,
                  onStart: () {
                    _dragging = true;
                    EcjtuFontScaleDrag.active = true;
                  },
                  onPreview: (next) {
                    setState(() => _glassFraction = (next - 90) / 40);
                    _schedulePagePreview();
                  },
                  onCommit: (next) {
                    _pagePreview?.cancel();
                    _pagePreview = null;
                    _dragging = false;
                    EcjtuFontScaleDrag.active = false;
                    setState(() {
                      _glassFraction = null;
                      _draft = next;
                    });
                    widget.onChanged(next);
                  },
                )
              : SliderTheme(
                  data: SliderTheme.of(context).copyWith(
                    trackHeight: 2,
                    showValueIndicator: ShowValueIndicator.never,
                    tickMarkShape: SliderTickMarkShape.noTickMark,
                    overlayShape: SliderComponentShape.noOverlay,
                    thumbShape: const RoundSliderThumbShape(
                      enabledThumbRadius: 6,
                      disabledThumbRadius: 6,
                      elevation: 0,
                      pressedElevation: 0,
                    ),
                    trackShape: const RoundedRectSliderTrackShape(),
                  ),
                  child: track(
                    glass
                        ? Focus(
                            focusNode: _sliderFocus,
                            child: Semantics(
                              value: '$value%',
                              increasedValue: value < 130
                                  ? '${value + 1}%'
                                  : null,
                              decreasedValue: value > 90
                                  ? '${value - 1}%'
                                  : null,
                              onIncrease: value < 130
                                  ? () => widget.onChanged(value + 1)
                                  : null,
                              onDecrease: value > 90
                                  ? () => widget.onChanged(value - 1)
                                  : null,
                              child: SizedBox(
                                height: 48,
                                width: double.infinity,
                                child: KyantControl.slider(
                                  fraction,
                                  Theme.of(context).colorScheme.primary,
                                  null,
                                  sliderPressed: host
                                      ? _glassPointer != null
                                      : null,
                                  onSlide: host
                                      ? null
                                      : (v) => _preview((90 + v * 40).round()),
                                ),
                              ),
                            ),
                          )
                        : IgnorePointer(
                            child: Slider(
                              value: value.toDouble(),
                              min: 90,
                              max: 130,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 24,
                              ),
                              semanticFormatterCallback: (next) =>
                                  '${next.round()}%',
                              focusNode: _sliderFocus,
                              onChanged: (next) =>
                                  widget.onChanged(next.round()),
                            ),
                          ),
                  ),
                ),
        ),
        SizedBox(
          width: 42 * MediaQuery.textScalerOf(context).scale(1).clamp(1.0, 1.5),
          child: Text(
            '$value%',
            textAlign: TextAlign.right,
            style: TextStyle(
              color: EcjtuColors.textFor(context),
              fontSize: 13,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ],
    );
  }
}

class _ManualWeekControls extends StatelessWidget {
  const _ManualWeekControls({
    required this.semester,
    required this.week,
    required this.weekDay,
    required this.terms,
    required this.onSemesterChanged,
    required this.onWeekChanged,
    required this.onWeekDayChanged,
    required this.onSave,
  });

  final String semester;
  final int week;
  final int weekDay;
  final List<String> terms;
  final ValueChanged<String> onSemesterChanged;
  final ValueChanged<int> onWeekChanged;
  final ValueChanged<int> onWeekDayChanged;
  final VoidCallback onSave;

  @override
  Widget build(BuildContext context) {
    final compact = EcjtuMetrics.isCompact(MediaQuery.sizeOf(context));
    return Wrap(
      spacing: 6,
      runSpacing: 8,
      children: [
        SizedBox(
          width: compact ? 112 : 130,
          child: EcjtuSelectBox<String>(
            compactMenu: true,
            value: semester,
            items: terms,
            labelBuilder: (value) => value,
            onChanged: onSemesterChanged,
          ),
        ),
        SizedBox(
          width: compact ? 96 : 110,
          child: EcjtuSelectBox<int>(
            compactMenu: true,
            value: week,
            items: [for (var value = 1; value <= 30; value++) value],
            labelBuilder: (value) => '第 $value 周',
            onChanged: onWeekChanged,
          ),
        ),
        SizedBox(
          width: compact ? 96 : 110,
          child: EcjtuSelectBox<int>(
            compactMenu: true,
            value: weekDay,
            items: [for (var value = 1; value <= 7; value++) value],
            labelBuilder: (value) => '第 $value 天',
            onChanged: onWeekDayChanged,
          ),
        ),
        EcjtuDialogAction(label: '保存', onPressed: onSave),
      ],
    );
  }
}

class _AboutDialog extends StatelessWidget {
  const _AboutDialog();
  @override
  Widget build(BuildContext context) => EcjtuDialog(
    maxWidth: 720,
    title: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('关于${AppEdition.displayName}'),
        const SizedBox(height: 3),
        Text(
          AppEdition.aboutVersionLine,
          style: TextStyle(
            fontSize: EcjtuMetrics.fontCaptionFor(MediaQuery.sizeOf(context)),
            color: EcjtuColors.mutedFor(context),
          ),
        ),
      ],
    ),
    content: const _AboutContent(),
  );
}

class _AboutContent extends StatelessWidget {
  const _AboutContent();
  @override
  Widget build(BuildContext context) => SizedBox(
    width: 668,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: items(context),
    ),
  );

  List<Widget> items(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final ink = EcjtuColors.textFor(context);
    final muted = EcjtuColors.mutedFor(context);
    final border = EcjtuColors.borderFor(context);
    final accent =
        EcjtuControlPalette.maybeOf(context)?.foreground ??
        (dark ? const Color(0xFF8FD0FF) : const Color(0xFF176C9E));
    final size = MediaQuery.sizeOf(context);
    final numberStyle = TextStyle(
      color: accent,
      fontSize: EcjtuMetrics.fontSmallFor(size),
      fontWeight: FontWeight.w700,
      height: 1.7,
    );
    final direction = Directionality.of(context);
    final scaler = MediaQuery.textScalerOf(context);
    late final numberWidth = TextPainter.computeWidth(
      text: TextSpan(text: '99.', style: numberStyle),
      textDirection: direction,
      textScaler: scaler,
      maxLines: 1,
    );
    double measureNumber() => numberWidth;

    final groups = ProductInformation.releaseGroups(
      desktop: !EcjtuGlass.of(context).mobile,
    );
    return [
      Container(
        padding: const EdgeInsets.only(bottom: 18),
        decoration: BoxDecoration(
          border: Border(bottom: BorderSide(color: border)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    AppEdition.displayName,
                    style: TextStyle(
                      color: ink,
                      fontSize: EcjtuMetrics.fontBodyFor(size),
                      fontWeight: FontWeight.w700,
                      height: 1.4,
                    ),
                  ),
                ),
              ],
            ),
            for (final paragraph in ProductInformation.introduction) ...[
              const SizedBox(height: 8),
              Text(
                paragraph,
                style: TextStyle(
                  color: muted,
                  fontSize: EcjtuMetrics.fontSmallFor(size),
                  height: 1.7,
                ),
              ),
            ],
          ],
        ),
      ),
      const SizedBox(height: 18),
      Text(
        '${AppEdition.productVersion} 更新',
        style: TextStyle(
          color: ink,
          fontSize: EcjtuMetrics.fontBodyFor(size),
          fontWeight: FontWeight.w700,
        ),
      ),
      const SizedBox(height: 12),
      for (final group in groups) ...[
        if (group.heading.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 10, bottom: 12),
            child: Text(
              group.heading,
              style: TextStyle(
                color: accent,
                fontWeight: FontWeight.w700,
                fontSize: EcjtuMetrics.fontBodyFor(size),
              ),
            ),
          ),
        for (var i = 0; i < group.items.length; i++)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: _AboutReleaseItem(
              number: '${i + 1}',
              title: group.items[i].title,
              body: group.items[i].body,
              numberStyle: numberStyle,
              numberWidth: measureNumber,
            ),
          ),
      ],
    ];
  }
}

class _AboutReleaseItem extends StatelessWidget {
  const _AboutReleaseItem({
    required this.number,
    required this.title,
    required this.body,
    required this.numberStyle,
    required this.numberWidth,
  });

  final String number;
  final String title;
  final String body;
  final TextStyle numberStyle;
  final ValueGetter<double> numberWidth;

  @override
  Widget build(BuildContext context) {
    final ink = EcjtuColors.textFor(context);
    final muted = EcjtuColors.mutedFor(context);
    final size = MediaQuery.sizeOf(context);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: numberWidth() + 10,
          child: Text(
            '$number.',
            maxLines: 1,
            softWrap: false,
            style: numberStyle,
          ),
        ),
        Expanded(
          child: Text.rich(
            TextSpan(
              children: [
                TextSpan(
                  text: '$title：',
                  style: TextStyle(color: ink, fontWeight: FontWeight.w700),
                ),
                TextSpan(text: body),
              ],
            ),
            style: TextStyle(
              color: muted,
              fontSize: EcjtuMetrics.fontSmallFor(size),
              height: 1.7,
            ),
          ),
        ),
      ],
    );
  }
}

class _RecentUsageSettings extends StatefulWidget {
  const _RecentUsageSettings({required super.key, required this.account});
  final String account;
  @override
  State<_RecentUsageSettings> createState() => _RecentUsageSettingsState();
}

class _RecentUsageSettingsState extends State<_RecentUsageSettings> {
  late final space = PersonalSpace(widget.account);
  bool ready = false;

  @override
  void initState() {
    super.initState();
    refresh();
  }

  Future<void> refresh([void Function(PersonalSpace)? change]) async {
    await space.update(change);
    if (mounted) setState(() => ready = true);
  }

  Future<void> clear() async {
    final confirmed = await showEcjtuDialog<bool>(
      context: context,
      builder: (ctx) => EcjtuDialog(
        title: const Text('清空最近使用记录？'),
        content: const Text('将清空当前账户在本机的使用记录，收藏和置顶会保留。'),
        actions: [
          EcjtuDialogAction(label: '取消', onPressed: () => Navigator.pop(ctx)),
          EcjtuDialogAction(
            label: '清空',
            onPressed: () => Navigator.pop(ctx, true),
          ),
        ],
      ),
    );
    if (confirmed == true && mounted) await refresh((s) => s.recent.clear());
  }

  @override
  Widget build(BuildContext context) {
    if (!ready) return const SizedBox.shrink();
    return Column(
      children: [
        SettingsRow(
          title: '记录最近使用',
          detail: '在个人侧栏显示最近打开的功能',
          nested: true,
          trailing: SettingsSwitch(
            value: space.enabled,
            onChanged: (value) => refresh((s) => s.enabled = value),
          ),
        ),
        if (space.recent.isNotEmpty)
          _SettingsActionRow(title: '清空最近使用记录', onTap: clear),
      ],
    );
  }
}

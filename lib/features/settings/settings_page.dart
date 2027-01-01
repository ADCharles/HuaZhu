import '../../data/campus_data.dart';
import '../../app/remote_features.dart';
import '../../widgets/ios_glass.dart';
import 'package:huazhu/widgets/ecjtu_feedback.dart';
import '../../widgets/mobile_glass_search.dart';
import '../../widgets/mobile_sheet_header.dart';
import '../../widgets/mobile_sheet.dart' show createMobileSheetScrollController, mobileSheetColor;
import 'package:flutter/cupertino.dart' show CupertinoButton, CupertinoIcons, CupertinoSheetRoute;
import '../../widgets/mobile_chrome_button.dart';
import 'package:liquid_glass_widgets/kyant_backdrop.dart';
import '../../widgets/personal_space.dart';
import '../../widgets/mobile_account_drawer.dart';
import '../../widgets/ecjtu_flat_rectangle.dart';
import '../../widgets/ecjtu_scaled_surface.dart';
import '../../widgets/ecjtu_search_reveal.dart';
import '../../widgets/ecjtu_ios_search_navigation.dart' show EcjtuIosSearchNavigation;
import '../../platform/ios_platform.dart';
import 'package:huazhu/widgets/ecjtu_text_field.dart';
import '../../widgets/ecjtu_navigation_motion.dart';
import 'dart:typed_data';
import 'dart:convert';
import '../../platform/native_document_save.dart';
import 'product_information.dart';
import 'package:huazhu/widgets/ecjtu_text_context_menu.dart';
import '../update/android_update_service.dart';
import '../arrangement/score_models.dart';
import '../workbench/mobile_message_controls.dart';
import 'settings_rows.dart';
import '../../widgets/ecjtu_mobile_shell.dart';
import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show ScrollCacheExtent;
import 'package:flutter/services.dart';

import '../../data/app_models.dart';
import '../../app/ai_local_controls.dart';
import '../../data/developer_api_config.dart';
import '../authentication/authentication_legal_documents.dart';
import '../../theme/display_font_picker.dart';
import '../../theme/ecjtu_theme.dart';
import '../../theme/ecjtu_control_palette.dart';
import '../../theme/ecjtu_desktop_tokens.dart';
import '../../theme/ecjtu_glass.dart';
import '../../widgets/ecjtu_desktop_navigation_scope.dart';
import '../../widgets/ecjtu_widgets.dart';
import 'settings_models.dart';
import 'settings_storage.dart';
import 'settings_sync_status.dart';
import 'developer_unlock.dart';
import 'developer_mode_page.dart';
import 'open_source_notices_page.dart';
import '../web/web_view_runtime.dart';
import '../../platform/windows_close.dart';
import '../../app/app_edition.dart';
import '../calendar/diary_storage.dart';
import '../calendar/diary_backup_dialog.dart';
import '../update/update_dialog.dart';
import '../update/windows_update_service.dart';

enum SettingsSection {
  profile,
  calendar,
  appearance,
  accounts,
  accountList,
  addAccount,
  data,
  cache,
  components,
  aiConnection,
  calendarFallback,
  about,
  terms,
  privacy,
  personalInformation,
  openSource,
  donation,
}

enum _SettingsField {
  themeMode(SettingsSection.appearance, '外观模式'),
  colorStyle(SettingsSection.appearance, '界面配色'),
  fontFamily(SettingsSection.appearance, '界面字体'),
  fontSize(SettingsSection.appearance, '字体大小'),
  headerAccount(SettingsSection.appearance, '首页账户信息'),
  backToTop(SettingsSection.appearance, '回到顶部按钮'),
  login(SettingsSection.accounts, '登录系统'),
  recovery(SettingsSection.accounts),
  academicRefresh(SettingsSection.data, '自动获取教务数据'),
  studentRefresh(SettingsSection.data, '自动获取学工数据'),
  syncControls(SettingsSection.data, '显示同步情况'),
  autoRelogin(SettingsSection.data, '会话失效自动登录'),
  offline(SettingsSection.data, '离线模式'),
  category(SettingsSection.cache, '缓存项目'),
  duration(SettingsSection.cache, '缓存时长'),
  calendarDays(SettingsSection.cache, '日历缓存范围'),
  persistent(SettingsSection.cache, '缓存跨启动保留'),
  calendar(SettingsSection.calendar, '日历'),
  customCalendar(SettingsSection.calendar, '自定义接口'),
  customMode(SettingsSection.calendar, '显示方式'),
  customFormat(SettingsSection.calendar, '响应格式'),
  manualWeek(SettingsSection.calendar, '手动教学周'),
  selects(SettingsSection.components, '下拉框样式'),
  search(SettingsSection.components, '搜索框样式'),
  slide(SettingsSection.components, '页面滑入动画'),
  swipeBack(SettingsSection.components, '滑动返回'),
  schedule(SettingsSection.components, '课表显示'),
  noticePreview(SettingsSection.components, '通知展示'),
  noticeMode(SettingsSection.components, '通知浏览方式');

  const _SettingsField(this.section, [this._title]);
  final SettingsSection section;
  final String? _title;

  String get title => _title ?? '开启${AuthMode.mobile.displayName}恢复';
}

class SettingsPage extends StatefulWidget {
  const SettingsPage({
    this.inspectAiCatalog,
    super.key,
    required this.settings,
    required this.onSettingsChanged,
    this.syncItems = const <SettingsSyncItem>[],
    this.account,
    this.scoreSnapshot = const ScoreSnapshot(),
    this.onAuthModeChanged,
    this.onCalendarUrlChanged,
    this.onCalendarSourceChanged,
    this.onManageAccounts,
    this.onAddAccount,
    this.onSignOut,
    this.onExportScores,
    this.onClearCache,
    this.onRefreshHistoricalData,
    this.aiConnectionContent,
    this.diaryAccount = '',
    this.diaryStorage,
    this.diaryPasswordLoader,
    this.onDiaryRestored,
    this.calendarLinkFocusRequest = 0,
    this.onCalendarLinkFocusHandled,
    this.focusSection,
    this.focusSectionRequest = 0,
    this.allowAiControls = false,
    this.accountManagement,
    this.visible = true,
    this.onSectionBack,
    this.sheetHasParent = false,
    this.mobileHome = false,
    this.onSelectSection,
  });

  final int calendarLinkFocusRequest;
  final Map<String,Object?> Function(bool,String,Set<String>)? inspectAiCatalog;
  final bool allowAiControls;
  final bool visible;
  final VoidCallback? onSectionBack;
  final bool sheetHasParent;
  final bool mobileHome;
  final ValueChanged<SettingsSection>? onSelectSection;
  final Widget? accountManagement;
  final VoidCallback? onCalendarLinkFocusHandled;
  final SettingsSection? focusSection;
  final int focusSectionRequest;
  final AppSettings settings;
  final ValueChanged<AppSettings> onSettingsChanged;
  final List<SettingsSyncItem> syncItems;
  final AccountIdentity? account;
  final ScoreSnapshot scoreSnapshot;
  final ValueChanged<AuthMode>? onAuthModeChanged;
  final Future<void> Function(String value)? onCalendarUrlChanged;
  final Future<CalendarSource?> Function(CalendarSource source)?
  onCalendarSourceChanged;
  final VoidCallback? onManageAccounts;
  final VoidCallback? onAddAccount;
  final VoidCallback? onSignOut;
  final Future<String?> Function()? onExportScores;
  final Future<int> Function()? onClearCache;
  final Future<void> Function()? onRefreshHistoricalData;
  final Widget? aiConnectionContent;
  final String diaryAccount;
  final DiaryStorage? diaryStorage;
  final Future<String?> Function()? diaryPasswordLoader;
  final Future<void> Function()? onDiaryRestored;

  @override
  State<SettingsPage> createState() => SettingsPageState();
}

class SettingsPageState extends State<SettingsPage>
    with SingleTickerProviderStateMixin {
  final _sectionKeys = <SettingsSection, GlobalKey>{};
  final _editors = <ChangeNotifier>[];

  T _own<T extends ChangeNotifier>(T editor) {
    _editors.add(editor);
    return editor;
  }

  late final _calendarLinkKey = GlobalKey();
  late final FocusNode _directoryLinkFocus = _own(FocusNode())
    ..addListener(() {
      if (!_directoryLinkFocus.hasFocus) unawaited(_saveCalendarUrl());
    });
  bool _showCalendarLinkForFocus = false;
  late AppSettings _settings = widget.settings;
  bool _actionInProgress = false;
  bool _confirmingAuthMode = false;
  bool _searchSettings = false;
  final _headerOverContent = ValueNotifier<bool>(false);
  late final _searchMotion = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 250),
  );
  late final CurvedAnimation _searchProgress;
  final _directoryCover = ProxyAnimation(kAlwaysDismissedAnimation);
  late final _leadingVisibility = AnimationMax<double>(
    ReverseAnimation(_searchMotion),
    _directoryCover,
  );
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
  final _directoryCells = <(SettingsSection?, String, bool, bool), Widget>{};
  final _controlRows = <_SettingsField, (Object?, SettingsRow)>{};
  _SheetSettingsList? _sheetAppearance;
  Widget? _sheetDirectory;
  final _directoryLists = <(bool, bool), Widget>{};
  final _sheetDetails = <SettingsSection, (Record, _SheetSettingsList)>{};
  Widget? _directorySummary;
  Record? _summaryInputs;
  Record? _directoryInputs;
  Widget? _sheetAbout;
  Record? _aboutInputs;
  bool _scoresCopied = false;
  int _developerTapCount = 0;
  bool _developerOpen = false;
  late final _developerScroll = _own(
    createMobileSheetScrollController(context),
  );
  int _selectedCacheCategory = 0;
  late final _calendarUrlController = _own(
    TextEditingController(text: widget.account?.calendarUrl ?? ''),
  );
  late final _calendarUrlFocus = _own(FocusNode())
    ..addListener(_calendarUrlFocusChanged);
  TextEditingController? _customCalendarEditor;
  TextEditingController get _customCalendarController =>
      _customCalendarEditor ??= _own(
        TextEditingController(text: _settings.customCalendarUrl),
      );
  late final FocusNode _customCalendarFocus = _own(FocusNode())
    ..addListener(() {
      if (!_customCalendarFocus.hasFocus) _saveCustomCalendar();
    });
  String? _customCalendarError;
  late final _httpProxyController = _own(
    TextEditingController(text: _settings.httpProxy),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sheetAppearance = null;
    _sheetDetails.clear();
    _sheetDirectory = null;
    _directorySummary = null;
    _sheetAbout = null;
    _controlRows.clear();
  }

  @override
  void didUpdateWidget(covariant SettingsPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.focusSectionRequest != widget.focusSectionRequest)
      _focusSection();
    if (oldWidget.settings != widget.settings ||
        oldWidget.account?.studentId != widget.account?.studentId) {
      _settings = widget.settings;
    }
    if (widget.mobileHome ||
        !widget.visible ||
        widget.focusSection != oldWidget.focusSection ||
        widget.account?.studentId != oldWidget.account?.studentId ||
        !_fullDeveloperModeAvailable) {
      _developerOpen = false;
    }
    final custom = _customCalendarEditor;
    if (custom != null &&
        !_customCalendarFocus.hasFocus &&
        custom.text != _settings.customCalendarUrl) {
      custom.text = _settings.customCalendarUrl;
    }
    if (widget.calendarLinkFocusRequest > 0 &&
        oldWidget.calendarLinkFocusRequest != widget.calendarLinkFocusRequest) {
      _focusCalendarLink();
    }
    if ((oldWidget.account?.studentId != widget.account?.studentId ||
            oldWidget.account?.calendarUrl != widget.account?.calendarUrl) &&
        !_calendarUrlFocus.hasFocus &&
        !_directoryLinkFocus.hasFocus) {
      _calendarUrlController.text = widget.account?.calendarUrl ?? '';
    }
  }

  @override
  void initState() {
    super.initState();
    _searchProgress = CurvedAnimation(
      parent: _searchMotion,
      curve: MobileSheetHeader.searchCurve,
      reverseCurve: MobileSheetHeader.searchCurve.flipped,
    );
    RemoteFeatures.current.addListener(_featuresChanged);
    _focusSection();
    if (widget.calendarLinkFocusRequest > 0) _focusCalendarLink();
  }

  void _focusCalendarLink() {
    _showCalendarLinkForFocus = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final target = _calendarLinkKey.currentContext;
      if (!mounted || target == null) return;
      Scrollable.ensureVisible(target, alignment: .25, duration: Duration.zero);
      _calendarUrlFocus.requestFocus();
      widget.onCalendarLinkFocusHandled?.call();
    });
  }

  void _focusSection() {
    if (widget.mobileHome || _sheet) return;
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

  void _featuresChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    RemoteFeatures.current.removeListener(_featuresChanged);
    _headerOverContent.dispose();
    _directoryCover.parent = null;
    _searchProgress.dispose();
    _searchMotion.dispose();
    _directorySearching.dispose();
    _settingsQuery.dispose();
    for (final editor in _editors) {
      editor.dispose();
    }
    super.dispose();
  }

  void _calendarUrlFocusChanged() {
    if (!_calendarUrlFocus.hasFocus) unawaited(_saveCalendarUrl());
  }

  Future<void> _saveCalendarUrl() async {
    final callback = widget.onCalendarUrlChanged;
    if (callback == null || widget.account == null) return;
    final value = _calendarUrlController.text.trim();
    if (value == (widget.account?.calendarUrl ?? '').trim()) return;
    await callback(value);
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
    final developer = _developerOpen && _fullDeveloperModeAvailable;
    final title = developer
        ? '开发者模式'
        : home ? '设置' : _title(widget.focusSection ?? SettingsSection.data);
    final header = _sheetHeaders.putIfAbsent(
      (title, home, _searchSettings),
      () => RepaintBoundary(
        child: MobileSheetHeader(
          close: home,
          title: title,
          backLabel: developer ? '返回数据管理' : null,
          onBack: () => _changeSection(
            developer ? _closeDeveloperMode : widget.onSectionBack,
          ),
          editorActive: searching,
          editorProgress: home ? _searchProgress : null,
          leadingVisibility: _leadingVisibility,
          titleVisibility: !_searchSettings
              ? null
              : home ? ReverseAnimation(_directoryCover) : _directoryCover,
          trailing: developer
              ? _developerTopAction()
              : home
              ? TextFieldTapRegion(
                  child: Builder(
                    builder: (context) => _searchAction(context, searching),
                  ),
                )
              : null,
        ),
      ),
    );
    return PopScope(
      // A single handler owns nested back events so a developer page or
      // search consumes only its own level, including predictive back.
      canPop: !searching && !developer && !widget.sheetHasParent,
      onPopInvokedWithResult: (popped, _) {
        if (popped) return;
        if (developer) {
          _changeSection(_closeDeveloperMode);
        } else if (searching && _searchSettings) {
          _toggleSearch();
        } else if (widget.sheetHasParent) {
          _changeSection(widget.onSectionBack);
        }
      },
      child: MobileSheetViewport(
        headerOverContent: home ? _headerOverContent : null,
        header: _sheetSampling(header, home: home),
        content: NotificationListener<ScrollNotification>(
          onNotification: (event) {
            if (home && event.depth == 0 && event.metrics.axis == Axis.vertical) {
              _headerOverContent.value = event.metrics.extentBefore > 0;
            }
            if (event is ScrollStartNotification &&
                searching &&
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

  Widget _sheetSampling(Widget child, {required bool home}) =>
      IosPlatform.usesSystemGlass
          ? child
          : ValueListenableBuilder<bool>(
              valueListenable: _headerOverContent,
              child: child,
              builder: (context, scrolled, child) => BackdropSampling(
                paused: (home && !scrolled) || BackdropSampling.pausedOf(context),
                child: child!,
              ),
            );

  Widget _searchAction(BuildContext context, bool searching) {
    final label = searching ? '关闭搜索' : '搜索设置';
    final ink = MobileChromeButton.ink(context);
    final symbol = Icon(
      searching ? CupertinoIcons.xmark : CupertinoIcons.search,
      semanticLabel: label,
      size: 22,
      color: ink,
    );
    final button = MobileChromeButton(
      icon: IosPlatform.usesSystemGlass
          ? symbol
          : Semantics(
              label: label,
              button: true,
              child: ExcludeSemantics(
                child: AnimatedBuilder(
                    animation: _searchMotion,
                    builder: (_, _) {
                      final t = _searchMotion.value;
                      final phase = t < .5 ? t * .66 : .33 + (t - .5) * 1.34;
                      return ChromeReveal(
                        sigma: PaneGlassPulse.blurAt(phase),
                        child: Icon(
                          t >= .5 ? CupertinoIcons.xmark : CupertinoIcons.search,
                          size: 22,
                          color: ink,
                        ),
                      );
                    },
                  ),
              ),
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
    final paused = BackdropSampling.pausedOf(context);
    return AnimatedBuilder(
      animation: _searchMotion,
      builder: (_, child) => Transform.scale(
        scale: PaneGlassPulse.scaleAt(_searchMotion.value),
        child: BackdropSampling(
          paused: paused || _searchMotion.isAnimating,
          child: child!,
        ),
      ),
      child: button,
    );
  }

  bool get _sheet =>
      widget.onSectionBack != null && CupertinoSheetRoute.hasParentSheet(context);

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
    if (_searchSettings && !_deferSearchBlur) _settingsSearchFocus.unfocus();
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
      if (_sheet) {
        if (MediaQuery.disableAnimationsOf(context)) {
          _searchMotion.value = _searchSettings ? 1 : 0;
        } else if (_searchSettings) {
          _searchMotion.forward();
        } else {
          _searchMotion.reverse();
        }
        _directorySearching.value = _searchSettings;
      }
      if (!_searchSettings) {
        if (!_deferSearchBlur) _settingsSearchFocus.unfocus();
        if (_settingsSearchController.text.isNotEmpty) {
          _settingsSearchController.clear();
        }
        _settingsQuery.value = '';
      }
    });
  }

  String _title(SettingsSection section) => switch (section) {
        SettingsSection.calendar => '日历设置',
        SettingsSection.appearance => '显示模式',
        SettingsSection.accounts => '账号管理',
        SettingsSection.accountList => '已添加账户',
        SettingsSection.addAccount => '添加账户',
        SettingsSection.profile =>
          _settings.experimentalMultiAccount ? '个人信息' : '账号管理',
        SettingsSection.data => '数据管理',
        SettingsSection.cache => '缓存管理',
        SettingsSection.components => '组件管理',
        SettingsSection.aiConnection => 'AI 连接',
        SettingsSection.calendarFallback => '日历备用系统',
        SettingsSection.about => '关于',
        SettingsSection.terms => '用户协议',
        SettingsSection.privacy => '隐私政策',
        SettingsSection.personalInformation => '个人信息收集清单',
        SettingsSection.openSource => '开源软件声明',
        SettingsSection.donation => '支持开发',
      };
  bool get _deferSearchBlur =>
      _sheet && Theme.of(context).platform == TargetPlatform.android;

  Widget _body(BuildContext context) {
    final mobile = EcjtuMetrics.phoneLayout(context);
    final developer = mobile && _developerOpen && _fullDeveloperModeAvailable;
    final page = EcjtuPageEntrance(
      searchFocus: _deferSearchBlur && _searchSettings ? _settingsSearchFocus : null,
      identity: developer
          ? 'settings-developer'
          : widget.mobileHome
          ? 'settings-directory'
          : widget.focusSection ?? SettingsSection.data,
      enabled: mobile &&
          (!EcjtuMobileWorkspace.usesSplitNavigation(context) ||
              (!widget.mobileHome && widget.focusSection == SettingsSection.data)),
      onBack: developer ? _closeDeveloperMode : widget.onSectionBack,
      depth: widget.mobileHome
          ? 0
          : developer || const {
              SettingsSection.terms,
              SettingsSection.privacy,
              SettingsSection.personalInformation,
              SettingsSection.openSource,
            }.contains(widget.focusSection)
          ? 2
          : 1,
      child: developer ? _mobileDeveloperPage(context) : _buildSettings(context),
    );
    if (!mobile || _sheet) return page;
    return PopScope(
      canPop: !developer,
      onPopInvokedWithResult: (popped, _) {
        if (!popped && developer) _changeSection(_closeDeveloperMode);
      },
      child: page,
    );
  }

  Widget _phoneHeading(
    String title, {
    VoidCallback? search,
    String backLabel = '返回设置',
    VoidCallback? onBack,
    Widget? trailing,
  }) {
    final ink = MobileChromeButton.ink(context);
    final back = onBack ?? widget.onSectionBack;
    return Row(children: [
      if (back != null)
        MobileChromeButton(
          icon: Icon(widget.mobileHome ? CupertinoIcons.xmark : CupertinoIcons.chevron_left, semanticLabel: widget.mobileHome ? "关闭设置" : backLabel, color: ink, size: 21),
          onTap: back,
        )
      else const SizedBox(width: 44),
      Expanded(child: Text(title, textAlign: TextAlign.center,
        style: TextStyle(fontSize: 21, fontWeight: FontWeight.w600, color: EcjtuGlass.of(context).text))),
      if (trailing != null)
        trailing
      else if (search != null)
        MobileChromeButton(
          icon: Icon(CupertinoIcons.search, semanticLabel: '搜索设置', color: ink, size: 23),
          onTap: search,
        )
      else const SizedBox(width: 44),
    ]);
  }

  Widget _buildSettings(BuildContext context) {
    if (EcjtuGlass.of(context).mobile && widget.mobileHome) {
      if (!_sheet) return _buildMobileHome();
      // The nested navigator keeps the directory mounted underneath details.
      final reduced = MediaQuery.disableAnimationsOf(context);
      final summaryInputs = (
        widget.account,
        widget.scoreSnapshot.className,
        widget.scoreSnapshot.enrollmentStatus,
        _settings.calendarSource,
        _showCalendarLinkForFocus,
      );
      if (_directorySummary == null || _summaryInputs != summaryInputs) {
        _summaryInputs = summaryInputs;
        _directorySummary = Column(children: _directoryHeader());
      }
      final inputs = (
        _directorySummary,
        _settings.experimentalMultiAccount,
        widget.aiConnectionContent != null,
        reduced,
        ifSearching: _searchSettings
            ? (
                _settings.customCalendarEnabled,
                _selectedCacheCategory,
                AuthModeDetails.originalLoginSystem,
              )
            : null,
      );
      if (_directoryInputs == inputs && _sheetDirectory != null) {
        return _sheetDirectory!;
      }
      List<Widget>? previousCells;
      Widget? results;
      final directory = _SettingsDirectory(
        controller: _sheetScrollFor(null),
        searching: _searchSettings,
        progress: _searchProgress,
        cover: _directoryCover,
        summary: _directorySummary!,
        directory: ValueListenableBuilder<String>(
          valueListenable: _settingsQuery,
          builder: (_, query, _) {
            if (query.isEmpty) {
              return _directoryLists.putIfAbsent(
                (_settings.experimentalMultiAccount, widget.aiConnectionContent != null),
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
              results = _SheetSettingsList._rows(
                cells,
                footer: const SizedBox(height: 12),
              );
            }
            return results!;
          },
        ),
      );
      _directoryInputs = inputs;
      // The lens must sample a sibling layer local to this route. The outer
      // sheet source contains both pages and the search field itself.
      return _sheetDirectory = NativeBackdropStack(
        sheet: true,
        children: [
          ColoredBox(color: mobileSheetColor(context), child: directory),
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: _sheetSampling(
              MobileSheetHeader.directoryEditor(
                context,
                progress: _searchProgress,
                active: _searchSettings,
                editor: MobileGlassSearch(
                  controller: _settingsSearchController,
                  focusNode: _settingsSearchFocus,
                  autofocus: true,
                  inScene: true,
                  placeholder: '搜索设置',
                  onChanged: _onSheetQueryChanged,
                ),
              ),
              home: true,
            ),
          ),
        ],
      );
    }
    if (EcjtuDesktopNavigationScope.secondaryOf(context) ||
        (EcjtuGlass.of(context).mobile && widget.focusSection != null)) {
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
          if (_sheetAbout != null && _aboutInputs == inputs) return _sheetAbout!;
          _aboutInputs = inputs;
        }
        final Record? inputs = switch (section) {
          SettingsSection.data => (
            _settings.autoRefresh,
            _settings.autoSmartWorkRefresh,
            _settings.showDataSyncControls,
            _settings.autoRelogin,
            _settings.offlineMode,
            _fullDeveloperModeAvailable,
            widget.account?.studentId,
            widget.syncItems,
            widget.diaryAccount.isEmpty,
            widget.onRefreshHistoricalData != null,
            widget.onExportScores != null,
            _actionInProgress,
            _scoresCopied,
          ),
          SettingsSection.components => (
            _settings,
            RemoteFeatures.preview,
            EcjtuTextField.usesSystemSearch,
          ),
          _ => null,
        };
        if (inputs != null) {
          final cached = _sheetDetails[section];
          if (cached != null && cached.$1 == inputs) return cached.$2;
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
            after: data && _fullDeveloperModeAvailable
                ? Padding(
                    padding: const EdgeInsets.only(top: 16),
                    child: _fullDeveloperModeEntry(),
                  )
                : null,
          );
          if (inputs != null) _sheetDetails[section] = (inputs, list);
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
        SettingsSection.profile ||
        SettingsSection.accounts => AiProtectedControls(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (widget.account != null) ...[
                _buildStudentInformation(),
                const SizedBox(height: 16),
              ],
              _SettingsPanel(child: _buildLoginSettings()),
              const SizedBox(height: 16),
              _SettingsPanel(child: _buildAccountSettings()),
            ],
          ),
        ),
        SettingsSection.accountList || SettingsSection.addAccount =>
          widget.accountManagement ?? const SizedBox.shrink(),
        SettingsSection.data => Column(
          children: [
            if (widget.syncItems.isNotEmpty) ...[
              _SettingsSyncList(items: widget.syncItems),
              const SizedBox(height: 16),
            ],
            _SettingsPanel(child: _buildDataSettings()),
            if (_fullDeveloperModeAvailable) ...[
              const SizedBox(height: 16),
              _fullDeveloperModeEntry(),
            ],
          ],
        ),
        SettingsSection.cache => _buildCacheSettings(),
        SettingsSection.components => _buildComponentSettings(),
        SettingsSection.aiConnection =>
          widget.aiConnectionContent ?? const SizedBox.shrink(),
        SettingsSection.calendarFallback => _buildCalendarFallbackSettings(),
        SettingsSection.about =>
          EcjtuMetrics.phoneLayout(context)
              ? Column(
                  children: [
                    ..._aboutLinks(),
                    _buildAboutSummary(),
                  ],
                )
              : _buildAboutSummary(),
        SettingsSection.terms => _SettingsLegalDocument(
          embedded: true,
          document: authenticationLegalDocuments['terms']!,
        ),
        SettingsSection.privacy => _SettingsLegalDocument(
          embedded: true,
          document: authenticationLegalDocuments['privacy']!,
        ),
        SettingsSection.personalInformation => _SettingsLegalDocument(
          embedded: true,
          document: _personalInformationDocument,
        ),
        SettingsSection.openSource =>
          !widget.visible
              ? const SizedBox.shrink()
              : _sheet
              ? const OpenSourceNoticesContent(embedded: true)
              : const OpenSourceNoticesContent(),
        SettingsSection.donation => const _DonationContent(),
      };
      final aboutChild =
          EcjtuMetrics.phoneLayout(context) &&
          const {
            SettingsSection.terms,
            SettingsSection.privacy,
            SettingsSection.personalInformation,
            SettingsSection.openSource,
          }.contains(section);
      if (section == SettingsSection.openSource || aboutChild) {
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
              if (!_sheet) SizedBox(
                height: EcjtuMetrics.pageHeaderHeightFor(context),
                child: EcjtuMetrics.phoneLayout(context) ? _phoneHeading(title, backLabel: aboutChild ? '返回关于' : '返回设置') : EcjtuSectionTitle(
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
              if (!_sheet) SizedBox(height: EcjtuMetrics.pageHeaderGapFor(context)),
              Expanded(
                child: section == SettingsSection.openSource
                    ? body
                    : SingleChildScrollView(
                        key: ValueKey('about-child-scroll-$section'),
                        controller: _sheet ? _sheetScrollFor(section) : null,
                        padding: EdgeInsets.only(
                          top: _sheet ? MobileSheetViewport.inset : 0,
                          bottom: EcjtuMobileInsets.bottomOf(context) + 20,
                        ),
                        child: RepaintBoundary(
                          child: _SettingsPanel(child: body),
                        ),
                      ),
              ),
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
                if (!_sheet) SizedBox(
                  height: EcjtuMetrics.pageHeaderHeightFor(context),
                  child: EcjtuMetrics.phoneLayout(context) ? _phoneHeading(title) : EcjtuSectionTitle(
                    title,
                    action: widget.onSectionBack == null
                        ? null
                        : EcjtuBackAction(
                            label:
                                EcjtuMetrics.phoneLayout(context) &&
                                    const {
                                      SettingsSection.terms,
                                      SettingsSection.privacy,
                                      SettingsSection.personalInformation,
                                      SettingsSection.openSource,
                                    }.contains(section)
                                ? '返回关于'
                                : '返回设置',
                            onPressed: widget.onSectionBack,
                          ),
                  ),
                ),
                if (!_sheet) SizedBox(height: EcjtuMetrics.pageHeaderGapFor(context)),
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
                  AiProtectedControls(
                    child: _buildLoginSettings(showBottomBorder: true),
                  ),
                  _section(
                    SettingsSection.appearance,
                    _SettingsGroup(
                      title: '显示模式',
                      child: Builder(builder: (_) => _buildDisplaySettings()),
                    ),
                  ),
                  _section(
                    SettingsSection.accounts,
                    AiProtectedControls(
                      child: _SettingsGroup(
                        title: '账号管理',
                        child: Builder(builder: (_) => _buildAccountSettings()),
                      ),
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
                      child: Builder(builder: (_) => _buildCalendarFallbackSettings()),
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
    _SettingsField.recovery => widget.account?.authMode == AuthMode.mobile,
    _SettingsField.calendarDays => _selectedCacheCategory == 0,
    _SettingsField.customMode ||
    _SettingsField.customFormat => _settings.customCalendarEnabled,
    _ => true,
  };

  List<Widget> _directoryHeader() => [
    if (widget.account != null) ...[
      _buildStudentInformation(),
      const SizedBox(height: 14),
    ],
    _SettingsPanel(child: _buildCalendarSettings(directory: true)),
    const SizedBox(height: 20),
  ];

  List<Widget> _directoryRows(String query) {
    final entries = <(SettingsSection, String)>[
      (SettingsSection.data, '数据管理'),
      if (!_settings.experimentalMultiAccount)
        (SettingsSection.profile, '账号管理'),
      (SettingsSection.calendar, '日历设置'),
      (SettingsSection.appearance, '显示模式'),
      (SettingsSection.cache, '缓存管理'),
      (SettingsSection.components, '组件管理'),
      (SettingsSection.donation, '支持开发'),
      if (_settings.experimentalMultiAccount)
        (SettingsSection.accounts, '账号管理'),
      (SettingsSection.about, '关于'),
      if (query.isNotEmpty) ...[
        (SettingsSection.terms, '用户协议'),
        (SettingsSection.privacy, '隐私政策'),
        (SettingsSection.personalInformation, '个人信息收集清单'),
        (SettingsSection.openSource, '开源软件声明'),
        for (final field in _SettingsField.values)
          if (field.section != SettingsSection.components && _showField(field))
            (field.section, field.title),
      ],
    ];
    final visible = <(SettingsSection?, String)>[
      for (final entry in entries)
        if (query.isEmpty || entry.$2.toLowerCase().contains(query)) entry,
      if (widget.aiConnectionContent != null &&
          (query.isEmpty || 'ai 连接 mcp skill'.contains(query)))
        (SettingsSection.aiConnection, 'AI 连接'),
      if ((!_searchSettings || "软件更新".contains(query)) &&
          AppEdition.hasUpdateSettings &&
          (Platform.isAndroid || Platform.isWindows))
        (null, '软件更新'),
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
        child: InkWell(
          onTap: handleVersionTap,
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
      ),
  ];

  Widget _buildMobileHome() {
    final heading = SizedBox(
      height: EcjtuMetrics.pageHeaderHeightFor(context),
      child: _phoneHeading('设置', backLabel: '返回', search: _toggleSearch),
    );
    void updateQuery(String query) => _settingsQuery.value = query;
    final field = MobileGlassSearch(
      placeholder: '搜索设置',
      controller: _settingsSearchController,
      focusNode: _settingsSearchFocus,
      onChanged: updateQuery,
    );
    Widget search(String query) => EcjtuSearchLayout(
      visible: _searchSettings,
      query: query,
      placeholder: '搜索设置',
      onActiveChanged: (active) {
        if (active != _searchSettings) _toggleSearch();
      },
      onQueryChanged: updateQuery,
      focusNode: _settingsSearchFocus,
      heading: heading,
      field: field,
    );
    List<Widget>? previous;
    Widget? results;
    return EcjtuPageColumn(
      controller: _sheetScrollFor(null),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (EcjtuIosSearchNavigation.supported)
            ValueListenableBuilder<String>(
              valueListenable: _settingsQuery,
              builder: (_, query, _) => search(query),
            )
          else
            search(_settingsQuery.value),
          SizedBox(height: EcjtuMetrics.pageHeaderGapFor(context)),
          if (!_searchSettings) ..._directoryHeader(),
          ValueListenableBuilder<String>(
            valueListenable: _settingsQuery,
            builder: (_, value, _) {
              final cells = _directoryRows(value.trim().toLowerCase());
              if (results == null || !listEquals(previous, cells)) {
                previous = cells;
                results = ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: Column(children: cells),
                );
              }
              return results!;
            },
          ),
          ..._directoryFooter(),
        ],
      ),
    );
  }

  Widget _directoryCell(
    SettingsSection? section,
    String label,
    bool showBottomBorder,
  ) {
    final deferBlur = _deferSearchBlur && section != null;
    return _directoryCells.putIfAbsent(
      (section, label, showBottomBorder, deferBlur),
      () {
        final cell = EcjtuMobileCell(
          label: label,
          onTap: () {
            if (!mounted || !widget.mobileHome) return;
            _changeSection(() {
              if (section == null) {
                unawaited(showUpdateDialog(context));
              } else {
                widget.onSelectSection?.call(section);
              }
            });
          },
          showBottomBorder: showBottomBorder,
        );
        // Tapping a result would otherwise dismiss the IME on pointer down.
        return deferBlur ? TextFieldTapRegion(child: cell) : cell;
      },
    );
  }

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

  Widget _buildCalendarSettings({bool directory = false}) {
    final showLink = (_settings.calendarSource == CalendarSource.wechat ||
            _showCalendarLinkForFocus) &&
        widget.account != null;
    return Column(
      children: [
        _controlRow(
          _SettingsField.calendar,
          _settings.calendarSource,
          nested: false,
          showBottomBorder: showLink,
          detail: '打开后显示日历，课程安排按所选系统读取',
          minHeight: 76,
          trailing: (current) => _SettingsSegmented<CalendarSource>(
            value: current,
            selectionStyle: _SettingsSegmentSelection.raised,
            options: [
              for (final source in CalendarSource.values)
                _SettingsOption(source, source.displayName),
            ],
            onChanged: (value) => unawaited(_selectCalendarSource(value)),
            onReselected: () =>
                unawaited(_selectCalendarSource(_settings.calendarSource)),
          ),
        ),
        if (showLink)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
            child: LayoutBuilder(
              builder: (context, constraints) => EcjtuTextField(
                key: directory ? null : _calendarLinkKey,
                controller: _calendarUrlController,
                focusNode: directory ? _directoryLinkFocus : _calendarUrlFocus,
                keyboardType: TextInputType.url,
                textInputAction: TextInputAction.done,
                maxLines: 1,
                textAlignVertical: TextAlignVertical.center,
                style: Theme.of(
                  context,
                ).textTheme.bodyMedium?.copyWith(fontSize: 14, height: 1.4),
                maxLength: 500,
                onSubmitted: (_) => unawaited(_saveCalendarUrl()),
                decoration: InputDecoration(
                  isDense: true,
                  hintStyle: const TextStyle(fontSize: 14, height: 1.4),
                  constraints: const BoxConstraints(minHeight: 38),
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 8,
                  ),
                  hintText: constraints.maxWidth >= 640
                      ? '微信关注公众号华交教务->绑定账号->发送日历两字->复制链接于此'
                      : '微信->华交教务->发送日历，获取链接后填写',
                  counterText: '',
                ),

                contextMenuBuilder: buildEcjtuPlatformTextContextMenu,
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildLoginSettings({bool showBottomBorder = false}) {
    final account = widget.account;
    final callback = widget.onAuthModeChanged;
    return SettingsRow(
      title: _SettingsField.login.title,
      showBottomBorder: showBottomBorder,
      minHeight: 58,
      trailing: callback == null
          ? _SettingsValueText(account?.authMode.displayName ?? '未登录')
          : _SettingsSegmented<AuthMode>(
              value: account?.authMode ?? AuthMode.mobile,
              optimistic: false,
              options: [
                for (final mode in AuthMode.values)
                  _SettingsOption(mode, mode.displayName),
              ],
              onChanged: _confirmAuthModeChange,
            ),
    );
  }

  Future<void> _confirmAuthModeChange(AuthMode mode) async {
    final account = widget.account;
    final callback = widget.onAuthModeChanged;
    if (_confirmingAuthMode ||
        callback == null ||
        account == null ||
        account.authMode == mode)
      return;
    _confirmingAuthMode = true;
    try {
      final confirmed = await showEcjtuDialog<bool>(
        context: context,
        builder: (dialogContext) => EcjtuDialog(
          title: const Text('切换登录系统'),
          content: Text('是否切换到${mode.displayName}？'),
          actions: [
            EcjtuDialogAction(
              label: '取消',
              onPressed: () => Navigator.of(dialogContext).pop(false),
            ),
            EcjtuDialogAction(
              label: '确定',
              onPressed: () => Navigator.of(dialogContext).pop(true),
            ),
          ],
        ),
      );
      if (!mounted ||
          confirmed != true ||
          widget.account?.studentId != account.studentId ||
          widget.account?.authMode != account.authMode)
        return;
      callback(mode);
    } finally {
      _confirmingAuthMode = false;
    }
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
              fontFamily: AppFontFamilyDetails.fromStorage(selected.storageValue),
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
          trailing: (current) => mobile
              ? CupertinoButton(
                  padding: EdgeInsets.zero,
                  minimumSize: const Size(44, 44),
                  onPressed: _selectDisplayFont,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Flexible(child: Text(current.label, maxLines: 1,
                        overflow: TextOverflow.ellipsis, style: TextStyle(
                          color: EcjtuColors.mutedFor(context),
                          fontSize: EcjtuMetrics.fontLabelFor(MediaQuery.sizeOf(context)),
                          fontWeight: FontWeight.w400,
                        ))),
                      const SizedBox(width: 8),
                      RotatedBox(quarterTurns: 3, child: EcjtuChevronGlyph(
                        size: 8, color: EcjtuColors.mutedFor(context),
                      )),
                    ],
                  ),
                )
              : SizedBox(
            width: 180,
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
    final account = widget.account;
    final manage =
        widget.onManageAccounts != null && widget.accountManagement == null;
    final signOut = widget.onSignOut != null;
    final add = (manage || signOut) &&
        _settings.experimentalMultiAccount &&
        widget.onAddAccount != null &&
        widget.accountManagement == null;
    return Column(
      children: [
        if (_showField(_SettingsField.recovery))
          _switchRow(
            _SettingsField.recovery,
            _settings.mobileDeviceRecovery,
            nested: false,
            showBottomBorder: manage || signOut,
            detail: '其他设备登录后恢复当前设备的连接',
            onChanged: (value) =>
                _update(_settings.copyWith(mobileDeviceRecovery: value)),
          ),
        if (manage || signOut) const SizedBox(height: 1),
        if (manage)
          _SettingsActionRow(
            title: _settings.experimentalMultiAccount ? '管理所有账户' : '管理账户',
            onTap: widget.onManageAccounts,
            showChevron: true,
            showBottomBorder: add || signOut,
          ),
        if (add)
          _SettingsActionRow(
            title: '添加账户',
            onTap: widget.onAddAccount,
            showChevron: true,
            showBottomBorder: signOut,
          ),
        if (signOut)
          _SettingsActionRow(
            title: _settings.experimentalMultiAccount ? '退出所有账号' : '退出账户',
            onTap: account == null ? null : _confirmSignOut,
            destructive: true,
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
      '成绩详情',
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
      'scoreDetails',
      'curriculum',
      'notices',
    ];
    final feature = features[_selectedCacheCategory];
    // Older preferences inherit their values from these two categories.
    // Capture only the untouched siblings when changing the parent value.
    Iterable<String> inherited(int category) =>
        category == 1 ? const ['notices'] : features.getRange(4, features.length - 1);
    final minutes = switch (_selectedCacheCategory) {
      1 => _settings.smartWorkCacheMinutes,
      2 => _settings.mobileAppsCacheMinutes,
      3 => _settings.academicCacheMinutes,
      >= 4 => _settings.cacheMinutesFor(feature),
      _ => _settings.calendarCacheMinutes,
    };
    final persistent = switch (_selectedCacheCategory) {
      1 => _settings.smartWorkCachePersistent,
      2 => _settings.mobileAppsCachePersistent,
      3 => _settings.academicCachePersistent,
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
          detail: switch (_selectedCacheCategory) {
            1 => '网络获取成功后，在这段时间内功能列表与个人信息不再重复获取',
            2 => '网络获取成功后，在这段时间内应用列表不再重复获取',
            >= 3 => '网络获取成功后，在这段时间内不再重复获取',
            _ => '网络获取成功后，在这段时间内不再重复获取日历',
          },
          trailing: (current) => _CacheDurationControl(
            value: current.minutes,
            onChanged: (value) => _update(switch (_selectedCacheCategory) {
              1 || 3 => _settings.copyWith(
                smartWorkCacheMinutes: _selectedCacheCategory == 1 ? value : null,
                academicCacheMinutes: _selectedCacheCategory == 3 ? value : null,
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
                  if (feature == 'scores')
                    'scoreDetails': _settings.cacheMinutesFor('scoreDetails'),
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
                items: {
                  0,
                  1,
                  3,
                  5,
                  7,
                  14,
                  30,
                  60,
                  90,
                  current,
                }.toList()..sort(),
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
          detail: '开启后重启应用不清除获取记录，时长内依旧使用缓存；时长一过自动获取照常执行',
          trailing: (current) => SettingsSwitch(
            value: current.persistent && current.enabled,
            onChanged: current.enabled
                ? (value) => _update(switch (_selectedCacheCategory) {
                    1 || 3 => _settings.copyWith(
                      smartWorkCachePersistent: _selectedCacheCategory == 1 ? value : null,
                      academicCachePersistent: _selectedCacheCategory == 3 ? value : null,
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
                      if (feature == 'scores')
                        'scoreDetails': _settings.cachePersistentFor('scoreDetails'),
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
          detail: '登录或切换账户后在后台更新一次',
          onChanged: _changeAutoRefresh,
        ),
        _switchRow(
          _SettingsField.studentRefresh,
          _settings.autoSmartWorkRefresh,
          detail: '登录或切换账户后在后台更新一次',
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
        _switchRow(
          _SettingsField.autoRelogin,
          _settings.autoRelogin,
          detail: '登录状态失效后自动恢复，再继续获取数据',
          onChanged: (value) => _update(_settings.copyWith(autoRelogin: value)),
        ),
        if ((Platform.isAndroid || Platform.isIOS) && widget.account != null)
          _RecentUsageSettings(key: ValueKey(widget.account!.studentId), account: widget.account!.studentId),
        _SettingsActionRow(
          title: '重新获取全部数据',
          onTap: _actionInProgress || widget.onRefreshHistoricalData == null
              ? null
              : _confirmRefreshHistoricalData,
        ),
        _SettingsActionRow(
          title: '导出成绩',
          trailingText: _scoresCopied ? '已复制' : 'CSV',
          onTap: _actionInProgress || widget.onExportScores == null
              ? null
              : _exportScores,
        ),
        _SettingsActionRow(
          title: '备份日记',
          trailingText: '导出',
          onTap: _actionInProgress || widget.diaryAccount.isEmpty
              ? null
              : () => _runAction(
                  () => exportDiaryBackup(
                    context,
                    widget.diaryStorage ?? DiaryStorage.instance,
                    widget.diaryAccount,
                    defaultPasswordLoader: widget.diaryPasswordLoader,
                  ),
                ),
        ),
        _SettingsActionRow(
          title: '恢复日记',
          trailingText: '导入',
          onTap: _actionInProgress || widget.diaryAccount.isEmpty
              ? null
              : () => _runAction(() async {
                  final message = await importDiaryBackup(
                    context,
                    widget.diaryStorage ?? DiaryStorage.instance,
                    widget.diaryAccount,
                  );
                  if (message.isNotEmpty)
                    await widget.onDiaryRestored?.call();
                  return message;
                }),
        ),
        _switchRow(
          _SettingsField.offline,
          _settings.offlineMode,
          showBottomBorder: false,
          detail: '仅查看本机已保存的数据',
          onChanged: (value) => _update(_settings.copyWith(offlineMode: value)),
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
        content: const Text('下次打开各数据页面时，将重新获取数据。按学期查询的页面会从最早的学期开始。'),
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
      return '已安排重新获取';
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
            onChanged: (value) => _update(_settings.copyWith(iosSwipeBack: value)),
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
        if (Platform.isWindows)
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
                Platform.isAndroid ||
                        (Platform.isIOS && !IosPlatform.info.isPad)
                    ? '日程表'
                    : '窗口适应',
              ),
            ],
            onChanged: (value) =>
                _update(_settings.copyWith(showAllScheduleViews: value)),
          ),
        ),
        if (RemoteFeatures.preview)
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

  void _saveCustomCalendar() {
    final value = _customCalendarController.text.trim();
    final uri = Uri.tryParse(value);
    if (value.isNotEmpty &&
        (uri == null ||
            !['http', 'https'].contains(uri.scheme) ||
            uri.host.isEmpty)) {
      setState(() => _customCalendarError = '请输入有效的 HTTP 或 HTTPS 地址');
      return;
    }
    setState(() => _customCalendarError = null);
    _update(_settings.copyWith(customCalendarUrl: value));
  }

  Future<void> _showCustomCalendarFormats() => _showSettingsDialog<void>(
    builder: (_) => EcjtuDialog(
      title: const Text('自定义日历接口'),
      content: const SingleChildScrollView(
        child: SelectableText(
          '叠加：保留原日历，将自定义课程或事项加入当天安排。\n'
          '替换：当天安排由自定义接口提供。\n\n'
          '接口使用 GET 请求，自动附加 date=YYYY-MM-DD，保留地址原有参数。\n\n'
          '课程/事项 JSON\n'
          '{"events":[{"type":"course","title":"程序设计","date":"2026-10-02","sections":"1-2","classroom":"31-502","teacher":"张老师"},{"type":"course","title":"数据结构","date":"2026-10-02","startTime":"14:30","endTime":"16:10","classroom":"31-502"},{"title":"读书","start":"2026-10-02T18:30:00+08:00","end":"2026-10-02T19:30:00+08:00","location":"图书馆"}]}\n'
          '也可以直接返回数组。课程使用 type=course，可提供 sections/classSpan 或 sectionStart、sectionEnd；只提供 startTime、endTime 时会按日期、教室和校内作息推算节次。课程名支持 title、courseName、course，教师和教室支持常见中英文字段。普通事项需要 title、start，可选 end、location、description；全天事项设置 allDay=true。\n\n'
          'ICS\n'
          'BEGIN:VCALENDAR\nVERSION:2.0\nBEGIN:VEVENT\nSUMMARY:读书\nDTSTART:20261002T140000\nDTEND:20261002T150000\nEND:VEVENT\nEND:VCALENDAR\n'
          '支持全天、跨天、UTC（Z）、本地时间及 Asia/Shanghai、Asia/Taipei、Asia/Hong_Kong 时区。重复事项支持 DAILY、WEEKLY，以及 INTERVAL、BYDAY、UNTIL、COUNT、EXDATE。ICS 课程可添加 X-ECJTU-TYPE:course、X-ECJTU-SECTIONS:1-2、X-ECJTU-TEACHER:张老师；未给节次时会按 DTSTART、DTEND 和 LOCATION 推算。其他重复规则请在接口端展开为独立事项。\n\n'
          '教务 JSON\n'
          '{"weekcalendarpojoList":[{"course":"程序设计","classSpan":"1-2","weekDay":"星期五","classRoom":"31-502","teacherName":"张老师","weekSpan":"1-16"}]}\n'
          'weekcalendarpojoList 必须为数组；每条课程需要 course 和 classSpan，其他字段可选。空数组代表当天无课程。\n\n'
          '微信 HTML\n'
          '使用微信日历页面结构：li 内包含节次（如 1-2节）、课程名，以及教师、教室等字段。页面中的学期、教学周和星期信息可一并解析。',

          contextMenuBuilder: buildEcjtuPlatformTextContextMenu,
        ),
      ),
    ),
  );

  Widget _buildCalendarFallbackSettings() {
    final terms = _termOptions;
    final selectedTerm = terms.contains(_settings.manualSemester)
        ? _settings.manualSemester
        : terms.first;
    return Column(
      children: [
        _switchRow(
          _SettingsField.customCalendar,
          _settings.customCalendarEnabled,
          onChanged: (value) =>
              _update(_settings.copyWith(customCalendarEnabled: value)),
        ),
        if (_showField(_SettingsField.customMode)) ...[
          _controlRow(
            _SettingsField.customMode,
            _settings.customCalendarMode,
            trailing: (current) => !EcjtuMetrics.phoneLayout(context)
                ? SizedBox(
                    width: 180,
                    child: EcjtuSelectBox<CustomCalendarMode>(
                      value: current,
                      items: CustomCalendarMode.values,
                      labelBuilder: (value) =>
                          value == CustomCalendarMode.overlay ? '叠加' : '替换',
                      onChanged: (value) => _update(
                        _settings.copyWith(customCalendarMode: value),
                      ),
                    ),
                  )
                : _SettingsSegmented<CustomCalendarMode>(
                    value: current,
                    options: const [
                      _SettingsOption(CustomCalendarMode.overlay, '叠加'),
                      _SettingsOption(CustomCalendarMode.replace, '替换'),
                    ],
                    onChanged: (value) =>
                        _update(_settings.copyWith(customCalendarMode: value)),
                  ),
          ),
          SettingsRow(
            title: _SettingsField.customFormat.title,
            nested: true,
            trailingMinWidth: 360,
            trailing: SizedBox(
              width: 360,
              child: Row(
                children: [
                  Expanded(
                    child: EcjtuSelectBox<CustomCalendarFormat>(
                      value: _settings.customCalendarFormat,
                      items: CustomCalendarFormat.values,
                      labelBuilder: (value) => switch (value) {
                        CustomCalendarFormat.eventsJson => '课程/事项 JSON',
                        CustomCalendarFormat.ics => 'ICS 日历',
                        CustomCalendarFormat.wechatHtml => '微信 HTML',
                        CustomCalendarFormat.academicJson => '教务 JSON',
                      },
                      onChanged: (value) => _update(
                        _settings.copyWith(customCalendarFormat: value),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  EcjtuDialogAction(
                    onPressed: _showCustomCalendarFormats,
                    label: '查看格式说明',
                  ),
                ],
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 14),
            child: EcjtuTextField(
              controller: _customCalendarController,
              focusNode: _customCalendarFocus,
              keyboardType: TextInputType.url,
              textInputAction: TextInputAction.done,
              onSubmitted: (_) => _saveCustomCalendar(),
              decoration: InputDecoration(
                isDense: EcjtuMetrics.phoneLayout(context),
                contentPadding: EcjtuMetrics.phoneLayout(context)
                    ? const EdgeInsets.symmetric(horizontal: 10, vertical: 8)
                    : null,
                hintText: '接口地址',
                errorText: _customCalendarError,
              ),

              contextMenuBuilder: buildEcjtuPlatformTextContextMenu,
            ),
          ),
        ],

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
            title: '用户协议',
            showChevron: true,
            onTap: () =>
                _showLegalDocument(authenticationLegalDocuments['terms']!),
          ),
          _AboutSettingsActionRow(
            title: '隐私政策',
            showChevron: true,
            onTap: () =>
                _showLegalDocument(authenticationLegalDocuments['privacy']!),
          ),
          _AboutSettingsActionRow(
            title: '个人信息收集清单',
            showChevron: true,
            onTap: _showPersonalInformationList,
          ),
          _AboutSettingsActionRow(
            title: '开源软件声明',
            showChevron: true,
            onTap: _showOpenSourceNotices,
          ),
          _AboutSettingsActionRow(
            title: '清除缓存',
            showChevron: true,
            onTap: _actionInProgress || widget.onClearCache == null
                ? null
                : _clearCache,
          ),
          if (_fullDeveloperModeAvailable) _fullDeveloperModeEntry(),
          AiProtectedControls(
            child: _AboutSettingsActionRow(
              title: '版本号',
              trailingText: AppEdition.displayVersionLabel,
              onTap: handleVersionTap,
            ),
          ),
          if (AppEdition.hasUpdateSettings &&
              (Platform.isAndroid || Platform.isWindows))
            ListenableBuilder(
              listenable: Platform.isAndroid
                  ? AndroidUpdateService.instance
                  : WindowsUpdateService.instance,
              builder: (context, _) => _AboutSettingsActionRow(
                title: '软件更新',
                trailingText:
                    (Platform.isAndroid
                            ? AndroidUpdateService.instance
                            : WindowsUpdateService.instance)
                        .hasPending
                    ? '待安装'
                    : null,
                showChevron: true,
                onTap: () => showUpdateDialog(context),
              ),
            ),
        ],
      ),
    );
  }

  List<Widget> _aboutLinks() => [
    for (final entry in const <(SettingsSection, String)>[
      (SettingsSection.terms, '用户协议'),
      (SettingsSection.privacy, '隐私政策'),
      (SettingsSection.personalInformation, '个人信息收集清单'),
      (SettingsSection.openSource, '开源软件声明'),
    ])
      EcjtuMobileCell(
        label: entry.$2,
        showBottomBorder: true,
        onTap: () {
          if (mounted && widget.focusSection == SettingsSection.about) {
            _changeSection(() => widget.onSelectSection?.call(entry.$1));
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
      if (mounted && identical(_settings, settings) &&
          account == widget.account?.studentId) {
        widget.onSettingsChanged(settings);
      }
    });
  }

  Future<void> _selectCalendarSource(CalendarSource source) async {
    if (_showCalendarLinkForFocus) {
      _calendarUrlFocus.unfocus();
      setState(() => _showCalendarLinkForFocus = false);
    }
    if (_actionInProgress || source == _settings.calendarSource) return;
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
      if (!mounted || resolved == null) return;
      _update(
        _settings.copyWith(
          calendarSource: resolved,
          calendarSourceExplicit: resolved == source,
          calendarSourceMigrated: true,
        ),
      );
    } catch (error) {
      if (mounted) _showMessage(_errorText(error));
    } finally {
      if (mounted) setState(() => _actionInProgress = false);
    }
  }

  String _errorText(Object error) =>
      error.toString().replaceFirst('Bad state: ', '');

  void handleVersionTap() {
    _developerTapCount += 1;
    if (_developerTapCount < 10) return;
    _developerTapCount = 0;
    unawaited(_showExperimentalFeatures());
  }

  Future<void> _editDesktopDevice() async {
    var model = DeveloperApiConfig.desktopDevice;
    var brand = DeveloperApiConfig.brandForDevice(model);
    final result = await showEcjtuDialog<String>(
      context: context,
      builder: (dialogContext) => AiProtectedControls(
        child: StatefulBuilder(
          builder: (context, refresh) => EcjtuDialog(
            title: const Text('移动应用设备'),
            maxWidth: 480,
            content: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                SettingsRow(
                  title: '品牌',
                  nested: true,
                  trailing: SizedBox(
                    width: 210,
                    child: EcjtuSelectBox<String>(
                      value: brand,
                      items: DeveloperApiConfig.desktopBrands,
                      labelBuilder: (value) => value,
                      onChanged: (value) => refresh(() {
                        brand = value;
                        model = DeveloperApiConfig.devicesForBrand(value).first;
                      }),
                    ),
                  ),
                ),
                SettingsRow(
                  title: '机型',
                  nested: true,
                  trailing: SizedBox(
                    width: 210,
                    child: EcjtuSelectBox<String>(
                      value: model,
                      items: DeveloperApiConfig.devicesForBrand(brand),
                      labelBuilder: (value) => value,
                      onChanged: (value) => refresh(() => model = value),
                    ),
                  ),
                ),
              ],
            ),
            actions: [
              EcjtuDialogAction(
                label: '取消',
                onPressed: () => Navigator.pop(dialogContext),
              ),
              EcjtuDialogAction(
                label: '保存',
                onPressed: () => Navigator.pop(dialogContext, model),
              ),
            ],
          ),
        ),
      ),
    );
    if (result != null) await DeveloperApiConfig.selectDesktopDevice(result);
  }

  Future<void> _showExperimentalFeatures({BuildContext? presentationContext}) async {
    _httpProxyController.text = _settings.httpProxy;
    await showEcjtuDialog<void>(
      context: presentationContext ?? context,
      builder: (dialogContext) => AiProtectedControls(
        child: StatefulBuilder(
          builder: (context, setDialogState) => EcjtuDialog(
            title: const Text('实验性开发者模式'),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Align(
                  alignment: Alignment.centerLeft,
                  child: Text('开发与实验性功能'),
                ),
                SettingsRow(
                  title: '原版登录系统',
                  nested: true,
                  trailing: SettingsSwitch(
                    value: _settings.originalLoginSystem,
                    onChanged: (value) {
                      _update(
                        _settings.copyWith(originalLoginSystem: value),
                      );
                      setDialogState(() {});
                    },
                  ),
                ),
                SettingsRow(
                  title: '多账号管理',
                  nested: true,
                  trailing: SettingsSwitch(
                    value: _settings.experimentalMultiAccount,
                    onChanged: (value) {
                      _update(
                        _settings.copyWith(experimentalMultiAccount: value),
                      );
                      setDialogState(() {});
                    },
                  ),
                ),
                if (Platform.isWindows)
                  SettingsRow(
                    title: '移动应用设备',
                    detail: DeveloperApiConfig.desktopDevice,
                    nested: true,
                    trailing: EcjtuDialogAction(
                      label: '更改',
                      onPressed: () async {
                        await _editDesktopDevice();
                        if (dialogContext.mounted) setDialogState(() {});
                      },
                    ),
                  ),
                SettingsRow(
                  title: '演示模式（Dev）',
                  detail: '使用演示身份展示脱敏后的数据',
                  nested: true,
                  trailing: SettingsSwitch(
                    value: _settings.experimentalDemoMode,
                    onChanged: (value) {
                      _update(_settings.copyWith(experimentalDemoMode: value));
                      setDialogState(() {});
                    },
                  ),
                ),
                SettingsRow(
                  title: '网络代理（Beta）',
                  detail:
                      Platform.isWindows &&
                          (_settings.networkRouteMode !=
                                  WebViewRuntime.activeNetworkRouteMode ||
                              (_settings.networkRouteMode ==
                                      NetworkRouteMode.httpProxy &&
                                  _settings.httpProxy !=
                                      WebViewRuntime.activeHttpProxy))
                      ? '重启应用后生效'
                      : _settings.networkRouteMode == NetworkRouteMode.direct
                      ? '跳过系统 HTTP/HTTPS 代理'
                      : _settings.networkRouteMode == NetworkRouteMode.system
                      ? '使用系统网络代理设置'
                      : '通过指定的 HTTP 代理连接',
                  nested: true,
                  trailing: _SettingsSegmented<NetworkRouteMode>(
                    value: _settings.networkRouteMode,
                    options: [
                      for (final mode in NetworkRouteMode.values)
                        _SettingsOption(mode, mode.displayName),
                    ],
                    onChanged: (value) {
                      _update(_settings.copyWith(networkRouteMode: value));
                      setDialogState(() {});
                    },
                  ),
                ),
                if (_settings.networkRouteMode == NetworkRouteMode.httpProxy)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 8, 20, 14),
                    child: _ProxyServerEditor(controller: _httpProxyController),
                  ),
              ],
            ),
            actions: [
              EcjtuDialogAction(
                label: '确认',
                onPressed: () async {
                  if (_settings.networkRouteMode ==
                      NetworkRouteMode.httpProxy) {
                    final saved = await _saveHttpProxy();
                    if (!saved) return;
                  }
                  if (!dialogContext.mounted) return;
                  Navigator.of(dialogContext).pop();
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  bool get _fullDeveloperModeAvailable =>
      AppEdition.supportsFullDeveloperMode && _settings.fullDeveloperMode;

  Widget _fullDeveloperModeEntry() => AiProtectedControls(
    child: EcjtuMetrics.phoneLayout(context)
        ? _SettingsPanel(
            child: EcjtuMobileCell(
              label: '开发者模式',
              onTap: _openFullDeveloperMode,
            ),
          )
        : _AboutSettingsActionRow(
            title: '开发者模式',
            showChevron: true,
            onTap: _openFullDeveloperMode,
          ),
  );

  Widget _developerPage(BuildContext pageContext, {ScrollController? scroll}) =>
      AiProtectedControls(
        child: DeveloperModePage(
          controller: scroll,
          showRetiredMobileApps: _settings.showRetiredMobileApps,
          onRetiredMobileAppsChanged: (value) =>
              _update(_settings.copyWith(showRetiredMobileApps: value)),
          inspectAiCatalog: widget.inspectAiCatalog,
          onOpenExistingControls: () => _showExperimentalFeatures(
            presentationContext: pageContext,
          ),
        ),
      );

  Widget _developerTopAction() => AiProtectedControls(
    child: DeveloperModePage.topAction(_developerScroll),
  );

  Widget _mobileDeveloperPage(BuildContext context) {
    final body = Builder(
      builder: (pageContext) => _developerPage(pageContext, scroll: _developerScroll),
    );
    if (_sheet) return body;
    final metrics = EcjtuMetrics.columnForContext(context, MediaQuery.sizeOf(context));
    return Column(
      children: [
        Padding(
          padding: EdgeInsets.fromLTRB(
            metrics.horizontalPadding, metrics.topPadding, metrics.horizontalPadding, 0,
          ),
          child: _phoneHeading(
            '开发者模式',
            backLabel: '返回数据管理',
            onBack: _closeDeveloperMode,
            trailing: _developerTopAction(),
          ),
        ),
        Expanded(child: body),
      ],
    );
  }

  void _closeDeveloperMode() {
    if (!mounted || !_developerOpen) return;
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() => _developerOpen = false);
  }

  Future<void> _openFullDeveloperMode() async {
    if (!mounted || !_fullDeveloperModeAvailable || _developerOpen) return;
    if (EcjtuMetrics.phoneLayout(context)) {
      if (widget.mobileHome || !widget.visible ||
          (widget.focusSection != null && widget.focusSection != SettingsSection.data)) {
        return;
      }
      _changeSection(() => setState(() => _developerOpen = true));
      return;
    }
    await Navigator.of(context, rootNavigator: true).push<void>(
      MaterialPageRoute(builder: (routeContext) => _developerPage(routeContext)),
    );
  }

  Future<bool> _saveHttpProxy() async {
    final value = _httpProxyController.text.trim();
    final uri = Uri.tryParse(value.contains('://') ? value : 'http://$value');
    if (value.isEmpty ||
        uri == null ||
        !const {'http', 'https'}.contains(uri.scheme.toLowerCase()) ||
        uri.host.isEmpty ||
        !uri.hasPort ||
        uri.port < 1 ||
        uri.port > 65535 ||
        (uri.path.isNotEmpty && uri.path != '/') ||
        uri.hasQuery ||
        uri.hasFragment) {
      _showMessage('请输入有效的 HTTP/HTTPS 代理服务器和端口');
      return false;
    }
    final normalized = uri.replace(path: '').toString();
    _httpProxyController.text = normalized;
    final unlock = developerUnlockForProxy(uri);
    if (unlock != DeveloperUnlock.none) {
      final fullMode = unlock == DeveloperUnlock.fullMode;
      if (fullMode) {
        await SettingsStorage().unlockFullDeveloperMode();
        if (!mounted) return false;
      }
      _httpProxyController.clear();
      _update(
        _settings.copyWith(
          dataControlsUnlocked: true,
          fullDeveloperMode: _settings.fullDeveloperMode || fullMode,
          networkRouteMode: NetworkRouteMode.direct,
          httpProxy: '',
        ),
      );
      return true;
    }
    _update(_settings.copyWith(httpProxy: normalized));
    return true;
  }

  Future<void> _exportScores() async {
    final callback = widget.onExportScores;
    if (callback == null) return;
    await _runAction(() async {
      final csv = await callback();
      if (csv == null || csv.isEmpty) return '暂无可导出的成绩';
      final path = await saveNativeDocument(
        Uint8List.fromList(utf8.encode(csv)),
        'ecjtu-scores.csv',
        mimeType: 'text/csv',
      );
      if (path == null) return '';
      if (mounted) setState(() => _scoresCopied = false);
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
        content: const Text('将清除本机保存的实验、业务和页面缓存。账号设置不会被清除。'),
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

  Future<void> _confirmSignOut() async {
    final confirmed = await showDialog<bool>(
      context: context,
      useRootNavigator: !EcjtuPaneDialogScope.contains(context),
      builder: (context) => EcjtuDialog(
        title: Text(_settings.experimentalMultiAccount ? '退出所有账号' : '退出账号'),
        content: Text(
          _settings.experimentalMultiAccount
              ? '将删除本机保存的所有账号、密码和账号数据。'
              : '将删除当前账号在本机保存的密码和账号数据。',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('退出'),
          ),
        ],
      ),
    );
    if (mounted && confirmed == true) widget.onSignOut?.call();
  }

  Future<void> _runAction(Future<String> Function() action) async {
    if (_actionInProgress) return;
    setState(() => _actionInProgress = true);
    try {
      final message = await action();
      if (mounted && message.isNotEmpty) _showMessage(message);
    } catch (error) {
      if (mounted) _showMessage('操作失败：$error');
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

  Future<void> _showLegalDocument(AuthenticationLegalDocument document) async {
    final size = MediaQuery.sizeOf(context);
    await _showSettingsDialog<void>(
      builder: (context) => EcjtuDialog(
        title: Text(document.title),
        scrollContent: false,
        maxWidth: 840,
        content: SizedBox(
          height: (size.height - 180).clamp(320.0, 680.0),
          child: _SettingsLegalDocument(document: document),
        ),
        actions: [
          FilledButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('知道了'),
          ),
        ],
      ),
    );
  }

  Future<void> _showPersonalInformationList() {
    return _showLegalDocument(_personalInformationDocument);
  }

  AuthenticationLegalDocument get _personalInformationDocument => appInformationList;

  Future<void> _showDonation() async {
    await _showSettingsDialog<void>(
      builder: (context) => const _DonationDialog(),
    );
  }

  Future<T?> _showSettingsDialog<T>({required WidgetBuilder builder}) {
    return showEcjtuDialog<T>(context: context, builder: builder);
  }

  void _showMessage(String message) {
    showEcjtuFeedback(context, message);
  }
}

class _SettingsLegalDocument extends StatelessWidget {
  const _SettingsLegalDocument({required this.document, this.embedded = false});

  final AuthenticationLegalDocument document;
  final bool embedded;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final ink = EcjtuColors.textFor(context);
    final muted = EcjtuColors.mutedFor(context);
    final border = EcjtuColors.borderFor(context);
    final content = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _lead(context, document.subtitle, dark),
        const SizedBox(height: 12),
        _lead(context, document.lead, dark),
        for (final section in document.sections) ...[
          const SizedBox(height: 20),
          Text(
            section.title,
            style: TextStyle(
              color: ink,
              fontSize: 15,
              fontWeight: FontWeight.w700,
              height: 1.45,
            ),
          ),
          const SizedBox(height: 10),
          for (var index = 0; index < section.blocks.length; index++) ...[
            if (index > 0) const SizedBox(height: 10),
            _block(context, section.blocks[index], dark, ink, muted, border),
          ],
        ],
      ],
    );
    return SelectionArea(
      child: embedded
          ? Padding(padding: const EdgeInsets.all(20), child: content)
          : EcjtuDocumentScrollView(
              padding: const EdgeInsets.only(right: 8),
              child: content,
            ),

      contextMenuBuilder: buildEcjtuPlatformSelectionContextMenu,
    );
  }

  Widget _lead(BuildContext context, String text, bool dark) => Container(
    width: double.infinity,
    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
    decoration: BoxDecoration(
      color: EcjtuColors.surfaceFrom(
        context,
        (dark ? const Color(0xFF122942) : const Color(0xFFF2F8FC)),
      ),
      border: Border(
        left: BorderSide(
          color: dark ? const Color(0xFF61ADFF) : const Color(0xFF1976B8),
          width: 3,
        ),
      ),
    ),
    child: Text(text, style: const TextStyle(fontSize: 13, height: 1.7)),
  );

  Widget _block(
    BuildContext context,
    AuthenticationLegalBlock block,
    bool dark,
    Color ink,
    Color muted,
    Color border,
  ) {
    final bodyStyle = TextStyle(color: muted, fontSize: 13, height: 1.75);
    return switch (block.type) {
      AuthenticationLegalBlockType.paragraph => Text(
        block.text,
        style: bodyStyle,
      ),
      AuthenticationLegalBlockType.list => Column(
        children: [
          for (final item in block.items)
            Padding(
              padding: const EdgeInsets.only(bottom: 7),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('•', style: bodyStyle),
                  const SizedBox(width: 7),
                  Expanded(child: Text(item, style: bodyStyle)),
                ],
              ),
            ),
        ],
      ),
      AuthenticationLegalBlockType.table => Container(
        decoration: BoxDecoration(
          border: Border.all(color: border),
          borderRadius: BorderRadius.circular(6),
        ),
        clipBehavior: Clip.antiAlias,
        child: Table(
          border: TableBorder(
            horizontalInside: BorderSide(color: border),
            verticalInside: BorderSide(color: border),
          ),
          defaultVerticalAlignment: TableCellVerticalAlignment.top,
          children: [
            TableRow(
              decoration: BoxDecoration(
                color: EcjtuColors.surfaceFrom(
                  context,
                  (dark ? const Color(0xFF162C45) : const Color(0xFFEEF6FB)),
                ),
              ),
              children: [
                for (final value in block.columns)
                  _tableCell(value, ink, FontWeight.w700),
              ],
            ),
            for (final row in block.rows)
              TableRow(
                children: [
                  for (final value in row)
                    _tableCell(value, muted, FontWeight.w500),
                ],
              ),
          ],
        ),
      ),
    };
  }

  Widget _tableCell(String value, Color color, FontWeight weight) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 8),
    child: Text(
      value,
      style: TextStyle(
        color: color,
        fontSize: 12,
        fontWeight: weight,
        height: 1.55,
      ),
    ),
  );
}

BoxDecoration _settingsFrame(
  BuildContext context, {
  required Color color,
  required double radius,
  Color? outline,
}) {
  if (outline == null) {
    return EcjtuFlatRectangle(
      color: color,
      radius: radius,
    );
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
  Widget build(BuildContext context) => _table ??= Builder(builder: _buildTable);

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

class _SettingsDirectory extends StatefulWidget {
  const _SettingsDirectory({
    required this.controller,
    required this.searching,
    required this.progress,
    required this.cover,
    required this.summary,
    required this.directory,
  });

  final ScrollController controller;
  final bool searching;
  final Animation<double> progress;
  final ProxyAnimation cover;
  final Widget summary, directory;

  @override
  State<_SettingsDirectory> createState() => _SettingsDirectoryState();
}

class _SettingsDirectoryState extends State<_SettingsDirectory> {
  final _summaryKey = GlobalKey();
  double _travel = 0;

  @override
  void initState() {
    super.initState();
    widget.progress.addStatusListener(_settled);
  }


  void _settled(AnimationStatus status) {
    if (status.isCompleted || status.isDismissed) setState(() {});
  }

  @override
  void didUpdateWidget(_SettingsDirectory oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.searching != widget.searching) {
      final box = _summaryKey.currentContext?.findRenderObject();
      if (box is RenderBox && box.hasSize) {
        _travel = box.size.height - MobileSheetHeader.searchHeight;
      }
    }
  }

  @override
  void dispose() {
    widget.progress.removeStatusListener(_settled);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // Lay out the destination once. The summary ends at the first row and
    // paints above its zero-height slot while the viewport slides into place.
    final progress = widget.progress;
    final compact = !progress.isDismissed;
    final viewport = ClipRect(
      clipper: _DirectoryClip(progress),
      child: AnimatedBuilder(
        animation: progress,
        builder: (_, child) => Transform.translate(
          offset: Offset(0, compact ? _travel * (1 - progress.value) : 0),
          child: child,
        ),
        child: RepaintBoundary(
          child: _SheetSettingsList(
            controller: widget.controller,
            before: Padding(
              padding: EdgeInsets.only(
                top: compact ? MobileSheetHeader.searchHeight : 0,
              ),
              child: Align(
                alignment: Alignment.bottomCenter,
                heightFactor: compact ? 0 : 1,
                child: Offstage(
                  offstage: progress.isCompleted,
                  child: IgnorePointer(
                    ignoring: widget.searching,
                    child: FadeTransition(
                      opacity: ReverseAnimation(progress.drive(
                        CurveTween(curve: MobileSheetHeader.searchClearance),
                      )),
                      child: RepaintBoundary(key: _summaryKey, child: widget.summary),
                    ),
                  ),
                ),
              ),
            ),
            directory: widget.directory,
          ),
        ),
      ),
    );
    // Only the header binding depends on route changes during a push or swipe.
    return Builder(builder: (context) {
      widget.cover.parent = ModalRoute.of(context)?.secondaryAnimation;
      return viewport;
    });
  }
}

class _DirectoryClip extends CustomClipper<Rect> {
  const _DirectoryClip(this.progress) : super(reclip: progress);
  final Animation<double> progress;

  @override
  Rect getClip(Size size) => Rect.fromLTRB(
    0,
    progress.status.isAnimating
        ? MobileSheetViewport.inset +
            MobileSheetHeader.searchHeight *
                MobileSheetHeader.searchClearance.transform(progress.value)
        : 0,
    size.width,
    size.height,
  );

  @override
  bool shouldReclip(_DirectoryClip oldClipper) => progress != oldClipper.progress;
}

class _SheetSettingsList extends StatelessWidget {
  const _SheetSettingsList({
    super.key,
    required this.controller,
    this.rows = const [],
    this.before,
    this.after,
    this.directory,
  });

  final ScrollController controller;
  final List<Widget> rows;
  final Widget? before, after, directory;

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
            child: before == null || directory != null ? before : RepaintBoundary(child: before),
          ),
        ),
        if (directory != null)
          directory!
        else if (rows.isNotEmpty)
          _group(context),
        if (after != null) SliverToBoxAdapter(child: after),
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

class _SettingsGroupState extends State<_SettingsGroup>
    with SingleTickerProviderStateMixin {
  bool _expanded = false;
  late final _motion = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 245),
    reverseDuration: const Duration(milliseconds: 210),
  );
  late final _size = _motion.drive(CurveTween(curve: Curves.easeInOutCubic));
  late final _rotation = _size.drive(Tween<double>(begin: 0, end: .5));

  void _toggle() {
    setState(() => _expanded = !_expanded);
    if (MediaQuery.disableAnimationsOf(context)) {
      _motion.value = _expanded ? 1 : 0;
    } else {
      _expanded ? _motion.forward() : _motion.reverse();
    }
  }

  @override
  void dispose() {
    _motion.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        border: SettingsRow.separator(
          EcjtuColors.borderFrom(context, Theme.of(context).brightness == Brightness.dark
              ? EcjtuColors.darkBorder : const Color(0xFFEAECF0)),
          visible: widget.showBottomBorder,
        ),
      ),
      child: Column(children: [
        Semantics(
          expanded: _expanded,
          button: true,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: _toggle,
            child: SettingsRow(
              title: widget.title,
              nested: true,
              showBottomBorder: false,
              trailing: RotationTransition(
                turns: _rotation,
                child: EcjtuChevronGlyph(color: EcjtuColors.mutedFor(context)),
              ),
            ),
          ),
        ),
        AnimatedBuilder(
          animation: _motion,
          builder: (_, child) => _motion.isDismissed
              ? const SizedBox.shrink()
              : SizeTransition(
                  sizeFactor: _size,
                  alignment: Alignment.topCenter,
                  child: child,
                ),
          child: ExcludeSemantics(
            excluding: !_expanded,
            child: IgnorePointer(
              ignoring: !_expanded,
              child: SizedBox(width: double.infinity, child: widget.child),
            ),
          ),
        ),
      ]),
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
          borderRadius: BorderRadius.circular(CupertinoSheetRoute.hasParentSheet(context) ? 22 : 8),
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
    this.destructive = false,
    this.showBottomBorder = true,
  });

  final bool showBottomBorder;
  final String title;
  final String? trailingText;
  final bool showChevron;
  final VoidCallback? onTap;
  final bool destructive;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final titleColor = destructive
        ? (dark ? const Color(0xFFFF9B91) : const Color(0xFFB42318))
        : (EcjtuColors.textFor(context));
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

class _SettingsValueText extends StatelessWidget {
  const _SettingsValueText(this.value);

  final String value;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Text(
      value,
      textAlign: TextAlign.right,
      style: TextStyle(
        color: EcjtuColors.mutedFor(context),
        fontSize: 12,
        fontWeight: FontWeight.w500,
      ),
    );
  }
}

class _SettingsAccountSummary extends StatelessWidget {
  const _SettingsAccountSummary({required this.label, this.detail, this.state});

  final String label;
  final String? detail;
  final String? state;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: TextStyle(
                  color: EcjtuColors.textFor(context),
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                ),
              ),
              if (detail != null) ...[
                const SizedBox(height: 2),
                Text(
                  detail!,
                  style: TextStyle(
                    color: EcjtuColors.mutedFor(context),
                    fontSize: 13,
                    fontWeight: FontWeight.w400,
                  ),
                ),
              ],
            ],
          ),
        ),
        if (state != null) ...[
          const SizedBox(width: 16),
          _SettingsValueText(state!),
        ],
      ],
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
    this.onReselected,
  });

  final T value;
  final List<_SettingsOption<T>> options;
  final ValueChanged<T> onChanged;
  final _SettingsSegmentSelection selectionStyle;
  final bool optimistic;
  final VoidCallback? onReselected;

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
      widget.onReselected?.call();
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
    final nativeTrack = NativeBackdrop.enabled &&
        Theme.of(context).platform == TargetPlatform.android &&
        !MediaQuery.disableAnimationsOf(context) && !MediaQuery.highContrastOf(context);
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
    final glass = EcjtuMetrics.phoneLayout(context) &&
        !IosPlatform.usesNativeTabs && !MediaQuery.highContrastOf(context);
    final host = glass && NativeBackdrop.enabled &&
        Theme.of(context).platform == TargetPlatform.android &&
        !MediaQuery.disableAnimationsOf(context);
    final fraction = _glassFraction ?? ((_draft ?? widget.value) - 90) / 40;
    final value = (90 + 40 * fraction).round();
    Widget track(Widget child) => host ? _glassTrack(child) : GestureDetector(
      key: _trackKey,
      behavior: HitTestBehavior.opaque,
      onHorizontalDragStart: _start,
      onHorizontalDragUpdate: (details) => _move(details.globalPosition.dx),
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
                        increasedValue: value < 130 ? '${value + 1}%' : null,
                        decreasedValue: value > 90 ? '${value - 1}%' : null,
                        onIncrease: value < 130 ? () => widget.onChanged(value + 1) : null,
                        onDecrease: value > 90 ? () => widget.onChanged(value - 1) : null,
                        child: SizedBox(height: 48, width: double.infinity,
                          child: KyantControl.slider(fraction,
                              Theme.of(context).colorScheme.primary, null,
                              sliderPressed: host ? _glassPointer != null : null,
                              onSlide: host ? null : (v) => _preview((90 + v * 40).round()))),
                      ),
                    )
                  : IgnorePointer(
                child: Slider(
                  value: value.toDouble(),
                  min: 90,
                  max: 130,
                  padding: const EdgeInsets.symmetric(horizontal: 24),
                  semanticFormatterCallback: (next) => '${next.round()}%',
                  focusNode: _sliderFocus,
                  onChanged: (next) => widget.onChanged(next.round()),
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

class _ProxyServerEditor extends StatefulWidget {
  const _ProxyServerEditor({required this.controller});

  final TextEditingController controller;

  @override
  State<_ProxyServerEditor> createState() => _ProxyServerEditorState();
}

class _ProxyServerEditorState extends State<_ProxyServerEditor> {
  late String _scheme;
  late final TextEditingController _host;
  late final TextEditingController _port;
  late final TextEditingController _username;
  late final TextEditingController _password;
  bool _showPassword = false;

  @override
  void initState() {
    super.initState();
    final value = widget.controller.text.trim();
    final uri = Uri.tryParse(value.contains('://') ? value : 'http://$value');
    _scheme = uri?.scheme.toLowerCase() == 'https' ? 'https' : 'http';
    _host = TextEditingController(text: uri?.host ?? '');
    _port = TextEditingController(
      text: uri != null && uri.hasPort ? '${uri.port}' : '',
    );
    final userInfo = uri?.userInfo ?? '';
    final separator = userInfo.indexOf(':');
    _username = TextEditingController(
      text: Uri.decodeComponent(
        separator < 0 ? userInfo : userInfo.substring(0, separator),
      ),
    );
    _password = TextEditingController(
      text: separator < 0
          ? ''
          : Uri.decodeComponent(userInfo.substring(separator + 1)),
    );
    _sync();
  }

  @override
  void dispose() {
    _host.dispose();
    _port.dispose();
    _username.dispose();
    _password.dispose();
    super.dispose();
  }

  void _sync() {
    final host = _host.text.trim();
    final port = int.tryParse(_port.text.trim());
    final username = _username.text;
    final password = _password.text;
    final credentials = username.isEmpty
        ? ''
        : '${Uri.encodeComponent(username)}:${Uri.encodeComponent(password)}@';
    final formattedHost = host.contains(':') && !host.startsWith('[')
        ? '[$host]'
        : host;
    widget.controller.text =
        '$_scheme://$credentials$formattedHost${port == null ? '' : ':$port'}';
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        LayoutBuilder(
          builder: (context, constraints) {
            final narrow = constraints.maxWidth < 460;
            final scheme = Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('协议'),
                const SizedBox(height: 5),
                SizedBox(
                  width: narrow ? double.infinity : 112,
                  child: EcjtuSelectBox<String>(
                    value: _scheme,
                    items: const ['http', 'https'],
                    labelBuilder: (value) => value.toUpperCase(),
                    onChanged: (value) {
                      setState(() => _scheme = value);
                      _sync();
                    },
                  ),
                ),
              ],
            );
            final host = Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('服务器地址'),
                const SizedBox(height: 5),
                EcjtuTextField(
                  controller: _host,
                  keyboardType: TextInputType.url,
                  decoration: const InputDecoration(hintText: '127.0.0.1'),
                  onChanged: (_) => _sync(),

                  contextMenuBuilder: buildEcjtuPlatformTextContextMenu,
                ),
              ],
            );
            final port = Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('端口'),
                const SizedBox(height: 5),
                EcjtuTextField(
                  controller: _port,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(hintText: '7890'),
                  onChanged: (_) => _sync(),

                  contextMenuBuilder: buildEcjtuPlatformTextContextMenu,
                ),
              ],
            );
            if (narrow) {
              return Column(
                children: [
                  scheme,
                  const SizedBox(height: 8),
                  host,
                  const SizedBox(height: 8),
                  port,
                ],
              );
            }
            return Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                scheme,
                const SizedBox(width: 8),
                Expanded(child: host),
                const SizedBox(width: 8),
                SizedBox(width: 104, child: port),
              ],
            );
          },
        ),
        const SizedBox(height: 8),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: EcjtuTextField(
                controller: _username,
                decoration: const InputDecoration(labelText: '用户名（可选）'),
                onChanged: (_) => _sync(),

                contextMenuBuilder: buildEcjtuPlatformTextContextMenu,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: EcjtuTextField(
                controller: _password,
                obscureText: !_showPassword,
                decoration: InputDecoration(
                  labelText: '密码（可选）',
                  suffixIcon: IconButton(
                    tooltip: _showPassword ? '隐藏密码' : '显示密码',
                    onPressed: () =>
                        setState(() => _showPassword = !_showPassword),
                    icon: Icon(
                      _showPassword
                          ? Icons.visibility_off_outlined
                          : Icons.visibility_outlined,
                    ),
                  ),
                ),
                onChanged: (_) => _sync(),

                contextMenuBuilder: buildEcjtuPlatformTextContextMenu,
              ),
            ),
          ],
        ),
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
  const _AboutContent({this.showIntroduction = true, this.showUpdates = true});
  final bool showIntroduction, showUpdates;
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

    final groups = RemoteFeatures.current.bulletins.lookup(
      AppEdition.productVersion, Platform.operatingSystem,
    ) ?? ProductInformation.releaseGroups(desktop: Platform.isWindows);
    return [
      if (showIntroduction)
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
                  if (AppEdition.hasUpdateSettings &&
                      (Platform.isWindows || Platform.isAndroid))
                    EcjtuDialogAction(
                      label: '检查更新',
                      onPressed: () => showUpdateDialog(context),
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
      const SizedBox(height: 16),
      SelectableText(
        '网站：DongCharles.com\n邮箱：contact@dev.DongCharles.com',
        style: TextStyle(
          color: muted,
          fontSize: EcjtuMetrics.fontSmallFor(size),
          height: 1.7,
        ),
      ),
      if (showUpdates) ...[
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
      ],
      const SizedBox(height: 18),
      Align(
        alignment: Alignment.centerRight,
        child: Text(
          'By 阿东Charles',
          style: TextStyle(
            color: muted,
            fontSize: EcjtuMetrics.fontCaptionFor(size),
          ),
        ),
      ),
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

class _DonationDialog extends StatelessWidget {
  const _DonationDialog();

  @override
  Widget build(BuildContext context) => const EcjtuDialog(
    title: Text('支持开发'),
    content: SizedBox(width: 620, child: _DonationContent()),
  );
}

class _DonationContent extends StatefulWidget {
  const _DonationContent();

  @override
  State<_DonationContent> createState() => _DonationContentState();
}

class _DonationContentState extends State<_DonationContent> {
  bool _showCodes = false;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Padding(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _showCodes ? _buildCodes(context, dark) : _buildNotice(context, dark),
          if (!_showCodes) ...[
            const SizedBox(height: 20),
            Align(
              alignment: Alignment.centerRight,
              child: EcjtuDialogAction(
                label: '我已了解，查看收款码',
                onPressed: () => setState(() => _showCodes = true),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildNotice(BuildContext context, bool dark) {
    return Column(
      key: const ValueKey('donation-notice'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          '自愿支持说明',
          style: TextStyle(
            color: EcjtuColors.textFor(context),
            fontSize: 16,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 12),
        const Text(
          '本功能仅用于自愿、无偿地支持开发者，不构成投资、众筹、购买服务或预付费，也不承诺任何财务回报、实物、股权、分红、特殊功能或未来收益。',
        ),
        const SizedBox(height: 12),
        const Text(
          '支持款将直接进入开发者个人收款账户，不建立资金池，主要用于 AI/API Token、开发测试及项目维护。请根据自身情况理性、小额支持，避免大额或高频转账；如发生误付或异常情况，请通过邮箱联系。',
        ),
      ],
    );
  }

  Widget _buildCodes(BuildContext context, bool dark) {
    return LayoutBuilder(
      key: const ValueKey('donation-codes'),
      builder: (context, constraints) {
        final imageWidth = constraints.maxWidth < 500 ? 210.0 : 240.0;
        return Wrap(
          alignment: WrapAlignment.center,
          spacing: 18,
          runSpacing: 18,
          children: [
            _DonationCode(
              title: '微信支付',
              asset: CampusData.wechatImage,
              width: imageWidth,
            ),
            _DonationCode(
              title: '支付宝',
              asset: CampusData.alipayImage,
              width: imageWidth,
            ),
          ],
        );
      },
    );
  }
}

class _DonationCode extends StatelessWidget {
  const _DonationCode({
    required this.title,
    required this.asset,
    required this.width,
  });

  final String title;
  final String asset;
  final double width;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(6),
          child: Image.asset(
            asset,
            width: width,
            fit: BoxFit.contain,
            cacheWidth: (width * MediaQuery.devicePixelRatioOf(context)).ceil(),
          ),
        ),
        const SizedBox(height: 8),
        Text(title, style: const TextStyle(fontWeight: FontWeight.w600)),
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
          EcjtuDialogAction(label: '清空', onPressed: () => Navigator.pop(ctx, true)),
        ],
      ),
    );
    if (confirmed == true && mounted) await refresh((s) => s.recent.clear());
  }

  @override
  Widget build(BuildContext context) {
    if (!ready) return const SizedBox.shrink();
    return Column(children: [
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
    ]);
  }
}

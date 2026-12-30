import '../../app/remote_features.dart';
import '../../widgets/feature_unavailable.dart';
import '../../widgets/mobile_chrome_button.dart';
import '../../widgets/mobile_sheet_header.dart';
import '../../widgets/mobile_glass_search.dart';
import '../../widgets/ecjtu_ios_search_navigation.dart';
import '../../widgets/ecjtu_search_reveal.dart';
import 'package:huazhu/widgets/ecjtu_text_field.dart';
import 'package:huazhu/widgets/ecjtu_text_context_menu.dart';
import '../../theme/ecjtu_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show ScrollCacheExtent;

import '../../widgets/ecjtu_icon.dart';
import '../../widgets/ecjtu_page.dart';
import '../workbench/smart_work_widgets.dart';
import 'physics_catalog.dart';
import '../../widgets/ecjtu_swipe_back.dart';
import '../../widgets/ecjtu_mobile_workspace.dart';

class PhysicsPage extends StatefulWidget {
  const PhysicsPage({
    super.key,
    required this.onBack,
    required this.onOpenOfficial,
    this.onOpenCalculator,
    this.initialCatalogOpen = false,
    this.selectedCalculatorId,
    this.onNavigationChanged,
  });

  final VoidCallback onBack;
  final VoidCallback onOpenOfficial;
  final ValueChanged<PhysicsCalculatorDefinition>? onOpenCalculator;
  final bool initialCatalogOpen;
  final String? selectedCalculatorId;
  final ValueChanged<bool>? onNavigationChanged;

  @override
  State<PhysicsPage> createState() => _PhysicsPageState();
}

class _PhysicsPageState extends State<PhysicsPage> {
  bool _catalogOpen = false;
  bool _searchOpen = false;
  String _query = '';
  final _catalogCards = <PhysicsCalculatorDefinition, Widget>{};
  Widget? _phoneCatalogPage;
  ScrollController? _phoneScroll;
  ValueNotifier<String>? _phoneFilter;
  late final _searchText = [
    for (final item in PhysicsCatalog.calculators)
      '${item.title} ${item.detail}'.toLowerCase(),
  ];

  @override
  void initState() {
    super.initState();
    _catalogOpen = widget.initialCatalogOpen;
  }

  @override
  void didUpdateWidget(covariant PhysicsPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.selectedCalculatorId != oldWidget.selectedCalculatorId ||
        (widget.onOpenCalculator == null) != (oldWidget.onOpenCalculator == null)) {
      _catalogCards.clear();
      _phoneCatalogPage = null;
    }
    if (oldWidget.initialCatalogOpen != widget.initialCatalogOpen &&
        _catalogOpen != widget.initialCatalogOpen) {
      _catalogOpen = widget.initialCatalogOpen;
      _resetSearch();
      if (_catalogOpen) _phoneFilter?.value = '';
    }
  }

  @override
  void dispose() {
    _phoneScroll?.dispose();
    _phoneFilter?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final key = ValueKey<String>(_catalogOpen ? 'catalog' : 'home');
    return EcjtuSwipeBack(
      directoryOnly: true,
      enabled: EcjtuMobileWorkspace.directoryNavigationOf(context),
      navigationIdentity: _catalogOpen,
      useParentMotion: false,
      onBack: _back,
      child: SmartWorkPageSwitcher(
        pageKey: key,
        navigationDepth: _catalogOpen ? 1 : 0,
        onBack: _back,
        child: _catalogOpen ? _buildCatalog() : _buildHome(),
      ),
    );
  }

  Widget _buildHome() {
    return WorkbenchSubpageColumn(
      key: const ValueKey<String>('physics-home-page'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SmartWorkPageHeader(
            title: '物理实验',
            backTitle: '返回工作台',
            onBack: _backToWorkbench,
          ),
          SizedBox(height: workbenchHeaderGap(context)),
          const FeatureAdvisory(RemoteFeature.physics),
          _PhysicsModuleEntry(
            icon: 'smart_work_physics.svg',
            title: '物理实验官网',
            detail: '',
            onPressed: widget.onOpenOfficial,
          ),
          SizedBox(height: workbenchEntryGap(context)),
          _PhysicsModuleEntry(
            icon: 'smart_work_calculator.svg',
            title: '物理实验计算器',
            detail: '',
            onPressed: () {
              _phoneFilter?.value = '';
              setState(() => _catalogOpen = true);
              _notifyNavigation();
            },
          ),
        ],
      ),
    );
  }

  Widget _card(PhysicsCalculatorDefinition calculator) {
    return _catalogCards.putIfAbsent(
      calculator,
      () => _PhysicsModuleEntry(
        icon: 'smart_work_calculator.svg',
        title: calculator.title,
        detail: '',
        selected: widget.selectedCalculatorId == calculator.id,
        onPressed: calculator.implemented && widget.onOpenCalculator != null
            ? () => widget.onOpenCalculator?.call(calculator)
            : null,
      ),
    );
  }

  void _resetSearch() {
    _searchOpen = false;
    _query = '';
    _phoneCatalogPage = null;
  }

  void _setQuery(String value) {
    _query = value;
    _phoneFilter?.value = value.trim().toLowerCase();
  }

  Widget _catalogSearch(
    BuildContext context,
    StateSetter update, {
    bool localFilter = false,
  }) {
    void onChanged(String value) {
      if (localFilter) {
        _setQuery(value);
      } else {
        update(() => _setQuery(value));
      }
    }

    return EcjtuSearchLayout(
      visible: _searchOpen,
      headingWidth: 420,
      query: _query,
      placeholder: '搜索计算器',
      onQueryChanged: onChanged,
      onActiveChanged: (active) => update(() {
        _searchOpen = active;
      }),
      heading: SmartWorkPageHeader(
        title: '物理实验计算器',
        fallbackTitle: Theme.of(context).platform == TargetPlatform.iOS
            ? '计算器'
            : null,
        backTitle: '返回物理实验',
        onBack: _back,
        trailing: _PhysicsSearchButton(
          active: _searchOpen,
          onPressed: () => update(() {
            _searchOpen = !_searchOpen;
            if (!_searchOpen) _setQuery('');
          }),
        ),
      ),
      field: _PhysicsSearchField(
        localFilter: localFilter,
        value: _query,
        active: _searchOpen,
        onChanged: onChanged,
      ),
    );
  }

  Widget _emptyCatalog(BuildContext context) => Text(
    '没有找到匹配的计算器',
    style: TextStyle(
      color: Theme.of(context).brightness == Brightness.dark
          ? const Color(0xFF9EACC3)
          : const Color(0xFF667B8E),
      fontSize: EcjtuMetrics.fontCaptionFor(MediaQuery.sizeOf(context)),
      height: 1.5,
    ),
  );

  Widget _phoneCatalog() {
    final filter = _phoneFilter ??= ValueNotifier(_query.trim().toLowerCase());
    final gap = workbenchEntryGap(context);

    return EcjtuPageSlivers(
      key: const ValueKey<String>('physics-catalog-page'),
      controller: _phoneScroll ??= ScrollController(),
      contentFrameMaxWidth: 1580,
      scrollCacheExtent: const ScrollCacheExtent.pixels(96),
      slivers: [
        SliverToBoxAdapter(
          child: Padding(
            padding: EdgeInsets.only(
              bottom: EcjtuMetrics.pageHeaderGapFor(context),
            ),
            child: StatefulBuilder(
              builder: (context, update) =>
                  _catalogSearch(context, update, localFilter: true),
            ),
          ),
        ),
        ValueListenableBuilder<String>(
          valueListenable: filter,
          builder: (context, query, _) {
            const all = PhysicsCatalog.calculators;
            final matches = query.isEmpty
                ? all
                : [
                    for (var i = 0; i < all.length; i++)
                      if (_searchText[i].contains(query)) all[i],
                  ];
            if (matches.isEmpty) {
              return SliverToBoxAdapter(
                child: Align(
                  alignment: Alignment.topLeft,
                  child: _emptyCatalog(context),
                ),
              );
            }
            return SliverList.builder(
              itemCount: matches.length,
              addAutomaticKeepAlives: false,
              addRepaintBoundaries: false,
              addSemanticIndexes: false,
              itemBuilder: (_, index) => KeepAlive(
                keepAlive: true,
                child: RepaintBoundary(
                  child: Padding(
                    padding: EdgeInsets.only(top: index == 0 ? 0 : gap),
                    child: _card(matches[index]),
                  ),
                ),
              ),
            );
          },
        ),
      ],
    );
  }

  Widget _buildCatalog() {
    if (Theme.of(context).platform == TargetPlatform.android) {
      final window =
          EcjtuMobileWorkspace.layoutOf(context)?.window ?? MediaQuery.sizeOf(context);
      if (window.shortestSide < 600) {
        return _phoneCatalogPage ??= _phoneCatalog();
      }
    }
    final query = _query.trim().toLowerCase();
    final calculators = PhysicsCatalog.calculators
        .where(
          (calculator) =>
              query.isEmpty ||
              '${calculator.title} ${calculator.detail}'.toLowerCase().contains(
                query,
              ),
        )
        .toList(growable: false);
    return WorkbenchSubpageColumn(
      key: const ValueKey<String>('physics-catalog-page'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _catalogSearch(context, setState),
          SizedBox(height: EcjtuMetrics.pageHeaderGapFor(context)),
          ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth: workbenchEntryMaxWidth(context),
            ),
            child: calculators.isEmpty
                ? _emptyCatalog(context)
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      for (
                        var index = 0;
                        index < calculators.length;
                        index++
                      ) ...[
                        _card(calculators[index]),
                        if (index < calculators.length - 1)
                          SizedBox(height: workbenchEntryGap(context)),
                      ],
                    ],
                  ),
          ),
        ],
      ),
    );
  }

  void _back() {
    FocusManager.instance.primaryFocus?.unfocus(
      disposition: UnfocusDisposition.scope,
    );
    if (_catalogOpen) {
      setState(() {
        _catalogOpen = false;
        _resetSearch();
      });
      _notifyNavigation();
    } else {
      _backToWorkbench();
    }
  }

  void _backToWorkbench() {
    setState(() {
      _catalogOpen = false;
      _resetSearch();
    });
    _notifyNavigation();
    widget.onBack();
  }

  void _notifyNavigation() => widget.onNavigationChanged?.call(_catalogOpen);
}

class _PhysicsSearchField extends StatefulWidget {
  const _PhysicsSearchField({
    required this.localFilter,
    required this.value,
    required this.onChanged,
    required this.active,
  });

  final bool localFilter;
  final String value;
  final bool active;
  final ValueChanged<String> onChanged;

  @override
  State<_PhysicsSearchField> createState() => _PhysicsSearchFieldState();
}

class _PhysicsSearchFieldState extends State<_PhysicsSearchField> {
  late final TextEditingController _controller;
  final _focus = FocusNode();

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.value);
  }

  @override
  void didUpdateWidget(covariant _PhysicsSearchField oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.active != widget.active) {
      if (widget.active) {
        if (!EcjtuMetrics.phoneLayout(context)) _focus.requestFocus();
      } else {
        _focus.unfocus();
      }
    }
    // Local filtering updates the rows without pushing each edit back here.
    final closing = widget.localFilter && oldWidget.active && !widget.active;
    if ((closing || oldWidget.value != widget.value) &&
        _controller.text != widget.value) {
      _controller.value = TextEditingValue(
        text: widget.value,
        selection: TextSelection.collapsed(offset: widget.value.length),
      );
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (EcjtuIosSearchNavigation.supported) {
      return EcjtuIosSearchNavigation(
        title: '搜索',
        query: widget.value,
        expanded: true,
        active: widget.active,
        onQueryChanged: widget.onChanged,
        onActiveChanged: (_) {},
      );
    }

    if (EcjtuMetrics.phoneLayout(context)) {
      return MobileGlassSearch(
        placeholder: '搜索物理实验计算器', controller: _controller, focusNode: _focus,
        autofocus: widget.active, onChanged: widget.onChanged,
      );
    }
    final dark = Theme.of(context).brightness == Brightness.dark;
    final size = MediaQuery.sizeOf(context);
    return ListenableBuilder(
      listenable: _focus,
      builder: (context, _) => Container(
        key: const ValueKey('physics-search-painted-outline'),
        width: double.infinity,
        height: EcjtuBackAction.heightFor(context),
        padding: const EdgeInsets.symmetric(horizontal: 11),
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.surface,
          borderRadius: BorderRadius.circular(7),
          border: Border.all(
            color: _focus.hasFocus
                ? Theme.of(context).colorScheme.primary.withValues(alpha: .55)
                : EcjtuColors.borderFor(context),
          ),
        ),
        child: Center(
          child: EcjtuTextField(
            controller: _controller,
            focusNode: _focus,
            autofocus: widget.active,
            textAlignVertical: TextAlignVertical.center,
            onChanged: widget.onChanged,
            textInputAction: TextInputAction.search,
            style: TextStyle(
              color: EcjtuColors.platformText(
                dark,
                (dark ? const Color(0xFFE1EDFF) : const Color(0xFF223549)),
              ),
              fontSize: EcjtuMetrics.fontBodyFor(size),
              height: 1.2,
            ),
            decoration: InputDecoration(
              hintText: '搜索物理实验计算器',
              hintStyle: TextStyle(
                color: EcjtuColors.platformMuted(
                  dark,
                  (dark ? const Color(0xFF9EACC3) : const Color(0xFF667B8E)),
                ),
                fontSize: EcjtuMetrics.fontBodyFor(size),
              ),
              isDense: true,
              isCollapsed: true,
              filled: false,
              contentPadding: EdgeInsets.zero,
              border: InputBorder.none,
              enabledBorder: InputBorder.none,
              focusedBorder: InputBorder.none,
              disabledBorder: InputBorder.none,
            ),

            contextMenuBuilder: buildEcjtuPlatformTextContextMenu,
          ),
        ),
      ),
    );
  }
}

class _PhysicsModuleEntry extends StatelessWidget {
  const _PhysicsModuleEntry({
    required this.icon,
    required this.title,
    required this.detail,
    this.onPressed,
    this.selected = false,
  });

  final String icon;
  final String title;
  final String detail;
  final VoidCallback? onPressed;
  final bool selected;

  @override
  Widget build(BuildContext context) => ConstrainedBox(
    constraints: BoxConstraints(maxWidth: workbenchEntryMaxWidth(context)),
    child: EcjtuEntryCard(
      fixedPreview: !workbenchPhoneLayout(context),
      icon: icon,
      title: title,
      detail: detail,
      selected: selected,
      onPressed: onPressed,
    ),
  );
}

class _PhysicsSearchButton extends StatelessWidget {
  const _PhysicsSearchButton({required this.active, required this.onPressed});

  final bool active;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    if (EcjtuMetrics.phoneLayout(context) && !EcjtuIosSearchNavigation.supported) {
      return Transform.translate(
        offset: MobileBackSlot.of(context) == null ? Offset.zero : const Offset(0, -5.5),
        child: Tooltip(
          message: active ? '关闭搜索' : '搜索计算器',
          child: MobileSheetHeader.pulse(context, active, MobileChromeButton(
            inScene: true,
            onTap: onPressed,
            icon: MobileSheetHeader.searchSymbol(context, active: active, size: 21),
          )),
        ),
      );
    }
    if (EcjtuIosSearchNavigation.supported) {
      return EcjtuSearchAction(
        active: active,
        label: '搜索计算器',
        onPressed: onPressed,
      );
    }
    final foreground = EcjtuColors.textFor(context);
    return SizedBox(
      width: EcjtuBackAction.heightFor(context),
      height: EcjtuBackAction.heightFor(context),
      child: IconButton(
        tooltip: '搜索计算器',
        onPressed: onPressed,
        icon: EcjtuIcon('smart_work_search.svg', size: 16, color: foreground),
        padding: EdgeInsets.zero,
        style: EcjtuBackAction.styleFor(context).copyWith(
          fixedSize: WidgetStatePropertyAll(
            Size.square(EcjtuBackAction.heightFor(context)),
          ),
          minimumSize: WidgetStatePropertyAll(
            Size.square(EcjtuBackAction.heightFor(context)),
          ),
          padding: const WidgetStatePropertyAll(EdgeInsets.zero),
          overlayColor: const WidgetStatePropertyAll(Colors.transparent),
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        ),
      ),
    );
  }
}

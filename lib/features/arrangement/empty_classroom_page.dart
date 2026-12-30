import 'package:flutter/material.dart';

import '../../widgets/ecjtu_widgets.dart';
import '../workbench/smart_work_widgets.dart';
import '../../theme/ecjtu_theme.dart';
import 'empty_classroom_client.dart';
import 'arrangement_controls.dart';
import 'weixin_empty_classroom_client.dart';

export 'empty_classroom_client.dart';

class EmptyClassroomPage extends StatefulWidget {
  const EmptyClassroomPage({
    super.key,
    required this.onBack,
    this.onSearch,
    this.currentTerm,
    this.currentWeek,
    this.weixinClient,
    this.preferWechat = false,
    this.onSourceChanged,
    this.onRefresh,
    this.initialCatalog,
  });
  final VoidCallback onBack;
  final Future<EmptyClassroomCatalog> Function(EmptyClassroomQuery)? onSearch;
  final String? currentTerm;
  final int? currentWeek;

  /// 微信端空教室客户端（空则隐藏微信数据源入口）。
  final WeixinEmptyClassroomClient? weixinClient;
  final bool preferWechat;
  final ValueChanged<bool>? onSourceChanged;
  final VoidCallback? onRefresh;
  final EmptyClassroomCatalog? initialCatalog;

  @override
  State<EmptyClassroomPage> createState() => _EmptyClassroomPageState();
}

class _EmptyClassroomPageState extends State<EmptyClassroomPage> {
  static const _preferred = ['31栋', '25栋', '14栋'];
  static const _quickRanges = <(int, int)>[
    (1, 2),
    (3, 4),
    (5, 6),
    (7, 8),
    (9, 10),
    (11, 12),
    (1, 4),
    (5, 8),
    (9, 12),
  ];
  String? _term;
  String? _building;

  /// 数据源：false=教务端（需登录），true=微信端（免登录）。
  bool _weixinSource = false;
  int _sourceRevision = 0;

  /// 微信端：教室楼栋筛选（查询结果里出现后才可选）。
  String? _weixinBuilding;
  List<WeixinEmptyClassroomRecord> _weixinRecords = const [];
  List<String> _weixinBuildings = const [];
  List<WeixinEmptyClassroomRecord> _weixinVisibleRecords = const [];
  int _weixinVisibleLimit = 60;
  WeixinEmptyClassroomOptions? _weixinOptions;

  /// 微信端：节次对（classSpan），微信端只支持成对节次。
  String _weixinClassSpan = '3,4';

  late int _week = widget.currentWeek?.clamp(1, 25) ?? 1;
  bool _weekChangedByUser = false;
  int _day = DateTime.now().weekday;
  int _first = 1;
  int _last = 2;
  int? _quickRange = 0;
  EmptyClassroomCatalog? _catalog;
  bool _loading = false;
  bool _loadingOptions = false;
  bool _searched = false;
  String? _error;
  @override
  void initState() {
    super.initState();
    _term = widget.currentTerm ?? _recentTerms().firstOrNull;
    _weixinSource = widget.preferWechat && widget.weixinClient != null;
    _catalog = widget.initialCatalog;
    if (_catalog != null) {
      final options = _catalog!;
      _term = options.terms.contains(_term)
          ? _term
          : options.selectedTerm ?? options.terms.firstOrNull ?? _term;
      _building = _sortedBuildings(options.buildings).firstOrNull;
    }
    _scheduleOptions();
  }

  void _scheduleOptions() {
    _loadingOptions = !_weixinSource && widget.onSearch != null && _catalog == null;
    final revision = _sourceRevision;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || revision != _sourceRevision) return;
      if (_weixinSource) {
        if (_weixinOptions == null) _loadWeixinOptions();
      } else {
        _loadOptions();
      }
    });
  }

  void _switchSource(bool v) {
    _sourceRevision++;
    _loading = false;
    _weixinSource = v;
    _searched = false;
    _error = null;
    if (v &&
        _weixinOptions?.terms.isNotEmpty == true &&
        !_weixinOptions!.terms.contains(_term)) {
      _term =
          _weixinOptions!.selectedTerm ??
          _weixinOptions!.terms.first;
    }
    if (!v &&
        _catalog?.terms.isNotEmpty == true &&
        !_catalog!.terms.contains(_term)) {
      _term =
          _termForToday(_catalog!.terms) ??
          _catalog!.selectedTerm ??
          _catalog!.terms.first;
    }
    final sourceWeeks = v
        ? _weixinOptions?.weeks
        : _catalog?.weeks;
    if (sourceWeeks != null &&
        sourceWeeks.isNotEmpty &&
        !sourceWeeks.contains(_week)) {
      _week = sourceWeeks.first;
    }
    final sourceDays = v
        ? _weixinOptions?.days
        : _catalog?.days;
    if (sourceDays != null &&
        sourceDays.isNotEmpty &&
        !sourceDays.contains(_day)) {
      _day = sourceDays.first;
    }
    _scheduleOptions();
  }

  Future<void> _loadWeixinOptions() async {
    final revision = _sourceRevision;
    try {
      final options = await widget.weixinClient!.loadOptions();
      if (!mounted || revision != _sourceRevision) return;
      setState(() {
        _weixinOptions = options;
        if (_weixinSource) {
          _term = options.terms.contains(_term)
              ? _term
              : options.selectedTerm ?? options.terms.firstOrNull ?? _term;
          if (options.weeks.isNotEmpty && !options.weeks.contains(_week)) {
            _week = options.weeks.first;
          }
          if (options.days.isNotEmpty && !options.days.contains(_day)) {
            _day = options.days.first;
          }
        }
      });
    } catch (_) {
      // The query endpoint can still be used when the optional form is unavailable.
    }
  }

  @override
  void didUpdateWidget(covariant EmptyClassroomPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.preferWechat != oldWidget.preferWechat ||
        (widget.weixinClient == null) != (oldWidget.weixinClient == null)) {
      final useWechat = widget.preferWechat && widget.weixinClient != null;
      if (_weixinSource != useWechat) _switchSource(useWechat);
    }
    if (!_weekChangedByUser &&
        widget.currentWeek != oldWidget.currentWeek &&
        widget.currentWeek != null) {
      _week = widget.currentWeek!.clamp(1, 25);
    }
  }

  Future<void> _loadOptions() async {
    // The initial form is obtained without querying every building.
    if (!mounted || widget.onSearch == null ||
        (_catalog != null && !_catalog!.needsRefresh)) return;
    final revision = _sourceRevision;
    setState(() {
      _loadingOptions = _catalog == null;
      _error = null;
    });
    try {
      final result = await widget.onSearch!(
        EmptyClassroomQuery(
          term: _term ?? '',
          week: _week,
          day: _day,
          firstClass: _first,
          lastClass: _last,
          building: '',
        ),
      );
      if (!mounted || revision != _sourceRevision) return;
      if (_loading || _searched) {
        if (_loadingOptions) setState(() => _loadingOptions = false);
        return;
      }
      setState(() {
        _catalog = result;
        if (!_weixinSource) {
          _term = result.terms.contains(_term)
              ? _term
              : _termForToday(result.terms) ??
                    result.selectedTerm ??
                    result.terms.firstOrNull;
        }
        final buildings = _sortedBuildings(result.buildings);
        _building = buildings.contains(_building)
            ? _building
            : buildings.firstOrNull;
        if (!_weixinSource &&
            result.weeks.isNotEmpty &&
            !result.weeks.contains(_week)) {
          _week = result.weeks.first;
        }
        if (!_weixinSource &&
            result.days.isNotEmpty &&
            !result.days.contains(_day)) {
          _day = result.days.first;
        }
        if (result.firstClasses.isNotEmpty &&
            !result.firstClasses.contains(_first)) {
          _first = result.firstClasses.first;
        }
        if (result.lastClasses.isNotEmpty &&
            !result.lastClasses.contains(_last)) {
          _last = result.lastClasses.first;
        }
        _loadingOptions = false;
      });
    } catch (error) {
      if (mounted && revision == _sourceRevision && _catalog == null)
        setState(() {
          _loadingOptions = false;
          _error = error.toString().replaceFirst('Bad state: ', '');
        });
    }
  }

  /// 微信端学期候选：教务学期接口不可用时按当前日期推算最近 4 个学期，
  /// 形如 `2026.1`（8 月起的第一学期记 1，春季学期记 2）。
  static List<String> _recentTerms() {
    final now = DateTime.now();
    var year = now.month >= 8 ? now.year : now.year - 1;
    var sem = now.month >= 8 || now.month <= 2 ? 1 : 2;
    final result = <String>[];
    for (var step = 0; step < 4; step++) {
      result.add('$year.$sem');
      if (sem == 1) {
        sem = 2;
        year -= 1;
      } else {
        sem = 1;
      }
    }
    return result;
  }

  /// 学期下拉选项：教务学期接口优先，微信端/教务端共用。
  List<String> _termOptions(EmptyClassroomCatalog? catalog) {
    if (_weixinSource && _weixinOptions?.terms.isNotEmpty == true) {
      return _weixinOptions!.terms;
    }
    final options = <String>[];
    final catalogTerms = catalog?.terms ?? const <String>[];
    if (catalogTerms.isNotEmpty) options.addAll(catalogTerms);
    if (!_weixinSource && options.isNotEmpty) return options;
    for (final term in _recentTerms()) {
      if (!options.contains(term)) options.add(term);
    }
    return options;
  }

  /// 楼栋排序键：纯数字楼栋加「栋」（31→31栋），便于与首选列表匹配。
  static String _buildingKey(String building) =>
      RegExp(r'^\d+$').hasMatch(building) ? '$building栋' : building;

  static int _buildingRank(String building) {
    final index = _preferred.indexOf(_buildingKey(building));
    return index < 0 ? 99 : index;
  }

  List<String> _sortedBuildings(List<String> source) =>
      [...source]..sort((a, b) {
        final rank = _buildingRank(a).compareTo(_buildingRank(b));
        return rank != 0 ? rank : _buildingKey(a).compareTo(_buildingKey(b));
      });

  /// 微信端结果按常用楼栋优先，其余按楼栋、教室号升序。
  static int _compareWeixinRecords(
    WeixinEmptyClassroomRecord a,
    WeixinEmptyClassroomRecord b,
  ) {
    final rank = _buildingRank(a.building).compareTo(_buildingRank(b.building));
    if (rank != 0) return rank;
    final byBuilding = a.building.compareTo(b.building);
    return byBuilding != 0 ? byBuilding : a.roomNumber.compareTo(b.roomNumber);
  }

  String? _termForToday(List<String> terms) {
    final now = DateTime.now();
    final expected =
        '${now.month >= 8 ? now.year : now.year - 1}.${now.month >= 8 || now.month <= 2 ? 1 : 2}';
    return terms.contains(expected) ? expected : null;
  }

  Future<void> _search() async {
    final revision = _sourceRevision;
    if (_weixinSource) {
      final client = widget.weixinClient;
      if (client == null) return;
      setState(() {
        _loading = true;
        _error = null;
      });
      try {
        final term = (_term != null && _term!.trim().isNotEmpty)
            ? _term!
            : _recentTerms().first;
        final records = await client.query(
          term: term,
          week: _week,
          day: _day,
          classSpan: _weixinClassSpan,
        );
        if (mounted && revision == _sourceRevision)
          setState(() {
            _searched = true;
            _loading = false;
            // 查询结果里出现楼栋后，保持上次选中的筛选。
            final buildings = records.map((r) => r.building).toSet().toList();
            buildings.sort((a, b) {
              final rank = _buildingRank(a).compareTo(_buildingRank(b));
              return rank != 0
                  ? rank
                  : _buildingKey(a).compareTo(_buildingKey(b));
            });
            _weixinBuilding = buildings.contains(_weixinBuilding)
                ? _weixinBuilding
                : null;
            _weixinBuildings = buildings;
            final sorted = [...records]..sort(_compareWeixinRecords);
            _weixinRecords = sorted;
            _weixinVisibleLimit = 60;
            _weixinVisibleRecords = [
              for (final record in sorted)
                if (_weixinBuilding == null ||
                    record.building == _weixinBuilding)
                  record,
            ];
          });
      } catch (error) {
        if (mounted && revision == _sourceRevision)
          setState(() {
            _loading = false;
            _error = error.toString().replaceFirst('Bad state: ', '');
          });
      }
      return;
    }
    // 教务端：原逻辑。
    if (_term == null || _building == null || widget.onSearch == null) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final result = await widget.onSearch!(
        EmptyClassroomQuery(
          term: _term!,
          week: _week,
          day: _day,
          firstClass: _first,
          lastClass: _last,
          building: _building!,
        ),
      );
      if (mounted && revision == _sourceRevision)
        setState(() {
          _catalog = result;
          _searched = true;
          _loading = false;
        });
    } catch (error) {
      if (mounted && revision == _sourceRevision)
        setState(() {
          _loading = false;
          _error = error.toString().replaceFirst('Bad state: ', '');
        });
    }
  }

  Widget _select<T>(
    T value,
    List<T> items,
    String Function(T) label,
    ValueChanged<T> change, {
    double width = 112,
  }) => SizedBox(
    width: width,
    child: EcjtuSelectBox<T>(
      compactMenu: true,
      value: value,
      items: items,
      labelBuilder: label,
      onChanged: change,
    ),
  );

  /// 下拉框宽度：按最长选项估算文本宽（CJK 按 15px、其余按 8px，实际字号上限
  /// 14px，含余量），再加内边距与箭头约 46px；下限 112。
  /// 上限永远取当前窗口可用宽度——窗口可以随时缩放，绝不能超出屏幕。
  double _dropdownWidth(List<String> labels, double maxWidth) {
    var widest = 0.0;
    for (final label in labels) {
      var text = 0.0;
      for (final rune in label.runes) {
        text += rune > 0x2E7F ? 15.0 : 8.0;
      }
      if (text > widest) widest = text;
    }
    final available = maxWidth.isFinite && maxWidth > 0 ? maxWidth : 240.0;
    if (available < 112) return available;
    final padded = widest + 46;
    if (padded < 112) return 112;
    return padded < available ? padded : available;
  }

  /// 微信端楼栋下拉：选项来自最近一次查询结果，14/25/31 优先排序；
  /// 显示名纯数字加「栋」，宽度按最长选项自适应且不超出窗口。
  Widget _weixinBuildingDropdown(double maxWidth, {bool fillWidth = false}) {
    final buildings = _weixinBuildings;
    final labels = <String>[
      '全部楼栋',
      for (final key in buildings) buildingLabelOf(key),
    ];
    return SizedBox(
      width: fillWidth ? maxWidth : _dropdownWidth(labels, maxWidth),
      child: EcjtuSelectBox<String>(
        compactMenu: true,
        value: _weixinBuilding ?? '',
        items: ['', ...buildings],
        labelBuilder: (key) => key.isEmpty ? '全部楼栋' : buildingLabelOf(key),
        onChanged: (key) {
          setState(() {
            _weixinBuilding = key.isEmpty ? null : key;
            _weixinVisibleLimit = 60;
            _weixinVisibleRecords = [
              for (final record in _weixinRecords)
                if (_weixinBuilding == null ||
                    record.building == _weixinBuilding)
                  record,
            ];
          });
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final catalog = _catalog;
    final termOptions = _termOptions(catalog);
    final buildings = _sortedBuildings(catalog?.buildings ?? <String>[]);
    final weeks = !_weixinSource && catalog?.weeks.isNotEmpty == true
        ? catalog!.weeks
        : _weixinSource && _weixinOptions?.weeks.isNotEmpty == true
        ? _weixinOptions!.weeks
        : List.generate(25, (i) => i + 1);
    final days = !_weixinSource && catalog?.days.isNotEmpty == true
        ? catalog!.days
        : _weixinSource && _weixinOptions?.days.isNotEmpty == true
        ? _weixinOptions!.days
        : List.generate(7, (i) => i + 1);
    final firstClasses = catalog?.firstClasses.isNotEmpty == true
        ? catalog!.firstClasses
        : List.generate(12, (i) => i + 1);
    final lastClasses = catalog?.lastClasses.isNotEmpty == true
        ? catalog!.lastClasses.where((value) => value >= _first).toList()
        : List.generate(13 - _first, (i) => i + _first);
    final weixinSpans = _weixinOptions?.classSpans.isNotEmpty == true
        ? _weixinOptions!.classSpans
        : const ['1,2', '3,4', '5,6', '7,8', '9,10', '11,12'];
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SmartWorkPageHeader(
          key: const ValueKey('empty-classroom-header'),
          title: '空教室',
          backTitle: '返回教务工具',
          onBack: widget.onBack,
        ),
        SizedBox(height: EcjtuMetrics.pageHeaderGapFor(context)),
        LayoutBuilder(
          key: const ValueKey('empty-classroom-toolbar'),
          builder: (context, constraints) {
            final narrow = constraints.maxWidth < 640;
            final labels = [
              '教务端',
              '2026.1',
              '第25周',
              '星期六',
              '第12节起',
              '第12节止',
              ...buildings,
            ];
            final style = Theme.of(
              context,
            ).textTheme.bodyMedium!.copyWith(fontSize: 14);
            var minimum = 96.0;
            for (final label in labels) {
              final painter = TextPainter(
                text: TextSpan(text: label, style: style),
                textDirection: Directionality.of(context),
                textScaler: MediaQuery.textScalerOf(context),
              )..layout();
              if (painter.width + 36 > minimum) minimum = painter.width + 36;
              painter.dispose();
            }
            final columns = ((constraints.maxWidth + 8) / (minimum + 8))
                .floor()
                .clamp(1, 6);
            final controlWidth = narrow
                ? (constraints.maxWidth - 8 * (columns - 1)) / columns
                : minimum.clamp(112, 200).toDouble();
            return Wrap(
              spacing: 8,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                // 数据源切换：教务端（需登录）/ 微信端（免登录）。
                if (widget.weixinClient != null)
                  _select(
                    _weixinSource,
                    [false, true],
                    (v) => v ? '微信端' : '教务端',
                    (v) {
                      if (v == _weixinSource) return;
                      setState(() => _switchSource(v));
                      widget.onSourceChanged?.call(v);
                    },
                    width: controlWidth,
                  ),
                if ((_weixinSource || catalog != null) &&
                    _term != null &&
                    termOptions.contains(_term))
                  _select(
                    _term!,
                    termOptions,
                    (v) => v,
                    (v) => setState(() => _term = v),
                    width: controlWidth,
                  ),
                if (_weixinSource || catalog != null)
                  _select(
                    _week,
                    weeks,
                    (v) => '第$v周',
                    (v) => setState(() {
                      _week = v;
                      _weekChangedByUser = true;
                    }),
                    width: controlWidth,
                  ),
                if (_weixinSource || catalog != null)
                  _select(
                    _day,
                    days,
                    (v) => '星期${'一二三四五六日'[v - 1]}',
                    (v) => setState(() => _day = v),
                    width: controlWidth,
                  ),
                if (_weixinSource) ...[
                  // 楼栋下拉：查询后从结果里提取，14/25/31 优先。
                  if (_weixinRecords.isNotEmpty) ...[
                    _weixinBuildingDropdown(
                      narrow ? controlWidth : constraints.maxWidth,
                      fillWidth: narrow,
                    ),
                  ],
                ] else if (catalog != null) ...[
                  _select(
                    _first,
                    firstClasses,
                    (v) => '第$v节起',
                    (v) => setState(() {
                      _first = v;
                      _quickRange = null;
                      if (_last < v) _last = v;
                    }),
                    width: controlWidth,
                  ),
                  _select(
                    _last,
                    lastClasses,
                    (v) => '第$v节止',
                    (v) => setState(() {
                      _last = v;
                      _quickRange = null;
                    }),
                    width: controlWidth,
                  ),
                  // 楼栋下拉常驻：选项由 GET 表单页动态填充，无需先查询一次；
                  // 微信端没有该能力，仍走「查询后从结果提取」。
                  if (_building != null && buildings.isNotEmpty)
                    _select(
                      _building!,
                      buildings,
                      (v) => v,
                      (v) => setState(() => _building = v),
                      width: narrow
                          ? controlWidth
                          : _dropdownWidth(buildings, constraints.maxWidth),
                    ),
                ],
                if (_weixinSource || catalog != null)
                  SizedBox(
                    width: narrow ? controlWidth : 80,
                    child: ArrangementActionButton(
                      label: '查询',
                      onPressed:
                          _loading ||
                              (!_weixinSource &&
                                  (_loadingOptions || _building == null))
                          ? null
                          : _search,
                    ),
                  ),
              ],
            );
          },
        ),
        if (!_weixinSource && _loadingOptions)
          const SmartWorkLoading(message: '正在读取空教室'),
        if (_weixinSource) ...[
          const SizedBox(height: 10),
          ArrangementSegmentChoices(
            labels: [
              for (final span in weixinSpans) '${span.replaceAll(',', '-')}节',
            ],
            selectedIndex: weixinSpans
                .indexOf(_weixinClassSpan)
                .clamp(0, weixinSpans.length - 1),
            onChanged: (index) => setState(() {
              _weixinClassSpan = weixinSpans[index];
            }),
          ),
        ] else if (catalog != null) ...[
          const SizedBox(height: 10),
          ArrangementSegmentChoices(
            labels: const [
              '1-2节',
              '3-4节',
              '5-6节',
              '7-8节',
              '9-10节',
              '11-12节',
              '1-4节',
              '5-8节',
              '9-12节',
            ],
            selectedIndex: _quickRange,
            onChanged: (index) => setState(() {
              _first = _quickRanges[index].$1;
              _last = _quickRanges[index].$2;
              _quickRange = index;
            }),
          ),
        ],
        if (_loading) const SmartWorkLoading(message: '正在查询空教室'),
        if (_error != null)
          Padding(
            padding: const EdgeInsets.only(top: 16),
            child: Text(_error!),
          ),
        if (!_weixinSource &&
            !_loading &&
            _error == null &&
            catalog != null &&
            _searched &&
            catalog.records.isEmpty &&
            _building != null)
          const Padding(
            padding: EdgeInsets.only(top: 20),
            child: Text('没有查到符合条件的教室'),
          ),
        if (!_loading && !_weixinSource && _searched && catalog != null) ...[
          const SizedBox(height: 18),
          LayoutBuilder(
            builder: (context, constraints) {
              final records = catalog.records;
              final widest = records.fold<double>(184, (width, room) {
                final estimate =
                    28.0 +
                    (room.building.length + room.room.length + 3) *
                        9 *
                        MediaQuery.textScalerOf(context).scale(16) /
                        16;
                return estimate > width ? estimate : width;
              });
              const gap = 10.0;
              final columns = ((constraints.maxWidth + gap) / (widest + gap))
                  .floor()
                  .clamp(1, 5);
              final cardWidth =
                  (constraints.maxWidth - gap * (columns - 1)) / columns;
              return _EqualHeightRoomGrid(
                columns: columns,
                gap: gap,
                children: [
                  for (final room in records)
                    SizedBox(
                      width: cardWidth,
                      child: Container(
                        key: ValueKey(
                          'classroom-card-${room.building}-${room.room}',
                        ),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 12,
                        ),
                        decoration: BoxDecoration(
                          color: EcjtuColors.surfaceFrom(
                            context,
                            dark
                                ? EcjtuColors.darkSegmentedSurface
                                : Colors.white,
                          ),
                          border: Border.all(
                            color: EcjtuColors.borderFrom(
                              context,
                              dark
                                  ? EcjtuColors.darkSegmentedBorder
                                  : EcjtuColors.border,
                            ),
                          ),
                          borderRadius: BorderRadius.circular(7),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '${room.building} · ${room.room}',
                              style: const TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            const SizedBox(height: 5),
                            Text(
                              '${room.campus} · ${room.type} · 座位数${room.seats}',
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              );
            },
          ),
        ],
        if (!_loading && _weixinSource && _searched) ...[
          const SizedBox(height: 18),
          if (_weixinRecords.isEmpty)
            const Padding(
              padding: EdgeInsets.only(top: 20),
              child: Text('没有查到符合条件的教室'),
            ),
          LayoutBuilder(
            builder: (context, constraints) {
              const gap = 10.0;
              final columns = ((constraints.maxWidth + gap) / (300 + gap))
                  .floor()
                  .clamp(1, 4);
              final cardWidth =
                  (constraints.maxWidth - gap * (columns - 1)) / columns;
              return _EqualHeightRoomGrid(
                columns: columns,
                gap: gap,
                children: [
                  for (final record in _weixinVisibleRecords.take(
                    _weixinVisibleLimit,
                  ))
                    SizedBox(
                      width: cardWidth,
                      child: _WeixinRoomCard(record: record),
                    ),
                ],
              );
            },
          ),
          if (_weixinVisibleRecords.length > _weixinVisibleLimit)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Center(
                child: ArrangementActionButton(
                  label: '显示更多',
                  onPressed: () => setState(() => _weixinVisibleLimit += 60),
                ),
              ),
            ),
        ],
      ],
    );
  }
}

class _EqualHeightRoomGrid extends StatelessWidget {
  const _EqualHeightRoomGrid({
    required this.columns,
    required this.gap,
    required this.children,
  });
  final int columns;
  final double gap;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      for (var start = 0; start < children.length; start += columns) ...[
        if (start > 0) SizedBox(height: gap),
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (var column = 0; column < columns; column++) ...[
                if (column > 0) SizedBox(width: gap),
                Expanded(
                  child: start + column < children.length
                      ? children[start + column]
                      : const SizedBox(),
                ),
              ],
            ],
          ),
        ),
      ],
    ],
  );
}

class _WeixinRoomCard extends StatelessWidget {
  const _WeixinRoomCard({required this.record});

  final WeixinEmptyClassroomRecord record;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return RepaintBoundary(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color: EcjtuColors.surfaceFrom(
            context,
            dark ? EcjtuColors.darkSegmentedSurface : Colors.white,
          ),
          border: Border.all(
            color: EcjtuColors.borderFrom(
              context,
              dark ? EcjtuColors.darkSegmentedBorder : EcjtuColors.border,
            ),
          ),
          borderRadius: BorderRadius.circular(7),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              record.displayName,
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 5),
            Text('${record.type} · 座位数${record.seats}'),
          ],
        ),
      ),
    );
  }
}

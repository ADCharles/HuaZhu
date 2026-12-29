import 'dart:convert';
import 'dart:ui' show ImageFilter;

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'academics.dart';
import 'app/release_bulletins.dart';
import 'communication.dart';
import 'features/calendar/diary_models.dart';
import 'services.dart';
import 'theme/control_palette.dart';
import 'theme/desktop_tokens.dart';
import 'theme/display_font.dart';
import 'theme/display_font_picker.dart';

part 'calendar.dart';
part 'settings.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(HuaZhu(preferences: await SharedPreferences.getInstance()));
}

const version = '1.0.1';
const _icons = [
  CupertinoIcons.calendar,
  CupertinoIcons.briefcase,
  Icons.school_outlined,
  CupertinoIcons.person_2,
  CupertinoIcons.chat_bubble_2,
  CupertinoIcons.gear_alt,
];
const _groups = {
  '日历': ['日历', '今日笺', '日记记录'],
  '工作台': [
    '学工服务',
    '学工信息',
    '学工通知',
    '物理实验',
    '增强插件',
    '移动应用',
    '交大应用',
    '通知',
    '校历',
    '智慧电表',
    '快速请假',
    '我的收藏',
  ],
  '教务': ['课程表', '考试安排', '补考安排', '实验安排', '教务工具', '空闲教室', '成绩查询', '学分统计', '绩点规划'],
  '通讯': ['消息', '通讯录', '群聊'],
  'AI 助手': ['AI 助手', '对话记录', '模型设置'],
  '设置': ['数据管理', '日历设置', '显示模式', '缓存管理', '组件管理', 'AI 连接', '账号管理', '关于'],
};
const _weekdays = '一二三四五六日';
String _date(DateTime d) => '${d.month}月${d.day}日';
String _weekday(DateTime d) => '星期${_weekdays[d.weekday - 1]}';
int _week(DateTime d) =>
    DateTime.utc(
          d.year,
          d.month,
          d.day,
        ).difference(DateTime.utc(2026, 9, 7)).inDays ~/
        7 +
    1;
String _term(DateTime d) {
  final week = _week(d);
  return week >= 1 && week <= 20
      ? '2026.2  第 $week 周'
      : '${d.year} 年 ${d.month} 月';
}

class HuaZhu extends StatefulWidget {
  const HuaZhu({super.key, required this.preferences, this.fonts});
  final DisplayFonts? fonts;
  final SharedPreferences preferences;
  @override
  State<HuaZhu> createState() => _HuaZhuState();
}

ThemeData _theme(Brightness brightness, DisplayFont font) {
  final dark = brightness == Brightness.dark;
  final base = HuaZhuDesktopNeutral(dark);
  final primary = dark ? const Color(0xff7eb6fa) : const Color(0xff006cc4);
  final surface = dark ? const Color(0xff181819) : Colors.white;
  final color = ColorScheme.fromSeed(seedColor: primary, brightness: brightness)
      .copyWith(
        surface: surface,
        primary: primary,
        onSurface: dark ? const Color(0xffdedee0) : const Color(0xff1b1b1c),
        outlineVariant: dark
            ? const Color(0xff3e3e40)
            : const Color(0xffdadce1),
        surfaceContainerHighest: dark
            ? const Color(0xff303035)
            : const Color(0xffecf5fc),
      );
  return ThemeData(
    useMaterial3: true,
    brightness: brightness,
    colorScheme: color,
    scaffoldBackgroundColor: surface,
    fontFamily: font.family,
    fontFamilyFallback: displayFontFallback(font.family),
    extensions: [
      font,
      HuaZhuControlPalette(
        surface: surface,
        subtle: base.card,
        border: color.outlineVariant,
        foreground: color.onSurface,
        muted: base.secondary,
        selected: primary.withValues(alpha: .10),
        hover: base.hover,
        focus: primary,
        activeTrack: primary,
        inactiveTrack: base.secondary,
        thumb: Colors.white,
        success: dark ? Colors.lightGreenAccent : Colors.green.shade700,
      ),
    ],
    visualDensity: VisualDensity.standard,
    dividerColor: color.outlineVariant,
    dividerTheme: DividerThemeData(
      color: color.outlineVariant,
      thickness: 1,
      space: 1,
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        side: BorderSide(color: color.outlineVariant),
        foregroundColor: color.onSurface,
        minimumSize: const Size(44, 40),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(7)),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: base.hover,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide.none,
      ),
    ),
  );
}

class _HuaZhuState extends State<HuaZhu> {
  SharedPreferences get prefs => widget.preferences;
  late ThemeMode mode = ThemeMode.values.firstWhere(
    (m) => m.name == prefs.getString('theme'),
    orElse: () => ThemeMode.system,
  );
  late double scale = prefs.getDouble('scale') ?? 1;
  static const _fontKey = 'fontFamily';
  DisplayFonts get fonts => widget.fonts ?? DisplayFonts.instance;
  DisplayFont? _font;
  late ThemeData _lightTheme;
  late ThemeData _darkTheme;

  @override
  void initState() {
    super.initState();
    final value = prefs.get(_fontKey);
    if (value is String && value != DisplayFont.system.storageValue) {
      _restoreFont(value);
    } else {
      _setFont(DisplayFont.system);
    }
  }

  Future<void> _restoreFont(String value) async {
    final restored = await fonts.restore(value);
    if (mounted) setState(() => _setFont(restored ?? DisplayFont.system));
  }

  void _setFont(DisplayFont font) {
    _font = font;
    _lightTheme = _theme(Brightness.light, font);
    _darkTheme = _theme(Brightness.dark, font);
  }

  Future<void> _applyFont(DisplayFont font) async {
    if (!await prefs.setString(_fontKey, font.storageValue)) {
      throw StateError('字体设置保存失败');
    }
    if (mounted && _font != font) setState(() => _setFont(font));
  }

  @override
  Widget build(BuildContext context) {
    final font = _font;
    if (font == null) return const SizedBox.shrink();
    return MaterialApp(
      title: '华助',
      debugShowCheckedModeBanner: false,
      themeMode: mode,
      theme: _lightTheme,
      darkTheme: _darkTheme,
      locale: const Locale('zh', 'CN'),
      supportedLocales: const [Locale('zh', 'CN')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      builder: (context, child) => MediaQuery.withClampedTextScaling(
        minScaleFactor: scale,
        maxScaleFactor: scale,
        child: child!,
      ),
      home: _Workspace(
        prefs: prefs,
        mode: mode,
        scale: scale,
        fonts: fonts,
        font: font,
        applyFont: _applyFont,
        themeChanged: (v) {
          setState(() => mode = v);
          prefs.setString('theme', v.name);
        },
        scaleChanged: (v) {
          setState(() => scale = v);
          prefs.setDouble('scale', v);
        },
      ),
    );
  }
}

class _Workspace extends StatefulWidget {
  const _Workspace({
    required this.prefs,
    required this.mode,
    required this.scale,
    required this.fonts,
    required this.font,
    required this.applyFont,
    required this.themeChanged,
    required this.scaleChanged,
  });
  final SharedPreferences prefs;
  final ThemeMode mode;
  final double scale;
  final DisplayFonts fonts;
  final DisplayFont font;
  final Future<void> Function(DisplayFont font) applyFont;
  final ValueChanged<ThemeMode> themeChanged;
  final ValueChanged<double> scaleChanged;
  @override
  State<_Workspace> createState() => _WorkspaceState();
}

class _WorkspaceState extends State<_Workspace> {
  final stack = <String>['日历'];
  String get page => stack.last;
  int get section => _groups.entries.toList().indexWhere(
    (e) => e.key == page || e.value.contains(page),
  );
  String get category => _groups.keys.elementAt(section);
  List<String> get entries => _groups[category]!;
  DateTime date = DateTime(2026, 11, 2);
  String search = '';
  bool wide = false;
  SharedPreferences get prefs => widget.prefs;
  void refresh() => setState(() {});
  void open(String name) {
    if (name == page) return;
    if (!_groups.containsKey(name) &&
        !_groups.values.any((list) => list.contains(name))) {
      return;
    }
    setState(() {
      search = '';
      if (stack.contains(name)) {
        stack.removeRange(stack.indexOf(name) + 1, stack.length);
      } else {
        stack.add(name);
      }
    });
  }

  void back() {
    if (stack.length > 1) {
      setState(() {
        stack.removeLast();
        search = '';
      });
    }
  }

  void select(int index) {
    final name = _groups.keys.elementAt(index);
    setState(() {
      search = '';
      stack
        ..clear()
        ..add(name);
      if (wide && index != 0 && index != 4) stack.add(_groups[name]!.first);
    });
  }

  void moveDate(DateTime d) {
    setState(() => date = DateUtils.dateOnly(d));
  }

  void shift(int days) =>
      moveDate(DateTime(date.year, date.month, date.day + days));

  Widget _content() {
    if (page == category && section != 0 && section != 4) return directory();
    return switch (section) {
      0 => calendar(),
      1 => CampusServiceView(key: ValueKey(page), page: page),
      2 => AcademicView(key: ValueKey(page), page: page),
      3 ||
      4 => CommunicationView(key: ValueKey(page), page: page, onOpen: open),
      _ => settings(),
    };
  }

  @override
  Widget build(BuildContext context) {
    wide = MediaQuery.sizeOf(context).width >= 925;
    final dark = Theme.of(context).brightness == Brightness.dark;
    return PopScope(
      canPop: stack.length == 1,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) back();
      },
      child: Scaffold(
        backgroundColor: dark
            ? const Color(0xff101012)
            : wide
            ? const Color(0xffd8edfc)
            : const Color(0xfff4f5f7),
        body: SafeArea(child: wide ? desktop(dark) : mobile(dark)),
      ),
    );
  }

  Widget desktop(bool dark) {
    final colors = Theme.of(context).colorScheme;
    final rail = HuaZhuControlPalette.maybeOf(context)!;
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 24, 8),
          child: Row(
            children: [
              Image.asset('assets/huazhu.png', width: 42, height: 38),
              const SizedBox(width: 8),
              const Text(
                'HuaZhu',
                style: TextStyle(fontSize: 19, fontWeight: FontWeight.bold),
              ),
              const SizedBox(width: 28),
              const Text('林同学  ·  星帆班', style: TextStyle(fontSize: 16)),
              const Spacer(),
              Text(
                '${_date(date)}  ${_term(date)}',
                style: const TextStyle(fontSize: 16),
              ),
            ],
          ),
        ),
        Expanded(
          child: Container(
            margin: const EdgeInsets.fromLTRB(6, 0, 8, 10),
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: colors.outlineVariant),
            ),
            child: Row(
              children: [
                SizedBox(
                  width: 76,
                  child: Column(
                    children: [
                      for (int i = 0; i < _groups.length; i++) ...[
                        if (i == 4) const Spacer(),
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 5),
                          child: IconButton(
                            tooltip: _groups.keys.elementAt(i),
                            onPressed: () => select(i),
                            style: IconButton.styleFrom(
                              fixedSize: const Size.square(56),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                              foregroundColor: i == section
                                  ? colors.primary
                                  : rail.foreground,
                              backgroundColor: i == section
                                  ? rail.selected
                                  : Colors.transparent,
                            ),
                            icon: Icon(_icons[i], size: 26),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                Material(
                  color: dark
                      ? const Color(0xff222225)
                      : const Color(0xffedf6fc),
                  child: SizedBox(
                    width: 228,
                    child: Column(
                      children: [
                        _Title(category),
                        if (section == 0) ...[
                          Padding(
                            padding: const EdgeInsets.all(12),
                            child: Text(
                              _term(date),
                              style: const TextStyle(fontSize: 16),
                            ),
                          ),
                          Expanded(
                            child: ListView(
                              children: [
                                for (int i = 1; i <= 7; i++)
                                  _dayLink(
                                    DateTime(
                                      date.year,
                                      date.month,
                                      date.day + i - date.weekday,
                                    ),
                                  ),
                                const SizedBox(height: 16),
                                for (final entry in entries.skip(1))
                                  _link(entry),
                              ],
                            ),
                          ),
                          SafeArea(
                            top: false,
                            child: Padding(
                              padding: const EdgeInsets.all(14),
                              child: Row(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                children: [
                                  OutlinedButton(
                                    onPressed: () => shift(-7),
                                    child: const Text('上一周'),
                                  ),
                                  OutlinedButton(
                                    onPressed: () => shift(7),
                                    child: const Text('下一周'),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ] else ...[
                          if (section == 1 || section == 5) _searchBox(),
                          Expanded(
                            child: ListView(
                              children: [
                                for (final name in entries.where(
                                  (v) => v.contains(search),
                                ))
                                  _link(name),
                              ],
                            ),
                          ),
                          if (section == 5)
                            const Padding(
                              padding: EdgeInsets.all(18),
                              child: Text('版本号  $version'),
                            ),
                        ],
                      ],
                    ),
                  ),
                ),
                Expanded(
                  child: Material(
                    color: colors.surface,
                    child: Column(
                      children: [
                        _Title(
                          page,
                          action: stack.length > 1
                              ? OutlinedButton(
                                  onPressed: back,
                                  child: Text('返回${stack[stack.length - 2]}'),
                                )
                              : null,
                        ),
                        Expanded(child: _content()),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _dayLink(DateTime d) => _link(
    '周${_weekdays[d.weekday - 1]}   ${d.month}/${d.day}',
    selected: DateUtils.isSameDay(date, d),
    action: () {
      moveDate(d);
      open('日历');
    },
  );
  Widget _link(String label, {bool? selected, VoidCallback? action}) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 2),
    child: ListTile(
      visualDensity: VisualDensity.compact,
      selected: selected ?? page == label,
      selectedTileColor: HuaZhuControlPalette.maybeOf(context)!.selected,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      title: Text(label, style: const TextStyle(fontSize: 16)),
      onTap: action ?? () => open(label),
    ),
  );
  Widget _searchBox() => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
    child: TextField(
      key: ValueKey(category),
      onChanged: (q) => setState(() => search = q.trim()),
      decoration: InputDecoration(
        isDense: true,
        prefixIcon: const Icon(CupertinoIcons.search, size: 18),
        hintText: '搜索$category',
      ),
    ),
  );
  Widget directory() => Column(
    children: [
      if (!wide) _searchBox(),
      Expanded(
        child: ListView(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          children: [
            _Card(
              child: Column(
                children: [
                  for (final item in entries.where((v) => v.contains(search)))
                    ListTile(
                      title: Text(item),
                      trailing: const Icon(
                        CupertinoIcons.chevron_right,
                        size: 17,
                      ),
                      onTap: () => open(item),
                    ),
                  if (!entries.any((e) => e.contains(search)))
                    const Padding(
                      padding: EdgeInsets.all(28),
                      child: Text('没有匹配的项目'),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    ],
  );

  Widget mobile(bool dark) {
    final colors = Theme.of(context).colorScheme;
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 5, 12, 6),
          child: Row(
            children: [
              IconButton.filledTonal(
                tooltip: stack.length > 1 ? '返回' : '设置',
                onPressed: stack.length > 1 ? back : () => open('设置'),
                icon: Icon(
                  stack.length > 1
                      ? CupertinoIcons.chevron_left
                      : CupertinoIcons.gear_alt,
                ),
              ),
              Expanded(
                child: Text(
                  page == '日历' ? '华助' : page,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 20,
                  ),
                ),
              ),
              IconButton(
                tooltip: 'AI 助手',
                onPressed: () => open('AI 助手'),
                icon: const Icon(CupertinoIcons.chat_bubble_2),
              ),
            ],
          ),
        ),
        Expanded(child: _content()),
        if (MediaQuery.viewInsetsOf(context).bottom == 0)
          Container(
            margin: const EdgeInsets.fromLTRB(18, 3, 18, 8),
            constraints: const BoxConstraints(maxWidth: 520),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(42),
              border: Border.all(color: colors.outlineVariant),
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(42),
              child: BackdropFilter(
                filter: ImageFilter.blur(sigmaX: 8, sigmaY: 8),
                child: Material(
                  color: dark
                      ? const Color(0xcc252527)
                      : const Color(0xddffffff),
                  child: Padding(
                    padding: const EdgeInsets.all(4),
                    child: Row(
                      children: [
                        for (int i = 0; i < 4; i++)
                          Expanded(
                            child: Semantics(
                              selected: section == i,
                              button: true,
                              child: InkWell(
                                onTap: () => select(i),
                                child: AnimatedContainer(
                                  duration: const Duration(milliseconds: 170),
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 5,
                                  ),
                                  decoration: BoxDecoration(
                                    borderRadius: BorderRadius.circular(32),
                                    color: i == section
                                        ? colors.onSurface.withValues(
                                            alpha: .09,
                                          )
                                        : Colors.transparent,
                                  ),
                                  child: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(
                                        i == 0
                                            ? CupertinoIcons.house
                                            : _icons[i],
                                        size: 23,
                                        color: i == section
                                            ? colors.primary
                                            : colors.onSurface,
                                      ),
                                      Text(
                                        i == 0
                                            ? '主页'
                                            : _groups.keys.elementAt(i),
                                        style: TextStyle(
                                          fontSize: 12,
                                          color: i == section
                                              ? colors.primary
                                              : colors.onSurface,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class _Title extends StatelessWidget {
  const _Title(this.title, {this.action});
  final String title;
  final Widget? action;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(24, 22, 24, 5),
    child: Row(
      children: [
        Container(
          width: 4,
          height: 20,
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.primary,
            borderRadius: BorderRadius.circular(3),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Text(
            title,
            style: const TextStyle(fontSize: 24, fontWeight: FontWeight.bold),
            overflow: TextOverflow.ellipsis,
          ),
        ),
        ?action,
      ],
    ),
  );
}

class _Card extends StatelessWidget {
  const _Card({required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) => Material(
    color: Theme.of(context).colorScheme.surface,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(14),
      side: BorderSide(color: Theme.of(context).colorScheme.outlineVariant),
    ),
    clipBehavior: Clip.antiAlias,
    child: child,
  );
}

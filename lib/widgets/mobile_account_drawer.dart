import '../app/business_access.dart';
import '../app/remote_features.dart';
import 'ios_glass.dart';
import '../platform/ios_platform.dart';
import 'dart:async';
import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:liquid_glass_widgets/kyant_backdrop.dart' show BackdropSampling;
import 'mobile_glass_search.dart';
import 'ecjtu_search_reveal.dart' show EcjtuSearchSymbol;
import 'package:liquid_glass_widgets/kyant_backdrop.dart' show NativeBackdrop, NativeBackdropStack, LocalBackdropScope;
import 'mobile_sheet_header.dart';
import 'mobile_settings_entry_warm_up.dart';
import 'mobile_sheet.dart';
import 'dart:typed_data';
import 'package:extended_image/extended_image.dart' as editor;
import 'package:image_picker/image_picker.dart' show ImagePicker, ImageSource;
import 'mobile_chrome_button.dart';
import 'ecjtu_mobile_workspace.dart' show PaneGlassPulse;
import 'ecjtu_ink_center.dart';
import 'browser_avatar_name.dart';
import 'personal_space.dart';
import '../theme/ecjtu_theme.dart';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;
import 'package:file_selector/file_selector.dart';
import 'package:flutter/cupertino.dart';
import '../theme/ecjtu_glass.dart';
import 'ecjtu_icon.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart' as liquid;
import 'package:path_provider/path_provider.dart';
import '../data/app_models.dart';

class LocalStudentAvatar extends StatefulWidget {
  const LocalStudentAvatar(
    this.account, {
    super.key,
    this.edit = false,
    this.radius = 22,
  });
  static Future<void> prepare(BuildContext context, String id) async {
    try {
      final file = await _AvatarState.path(id);
      if (await file.exists() && context.mounted) {
        await precacheImage(_AvatarState.provider(file), context);
      }
    } on Exception {
      return;
    }
  }

  final AccountIdentity account;
  final bool edit;
  final double radius;
  @override
  State<LocalStudentAvatar> createState() => _AvatarState();
}

class _AvatarState extends State<LocalStudentAvatar> {
  static final changes = ValueNotifier<int>(0);
  File? file;
  int revision = 0;
  @override
  void dispose() {
    changes.removeListener(load);
    super.dispose();
  }

  bool busy = false;
  static ImageProvider provider(File file) =>
      ResizeImage(FileImage(file), width: 192, allowUpscaling: false);

  static Future<File> path(String id) async => File(
    '${(await getApplicationSupportDirectory()).path}/avatars/${base64Url.encode(utf8.encode(id))}.png',
  );
  @override
  void initState() {
    super.initState();
    changes.addListener(load);
    load();
  }

  @override
  void didUpdateWidget(LocalStudentAvatar old) {
    super.didUpdateWidget(old);
    if (old.account.studentId != widget.account.studentId) {
      file = null;
      load();
    }
  }

  Future<void> load() async {
    final id = widget.account.studentId;
    try {
      final ticket = ++revision;
      final f = await path(id);
      final exists = await f.exists();
      if (mounted && ticket == revision && id == widget.account.studentId) {
        final next = exists ? f : null;
        if (file?.path != next?.path || exists) setState(() => file = next);
      }
    } on Exception {
      return;
    }
  }

  final _photoBounds = GlobalKey();

  Future<void> pick({bool reset = false}) async {
    if (busy) return;
    busy = true;
    final id = widget.account.studentId;
    try {
      if (reset) {
        final current = await path(id);
        if (await current.exists()) await current.delete();
        await provider(current).evict();
        changes.value++;
        return;
      }
      final image = Platform.isAndroid || Platform.isIOS
          ? await ImagePicker().pickImage(
              source: ImageSource.gallery,
              maxWidth: 1536,
              maxHeight: 1536,
              requestFullMetadata: false,
            )
          : await openFile(
        acceptedTypeGroups: [
          const XTypeGroup(
            label: '图片',
            uniformTypeIdentifiers: ['public.image'],
            extensions: ['png', 'jpg', 'jpeg', 'webp'],
          ),
        ],
      );
      if (image == null || !mounted || widget.account.studentId != id) return;
      final bytes = await image.readAsBytes();
      if (!mounted || widget.account.studentId != id) return;
      final cropped = await Navigator.of(context, rootNavigator: true).push<Uint8List>(
        CupertinoPageRoute(
          fullscreenDialog: true,
          builder: (_) => AvatarCropPage(image: bytes),
        ),
      );
      if (!mounted || cropped == null || widget.account.studentId != id) return;
      final f = await path(id);
      await f.parent.create(recursive: true);
      final temp = File('${f.path}.tmp');
      await temp.writeAsBytes(cropped, flush: true);
      await temp.rename(f.path);
      await provider(f).evict();
      changes.value++;
    } catch (_) {
      if (mounted) {
        if (IosPlatform.usesSystemGlass) {
          await showIosGlassAlert(context, title: '无法设置头像',
              message: '请换一张图片重试', action: '好');
          return;
        }
        await liquid.GlassDialog.show<void>(
          context: context,
          title: '无法设置头像',
          message: '请换一张图片重试',
          actions: [
            liquid.GlassDialogAction(label: '好', onPressed: () => Navigator.of(context, rootNavigator: true).pop()),
          ],
        );
      }
    } finally {
      busy = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final name = browserAvatarName(widget.account.studentName);
    final c = EcjtuGlass.of(context);
    final avatar = ClipOval(
      child: SizedBox.square(
        dimension: widget.radius * 2,
        child: DecoratedBox(
          decoration: const BoxDecoration(color: Color(0xff306bb0)),
          child: file != null
              ? Image(image: provider(file!), fit: BoxFit.cover, key: ObjectKey(file))
              : Center(
                  child: name.isEmpty
                      ? const Icon(
                          CupertinoIcons.person_fill,
                          color: CupertinoColors.white,
                        )
                      : SizedBox(
                          width: widget.radius * 1.68,
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              name,
                              maxLines: 1,
                              style: TextStyle(
                                fontFamily: EcjtuTheme.bodyFontOf(context),
                                fontSize:
                                    widget.radius *
                                    (name.characters.length > 1 ? .80 : 1.08),
                                height: 1.1,
                                fontWeight: FontWeight.w500,
                                color: const Color(0xffffffff),
                              ),
                            ),
                          ),
                        ),
                ),
        ),
      ),
    );
    if (!widget.edit) return avatar;
    Widget trigger(VoidCallback onTap) => Semantics(
      key: _photoBounds,
      label: '更换本地头像',
      button: true,
      child: CupertinoButton(
        padding: EdgeInsets.zero,
        onPressed: onTap,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            avatar,
            Positioned(
              right: -2,
              bottom: -2,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: c.content,
                ),
                child: Padding(
                  padding: const EdgeInsets.all(3),
                  child: Icon(
                    CupertinoIcons.camera_fill,
                    size: 14,
                    color: c.text,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
    if (file == null) return trigger(() => pick());
    if (IosPlatform.usesSystemGlass) {
      return IosMenuTrigger(
        label: '更换本地头像',
        items: const ['更换头像', '恢复默认头像'],
        symbols: const ['photo', 'arrow.counterclockwise'],
        onSelected: (index) => unawaited(pick(reset: index == 1)),
        child: trigger(() {}),
      );
    }
    final sampled = NativeBackdrop.enabled && Platform.isAndroid &&
        !ui.ImageFilter.isShaderFilterSupported;
    final material = MobileChromeButton.menuMaterial(context);
    return liquid.GlassPopover(
      alignment: liquid.GlassMenuAlignment.topLeft,
      anchorGap: 6,
      sourceBoundsKey: _photoBounds,
      showTriggerGhost: false,
      inScene: sampled,
      useRootOverlay: true,
      interactionScale: 1,
      stretch: 0,
      enableInteractionGlow: false,
      settings: sampled ? material.copyWith(blur: .55) : material,
      popoverWidth: (MediaQuery.textScalerOf(context).scale(16) * 7 + 88)
          .clamp(0.0, MediaQuery.sizeOf(context).width - 24).toDouble(),
      popoverBorderRadius: 24,
      triggerBuilder: (_, toggle) => trigger(toggle),
      contentBuilder: (_, close) {
        Widget option(String text, IconData icon, {required bool reset}) =>
            CupertinoButton(
              minimumSize: const Size(44, 48),
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 8),
              onPressed: () {
                close();
                unawaited(pick(reset: reset));
              },
              child: Row(children: [
                Expanded(child: Text(text, style: TextStyle(fontSize: 16, color: c.text))),
                const SizedBox(width: 8),
                Icon(icon, color: c.text, size: 19),
              ]),
            );
        return Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            option('更换头像', CupertinoIcons.photo, reset: false),
            option('恢复默认头像', CupertinoIcons.arrow_counterclockwise, reset: true),
          ]),
        );
      },
    );
  }
}

class ProfileReturnButton extends StatefulWidget {
  const ProfileReturnButton({
    super.key,
    required this.animation,
    this.grouped = false,
    this.detail = false,
    this.dragProgress,
    required this.surfaceKey,
  });
  final GlobalKey surfaceKey;
  final double? dragProgress;
  final bool grouped, detail;
  final Animation<double> animation;

  @override
  State<ProfileReturnButton> createState() => _ProfileReturnButtonState();
}

class _ProfileReturnButtonState extends State<ProfileReturnButton> {
  (Animation<double>, Color, bool, GlobalKey)? _inputs;
  late Widget _returnAction;
  late Widget _search;
  Widget? _fixedPanel;

  @override
  Widget build(BuildContext context) {
    final animation = widget.animation;
    final detail = widget.detail;
    final resizing = widget.grouped && !detail;
    final ink = MobileChromeButton.ink(context);
    // The parent supplies a new drag position each frame. The symbols already
    // listen to the route animation independently of the surface width.
    if (IosPlatform.usesSystemGlass) {
      return AnimatedBuilder(animation: animation, builder: (context, _) {
        final position = widget.dragProgress ?? animation.value;
        final collapsed = detail || position >= .5;
        return IosGlassToolbar(
          key: widget.surfaceKey,
          color: ink,
          reservePair: resizing,
          actions: [
            if (resizing && !collapsed) ('magnifyingglass', '搜索工作台', () {}),
            if (collapsed)
              ('chevron.right', '收起侧栏', () => Navigator.maybePop(context))
            else
              ('huazhu.ai', 'AI', () => Navigator.maybePop(context)),
          ],
        );
      });
    }
    final inputs = (animation, ink, detail, widget.surfaceKey);
    if (_inputs != inputs) {
      _inputs = inputs;
      _fixedPanel = null;
      final arrow = Icon(CupertinoIcons.chevron_right, color: ink, size: 21);
      final icon = detail ? arrow : Stack(
        alignment: Alignment.center,
        clipBehavior: Clip.none,
        children: [
          MobileSheetHeader.symbol(
            EcjtuIcon('shell_ai.svg', size: 23, color: ink),
            ReverseAnimation(animation),
          ),
          MobileSheetHeader.symbol(arrow, animation),
        ],
      );
      _returnAction = Positioned(
        key: const ValueKey('profile-return'),
        right: 0,
        top: 0,
        width: 44,
        height: 44,
        child: CupertinoButton(
          padding: EdgeInsets.zero,
          onPressed: () => Navigator.maybePop(context),
          pressedOpacity: MobileChromeFeedback.iconOpacity(context),
          child: Semantics(label: '收起侧栏', child: icon),
        ),
      );
      _search = EcjtuSearchSymbol.launcher(size: 23, color: ink);
    }

    Widget panel(double width, double extra) => SizedBox(
      width: width,
      height: 44,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned.fill(
            child: MobileActionSurface(
              key: widget.surfaceKey,
              width: width,
              child: const SizedBox.expand(),
            ),
          ),
          if (extra > .2)
            Positioned(
              right: 46 * extra,
              top: 0,
              width: 44,
              height: 44,
              child: ChromeReveal(
                opacity: Curves.easeInOut.transform(
                  ((extra - .2) / .8).clamp(0, 1),
                ),
                sigma: 8 * (1 - extra),
                child: _search,
              ),
            ),
          _returnAction,
        ],
      ),
    );

    return LocalBackdropScope(
      child: AnimatedBuilder(
        animation: animation,
        child: resizing ? null : (_fixedPanel ??= panel(44, 0)),
        builder: (_, fixedPanel) {
          final reverse = animation.status == AnimationStatus.reverse;
          final position = widget.dragProgress ?? animation.value;
          final t = reverse ? 1 - animation.value : animation.value;
          final extra = resizing ? 1 - position : 0.0;
          final width = 44 + 48 * extra;
          return Opacity(
            opacity: detail ? position : 1,
            child: Transform.scale(
              scale: detail ? 1 : PaneGlassPulse.scaleAt(t),
              alignment: Alignment(1 - 44 / width, 0),
              child: MobileChromeFeedback(child: fixedPanel ?? panel(width, extra)),
            ),
          );
        },
      ),
    );
  }
}

class MobileAccountDrawer extends StatefulWidget {
  static final settingsEntry = MobileSettingsEntryWarmUp();

  const MobileAccountDrawer({
    super.key,
    required this.active,
    required this.accounts,
    required this.multi,
    required this.onSwitch,
    required this.onSettings,
    required this.onManage,
    this.onManagerOrigin,
    this.onPopoverChanged,
    this.externalReturn = false,
    this.favoritesOpen = false,
    this.onFavoritesChanged,
    this.onDiary,
    this.onOpen,
    this.academic = const [],
    this.workbench,
    this.loadCatalog,
    this.onSync,
    this.onAdd,
    this.onSignOut,
  });
  final AccountIdentity active;
  final List<AccountIdentity> accounts;
  final bool externalReturn;
  final bool favoritesOpen;
  final ValueChanged<bool>? onFavoritesChanged;
  final bool multi;
  final ValueChanged<String> onSwitch;
  final VoidCallback onSettings, onManage;
  final ValueChanged<Offset>? onManagerOrigin;
  final ValueChanged<bool>? onPopoverChanged;
  final VoidCallback? onDiary;
  final ValueChanged<PersonalLink>? onOpen;
  final Iterable<PersonalLink> academic;
  final Iterable<PersonalLink>? workbench;
  final Stream<List<PersonalLink>> Function()? loadCatalog;
  final VoidCallback? onSync, onAdd, onSignOut;
  @override
  State<MobileAccountDrawer> createState() => _DrawerState();
}

class _DrawerState extends State<MobileAccountDrawer> {
  final _expanded = ValueNotifier(false);
  final _linksRevision = ValueNotifier(0);
  late final space = PersonalSpace(widget.active.studentId);
  late bool editing = widget.favoritesOpen;
  bool _toggled = false;
  bool _restoredLinks = false;
  void _linksRevisionChanged() {
    if (mounted) setState(() {});
  }

  @override
  void initState() {
    super.initState();
    RemoteFeatures.current.addListener(_linksRevisionChanged);
    if (space.restoreIfReady()) {
      editing = widget.favoritesOpen || space.favoritesOpen;
      _restoredLinks = true;
      return;
    }
    unawaited(space.update().then((_) {
      if (!mounted) return;
      if (!_toggled) {
        final open = widget.favoritesOpen || space.favoritesOpen;
        if (open == editing &&
            space.favorites.isEmpty &&
            space.recent.isEmpty) {
          return;
        }
        editing = open;
      }
      _restoredLinks = true;
      _linksRevision.value++;
    }));
  }

  @override
  void dispose() {
    RemoteFeatures.current.removeListener(_linksRevisionChanged);
    _expanded.dispose();
    _linksRevision.dispose();
    super.dispose();
  }

  Future<void> save([void Function(PersonalSpace)? change]) async {
    await space.update(change);
    if (mounted) _linksRevision.value++;
  }

  Future<void> options(PersonalLink link) async {
    final favorite = space.favorites.containsKey(link.key);
    final pinned = space.pins.contains(link.key);
    await liquid.showGlassConfirmationDialog<void>(
      context: context,
      title: link.title,
      cancelLabel: '取消',
      actions: [
        liquid.GlassConfirmationDialogAction(
          label: pinned ? '取消置顶' : '置顶',
          onPressed: () => save((s) => s.pin(link)),
        ),
        liquid.GlassConfirmationDialogAction(
          label: favorite ? '取消收藏' : '收藏',
          onPressed: () => save((s) => s.star(link)),
        ),
        if (space.recent.containsKey(link.key))
          liquid.GlassConfirmationDialogAction(
            label: '从最近使用移除',
            onPressed: () => save((s) => s.recent.remove(link.key)),
          ),
      ],
    );
  }

  final _identityBounds = GlobalKey();
  final popover = liquid.GlassPopoverController();
  void go(VoidCallback fn) {
    Navigator.of(context).pop();
    fn();
  }

  @override
  Widget build(BuildContext context) {
    final a = widget.active;
    final c = EcjtuGlass.of(context);
    final savedAccounts = widget.accounts;
    late final accounts = {
      a.studentId: a,
      for (final item in savedAccounts)
        if (item.studentId != a.studentId) item.studentId: item,
    };
    final sampled = NativeBackdrop.enabled && Platform.isAndroid &&
        !ui.ImageFilter.isShaderFilterSupported;
    final glass = sampled
        ? MobileChromeButton.menuMaterial(context).copyWith(blur: .55)
        : MobileChromeButton.menuMaterial(context).copyWith(
            lensModel: liquid.GlassLensModel.backdropButton,
            backdropLens: (height: 12.0, amount: 18.0),
          );
    final type = EcjtuTheme.textOf(context);
    final metrics = EcjtuMetrics.columnForContext(
      context,
      MediaQuery.sizeOf(context),
    );
    final edge = (metrics.horizontalPadding + 6).clamp(20.0, 28.0).toDouble();
    final gap = EcjtuMetrics.pageHeaderGapFor(context);
    final primary = type.titleMedium!.copyWith(
      color: c.text,
      fontSize: 18,
      height: 24 / 18,
      fontWeight: FontWeight.w500,
    );
    final secondary = type.bodyMedium!.copyWith(
      color: c.muted,
      fontSize: 15,
      height: 20 / 15,
    );
    Widget ink(String label, TextStyle style, {double center = .3795}) =>
        EcjtuInkCenter.control(
          fontSize: style.fontSize!,
          inkCenterEm: center,
          singleLineHeight: style.height ?? 1.3,
          child: Text(label, style: style),
        );
    final navigation = primary.copyWith(
      fontSize: 22,
      height: 26 / 22,
      fontWeight: FontWeight.w600,
    );
    Widget button(
      String label,
      Widget icon,
      VoidCallback action, {
      Widget? trailing,
    }) => CupertinoButton(
      pressedOpacity: 1,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 15),
      onPressed: action,
      child: Row(
        children: [
          SizedBox.square(
            dimension: 26,
            child: IconTheme(
              data: IconThemeData(size: 26, color: c.text),
              child: icon,
            ),
          ),
          const SizedBox(width: 20),
          if (trailing == null) Expanded(child: ink(label, navigation)) else ...[
            Flexible(child: ink(label, navigation)),
            const SizedBox(width: 7),
            trailing,
          ],

        ],
      ),
    );
    Widget accountRow(AccountIdentity b) => CupertinoButton(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 12),
      onPressed: () => b.studentId == a.studentId
          ? popover.close()
          : go(() => widget.onSwitch(b.studentId)),
      child: Row(
        children: [
          SizedBox(
            width: 28,
            child: b.studentId == a.studentId
                ? Icon(CupertinoIcons.check_mark, color: c.text, size: 18)
                : null,
          ),
          LocalStudentAvatar(b, radius: 18),
          const SizedBox(width: 13),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(b.studentName, style: primary),
                const SizedBox(height: 4),
                Wrap(
                  spacing: 10,
                  children: [
                    FittedBox(fit: BoxFit.scaleDown, child: Text(b.studentId, maxLines: 1, style: secondary)),
                    Text(b.authMode.displayName, style: secondary),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
    Widget circle(String label, Widget icon, VoidCallback tap) => Semantics(
      label: label,
      button: true,
      child: MobileChromeButton(inScene: true, icon: icon, onTap: tap),
    );
    final identity = type.titleLarge!.copyWith(
      fontSize: 18,
      height: 24 / 18,
      fontWeight: FontWeight.w400,
      color: c.text,
    );
    Widget accountAction(
      String label,
      IconData glyph,
      VoidCallback press, {
      bool danger = false,
    }) {
      final ink = danger
          ? CupertinoColors.systemRed.resolveFrom(context)
          : c.text;
      return Builder(builder: (row) => CupertinoButton(
        padding: const EdgeInsets.fromLTRB(40, 12, 16, 12),
        minimumSize: const Size(44, 50),
        onPressed: () {
          final box = row.findRenderObject();
          if (box is RenderBox && box.hasSize) {
            widget.onManagerOrigin?.call(box.localToGlobal(box.size.center(Offset.zero)));
          }
          press();
        },
        child: Row(
          children: [
            SizedBox.square(
              dimension: 28,
              child: Center(
                child: Icon(
                  glyph,
                  key: ValueKey('glyph-$label'),
                  size: 23,
                  color: ink,
                ),
              ),
            ),
            const SizedBox(width: 17),
            Expanded(
              child: EcjtuInkCenter(
                inkCenterEm: .3795,
                text: Text(
                  label,
                  style: primary.copyWith(
                    color: ink,
                    fontSize: 17,
                    height: 22 / 17,
                  ),
                ),
              ),
            ),
          ],
        ),
      ));
    }

    Future<void> signOut() async {
      final navigator = Navigator.of(context, rootNavigator: true);
      final yes = IosPlatform.usesSystemGlass
          ? await showIosGlassAlert(context,
              title: '退出${a.studentName}的登录？', cancel: '取消',
              action: '退出登录', destructive: true)
          : await liquid.GlassDialog.show<bool>(
        context: context,
        title: '退出${a.studentName}的登录？',
        actions: [
          liquid.GlassDialogAction(label: '取消', onPressed: () => navigator.pop(false)),
          liquid.GlassDialogAction(label: '退出登录', isDestructive: true,
            onPressed: () => navigator.pop(true)),
        ],
      );
      if (yes == true && mounted) go(widget.onSignOut!);
    }
    Widget accountMenu(
      BuildContext context,
      VoidCallback close,
    ) => ConstrainedBox(
      constraints: BoxConstraints(
        maxHeight:
            MediaQuery.sizeOf(context).height -
            MediaQuery.paddingOf(context).vertical -
            48,
      ),
      child: SingleChildScrollView(
        physics: const ClampingScrollPhysics(),
        padding: const EdgeInsets.all(10),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final b in accounts.values)
              KeyedSubtree(key: ValueKey(b.studentId), child: accountRow(b)),
            Container(
              height: .5,
              color: c.contentBorder,
              margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
            ),
            accountAction('账户管理', CupertinoIcons.person_2, () {
              close();
              widget.onManage();
            }),
            if (widget.multi && widget.onAdd != null)
              accountAction('添加账户', CupertinoIcons.person_badge_plus, () {
                close();
                widget.onAdd!();
              }),
            if (widget.onSignOut != null)
              accountAction(
                '退出登录',
                CupertinoIcons.square_arrow_right,
                signOut,
                danger: true,
              ),
          ],
        ),
      ),
    );
    Widget studentHeader() {
      final className = a.className.replaceFirstMapped(
        RegExp(r'\s*(\d+)\s*班$'),
        (m) => '\u2060${m[1]}\u2060班',
      );
      final close = circle(
        '收起侧栏',
        Icon(CupertinoIcons.chevron_right, color: c.text, size: 21),
        () => Navigator.pop(context),
      );
      final name = Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Flexible(child: ink(a.studentName, identity)),
          const SizedBox(width: 8),
          Icon(CupertinoIcons.chevron_down, size: 16, color: c.muted),
        ],
      );
      final studentInfo = secondary.copyWith(
        fontSize: 15,
        height: 20 / 15,
        fontWeight: FontWeight.w400,
        fontFeatures: const [FontFeature.tabularFigures()],
      );
      Widget detail(String value) => value.trim().isEmpty
          ? const SizedBox.shrink()
          : Padding(
              padding: const EdgeInsets.only(top: 3),
              child: Text(value, style: studentInfo, softWrap: true),
            );
      Widget trigger(VoidCallback toggle) => Semantics(
      button: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: toggle,
        child: SizedBox(
          height: 44,
          child: Align(
            alignment: AlignmentDirectional.centerStart,
            child: Row(
              key: _identityBounds,
              mainAxisSize: MainAxisSize.min,
              children: [
                LocalStudentAvatar(a, radius: 18),
                const SizedBox(width: 10),
                Flexible(child: name),
              ],
            ),
          ),
        ),
      ),
    );
      void expanded(bool value) {
        widget.onPopoverChanged?.call(value);
        _expanded.value = value;
      }
      Widget nativeAccounts() {
        final entries = <(String, String, String, VoidCallback)>[
          for (final b in accounts.values)
            (b.studentName, '${b.studentId} · ${b.authMode.displayName}',
             'person.crop.circle', () {
              if (b.studentId != a.studentId) go(() => widget.onSwitch(b.studentId));
            }),
          ('账户管理', '', 'person.2', widget.onManage),
          if (widget.multi && widget.onAdd != null)
            ('添加账户', '', 'person.badge.plus', widget.onAdd!),
          if (widget.onSignOut != null)
            ('退出登录', '', 'rectangle.portrait.and.arrow.right', signOut),
        ];
        return IosListPopover(
          label: a.studentName, selected: 0,
          items: [for (final item in entries) item.$1],
          subtitles: [for (final item in entries) item.$2],
          symbols: [for (final item in entries) item.$3],
          destructive: widget.onSignOut == null ? -1 : entries.length - 1,
          onOpen: () => expanded(true),
          onClose: () => expanded(false),
          onSelected: (index) => entries[index].$4(),
          child: trigger(() {}),
        );
      }
      return Padding(
        padding: const EdgeInsets.fromLTRB(10, 18, 10, 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: IosPlatform.usesSystemGlass ? nativeAccounts() : liquid.GlassPopover(
                    controller: popover,
                    showTriggerGhost: false,
                    sourceBoundsKey: _identityBounds,
                    sourceHasBackground: false,
                    inScene: sampled,
                    useRootOverlay: true,
                    enableInteractionGlow: false,
                    blurRampDuration: const Duration(milliseconds: 135),
                    settings: glass,
                    popoverWidth:
                        (MediaQuery.sizeOf(context).width - edge * 2 - 52)
                            .clamp(180.0, 290.0)
                            .toDouble(),
                    popoverBorderRadius: 29,
                    alignment: liquid.GlassMenuAlignment.topLeft,
                    screenPadding: EdgeInsets.symmetric(
                      horizontal: edge,
                      vertical: 16,
                    ),
                    interactionScale: 1,
                    stretch: 0,
                    onOpen: () => expanded(true),
                    onClose: () => expanded(false),
                    contentBuilder: accountMenu,
                    triggerBuilder: (_, toggle) => trigger(toggle),
                  ),
                ),
                const SizedBox(width: 8),
                if (widget.externalReturn)
                  const SizedBox.square(dimension: 44)
                else
                  close,
              ],
            ),
            const SizedBox(height: 6),
            detail(a.studentId),
            Wrap(
              spacing: 12,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                if (className.trim().isNotEmpty) detail(className),
                if (a.enrollmentStatus.trim().isNotEmpty)
                  detail(a.enrollmentStatus),
              ],
            ),
          ],
        ),
      );
    }

    Widget heading(String name) => Container(
      alignment: Alignment.centerLeft,
      constraints: const BoxConstraints(minHeight: 48),
      padding: const EdgeInsets.symmetric(horizontal: 10),
      child: ink(name, navigation.copyWith(fontSize: 20, height: 26 / 20)),
    );
    Widget item(PersonalLink link) {
      final button = CupertinoButton(
          minimumSize: const Size(double.infinity, 48),
          alignment: Alignment.centerLeft,
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
          onPressed: () => widget.onOpen?.call(link),
          child: ink(link.title, primary.copyWith(fontWeight: FontWeight.w400)),
        );
      if (IosPlatform.usesSystemGlass) {
        final pinned = space.pins.contains(link.key);
        final favorite = space.favorites.containsKey(link.key);
        final recent = space.recent.containsKey(link.key);
        return IosRowMenu(
          identity: link.key,
          onTap: () => widget.onOpen?.call(link),
          title: link.title,
          items: [
            pinned ? '取消置顶' : '置顶',
            favorite ? '取消收藏' : '收藏',
            if (recent) '从最近使用移除',
          ],
          symbols: [
            pinned ? 'pin.slash' : 'pin',
            favorite ? 'star.slash' : 'star',
            if (recent) 'trash',
          ],
          destructive: recent ? 2 : -1,
          onSelected: (index) => save((s) {
            switch (index) {
              case 0: s.pin(link);
              case 1: s.star(link);
              case 2: s.recent.remove(link.key);
            }
          }),
          child: button,
        );
      }
      return Semantics(
        onLongPress: () => options(link),
        child: GestureDetector(onLongPress: () => options(link), child: button),
      );
    }
    final expandDuration = Duration(
      milliseconds: MediaQuery.disableAnimationsOf(context) ? 0 : 260,
    );
    void toggleFavorites() {
      editing = !editing;
      _toggled = true;
      _linksRevision.value++;
      final open = editing;
      widget.onFavoritesChanged?.call(open);
      unawaited(space.update((s) => s.favoritesOpen = open));
    }

    final workbench = widget.workbench;
    late final academic = {for (final link in widget.academic) link.key: link};
    // A combined catalog can also supply tools through the academic list.
    late final tools = workbench == null
        ? academic
        : {for (final link in workbench) link.key: link};
    bool accessible(String key, PersonalLink entry) => BusinessAccess.link(entry.kind,entry.id) && switch (entry.kind) {
      'mobile' => widget.active.authMode == AuthMode.mobile,
      'campus' => widget.active.authMode != AuthMode.jwxt,
      'root' || 'enhancement' => tools.containsKey(key),
      _ => true,
    };

    Widget links() {
      final favorites = space.favorites.entries
          .where((e) => accessible(e.key, e.value))
          .map((e) => e.value);
      final pins = [
        if (!editing)
          for (final key in space.pins)
            if (space.favorites[key] case final link?)
              if (accessible(key, link)) link,
      ];
      final recent = space.enabled
          ? space.recent.entries
                .toList()
                .reversed
                .where(
                  (e) =>
                      !space.pins.contains(e.key) && accessible(e.key, e.value),
                )
                .take(5)
                .map((e) => e.value)
                .toList()
          : const <PersonalLink>[];
      late final available = {
        if (workbench != null) ...tools,
        ...academic,
        if (widget.loadCatalog == null) ...space.recent,
      }..removeWhere((key, _) => space.favorites.containsKey(key));
      final canAdd =
          editing && (widget.loadCatalog != null || available.isNotEmpty);
      final hasFavorites = editing && favorites.isNotEmpty;

      Future<void> addFavorite() async {
        final catalog = widget.loadCatalog?.call();
        final chosen = await showMobileCatalog(
          context,
          available: available,
          catalog: catalog,
          adding: true,
          excluded: space.favorites.keys.toSet(),
        );
        if (chosen != null && mounted) {
          if (!editing) toggleFavorites();
          await save((s) => s.star(chosen));
        }
      }

      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Expanded(
                child: button(
                  '我的收藏',
                  const Icon(CupertinoIcons.star),
                  toggleFavorites,
                  trailing: AnimatedRotation(
                    key: ValueKey(_restoredLinks),
                    turns: editing ? 0 : -.25,
                    duration: expandDuration,
                    curve: Curves.easeInOut,
                    child: EcjtuChevronGlyph(size: 12, color: c.muted),
                  ),
                ),
              ),
              if (hasFavorites && canAdd)
                CupertinoButton(
                  padding: EdgeInsets.zero,
                  onPressed: addFavorite,
                  child: Icon(
                    CupertinoIcons.plus,
                    size: 21,
                    color: c.text,
                    semanticLabel: '添加收藏',
                  ),
                ),
            ],
          ),
          SizedBox(
            width: double.infinity,
            child: AnimatedSize(
              key: ValueKey(_restoredLinks),
              duration: expandDuration,
              curve: Curves.easeOutCubic,
              alignment: Alignment.topCenter,
              child: RepaintBoundary(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (pins.isNotEmpty) ...[
                      const SizedBox(height: 24),
                      heading('已置顶'),
                      for (final link in pins) item(link),
                    ],
                    if (editing) ...[
                      for (final e in favorites) item(e),
                      if (!hasFavorites && canAdd)
                        CupertinoButton(
                          pressedOpacity: 1,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 12,
                          ),
                          onPressed: addFavorite,
                          child: Row(
                            children: [
                              Icon(
                                CupertinoIcons.plus_circle,
                                size: 23,
                                color: c.text,
                              ),
                              const SizedBox(width: 14),
                              ink('添加收藏', primary.copyWith(color: c.text)),
                            ],
                          ),
                        ),
                    ],
                  ],
                ),
              ),
            ),
          ),
          if (recent.isNotEmpty) ...[
            const SizedBox(height: 24),
            heading('最近使用'),
            for (final e in recent) item(e),
          ],
        ],
      );
    }

    // Skia adds a third stop after a partial gradient. Clamp at the fade
    // endpoint to use the warmed two-stop shader. Impeller prefers full width.
    const fadeEnd = .65;
    final impeller = ui.ImageFilter.isShaderFilterSupported;
    return ValueListenableBuilder<bool>(
      valueListenable: _expanded,
      builder: (_, expanded, child) => PopScope(
        canPop: !expanded,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop && _expanded.value && !IosPlatform.usesSystemGlass) popover.close();
        },
        child: child!,
      ),
      child: LocalBackdropScope(child: NativeBackdropStack(sheet: true, children: [
        DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: [
              c.dark ? const Color(0xFF19191C) : const Color(0xFFE8E8EA),
              c.mobileCanvas,
            ],
            end: impeller
                ? Alignment.centerRight
                : const Alignment(2 * fadeEnd - 1, 0),
            stops: impeller ? const [0, fadeEnd] : const [0, 1],
          ),
        ),
        child: SafeArea(
          minimum: EcjtuMetrics.mobileHomeMinimum(context),
          child: DefaultTextStyle(
            style: type.bodyLarge!.copyWith(
              color: c.text,
              fontSize: 17,
              height: 22 / 17,
            ),
            child: SingleChildScrollView(
              physics: const ClampingScrollPhysics(),
              padding: EdgeInsets.fromLTRB(
                edge - 10,
                0,
                edge - 10,
                52 + 2 * gap,
              ),
              child: Column(
                children: [
                  studentHeader(),
                  const SizedBox(height: 12),
                  if (widget.onDiary != null)
                    button(
                      '我的日记',
                      const Icon(CupertinoIcons.book),
                      () => go(widget.onDiary!),
                    ),
                  ValueListenableBuilder<int>(
                    valueListenable: _linksRevision,
                    builder: (_, _, _) => links(),
                  ),
                  if (widget.onSync != null)
                    button(
                      '刷新数据',
                      EcjtuIcon(
                        'desktop_refresh.svg',
                        size: 26,
                        color: c.text,
                      ),
                      () => go(widget.onSync!),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
      SafeArea(
        minimum: EcjtuMetrics.mobileHomeMinimum(context),
        child: Align(
          alignment: Alignment.bottomLeft,
          child: Padding(
            padding: EdgeInsets.only(left: edge, bottom: gap),
            child: circle(
              '设置',
              EcjtuIcon('desktop_settings.svg', size: 23, color: c.text),
              widget.onSettings,
            ),
          ),
        ),
      ),
      ])),
    );
  }
}

Future<PersonalLink?> showMobileCatalog(
  BuildContext context, {
  required Map<String, PersonalLink> available,
  required Stream<List<PersonalLink>>? catalog,
  PersonalSpace? recent,
  bool adding = false,
  Set<String> excluded = const {},
}) async {
  final c = EcjtuGlass.of(context);
  final primary = EcjtuTheme.textOf(
    context,
  ).titleMedium!.copyWith(color: c.text, fontSize: 17, height: 1.35);
  Future<void>? history;
  if (recent != null) {
    try {
      if (!recent.restoreIfReady()) {
        history = recent.update().catchError((Object _) {});
      }
    } on Object {
      // Use the serialized reader for legacy entries and incomplete migrations.
      history = recent.update().catchError((Object _) {});
    }
  }
  // Subscribe before the first sheet layout so memory hits are already
  // available when the list chooses its first visible rows.
  final feed = ValueNotifier<List<PersonalLink>?>(null);
  final loading = ValueNotifier(catalog != null);
  void finish() => loading.value = false;
  final subscription = catalog?.listen(
    (links) {
      feed.value = links;
      loading.value = true;
    },
    onError: (Object _) => finish(),
    onDone: finish,
  );
  try {
    final sheet = _CatalogSheet(
      colors: c,
      primary: primary,
      available: available,
      feed: feed,
      loading: loading,
      history: history,
      recent: recent,
      adding: adding,
      excluded: excluded,
    );
    return await showMobileSheet<PersonalLink>(
      context: context,
      handOffAfterDismissal: true,
      builder: (_) => sheet,
    );
  } finally {
    unawaited(subscription?.cancel());
    loading.dispose();
    feed.dispose();
  }
}

class _CatalogSheet extends StatefulWidget {
  const _CatalogSheet({
    required this.colors,
    required this.primary,
    required this.available,
    required this.feed,
    required this.loading,
    required this.history,
    required this.recent,
    required this.adding,
    required this.excluded,
  });

  final EcjtuGlass colors;
  final TextStyle primary;
  final Map<String, PersonalLink> available;
  final ValueListenable<List<PersonalLink>?> feed;
  final ValueListenable<bool> loading;
  final Future<void>? history;
  final PersonalSpace? recent;
  final bool adding;
  final Set<String> excluded;

  @override
  State<_CatalogSheet> createState() => _CatalogSheetState();
}

class _CatalogItem {
  _CatalogItem(this.link);

  final PersonalLink link;
  ({bool first, bool last, Widget child})? row;
  late final key = link.key;
  late final group = link.group.isEmpty ? '教务' : link.group;
  late final dedup = '${link.group}/${link.title.trim()}/${link.source}';
  late final search = '${link.title} $group'.toLowerCase();
}

class _CatalogSheetState extends State<_CatalogSheet> {
  final _query = ValueNotifier('');
  final _headerOverContent = ValueNotifier(false);
  Widget? _catalogBody;
  // Successive directory snapshots share unchanged PersonalLink instances.
  final _items = Expando<_CatalogItem>();

  _CatalogItem _item(PersonalLink link) => _items[link] ??= _CatalogItem(link);

  bool _settled = false;

  void _catalogChanged() {
    _catalogBody = null;
    if (_settled) setState(() {});
  }

  @override
  void initState() {
    super.initState();
    widget.feed.addListener(_catalogChanged);
    RemoteFeatures.current.addListener(_accessChanged);
  }

  void _accessChanged() {
    if (mounted) setState(() => _catalogBody = null);
  }

  @override
  void didUpdateWidget(_CatalogSheet oldWidget) {
    super.didUpdateWidget(oldWidget);
    _catalogBody = null;
  }

  @override
  void dispose() {
    RemoteFeatures.current.removeListener(_accessChanged);
    widget.feed.removeListener(_catalogChanged);
    _headerOverContent.dispose();
    _query.dispose();
    super.dispose();
  }

  Map<String, _CatalogItem> _merge(List<PersonalLink>? data) {
    final links = <String,_CatalogItem>{
      for (final entry in widget.available.entries)
        if (BusinessAccess.link(entry.value.kind,entry.value.id)) entry.key: _item(entry.value),
    };
    if (data != null) {
      for (final link in data) {
        if (!BusinessAccess.link(link.kind,link.id)) continue;
        final item = _item(link);
        if (!widget.excluded.contains(item.key)) links[item.key] = item;
      }
    }
    return links;
  }

  List<MapEntry<String, List<_CatalogItem>>> _sections(
    Map<String, _CatalogItem> links, {
    required bool includeRecent,
  }) {
    final groups = <String, List<_CatalogItem>>{};
    final recent = widget.recent;
    if (includeRecent && recent != null && recent.enabled) {
      final latest = recent.recent.keys.toList().reversed
          .map((key) => links[key])
          .whereType<_CatalogItem>()
          .take(5)
          .toList();
      if (latest.isNotEmpty) groups['最近使用'] = latest;
    }
    final recentKeys = groups['最近使用']?.map((item) => item.key).toSet();
    final seen = <String>{};
    for (final item in links.values) {
      if (recentKeys?.contains(item.key) == true || !seen.add(item.dedup)) {
        continue;
      }
      (groups[item.group] ??= []).add(item);
    }
    const order = ['最近使用', '教务', '工作台', '增强插件', '学工信息', '移动应用', '交大应用'];
    int rank(String name) {
      final index = order.indexOf(name);
      return index < 0 ? order.length : index;
    }

    return groups.entries.toList()
      ..sort((a, b) {
        final diff = rank(a.key) - rank(b.key);
        return diff == 0 ? a.key.compareTo(b.key) : diff;
      });
  }

  IconData _symbol(PersonalLink link) => switch (link.kind) {
    'notice' => CupertinoIcons.doc_text,
    'academic' => switch (link.title) {
      '成绩' => CupertinoIcons.chart_bar,
      '考试安排' => CupertinoIcons.doc_text,
      '补考安排' => CupertinoIcons.clock,
      '实验安排' => CupertinoIcons.timer,
      '教务工具' => CupertinoIcons.square_grid_2x2,
      _ => CupertinoIcons.calendar,
    },
    _ =>
      link.title.contains('电费')
          ? CupertinoIcons.bolt
          : CupertinoIcons.square_grid_2x2,
  };

  @override
  Widget build(BuildContext context) {
    _settled = !BackdropSampling.pausedOf(context);
    final catalog = widget.feed.value;
    final primary = widget.primary;
    return MobileSheetViewport(
      glassHeader: true,
      headerOverContent: _headerOverContent,
      header: Padding(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 12),
        child: SizedBox(
          height: 44,
          child: NavigationToolbar(
            leading: Semantics(
              label: '关闭',
              button: true,
              child: MobileChromeButton(
                icon: Icon(CupertinoIcons.xmark, color: widget.colors.text, size: 21),
                onTap: () => Navigator.pop(context),
              ),
            ),
            middle: Text(
              widget.adding ? '添加收藏' : '搜索工作台',
              style: primary.copyWith(fontWeight: FontWeight.w600),
            ),
            trailing: const SizedBox.square(dimension: 44),
          ),
        ),
      ),
      search: MobileGlassSearch(
        inScene: true,
        key: const ValueKey('catalog-search'),
        autofocus: _settled && !widget.adding,
        placeholder: '搜索应用和服务',
        onChanged: (value) => _query.value = value.trim().toLowerCase(),
      ),
      content: _catalogBody ??= NotificationListener<ScrollNotification>(
        onNotification: (event) {
          if (event.depth == 0 && event.metrics.axis == Axis.vertical) {
            _headerOverContent.value = event.metrics.extentBefore > 0;
          }
          return false;
        },
        child: FutureBuilder<void>(
          future: widget.history,
          builder: (_, _) {
            late final links = _merge(catalog);
            late final all = _sections(links, includeRecent: false);
            late final idle = !widget.adding && widget.recent?.enabled == true
                ? _sections(links, includeRecent: true)
                : all;
            return ValueListenableBuilder<String>(
              valueListenable: _query,
              builder: (_, query, _) => _list(
                query.isEmpty ? idle : all,
                query,
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _list(
    List<MapEntry<String, List<_CatalogItem>>> sections,
    String query,
  ) {
    final secondary = widget.primary.copyWith(color: widget.colors.muted, fontSize: 15);
    final heading = secondary.copyWith(fontWeight: FontWeight.w600);
    final groups = <({int start, String name, List<_CatalogItem> items})>[];
    var count = 0;
    for (final section in sections) {
      final items = query.isEmpty
          ? section.value
          : section.value.where((item) => item.search.contains(query)).toList();
      if (items.isEmpty) continue;
      groups.add((start: count, name: section.key, items: items));
      count += 1 + items.length;
    }
    final progress = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        const SheetActivityIndicator(radius: 7),
        const SizedBox(width: 7),
        Text('正在加载应用…', style: secondary),
      ],
    );
    return ListView.builder(
      key: ValueKey(widget.adding),
      padding: const EdgeInsets.fromLTRB(20, MobileSheetViewport.inset - 12, 20, 94),
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      itemCount: count == 0 ? 1 : count,
      itemBuilder: (context, index) {
        if (groups.isEmpty) {
          return Padding(
            padding: const EdgeInsets.all(24),
            child: ValueListenableBuilder<bool>(
              valueListenable: widget.loading,
              builder: (_, loading, _) => Center(
                child: loading
                    ? progress
                    : Text(
                        widget.adding ? '暂无可添加的项目' : '没有找到匹配的应用',
                        style: secondary,
                      ),
              ),
            ),
          );
        }
        final group = groups.lastWhere((g) => g.start <= index);
        if (index == group.start) {
          return Padding(
            padding: const EdgeInsets.fromLTRB(12, 18, 12, 8),
            child: Row(
              children: [
                Expanded(child: Text(group.name, style: heading)),
                if (index == 0)
                  Expanded(
                    child: SizedBox(
                      height: MediaQuery.textScalerOf(context).scale(heading.fontSize!) *
                          heading.height!,
                      child: ValueListenableBuilder<bool>(
                        valueListenable: widget.loading,
                        builder: (_, loading, _) => loading
                            ? FittedBox(
                                fit: BoxFit.scaleDown,
                                alignment: AlignmentDirectional.centerEnd,
                                child: progress,
                              )
                            : const SizedBox.shrink(),
                      ),
                    ),
                  ),
              ],
            ),
          );
        }
        final offset = index - group.start - 1;
        final item = group.items[offset];
        final first = offset == 0;
        final last = offset == group.items.length - 1;
        final cached = item.row;
        if (cached != null && cached.first == first && cached.last == last) {
          return cached.child;
        }
        // Keep only the builder when the row leaves the viewport.
        final child = Builder(
          builder: (_) => _row(item.link, first: first, last: last),
        );
        item.row = (first: first, last: last, child: child);
        return child;
      },
    );
  }

  Widget _row(PersonalLink link, {required bool first, required bool last}) {
    final c = widget.colors;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: c.dark ? const Color(0xff272628) : CupertinoColors.white,
        borderRadius: BorderRadius.vertical(
          top: first ? const Radius.circular(18) : Radius.zero,
          bottom: last ? const Radius.circular(18) : Radius.zero,
        ),
      ),
      child: Column(
        children: [
          if (!first)
            Padding(
              padding: const EdgeInsets.only(left: 54),
              child: SizedBox(
                width: double.infinity,
                height: .5,
                child: ColoredBox(color: c.contentBorder),
              ),
            ),
          CupertinoButton(
            padding: const EdgeInsets.symmetric(vertical: 15, horizontal: 16),
            onPressed: () => Navigator.pop(context, link),
            child: Row(
              children: [
                if (link.icon.isEmpty)
                  Icon(_symbol(link), color: c.accent, size: 23)
                else
                  EcjtuIcon(link.icon, size: 23, color: c.accent),
                const SizedBox(width: 15),
                Expanded(
                  child: Text(
                    link.title,
                    style: widget.primary.copyWith(fontWeight: FontWeight.w400),
                  ),
                ),
                const SizedBox(width: 8),
                Icon(
                  widget.adding ? CupertinoIcons.plus_circle : CupertinoIcons.chevron_right,
                  color: c.muted,
                  size: 21,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class AvatarCropPage extends StatefulWidget {
  const AvatarCropPage({super.key, required this.image});
  final Uint8List image;
  @override
  State<AvatarCropPage> createState() => _AvatarCropState();
}

class _AvatarCropState extends State<AvatarCropPage> {
  final _editor = GlobalKey<editor.ExtendedImageEditorState>();
  bool _saving = false;
  bool _ready = false;

  Future<void> _save() async {
    final state = _editor.currentState;
    final image = state?.image;
    final source = state?.getCropRect();
    if (_saving || image == null || source == null || source.isEmpty) return;
    setState(() => _saving = true);
    try {
      final side = source.shortestSide.round().clamp(1, 1536);
      final recorder = ui.PictureRecorder();
      Canvas(recorder).drawImageRect(
        image, source, Offset.zero & Size.square(side.toDouble()),
        Paint()..filterQuality = FilterQuality.medium,
      );
      final picture = recorder.endRecording();
      final output = await picture.toImage(side, side).whenComplete(picture.dispose);
      final data = await output.toByteData(format: ui.ImageByteFormat.png)
          .whenComplete(output.dispose);
      if (data == null) throw StateError('PNG encode failed');
      if (mounted && ModalRoute.of(context)?.isCurrent == true) {
        Navigator.pop(context, data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes));
      }
    } catch (_) {
      if (!mounted) return;
      setState(() => _saving = false);
      if (IosPlatform.usesSystemGlass) {
        await showIosGlassAlert(context, title: '裁剪失败', action: '好');
        return;
      }
      await liquid.GlassDialog.show<void>(
        context: context, title: '裁剪失败',
        actions: [
          liquid.GlassDialogAction(label: '好', onPressed: () =>
            Navigator.of(context, rootNavigator: true).pop()),
        ],
      );
    }
  }

  @override
  Widget build(BuildContext context) => CupertinoTheme(
    data: const CupertinoThemeData(brightness: Brightness.dark),
    child: CupertinoPageScaffold(
      backgroundColor: CupertinoColors.black,
      navigationBar: const CupertinoNavigationBar(
        automaticallyImplyLeading: false,
        backgroundColor: CupertinoColors.black,
        border: null,
        middle: Text('裁剪头像'),
      ),
      child: SafeArea(
        child: Column(children: [
          Expanded(
            child: IgnorePointer(
              ignoring: _saving,
              child: editor.ExtendedImage.memory(
                widget.image,
                mode: editor.ExtendedImageMode.editor,
                fit: BoxFit.contain,
                extendedImageEditorKey: _editor,
                enableLoadState: true,
                loadStateChanged: (state) {
                  if (state.extendedImageLoadState == editor.LoadState.loading) {
                    return const Center(child: SheetActivityIndicator());
                  }
                  if (state.extendedImageLoadState == editor.LoadState.failed) {
                    return const Center(child: Text('无法读取图片'));
                  }
                  if (!_ready) {
                    WidgetsBinding.instance.addPostFrameCallback((_) {
                      if (mounted && !_ready) setState(() => _ready = true);
                    });
                  }
                  return null;
                },
                initEditorConfigHandler: (_) => editor.EditorConfig(
                  cropAspectRatio: 1,
                  initCropRectType: editor.InitCropRectType.layoutRect,
                  cropLayerPainter: const _AvatarMask(),
                  hitTestSize: 0,
                  hitTestBehavior: HitTestBehavior.opaque,
                  maxScale: 8,
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 14),
            child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
              CupertinoButton(
                onPressed: _saving ? null : () => Navigator.pop(context),
                child: const Text('取消', style: TextStyle(color: CupertinoColors.white)),
              ),
              CupertinoButton(
                onPressed: !_ready || _saving ? null : () => _editor.currentState?.reset(),
                child: const Icon(CupertinoIcons.arrow_counterclockwise,
                    color: CupertinoColors.white, semanticLabel: '还原'),
              ),
              CupertinoButton(
                color: CupertinoColors.white,
                borderRadius: BorderRadius.circular(24),
                padding: const EdgeInsets.symmetric(horizontal: 21),
                onPressed: !_ready || _saving ? null : _save,
                child: _saving ? const SheetActivityIndicator()
                    : const Text('完成', style: TextStyle(
                        color: CupertinoColors.black, fontWeight: FontWeight.w600)),
              ),
            ]),
          ),
        ]),
      ),
    ),
  );
}

class _AvatarMask extends editor.EditorCropLayerPainter {
  const _AvatarMask();

  @override
  void paint(Canvas canvas, Size size, editor.ExtendedImageCropLayerPainter painter, Rect rect) {
    final mask = Path()
      ..fillType = PathFillType.evenOdd
      ..addRect(rect)
      ..addOval(painter.cropRect);
    canvas.drawPath(mask, Paint()..color = const Color(0xAA000000));
    canvas.drawOval(painter.cropRect, Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1
      ..color = const Color(0xCCFFFFFF));
  }
}

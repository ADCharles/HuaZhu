import '../../widgets/ios_glass.dart';
import '../../platform/ios_platform.dart';
import 'package:liquid_glass_widgets/kyant_backdrop.dart' show NativeBackdrop, BackdropLensSampler;
import 'dart:ui' as ui;
import 'package:flutter/cupertino.dart' show CupertinoSheetRoute;
import '../../theme/source_han_fonts.dart';
import '../../widgets/mobile_chrome_button.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart' as liquid;
import 'package:flutter/material.dart';
import '../../widgets/ecjtu_ios_icon_button.dart';
import '../../widgets/ecjtu_mobile_workspace.dart';

import '../../widgets/ecjtu_widgets.dart';
import '../../widgets/ecjtu_desktop_shell.dart';
import '../../theme/ecjtu_theme.dart';
import '../../theme/ecjtu_glass.dart';
import 'chat_theme.dart';
import 'chat_icons.dart';

export 'chat_theme.dart';
export 'chat_icons.dart';

void openComposerMenu(BuildContext context, MenuController menu, double width) {
  final anchor = context.findRenderObject();
  final overlay = Overlay.of(context).context.findRenderObject();
  if (!EcjtuMetrics.phoneLayout(context) || anchor is! RenderBox ||
      overlay is! RenderBox || !anchor.hasSize || !overlay.hasSize) {
    menu.open();
    return;
  }
  // MenuAnchor reserves space for constraints but still clamps the position
  // to the overlay edge. The composer may also be inside a scaled surface.
  final origin = anchor.localToGlobal(Offset.zero, ancestor: overlay);
  final right = overlay.size.width - width - 16;
  final left = right <= 16 ? 16.0 : origin.dx.clamp(16.0, right);
  menu.open(position: Offset(left - origin.dx, anchor.size.height));
}

MenuStyle composerMenuStyle(BuildContext context) {
  final colors = Theme.of(context).colorScheme;
  return MenuStyle(
    backgroundColor: WidgetStatePropertyAll(colors.surfaceContainerHigh),
    surfaceTintColor: const WidgetStatePropertyAll(Colors.transparent),
    elevation: const WidgetStatePropertyAll(6),
    shadowColor: WidgetStatePropertyAll(colors.shadow.withValues(alpha: .24)),
    padding: const WidgetStatePropertyAll(EdgeInsets.all(6)),
    shape: WidgetStatePropertyAll(RoundedRectangleBorder(borderRadius: BorderRadius.circular(20))),
  );
}

const double aiChatReadingWidth = 1000;

InputDecoration aiChatInputDecoration(BuildContext context) {
  final border = OutlineInputBorder(
    borderRadius: BorderRadius.circular(6),
    borderSide: BorderSide.none,
  );
  return InputDecoration(
    hintText: '输入消息，或输入 / 查看指令',
    filled: false,
    contentPadding: EdgeInsets.symmetric(horizontal: EcjtuMetrics.phoneLayout(context) ? 8 : 4, vertical: 10),
    border: border,
    enabledBorder: border,
    focusedBorder: border,
    disabledBorder: border,
  );
}

class AiChatBackdrop extends StatelessWidget {
  const AiChatBackdrop({super.key, required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) =>
      ColoredBox(color: EcjtuMetrics.phoneLayout(context) ? EcjtuGlass.of(context).mobileCanvas : Theme.of(context).colorScheme.surface, child: child);
}

class AiChatSurface extends StatelessWidget {
  const AiChatSurface({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(12),
    this.composer = false, this.userMessage=false,
  });
  final Widget child;
  final EdgeInsetsGeometry padding;
  final bool composer,userMessage;

  @override
  Widget build(BuildContext context) {
    if(!EcjtuMetrics.phoneLayout(context)||(!composer&&!userMessage))return EcjtuCard(padding:padding,child:child);
    final c=EcjtuGlass.of(context);
    if(userMessage)return Align(alignment:Alignment.centerRight,child:Container(
      constraints:BoxConstraints(maxWidth:MediaQuery.sizeOf(context).width*.80),
      padding:const EdgeInsets.symmetric(horizontal:16,vertical:11),
      decoration:BoxDecoration(color:c.dark?const Color(0xff272729):const Color(0xffeeeeef),borderRadius:BorderRadius.circular(21)),
      child:child));
    const inset = EdgeInsets.fromLTRB(8, 6, 8, 8);
    if (IosPlatform.usesSystemGlass) {
      return IosGlassSurface(
        radius: 22, child: Padding(padding: inset, child: child),
      );
    }
    final settings = MobileChromeButton.aiPanel(context, composer: true);
    const shape = liquid.LiquidRoundedSuperellipse(borderRadius: 22);
    if (Theme.of(context).platform == TargetPlatform.android && NativeBackdrop.enabled) {
      final glass = DecoratedBox(
        position: DecorationPosition.foreground,
        decoration: ShapeDecoration(
          shape: shape.copyWith(side: BorderSide(
            color: c.dark ? const Color(0x23FFFFFF) : const Color(0xBCFFFFFF),
            width: c.dark ? .5 : .75,
          )),
        ),
        child: liquid.AdaptiveGlass(
          shape: shape,
          settings: settings.copyWith(
            blur: ui.ImageFilter.isShaderFilterSupported ? 2.2
                : BackdropLensSampler.hasSheetSource(context) ? 0 : .55,
            glassColor: c.dark ? const Color(0xAC222225) : const Color(0x90FFFFFF),
            shadow: const [
              BoxShadow(color: Color(0x20000000), blurRadius: 18, offset: Offset(0, 2)),
            ],
          ),
          quality: liquid.GlassQuality.premium,
          child: Padding(padding: inset, child: child),
        ),
      );
      return ui.ImageFilter.isShaderFilterSupported
          ? glass
          : BackdropLensSampler(radius: 22, child: glass);
    }
    return liquid.GlassContainer(
      useOwnLayer: true,
      quality: liquid.GlassQuality.premium,
      shape: shape,
      settings: settings,
      padding: inset,
      child: child,
    );
  }
}

class AiChatHeaderBar extends StatelessWidget {
  const AiChatHeaderBar({
    super.key,
    required this.title,
    this.leading = const [],
    this.actions = const [],
    this.mode,
    this.settings,
    this.chat = false,
  });
  final Widget title;
  final List<Widget> leading, actions;
  final Widget? mode;
  final Widget? settings;
  final bool chat;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, bounds) {
        final mobile = EcjtuMetrics.phoneLayout(context);
        final inlineMode = mobile || bounds.maxWidth >= 700;
        final header = Padding(
          padding: EdgeInsets.fromLTRB(mobile ? 16 : 12, mobile ? 12 : 6, mobile ? 16 : 12, mobile ? 10 : 6),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(
                height: mobile ? 44 : null,
                child: Row(
                  children: [
                    ...leading,
                    const SizedBox(width: 10),
                    Expanded(
                      child: Builder(
                        builder: (context) {
                          final motion = EcjtuPaneMotion.of(context);
                          return Opacity(
                            opacity:
                                motion?.fullScreen == true && motion!.blurHeader
                                ? motion.headerHandoff
                                : 1,
                            child: title,
                          );
                        },
                      ),
                    ),
                    if (chat && inlineMode && mode != null) ...[
                      const SizedBox(width: 8),
                      if (mobile)
                        ConstrainedBox(
                          constraints: BoxConstraints(
                            maxWidth: bounds.maxWidth * .3,
                          ),
                          child: FittedBox(fit: BoxFit.scaleDown, child: mode!),
                        )
                      else
                        mode!,
                    ],
                    const SizedBox(width: 6),
                    if (chat && settings != null) settings!,
                    ...actions,
                  ],
                ),
              ),
              if (chat && !inlineMode && mode != null) ...[
                const SizedBox(height: 4),
                Align(alignment: Alignment.centerLeft, child: mode!),
              ],
            ],
          ),
        );
        return Theme.of(context).platform == TargetPlatform.windows
            ? Stack(
                children: [
                  const Positioned.fill(child: EcjtuWindowDragArea()),
                  header,
                ],
              )
            : ColoredBox(color:mobile?EcjtuGlass.of(context).mobileCanvas:EcjtuGlass.of(context).panel,child:header);
      },
    );
  }
}

class AiChatComposerToolbar extends StatelessWidget {
  const AiChatComposerToolbar({
    super.key,
    required this.attachment,
    required this.model,
    required this.contextIndicator,
    required this.send,
    this.permissions,
    this.taskActions = const [],
    this.contextHasMetrics = false,
  });
  final Widget attachment, model, contextIndicator, send;
  final Widget? permissions;
  final List<Widget> taskActions;
  final bool contextHasMetrics;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, bounds) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              attachment,
              if (permissions != null) permissions!,
              const SizedBox(width: 4),
              Expanded(
                child: Align(alignment: Alignment.centerLeft, child: model),
              ),
              ConstrainedBox(
                constraints: BoxConstraints(maxWidth: bounds.maxWidth * .36),
                child: contextIndicator,
              ),
              if (taskActions.length == 1) taskActions.first,
              if (taskActions.length > 1)
                MenuAnchor(
                  style: MenuStyle(
                    backgroundColor: WidgetStatePropertyAll(
                      Theme.of(context).colorScheme.surface,
                    ),
                    elevation: const WidgetStatePropertyAll(0),
                    shape: WidgetStatePropertyAll(
                      RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(6),
                      ),
                    ),
                    side: WidgetStatePropertyAll(
                      BorderSide(
                        color: Theme.of(context).colorScheme.outlineVariant,
                      ),
                    ),
                  ),
                  menuChildren: taskActions,
                  builder: (context, menu, _) => AiChatCompactAction(
                    tooltip: '发送方式',
                    icon: Icons.expand_more,
                    onPressed: () => menu.isOpen ? menu.close() : menu.open(),
                  ),
                ),
              const SizedBox(width: 6),
              send,
            ],
          ),
        ],
      );
    },
  );
}

class AiChatOverlayTheme extends StatelessWidget {
  const AiChatOverlayTheme({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => AiChatTheme(
    // Popup entries inherit the dialog font through this local overlay.
    child: Overlay.wrap(child: child),
  );
}

class AiChatDialogTheme extends AiChatOverlayTheme {
  const AiChatDialogTheme({super.key, required super.child});
}

class AiChatAction extends StatelessWidget {
  const AiChatAction({
    super.key,
    required this.label,
    required this.onPressed,
    this.emphasized = false,
  });
  final String label;
  final VoidCallback? onPressed;
  final bool emphasized;

  @override
  Widget build(BuildContext context) {
    if (CupertinoSheetRoute.hasParentSheet(context) && EcjtuMetrics.phoneLayout(context)) {
      final style = TextButton.styleFrom(
        minimumSize: const Size(64, 44),
        padding: const EdgeInsets.symmetric(horizontal: 14),
        textStyle: Theme.of(context).textTheme.titleSmall,
      );
      if (emphasized) {
        return FilledButton(style: style, onPressed: onPressed, child: Text(label));
      }
      return TextButton(style: style, onPressed: onPressed, child: Text(label));
    }
    return EcjtuDialogAction(label: label, onPressed: onPressed, selected: emphasized);
  }
}

class AiChatLinkAction extends StatelessWidget {
  const AiChatLinkAction({
    super.key,
    required this.title,
    required this.uri,
    required this.onPressed,
  });
  final String title;
  final Uri uri;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final download = uri.scheme == 'assistant-download';
    final label = download ? title : '打开$title';
    return Tooltip(
      message: label,
      child: Semantics(
        button: true,
        label: label,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 320),
          child: EcjtuDialogAction(
            label: label,
            onPressed: onPressed,
            content: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Flexible(
                  child: Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                const SizedBox(width: 8),
                AiChatIcon(
                  download ? Icons.download_outlined : Icons.open_in_new,
                  size: 16,
                  color: Theme.of(context).colorScheme.primary,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class AiChatCompactAction extends StatefulWidget {
  const AiChatCompactAction({
    super.key,
    required this.tooltip,
    required this.onPressed,
    this.icon,
    this.label,
    this.trailingIcon,
    this.selected = false,
    this.outlined = false,
    this.suffix,
    this.showTooltip = true,
    this.glyph,
    this.labelFlex = 1,
    this.flexibleSuffix = true,
    this.tonal = false,
    this.dense = false,
    this.revealWithPane = false,
  });

  final String tooltip;
  final bool revealWithPane;
  final VoidCallback? onPressed;
  final IconData? icon;
  final String? label;
  final IconData? trailingIcon;
  final bool selected;
  final bool outlined;
  final Widget? suffix;
  final bool showTooltip;
  final Widget? glyph;
  final int labelFlex;
  final bool flexibleSuffix;
  final bool tonal;
  final bool dense;

  @override
  State<AiChatCompactAction> createState() => _AiChatCompactActionState();
}

class _AiChatCompactActionState extends State<AiChatCompactAction> {
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final tooltip = widget.tooltip;
    final onPressed = widget.onPressed;
    final icon = widget.icon;
    final label = widget.label;
    final trailingIcon = widget.trailingIcon;
    final selected = widget.selected;
    final outlined = widget.outlined;
    final suffix = widget.suffix;
    final showTooltip = widget.showTooltip;
    final glyph = widget.glyph;
    final labelFlex = widget.labelFlex;
    final flexibleSuffix = widget.flexibleSuffix;
    final tonal = widget.tonal;
    final dense = widget.dense;
    if (outlined && label != null) {
      final button = Semantics(
        button: true,
        selected: selected,
        label: tooltip,
        child: EcjtuDialogAction(
          label: label,
          onPressed: onPressed,
          selected: selected,
          content: trailingIcon == null
              ? null
              : Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(label),
                    const SizedBox(width: 6),
                    RotatedBox(
                      quarterTurns: trailingIcon == Icons.expand_less ? 2 : 0,
                      child: EcjtuChevronGlyph(
                        size: 8,
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
        ),
      );
      return showTooltip ? Tooltip(message: tooltip, child: button) : button;
    }
    final colors = Theme.of(context).colorScheme;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final enabled = onPressed != null;
    final color = enabled
        ? selected
              ? colors.primary
              : colors.onSurfaceVariant
        : colors.onSurface.withValues(alpha: .35);
    final iconOnly = label == null && suffix == null && trailingIcon == null;
    final systemSymbol = <IconData, String>{
      Icons.settings_outlined: 'gearshape',
      Icons.menu: 'line.3.horizontal',
      Icons.edit_square: 'square.and.pencil',
      Icons.close: 'xmark',
      Icons.add: 'plus',
      Icons.attach_file: 'paperclip',
      Icons.arrow_upward: 'arrow.up',
      Icons.more_horiz: 'ellipsis',
      Icons.copy: 'doc.on.doc',
      Icons.delete_outline: 'trash',
    }[icon];
    if (Theme.of(context).platform == TargetPlatform.iOS &&
        iconOnly &&
        glyph == null &&
        systemSymbol != null) {
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 2),
        child: EcjtuIosIconButton(
          animateWithPane: widget.revealWithPane,
          symbol: systemSymbol,
          label: tooltip,
          color: color,
          onPressed: onPressed,
          fallback: Icon(icon, size: 17, color: color),
          size: dense ? 30 : 34,
          symbolSize: dense ? 14 : 17,
        ),
      );
    }
    final radius = BorderRadius.circular(6);
    final action = Semantics(
      button: true,
      enabled: enabled,
      selected: selected,
      label: tooltip,
      child: Material(
        color: selected || tonal
            ? EcjtuColors.surfaceFrom(
                context,
                dark
                    ? EcjtuColors.darkSegmentedSurface
                    : EcjtuColors.segmentedSurface,
              )
            : Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: radius,
          side: BorderSide(
            color: enabled && _focused ? colors.primary : Colors.transparent,
            width: 2,
          ),
        ),
        child: InkWell(
          onTap: onPressed,
          onFocusChange: (focused) {
            final visible =
                focused &&
                FocusManager.instance.highlightMode ==
                    FocusHighlightMode.traditional;
            if (_focused != visible) setState(() => _focused = visible);
          },
          borderRadius: radius,
          child: ConstrainedBox(
            constraints: BoxConstraints(
              minHeight: dense ? 28 : 34,
              minWidth: dense ? 28 : 34,
            ),
            child: Padding(
              padding: EdgeInsets.symmetric(
                horizontal: iconOnly ? (dense ? 6 : 9) : 8,
                vertical: dense ? 4 : 7,
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (glyph != null)
                    IconTheme(
                      data: IconThemeData(color: color, size: 17),
                      child: glyph,
                    ),
                  if (glyph == null && icon != null)
                    AiChatIcon(icon, size: dense ? 16 : 19, color: color),
                  if ((icon != null || glyph != null) && label != null)
                    const SizedBox(width: 6),
                  if (label != null)
                    Flexible(
                      flex: labelFlex,
                      child: Text(
                        label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontFamily: sourceHanFamily,
                          fontSize: 13,
                          color: color,
                        ),
                      ),
                    ),
                  if (suffix != null)
                    if (flexibleSuffix) Flexible(child: suffix) else suffix,
                  if (trailingIcon != null) ...[
                    const SizedBox(width: 3),
                    if (trailingIcon == Icons.expand_more ||
                        trailingIcon == Icons.expand_less ||
                        trailingIcon == Icons.chevron_right ||
                        trailingIcon == Icons.chevron_left)
                      RotatedBox(
                        quarterTurns: trailingIcon == Icons.expand_less
                            ? 2
                            : trailingIcon == Icons.chevron_right
                            ? 3
                            : trailingIcon == Icons.chevron_left
                            ? 1
                            : 0,
                        child: EcjtuChevronGlyph(size: 8, color: color),
                      )
                    else
                      AiChatIcon(trailingIcon, size: 14, color: color),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
    final button = showTooltip
        ? Tooltip(message: tooltip, child: action)
        : action;
    if (!widget.revealWithPane ||
        Theme.of(context).platform != TargetPlatform.android) {
      return button;
    }
    final opacity = EcjtuPaneMotion.of(context)?.incomingControlOpacity ?? 1;
    return IgnorePointer(
      ignoring: opacity < 1,
      child: Opacity(opacity: opacity, child: button),
    );
  }
}

import 'package:flutter/material.dart';
import '../../theme/display_font_model.dart';
import '../../theme/source_han_fonts.dart';
import '../../theme/ecjtu_theme.dart';

class AiChatTheme extends StatefulWidget {
  const AiChatTheme({super.key, required this.child});
  final Widget child;

  @override
  State<AiChatTheme> createState() => _AiChatThemeState();
}

class _AiChatThemeState extends State<AiChatTheme> {
  late ThemeData _data;
  late TextStyle _bodyFont;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final theme = Theme.of(context);
    final displayFont = theme.extension<DisplayFont>();
    final useDisplay = displayFont != null && displayFont.family != sourceHanFamily;
    _bodyFont = TextStyle(
      fontFamily: useDisplay ? theme.textTheme.bodyMedium?.fontFamily : sourceHanFamily,
      fontFamilyFallback: useDisplay
          ? theme.textTheme.bodyMedium?.fontFamilyFallback
          : sourceHanFallback,
    );
    _data = theme.copyWith(
      inputDecorationTheme: theme.inputDecorationTheme.copyWith(
        fillColor: EcjtuColors.surfaceFor(context),
      ),
      tooltipTheme: theme.tooltipTheme.copyWith(
        constraints: const BoxConstraints(maxWidth: 300),
        waitDuration:
            theme.tooltipTheme.waitDuration ??
            const Duration(milliseconds: 500),
        textStyle: (theme.tooltipTheme.textStyle ?? const TextStyle()).merge(_bodyFont),
      ),
      textTheme: theme.textTheme.apply(
        fontFamily: _bodyFont.fontFamily,
        fontFamilyFallback: _bodyFont.fontFamilyFallback,
      ),
      primaryTextTheme: theme.primaryTextTheme.apply(
        fontFamily: _bodyFont.fontFamily,
        fontFamilyFallback: _bodyFont.fontFamilyFallback,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Theme(
      data: _data,
      child: DefaultTextStyle.merge(
        style: _bodyFont,
        child: widget.child,
      ),
    );
  }
}

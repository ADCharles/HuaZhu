import 'package:flutter/material.dart';

const _emojiGlyphs = {
  'hi': '🙋',
  'ciya': '😁',
  'haixiu': '😊',
  'daxiao': '😄',
  'jingdaile': '😲',
  'weixiao': '🙂',
  'guilian': '😝',
  'xiuse': '☺',
  'qinqin': '😘',
  'piezui': '😒',
  'koubi': '🤥',
  'lenghan': '😰',
  'cahan': '😓',
  'nanguo': '😞',
  'qiudale': '😫',
  'ku': '😢',
  'guzhang': '👏',
  'touxiao': '🤭',
  'anwei': '🤗',
  'shuai': '😎',
  'ganga': '😅',
  'jingkong': '😱',
  'fanu': '😡',
  'bishi': '🙄',
  'daku': '😭',
  'yun': '😵',
  'zaijian': '👋',
  'dahaqian': '🥱',
  'tu': '🤮',
  'se': '😍',
  'heng': '😤',
  'kelian': '🥺',
  'yiwen': '❓',
  'dangao': '🎂',
  'liwu': '🎁',
};
final mobileChatEmojiCodes = List<String>.unmodifiable(_emojiGlyphs.keys);

String mobileChatEmojiGlyph(String code) => _emojiGlyphs[code] ?? code;

Widget mobileChatEmoji(String code, double size) => SizedBox.square(
  dimension: size,
  child: FittedBox(child: Text(mobileChatEmojiGlyph(code))),
);

String mobileChatDeliveryState(String current, String next) {
  const accepted = {'已发送': 1, '已送达': 2, '已读': 3};
  if ((accepted[current] ?? 0) > (accepted[next] ?? 0)) return current;
  return next;
}

class MobileChatText extends StatelessWidget {
  const MobileChatText(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) {
    final spans = <InlineSpan>[];
    var offset = 0;
    for (final match in RegExp(r'\[\\(\w+)\]').allMatches(text)) {
      final code = match.group(1)!;
      if (!mobileChatEmojiCodes.contains(code)) continue;
      if (match.start > offset) {
        spans.add(TextSpan(text: text.substring(offset, match.start)));
      }
      spans.add(
        WidgetSpan(
          alignment: PlaceholderAlignment.middle,
          child: mobileChatEmoji(code, 24),
        ),
      );
      offset = match.end;
    }
    spans.add(TextSpan(text: text.substring(offset)));
    return Text.rich(TextSpan(children: spans));
  }
}

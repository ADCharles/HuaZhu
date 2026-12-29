import 'package:flutter/widgets.dart';

String browserAvatarName(String fullName) {
  final name = fullName.trim();
  if (name.isEmpty) return '';
  if (!RegExp(r'^[\p{Script=Han}\s]+$', unicode: true).hasMatch(name)) {
    final words = name.split(RegExp(r'\s+'));
    return (words.first.characters.first +
            (words.length > 1 ? words.last.characters.first : ''))
        .toUpperCase();
  }
  final chars = name.replaceAll(RegExp(r'\s+'), '').characters;
  if (chars.length <= 2) return chars.last;
  const compound = {
    '欧阳',
    '歐陽',
    '司马',
    '司馬',
    '上官',
    '诸葛',
    '諸葛',
    '夏侯',
    '东方',
    '東方',
    '皇甫',
    '尉迟',
    '尉遲',
    '公孙',
    '公孫',
    '慕容',
    '令狐',
    '宇文',
    '长孙',
    '長孫',
    '司徒',
    '司空',
    '南宫',
    '南宮',
    '西门',
    '西門',
    '独孤',
    '獨孤',
    '司寇',
    '端木',
    '钟离',
    '鍾離',
    '闻人',
    '聞人',
    '澹台',
    '公羊',
    '仲孙',
    '仲孫',
    '轩辕',
    '軒轅',
    '万俟',
    '萬俟',
    '太史',
    '公冶',
    '宗政',
    '濮阳',
    '濮陽',
    '淳于',
    '单于',
    '單于',
    '太叔',
    '申屠',
    '公输',
    '公輸',
    '呼延',
    '闾丘',
    '閭丘',
    '东郭',
    '東郭',
    '百里',
  };
  if (chars.length == 3 && compound.contains(chars.take(2).toString())) {
    return chars.last;
  }
  return chars.takeLast(2).toString();
}

import 'dart:math' as math;

class DocumentTextSearch {
  static Map<String, Object?> search(
    List<Map<String, Object?>> pages, {
    required String query,
    int offset = 0,
    int limit = 8,
    int contextCharacters = 240,
  }) {
    final terms = query
        .split(RegExp(r'[|\n]'))
        .map((s) => s.trim().toLowerCase())
        .where((s) => s.isNotEmpty)
        .toSet()
        .toList();
    if (terms.isEmpty ||
        query.length > 256 ||
        terms.length > 8 ||
        offset < 0 ||
        limit < 1 ||
        limit > 20 ||
        contextCharacters < 40 ||
        contextCharacters > 800) {
      throw const FormatException('Invalid document search');
    }
    final patterns = [
      for (final term in terms)
        RegExp(
          RegExp(r'^[\u3400-\u9fff]+$').hasMatch(term)
              ? term.split('').map(RegExp.escape).join(r'\s{0,8}')
              : RegExp.escape(term),
          caseSensitive: false,
        ),
    ];
    final hits = <Map<String, Object?>>[];
    var hasText = false;
    for (final page in pages) {
      final text = page['text'] as String? ?? '';
      hasText |= text.trim().isNotEmpty;
      var cursor = 0;
      while (cursor < text.length) {
        var found = -1;
        var matched = '';
        for (final pattern in patterns) {
          final hit = pattern.allMatches(text, cursor).firstOrNull;
          if (hit != null && (found < 0 || hit.start < found)) {
            found = hit.start;
            matched = hit[0]!;
          }
        }
        if (found < 0) break;
        final start = math.max(0, found - contextCharacters);
        final end = math.min(
          text.length,
          found + matched.length + contextCharacters,
        );
        hits.add({
          'pageNumber': page['pageNumber'],
          'characterOffset': found,
          'matched': matched,
          'text': text.substring(start, end),
          'hasEarlierText': start > 0,
          'hasLaterText': end < text.length,
        });
        cursor = end;
      }
    }
    final selected = hits.skip(offset).take(limit).toList();
    return {
      'available': true,
      'contentStatus': hasText ? 'text' : 'no_text',
      'query': query,
      'pageCount': pages.length,
      'total': hits.length,
      'offset': offset,
      'nextOffset': offset + selected.length < hits.length
          ? offset + selected.length
          : null,
      'matches': selected,
    };
  }
}

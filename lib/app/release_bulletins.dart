typedef ReleaseItem = ({String title, String body});
typedef ReleaseGroup = ({String heading, List<ReleaseItem> items});

final class ReleaseBulletins {
  const ReleaseBulletins._(this._entries);
  static const empty = ReleaseBulletins._({});
  final Map<String, Map<String, List<ReleaseGroup>>> _entries;

  List<ReleaseGroup>? lookup(String version, String platform) {
    final scoped = _entries[version];
    return scoped?[platform] ?? scoped?['all'];
  }

  String? plainText(String version, String platform) {
    final groups = lookup(version, platform);
    if (groups == null) return null;
    return groups
        .map(
          (group) => [
            if (group.heading.isNotEmpty) group.heading,
            for (final entry in group.items) '${entry.title}\n${entry.body}',
          ].join('\n\n'),
        )
        .join('\n\n');
  }

  static ReleaseBulletins parse(Object? value) {
    if (value == null) return empty;
    const invalid = FormatException('版本公告格式无效');
    if (value is! Map || value.length > 24) throw invalid;
    final entries = <String, Map<String, List<ReleaseGroup>>>{};
    String label(Object? text, int max, {bool empty = false}) {
      if (text is! String ||
          !empty && text.trim().isEmpty ||
          text.length > max ||
          RegExp(
            r'[\x00-\x09\x0b-\x1f\x7f\u202a-\u202e\u2066-\u2069]',
          ).hasMatch(text)) {
        throw invalid;
      }
      return text.trim();
    }

    for (final e in value.entries) {
      final version = e.key;
      final scopes = e.value;
      if (version is! String ||
          !RegExp(
            r'^(?:0|[1-9]\d{0,4})(?:\.(?:0|[1-9]\d{0,4})){2}$',
          ).hasMatch(version) ||
          scopes is! Map ||
          scopes.isEmpty) {
        throw invalid;
      }
      final platforms = <String, List<ReleaseGroup>>{};
      for (final scope in scopes.entries) {
        final platform = scope.key;
        final raw = scope.value;
        if (platform is! String ||
            !const {'windows', 'android', 'ios', 'all'}.contains(platform) ||
            raw is! List ||
            raw.isEmpty ||
            raw.length > 12) {
          throw invalid;
        }
        final groups = <ReleaseGroup>[];
        for (final item in raw) {
          if (item is! Map ||
              item.keys.any((k) => k != 'heading' && k != 'items')) {
            throw invalid;
          }
          final list = item['items'];
          if (list is! List || list.isEmpty || list.length > 40) throw invalid;
          final items = <ReleaseItem>[];
          for (final row in list) {
            if (row is! Map || row.length != 2) throw invalid;
            items.add((
              title: label(row['title'], 64),
              body: label(row['body'], 1200),
            ));
          }
          groups.add((
            heading: label(item['heading'] ?? '', 48, empty: true),
            items: List.unmodifiable(items),
          ));
        }
        platforms[platform] = List.unmodifiable(groups);
      }
      entries[version] = Map.unmodifiable(platforms);
    }
    return ReleaseBulletins._(Map.unmodifiable(entries));
  }
}

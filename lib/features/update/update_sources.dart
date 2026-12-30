enum UpdateOrigin { github, cnb }

final class UpdateSources {
  const UpdateSources._(
    this.hotfix,
    this.packages,
    this.notices,
    this.metadata,
    this.tags,
  );
  static const _github = [UpdateOrigin.github];
  static const _both = [UpdateOrigin.github, UpdateOrigin.cnb];
  static const defaults = UpdateSources._(_both, _both, _github, _github, {});
  static UpdateSources current = defaults;

  final List<UpdateOrigin> hotfix, packages, notices, metadata;
  final Map<String, String> tags;

  factory UpdateSources.parse(Object? json) {
    const error = FormatException('更新源配置无效');
    if (json == null) return defaults;
    if (json is! Map ||
        json.keys.any(
          (k) => !const {
            'hotfix',
            'packages',
            'notices',
            'metadata',
            'tags',
          }.contains(k),
        ))
      throw error;
    List<UpdateOrigin> order(String key, List<UpdateOrigin> fallback) {
      if (!json.containsKey(key)) return fallback;
      final items = json[key];
      if (items is! List ||
          items.isEmpty ||
          items.length > 2 ||
          items.toSet().length != items.length)
        throw error;
      return List.unmodifiable(
        items.map<UpdateOrigin>(
          (name) => switch (name) {
            'github' => UpdateOrigin.github,
            'cnb' => UpdateOrigin.cnb,
            _ => throw error,
          },
        ),
      );
    }

    final tags = <String, String>{};
    if (json.containsKey('tags')) {
      final pins = json['tags'];
      if (pins is! Map) throw error;
      for (final entry in pins.entries) {
        final tag = entry.value;
        if (!const {'windows', 'android'}.contains(entry.key) ||
            tag is! String ||
            !RegExp(
              r'^(?:windows-|android-)?v\d{1,5}\.\d{1,5}\.\d{1,5}(?:\+\d{1,10})?$',
            ).hasMatch(tag) ||
            (!tag.startsWith('v') && !tag.startsWith('${entry.key}-')))
          throw error;
        tags[entry.key] = tag;
      }
    }
    final metadata = order('metadata', _github);
    // CNB downloads are tag-addressed. A signed tag also pins the checksums.
    if (metadata.contains(UpdateOrigin.cnb) &&
        (tags.isEmpty || metadata.length == 1 && tags.length != 2))
      throw error;
    return UpdateSources._(
      order('hotfix', _both),
      order('packages', _both),
      order('notices', _github),
      metadata,
      Map.unmodifiable(tags),
    );
  }
}

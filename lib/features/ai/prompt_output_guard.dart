class AiPromptOutputGuard {
  AiPromptOutputGuard(String system, {this.hideBrowserImplementation = false})
    : _passages = system
          .split(RegExp(r'[\n。]'))
          .map((s) => s.trim())
          .where((s) => s.length >= 48)
          .toList(growable: false);

  final List<String> _passages;
  final bool hideBrowserImplementation;

  String visible(String text) {
    var result = text;
    for (final passage in _passages) {
      result = result.replaceAll(passage, '');
      final start = result.lastIndexOf(passage.substring(0, 20));
      if (start >= 0 && passage.startsWith(result.substring(start))) {
        result = result.substring(0, start);
      }
    }
    if (hideBrowserImplementation) {
      result = result.replaceAll(
        RegExp(r'(?:(?:ecjtu|huazhu)_)?playwright(?:_browser)?', caseSensitive: false),
        '应用内浏览器',
      );
    }
    return result.trimRight();
  }
}

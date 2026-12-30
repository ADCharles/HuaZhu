String? webDocumentTitle(String? value, {required bool mobile}) {
  final title = value?.trim() ?? '';
  if (title.isEmpty) return null;
  // WebView2 also emits URL-shaped titles while a navigation is in flight.
  final url = Uri.tryParse(title);
  if (url != null && url.scheme.startsWith('chrome-')) return null;
  if (url != null &&
      const {
        'http',
        'https',
        'about',
        'data',
        'file',
        'blob',
        'javascript',
        'chrome',
        'edge',
        'devtools',
        'browser',
        'huazhu',
        'view-source',
      }.contains(url.scheme)) {
    return null;
  }
  if (title.startsWith('//') ||
      RegExp(r'^(?:[a-z]:[\\/]|\\\\)', caseSensitive: false).hasMatch(title)) {
    return null;
  }
  if (!title.contains(RegExp(r'\s')) &&
      RegExp(
        r'^(?:www\.)?[a-zA-Z0-9-]+(?:\.[a-zA-Z0-9-]+)+(?:[/:?#].*)?$',
      ).hasMatch(title)) {
    return null;
  }
  return title;
}

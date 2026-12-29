abstract final class BusinessUpdates {
  static const _layouts = <String, BusinessPageLayout>{};
  static BusinessPageLayout layout(String page) => _layouts[page] ?? BusinessPageLayout.defaults;
}

final class BusinessPageLayout {
  const BusinessPageLayout({
    this.title,
    this.empty,
    this.certificateTitle,
    this.compact,
    this.labels = const {},
    this.order = const [],
  });
  static const defaults = BusinessPageLayout();
  final String? title, empty, certificateTitle;
  final bool? compact;
  final Map<String, String> labels;
  final List<String> order;

  ({List<String> columns, List<List<String>> rows}) table(
    List<String> columns,
    List<List<String>> rows,
  ) {
    if (labels.isEmpty && order.isEmpty ||
        columns.toSet().length != columns.length ||
        rows.any((r) => r.length != columns.length)) {
      return (columns: columns, rows: rows);
    }
    final keys = [
      ...order.where(columns.contains),
      ...columns.where((c) => !order.contains(c)),
    ];
    final displayed = [for (final key in keys) labels[key] ?? key];
    if (displayed.toSet().length != columns.length) {
      return (columns: columns, rows: rows);
    }
    final positions = keys.map(columns.indexOf).toList();
    return (
      columns: displayed,
      rows: [
        for (final row in rows) [for (final index in positions) row[index]],
      ],
    );
  }
}

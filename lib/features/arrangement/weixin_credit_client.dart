class CreditSummary {
  const CreditSummary({
    required this.title,
    required this.required,
    required this.done,
    required this.lack,
  });

  final String title;
  final double required;
  final double done;
  final double lack;
}

class SecondaryCreditItem {
  const SecondaryCreditItem({required this.type, required this.credit});
  final String type;
  final double credit;
}

class SecondaryCreditSummary {
  const SecondaryCreditSummary({
    required this.name,
    required this.total,
    required this.items,
  });
  final String name;
  final double total;
  final List<SecondaryCreditItem> items;
}

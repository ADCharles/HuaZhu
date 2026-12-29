class ExperimentRecord {
  const ExperimentRecord({
    required this.term,
    required this.course,
    required this.courseType,
    required this.name,
    required this.method,
    required this.batch,
    required this.time,
    required this.location,
    required this.teacher,
    required this.isCompleted,
  });

  final String term;
  final String course;
  final String courseType;
  final String name;
  final String method;
  final String batch;
  final String time;
  final String location;
  final String teacher;
  final bool isCompleted;

  String get weekday {
    final match = RegExp(r'(?:星期|周)\s*([一二三四五六日天1-7])').firstMatch(time);
    if (match == null) return '';
    const labels = {
      '1': '一',
      '2': '二',
      '3': '三',
      '4': '四',
      '5': '五',
      '6': '六',
      '7': '日',
      '天': '日',
    };
    return '星期${labels[match[1]] ?? match[1]}';
  }

  String get sections {
    final match = RegExp(
      r'(?:第\s*)?(\d+(?:\s*[,，、-]\s*\d+)*)\s*节',
    ).firstMatch(time);
    return match == null
        ? ''
        : '${match[1]!.replaceAll(RegExp(r"\s+"), "").replaceAll(RegExp(r"[，、]"), ",")}节';
  }

  String timingDetail({required bool compact}) {
    if (weekday.isEmpty && sections.isEmpty) {
      return time.replaceFirst(RegExp(r'第\s*\d+\s*周[，,\s]*'), '').trim();
    }
    return [
      if (weekday.isNotEmpty) weekday,
      if (sections.isNotEmpty) sections,
    ].join(compact ? '\n' : '，');
  }

  int? get week {
    final match = RegExp(r'第\s*(\d+)\s*周').firstMatch(time);
    return match == null ? null : int.tryParse(match.group(1)!);
  }
}

class ExperimentCatalog {
  const ExperimentCatalog({
    required this.terms,
    required this.records,
    this.selectedTerm,
  });

  final List<String> terms;
  final List<ExperimentRecord> records;

  ExperimentCatalog replacingTerm(String term, ExperimentCatalog incoming) {
    final rows = incoming.records
        .where((record) => record.term == term)
        .toList();
    if (incoming.records.isNotEmpty && rows.isEmpty) {
      throw StateError('实验安排暂时无法读取，请稍后重试');
    }
    return ExperimentCatalog(
      terms: {...terms, ...incoming.terms, term}.toList(),
      selectedTerm: selectedTerm ?? incoming.selectedTerm,
      records: [...records.where((record) => record.term != term), ...rows],
    );
  }

  final String? selectedTerm;
}

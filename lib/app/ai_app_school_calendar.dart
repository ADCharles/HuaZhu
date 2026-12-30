import '../features/ai/ai_models.dart';
import '../features/workbench/notices_calendar_models.dart';
import '../features/update/update_models.dart';

class AiAppSchoolCalendar {
  AiAppSchoolCalendar({
    required this.readCatalog,
    required this.peekFile,
    required this.loadFile,
    required this.readPdf,
    required this.available,
    required this.canUseNetwork,
  });

  final Future<Map<String, Object?>> Function() readCatalog;
  final Future<SchoolCalendarFile?> Function(String year) peekFile;
  final Future<SchoolCalendarFile> Function(String year, bool force) loadFile;
  final Future<Map<String, Object?>> Function(
    SchoolCalendarFile file,
    int offset,
    int limit,
  )
  readPdf;
  final bool Function() available;
  final bool Function() canUseNetwork;
  final _parsed = <String, Map<String, Object?>>{};

  static void _validateYear(String year) {
    final match = RegExp(r'^(\d{4})-(\d{4})$').firstMatch(year);
    if (match == null || int.parse(match[2]!) != int.parse(match[1]!) + 1) {
      throw const AiToolException('invalid_arguments', '请选择校历目录中的学年');
    }
  }

  Future<Map<String, Object?>> read(
    String year, {
    int offset = 0,
    int limit = 8,
  }) async {
    _validateYear(year);
    final file = await peekFile(year);
    if (file == null) {
      return {
        'year': year,
        'available': false,
        'contentStatus': 'not_loaded',
        'discoverActions': {
          'tool': 'huazhu_list_actions',
          'arguments': {'category': 'school_calendar'},
        },
      };
    }
    if (file.academicYear != year) {
      throw const AiToolException('invalid_document', '校历学年不匹配');
    }
    if (!file.isPdf) {
      return {
        'year': year,
        'available': false,
        'contentStatus': 'unsupported_format',
        'format': file.extension,
      };
    }
    final digest = sha256Bytes(file.bytes);
    final key = '$digest|$offset|$limit';
    var result = _parsed.remove(key);
    if (result == null) {
      result = await readPdf(file, offset, limit);
    }
    _parsed[key] = result;
    while (_parsed.length > 32) {
      _parsed.remove(_parsed.keys.first);
    }
    return {
      'year': year,
      'fileName': file.fileName,
      'format': file.extension,
      'documentSha256': digest,
      ...result,
    };
  }

  AiSemanticAction readAction() => AiSemanticAction(
    id: 'school_calendar.read',
    title: '读取校历内容',
    description:
        '读取目录中指定学年的校历文件。复用已加载的校历，缺失时获取；force=true重新下载。完成后用huazhu_get_data(source:school_calendar,year:相同学年)读取实际各页文字及页码，不要把目录或打开成功当成内容。',
    featureId: 'school_calendar',
    kind: AiActionKind.button,
    isAvailable: available,
    arguments: [
      AiActionArgument(
        name: 'year',
        title: '学年',
        required: true,
        description: '使用school_calendar目录返回的year，例如2026-2027',
        maxLength: 9,
      ),
      AiActionArgument(
        name: 'force',
        title: '重新获取',
        type: AiArgumentType.boolean,
      ),
    ],
    invoke: (args) async {
      final year = args['year'] as String;
      _validateYear(year);
      final catalog = await readCatalog();
      final entries = catalog['entries'] as List? ?? const [];
      if (!entries.whereType<Map>().any((e) => e['year'] == year)) {
        throw const AiToolException('calendar_not_found', '当前目录中没有此学年的校历');
      }
      final force = args['force'] == true;
      if (force || await peekFile(year) == null) {
        if (!canUseNetwork()) {
          throw const AiToolException('offline_mode', '离线时只能读取已加载的校历');
        }
        final file = await loadFile(year, force);
        if (file.academicYear != year) {
          throw const AiToolException('invalid_document', '校历学年不匹配');
        }
      }
      await read(year);
    },
  );
}

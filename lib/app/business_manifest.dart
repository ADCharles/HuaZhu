import 'business_routes.dart';
import '../features/update/update_sources.dart';
import '../features/update/update_models.dart';
import '../features/arrangement/arrangement_rules.dart';
import '../features/arrangement/score_rules.dart';
import '../features/workbench/smart_work_rules.dart';
import '../features/workbench/notice_aliases.dart';
import 'business_layout.dart';

final class BusinessManifest {
  const BusinessManifest._(
    this.revision,
    this.minimum,
    this.maximum,
    this.rules,
    this.layouts,
    this.arrangements,
    this.noticeData,
    this.scores,
    this.routes,
    this.sources,
  );
  final int revision;
  final UpdateVersion minimum, maximum;
  final SmartWorkRules rules;
  final BusinessLayouts layouts;
  final ArrangementRules arrangements;
  final NoticeAliases noticeData;
  final ScoreRules scores;
  final BusinessRoutes routes;
  final UpdateSources sources;

  bool supports(UpdateVersion current) =>
      current.compareProductTo(minimum) >= 0 &&
      current.compareProductTo(maximum) <= 0;

  factory BusinessManifest.parse(Object? json) {
    if (json is! Map<String, dynamic> ||
        json.length != 3 ||
        json['schema'] is! int ||
        json['schema'] != 1 ||
        json['notices'] is! List ||
        (json['notices'] as List).isNotEmpty) {
      throw const FormatException('业务配置格式无效');
    }
    final value = json['hotfix'];
    if (value is! Map<String, dynamic> ||
        value.keys.any(
          (key) => !const {
            'schema',
            'revision',
            'minVersion',
            'maxVersion',
            'smartWork',
            'layouts',
            'arrangements',
            'noticeData',
            'scores',
            'routes',
            'sources',
          }.contains(key),
        ) ||
        value.containsKey('layouts') && value['layouts'] is! Map ||
        value.containsKey('arrangements') && value['arrangements'] is! Map ||
        value.containsKey('noticeData') && value['noticeData'] is! Map ||
        value.containsKey('routes') && value['routes'] is! Map ||
        value.containsKey('sources') && value['sources'] is! Map ||
        value.containsKey('scores') && value['scores'] is! Map ||
        value['schema'] is! int ||
        value['schema'] != 1 ||
        value['smartWork'] is! Map) {
      throw const FormatException('业务配置字段无效');
    }
    final revision = value['revision'];
    if (revision is! int || revision < 1 || revision > 0x7fffffff) {
      throw const FormatException('业务配置修订号无效');
    }
    UpdateVersion parse(Object? version) {
      if (version is! String || version.length > 17) {
        throw const FormatException('版本号无效');
      }
      final parsed = UpdateVersion.parse(version, 0);
      if (parsed.version != version) throw const FormatException('版本号无效');
      return parsed;
    }

    final min = parse(value['minVersion']);
    final max = parse(value['maxVersion']);
    if (min.compareTo(max) > 0) throw const FormatException('适用版本范围无效');
    return BusinessManifest._(
      revision,
      min,
      max,
      SmartWorkRules.parse(value['smartWork']),
      BusinessLayouts.parse(value['layouts']),
      ArrangementRules.parse(value['arrangements']),
      NoticeAliases.parse(value['noticeData']),
      ScoreRules.parse(value['scores']),
      BusinessRoutes.parse(value['routes']),
      UpdateSources.parse(value['sources']),
    );
  }
}

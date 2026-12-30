class RemoteNoticeSource {
  const RemoteNoticeSource(this.channel, {this.edition = ''})
    : assert(
        channel == 'dev' ||
            channel == 'test' ||
            channel == 'stable' ||
            channel == 'other',
      );

  final String channel, edition;
  String get scope =>
      channel == 'other' ? 'other.${Uri.encodeComponent(edition)}' : channel;
  String get tag => switch (channel) {
    'dev' => 'app-notices-dev',
    'test' => 'app-notices-test',
    'stable' => 'app-notices-v2',
    _ => 'app-notices-other',
  };
  String get cacheKey => 'huazhu.remote_notices.config.v3.$scope';
  String seenKey(String id) => 'huazhu.remote_notices.seen.v2.$scope.$id';
}

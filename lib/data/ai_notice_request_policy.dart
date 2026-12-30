import 'dart:async';

class AiNoticeRequestPolicy {
  static final Object _searchKey = Object();
  static bool get isSearch => Zone.current[_searchKey] == true;

  static Future<T> run<T>(String keyword, FutureOr<T> Function() operation) =>
      runZoned(
        () => Future<T>.sync(operation),
        zoneValues: {_searchKey: keyword.trim().isNotEmpty},
      );
}

import 'dart:math';

class IosMobileRequestSigner {
  IosMobileRequestSigner({DateTime Function()? clock, Random? random});
  static bool supports(Uri uri) => false;
  Map<String, String> headers({
    required String method,
    required Uri uri,
    String body = '',
  }) => {};
}

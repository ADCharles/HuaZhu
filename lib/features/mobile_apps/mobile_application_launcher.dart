import '../../data/app_models.dart';
import '../../data/developer_api_config.dart';
import 'mobile_container_authorization.dart';
import '../web/web_page_request.dart';

String mobileApplicationSessionUrl(
  String rawUrl,
  String verify, {
  String? previousVerify,
  bool directoryEntry = false,
  String domain = 'ecjtu',
  String serverAuthority = 'campus.invalid',
}) => '';

class MobileApplicationLauncher {
  const MobileApplicationLauncher();

  bool requiresMobilePortalSession(MobileApplication application) => false;

  Future<WebPageRequest> prepare(
    MobileApplication application, {
    required String studentId,
    String? portalVerify,
    String? courseSystem2Password,
    bool nativeMobile = false,
    bool directoryEntry = false,
    MobileContainerAuthorization? authorization,
  }) => throw StateError('暂无本地数据');

}

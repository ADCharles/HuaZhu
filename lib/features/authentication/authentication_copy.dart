import '../../data/app_models.dart';
import '../../app/app_edition.dart';

abstract final class AuthenticationCopy {
  static const brandWord = '华助';
  static const proBadge = AppEdition.badge;
  static const byline = 'By 阿东Charles';
  static const brand = 'HuaZhu';
  static const title = '登录华助';
  static const defaultLoginHint = '请使用「智慧交大」账号密码登录';

  static const mobileHint = '官方手机端接口，功能范围最广，适合以本软件为主使用；与智慧交大共用同一套密码';
  static const casHint = '官方网页版接口，除官方手机端里的应用外支持全部功能；与移动华交共用同一套密码';
  static const jwxtHint = '教务系统使用独立密码，适合查看成绩、课表、考试、培养方案等教务信息';
  static const mobileGuide =
      '使用官方手机端 App 接口登录，功能范围最广，已覆盖约 98% 的原版功能并提供扩展，适合以本软件为主使用；与智慧交大共用同一套密码。官方手机端同一账号通常仅允许一台设备登录；保存密码后可自动维护会话。';
  static const casGuide =
      '使用官方网页版接口登录。除官方手机端里的应用外，支持本软件提供的全部功能；与移动华交共用同一套密码。登录通常约 15 秒，极端情况下可达 90 秒；可与官方手机 App 同时使用。';
  static const jwxtGuide =
      '仅使用教务系统独有接口，使用独立密码，不与移动华交和智慧交大共享，适合查看成绩、课程、课表、考试、培养方案和日历等教务信息。';

  static const loginModeDescription = '登录方式说明';
  static const mobile = '移动华交';
  static const cas = '智慧交大';
  static const jwxt = '教务系统';
  static const close = '关闭';
  static const studentId = '学号';
  static const password = '密码';
  static const captcha = '验证码';
  static const captchaLoading = '正在加载验证码';
  static const captchaLoadFailed = '验证码加载失败';
  static const jwxtCaptcha = '教务验证码';
  static const refreshCaptcha = '刷新验证码';
  static const showPassword = '显示密码';
  static const hidePassword = '隐藏密码';
  static const rememberPassword = '保存密码在本机';
  static const legalConsent = '我已阅读并同意';
  static const terms = '用户协议';
  static const and = '和';
  static const privacy = '隐私政策';
  static const login = '登录';

  static const loggingIn = '正在登录中';
  static const completingCasAuthentication = '正在完成智慧交大认证，30s 到 90s 均为正常情况';
  static const establishingJwxtSession = '正在建立教务会话';
  static const acceptLegal = '请先阅读并同意用户协议和隐私政策';

  static const missingStudentId = '请输入学号';
  static const invalidCredentials = '请输入有效账号和密码';
  static const missingJwxtPassword = '未找到已保存的教务密码';
  static const accountMissingPassword = '该账号未保存密码，请重新输入密码';
  static const missingCaptcha = '请输入教务验证码';
  static const mobileLoginFailed = '移动华交登录失败';
  static const mobileJwxtFailed = '移动华交未能进入教务系统';
  static const mobileSessionExpired = '移动华交会话已失效';
  static const schoolEncryptionMissing = '学校登录接口未返回加密密码';
  static const schoolLoginTokenMissing = '学校登录页缺少登录令牌';
  static const casSessionFailed = 'CAS 未建立登录会话，请检查密码或稍后重试';
  static const jwxtHomeSessionFailed = '教务首页会话建立失败';
  static const jwxtSessionFailed = '密码验证通过，但教务会话建立失败';
  static const jwxtLoginFailed = '教务登录失败';
  static const jwxtWeakPassword = '教务系统要求先修改弱密码';
  static const loginSuccess = '登录成功';

  /// 上游（智慧交大/移动华交）会话失效时的提示。只有教务系统直接登录需要
  /// 验证码，这两种模式必须先恢复上游会话，再凭上游会话进入教务。
  static String portalReloginRequired(AuthMode mode) =>
      '${mode.displayName}会话已失效，请先重新登录${mode.displayName}，再用已保存的凭据进入教务系统';

  static String portalSessionRecoveryFailed(AuthMode mode) =>
      '${mode.displayName}会话恢复失败，请重新登录${mode.displayName}后再获取教务数据';

  static String loginWaitTitle(AuthMode mode) =>
      mode == AuthMode.mobile ? loggingIn : '正在登录${mode.displayName}';
}

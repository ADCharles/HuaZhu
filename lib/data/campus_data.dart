const restrictedAccountIds = <String>{};

abstract final class CampusData {
  static const networkHost = 'campus.invalid';
  static const studentHost = 'student.campus.invalid';
  static const experimentHost = 'lab.campus.invalid';
  static const mobileHost = 'mobile.campus.invalid';
  static const electricityHost = 'meter.campus.invalid';
  static const messageBase = 'https://message.campus.invalid';
  static const courseSsoHost = 'sso.campus.invalid';
  static const courseHost = 'courses.campus.invalid';
  static const wechatImage = 'assets/icons/app_icon.png';
  static const alipayImage = 'assets/icons/app_icon.png';
  static const verificationCode = '1234';
  static const promptCode = '1234';
  static String verificationError(String value) => '验证码错误';
}

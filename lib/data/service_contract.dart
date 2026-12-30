import '../app/business_updates.dart';
import 'dart:math';
import 'developer_api_config.dart';

class EcjtuEndpoints {
  const EcjtuEndpoints._();

  static String get mobileApplicationsAid => '';


  static String get mobilePortalClientId => '';


  static String get mobileApplicationClientId => '';
  static final jwxtOrigin = Uri.https('campus.invalid','/jwxtOrigin');
  static final mobileOrigin = Uri.https('campus.invalid','/mobileOrigin');
  static final mobileApplicationOrigin = Uri.https('campus.invalid','/mobileApplicationOrigin');
  static final casOrigin = Uri.https('campus.invalid','/casOrigin');
  static const ecardOrigin = 'https://campus.invalid/ecardOrigin';
  static const ecardServerOrigin = 'https://campus.invalid/ecardServerOrigin';
  static final smartWorkAppOrigin = Uri.https('campus.invalid','/smartWorkAppOrigin');
  static final smartWorkAppUrl = Uri.https('campus.invalid','/smartWorkAppUrl');
  static final smartWorkApiOrigin = Uri.https('campus.invalid','/smartWorkApiOrigin');
  static final physicsExperimentOfficial = Uri.https('campus.invalid','/physicsExperimentOfficial');
  static final smartWorkLeave = Uri.https('campus.invalid','/smartWorkLeave');
  static final smartWorkCounselorEvaluation = Uri.https('campus.invalid','/smartWorkCounselorEvaluation');
  static final smartWorkMutualEvaluation = Uri.https('campus.invalid','/smartWorkMutualEvaluation');

  static Uri jwxtHome() => Uri.https('campus.invalid','/jwxtHome');

  static Uri jwxtCaptcha() => Uri.https('campus.invalid','/jwxtCaptcha');

  static Uri jwxtLogin() => Uri.https('campus.invalid','/jwxtLogin');

  static Uri jwxtDcpLogin() => Uri.https('campus.invalid','/jwxtDcpLogin');

  static Uri jwxtIndex() => Uri.https('campus.invalid','/jwxtIndex');

  static Uri jwxtIndexInfo() => Uri.https('campus.invalid','/jwxtIndexInfo');

  static Uri jwxtScores() => Uri.https('campus.invalid','/jwxtScores');

  static Uri jwxtScoreDetails(String term) => Uri.https('campus.invalid','/jwxtScoreDetails');

  static Uri jwxtCurriculumPage() => Uri.https('campus.invalid','/jwxtCurriculumPage');

  static Uri jwxtCurriculumData() => Uri.https('campus.invalid','/jwxtCurriculumData');

  static Uri jwxtTerms() => Uri.https('campus.invalid','/jwxtTerms');

  static Uri jwxtRegistrations({String? term}) => Uri.https('campus.invalid','/jwxtRegistrations');

  static Uri jwxtExaminationTerms() => Uri.https('campus.invalid','/jwxtExaminationTerms');

  static Uri jwxtExperiments({String? term}) => Uri.https('campus.invalid','/jwxtExperiments');

  static Uri jwxtExaminationPage({String? term}) => Uri.https('campus.invalid','/jwxtExaminationPage');

  static Uri jwxtExaminations({
    required String term,
    required String studentId,
  }) => Uri.https('campus.invalid','/jwxtExaminations');

  static Uri jwxtRetakes(String term) => Uri.https('campus.invalid','/jwxtRetakes');

  static Uri jwxtStudentCalendar() => Uri.https('campus.invalid','/jwxtStudentCalendar');

  static Uri jwxtTeacherSchedulePage() => Uri.https('campus.invalid','/jwxtTeacherSchedulePage');

  static Uri jwxtTeacherScheduleData() => Uri.https('campus.invalid','/jwxtTeacherScheduleData');

  static Uri jwxtTeacherList() => Uri.https('campus.invalid','/jwxtTeacherList');

  static Uri jwxtTeacherListByDepartment() => Uri.https('campus.invalid','/jwxtTeacherListByDepartment');

  static Uri jwxtTeacherAssignPage() => Uri.https('campus.invalid','/jwxtTeacherAssignPage');

  static Uri jwxtTeacherAssignData() => Uri.https('campus.invalid','/jwxtTeacherAssignData');

  static Uri jwxtClassTaskPage() => Uri.https('campus.invalid','/jwxtClassTaskPage');

  static Uri jwxtClassTaskClasses() => Uri.https('campus.invalid','/jwxtClassTaskClasses');

  static Uri jwxtClassTaskData() => Uri.https('campus.invalid','/jwxtClassTaskData');

  static Uri jwxtStudentWorkbooksPage() => Uri.https('campus.invalid','/jwxtStudentWorkbooksPage');

  static Uri jwxtStudentWorkbookFile(String relativePath) => Uri.https('campus.invalid','/jwxtStudentWorkbookFile');

  static Uri mobilePortalLogin({
    required String studentId,
    required String password,
    required String clientId,
    required String deviceInfo,
    String captcha = '',
  }) => Uri.https('campus.invalid','/mobilePortalLogin');

  static Uri mobileApplicationDirectory({required String verify, String? aid}) => Uri.https('campus.invalid','/mobileApplicationDirectory');

  static Uri mobilePortalSessionProbe({required String verify}) => Uri.https('campus.invalid','/mobilePortalSessionProbe');

  static Uri mobilePortalMessage({
    required String action,
    required String verify,
    Map<String, String> values = const <String, String>{},
  }) => Uri.https('campus.invalid','/mobilePortalMessage');

  static Uri mobileAuthorize({
    required String clientId,
    required String state,
    required Uri redirectUri,
    required String verify,
  }) => Uri.https('campus.invalid','/mobileAuthorize');

  static Uri mobileAtrustAuthorizeFallback() => Uri.https('campus.invalid','/mobileAtrustAuthorizeFallback');

  static Uri mobileAtrustAuthorize({
    required String verify,
  }) => Uri.https('campus.invalid','/mobileAtrustAuthorize');

  static Uri mobileNoticeAuthorize({required String verify}) => Uri.https('campus.invalid','/mobileNoticeAuthorize');

  static Uri mobileNoticeList({
    required String studentId,
    int page = 1,
    String keyword = '',
    String category = '',
  }) => Uri.https('campus.invalid','/mobileNoticeList');


  static Uri mobileNoticeTypeList({required String studentId}) => Uri.https('campus.invalid','/mobileNoticeTypeList');

  static Uri mobileNoticeDetail({
    required String studentId,
    required String id,
  }) => Uri.https('campus.invalid','/mobileNoticeDetail');

  static Uri mobileApplicationRedirect(Uri target) => Uri.https('campus.invalid','/mobileApplicationRedirect');

  static Uri casLogin() => Uri.https('campus.invalid','/casLogin');

  static Uri casPasswordEncryption() => Uri.https('campus.invalid','/casPasswordEncryption');

  static Uri casLogout() => Uri.https('campus.invalid','/casLogout');

  static Uri portalHome() => Uri.https('campus.invalid','/portalHome');

  static Uri portalNoticeApi() => Uri.https('campus.invalid','/portalNoticeApi');

  static Uri schoolCalendarIndex() => Uri.https('campus.invalid','/schoolCalendarIndex');

  static Uri portalLogout() => Uri.https('campus.invalid','/portalLogout');

  static final chaoxingSsoOrigin = Uri.https('campus.invalid','/chaoxingSsoOrigin');


  static Uri chaoxingSsoEcjtu() => Uri.https('campus.invalid','/chaoxingSsoEcjtu');


  static const chaoxingLearningSpace = 'https://campus.invalid/chaoxingLearningSpace';


  static Uri chaoxingMobileSsoEntry() => Uri.https('campus.invalid','/chaoxingMobileSsoEntry');

  static Uri smartWorkLogin() => Uri.https('campus.invalid','/smartWorkLogin');

  static Uri smartWorkAuthorize() => Uri.https('campus.invalid','/smartWorkAuthorize');

  static Uri ecardServer(String path) => Uri.https('campus.invalid','/ecardServer');

  static Uri smartWorkApi(String path, [Map<String, String>? query]) => Uri.https('campus.invalid','/smartWorkApi');


  static Uri smartWorkEnrollmentInfoPath({
    required String scode,
    required String sccode,
  }) => Uri.https('campus.invalid','/smartWorkEnrollmentInfoPath');

  static Uri smartWorkUploadFile(String relativePath) => Uri.https('campus.invalid','/smartWorkUploadFile');
}

class RequestHeaders {
  const RequestHeaders._();

  static const form = <String,String>{};


  static const desktopUserAgent =
      'HuaZhu';

  static const ajax = <String,String>{};

  static Map<String, String> jwxt({bool ajaxRequest = false}) => {};

  static Map<String, String> mobile() => {};

  static Map<String, String> smartWorkLogin() => {};

  static Map<String, String> smartWorkLoginForm() => {};

  static const cas = <String,String>{};

  static const portalJson = <String,String>{};

  static Map<String, String> smartWork(String token) => {};

  static Map<String, String> smartWorkOAuth() => {};
}

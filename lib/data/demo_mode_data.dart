import 'demo_accounts.dart';
import 'app_models.dart';
import '../features/arrangement/arrangement_models.dart';
import '../features/arrangement/curriculum_models.dart';
import '../features/arrangement/score_models.dart';
import '../features/calendar/calendar_models.dart';
import '../features/electricity/electricity_models.dart';
import '../features/workbench/mobile_messages_models.dart';
import '../features/workbench/notices_calendar_models.dart';
import '../features/workbench/smart_work_models.dart';

class DemoModeData {
  const DemoModeData._();

  static const studentId = '2077114514198100';

  static AccountIdentity? account(AccountIdentity? value) {
    return value == null ? null : DemoAccounts.identity(1);
  }

  static CalendarReadResult? calendar(CalendarReadResult? value) {
    return DemoAccounts.calendar(
      1,
      DateTime.tryParse(value?.date ?? '') ?? DateTime(2026, 10, 1),
    );
  }

  static CalendarAcademicContext calendarContext(
    CalendarAcademicContext value,
  ) {
    return const CalendarAcademicContext(term: '2026.1', teachingWeek: 5);
  }

  static ArrangementSnapshot arrangement(ArrangementSnapshot value) {
    return DemoAccounts.arrangement(1);
  }

  static ScoreSnapshot scores(ScoreSnapshot value) {
    return DemoAccounts.scores(1);
  }

  static CurriculumSnapshot curriculum(CurriculumSnapshot value) {
    return DemoAccounts.curriculum(1);
  }

  static SmartWorkPersonalSnapshot smartWork(SmartWorkPersonalSnapshot value) {
    return DemoAccounts.smartWork(1);
  }

  static SmartWorkGenericRecords genericRecords(SmartWorkGenericRecords value) {
    return _generic(value);
  }

  static NoticePage notices(NoticePage value) {
    return NoticePage(
      source: value.source,
      items: [
        for (var index = 0; index < value.items.length; index++)
          value.items[index].copyWith(
            title: '演示通知${index + 1}',
            issuer: value.items[index].issuer.isEmpty ? '' : '演示发布单位',
            timestamp: DateTime(2026, 8, 19, 10, index).millisecondsSinceEpoch,
          ),
      ],
      page: value.page,
      pageSize: value.pageSize,
      totalCount: value.totalCount,
      hasMore: value.hasMore,
      unreadCount: value.unreadCount,
      updatedAt: value.updatedAt,
      cached: value.cached,
      stale: value.stale,
    );
  }

  static NoticeDetail noticeDetail(NoticeDetail value) {
    return NoticeDetail(
      id: value.id,
      source: value.source,
      title: '演示通知',
      issuer: value.issuer.isEmpty ? '' : '演示发布单位',
      time: value.time.isEmpty ? '' : '演示第1天 10:00',
      content: value.content.isEmpty ? '' : '演示通知内容',
      contentBaseUrl: value.contentBaseUrl,
      attachments: value.attachments,
    );
  }

  static MobileMessagesResult messages(MobileMessagesResult value) {
    return DemoAccounts.messages(1);
  }

  static ElectricityRechargeState electricity(ElectricityRechargeState value) {
    final selectors = [
      for (final selector in value.selectors)
        ElectricityLocationSelector(
          type: selector.type,
          selected: selector.selected,
          options: [
            for (var index = 0; index < selector.options.length; index++)
              ElectricityLocationOption(
                id: selector.options[index].id,
                name: _electricityOptionName(selector.type, index),
              ),
          ],
        ),
    ];
    final location = <String, String>{...value.location};
    for (final type in const [
      'bigArea',
      'area',
      'building',
      'unit',
      'level',
      'room',
      'subArea',
    ]) {
      if (location.containsKey(type)) {
        location['${type}Name'] = _electricityOptionName(type, 0);
      }
    }
    return ElectricityRechargeState(
      location: location,
      selectors: selectors,
      balance: value.balance,
      accountFields: const [
        ElectricityAccountField(
          name: '剩余电量',
          value: '128.60',
          unit: '度',
          show: true,
        ),
        ElectricityAccountField(
          name: '账户状态',
          value: '演示可用',
          unit: '',
          show: true,
        ),
      ],
      amounts: value.amounts,
      paymentMethods: value.paymentMethods,
    );
  }

  static String schoolCalendarYear(String _, int index) => '演示学年${index + 1}';

  static String schoolCalendarTitle(int index) => '华东交通大学演示学年${index + 1}校历';

  static CalendarCourse _calendarCourse(CalendarCourse value, int index) {
    return CalendarCourse(
      courseName: _courseName(index),
      weekday: value.weekday,
      sectionStart: value.sectionStart,
      sectionEnd: value.sectionEnd,
      teacher: value.teacher.isEmpty ? '' : '演示教师${index + 1}',
      classroom: value.classroom.isEmpty ? '' : '演示教室${index + 1}',
      weekRange: value.weekRange.isEmpty ? '' : _weekRange(index),
      courseType: value.courseType,
      teachingClass: value.teachingClass.isEmpty ? '' : '演示班级${index + 1}',
      pkType: value.pkType,
      weeks: value.weeks,
    );
  }

  static ScheduleRecord _schedule(ScheduleRecord value, int index) {
    return ScheduleRecord(
      term: '演示学期1',
      weekday: value.weekday,
      sectionStart: value.sectionStart,
      sectionEnd: value.sectionEnd,
      courseName: _courseName(index),
      courseCode: value.courseCode.isEmpty ? '' : _courseCode(index),
      courseType: value.courseType,
      examType: value.examType,
      teacher: value.teacher.isEmpty ? '' : '演示教师${index + 1}',
      classroom: value.classroom.isEmpty ? '' : '演示教室${index + 1}',
      weekRange: value.weekRange.isEmpty ? '' : _weekRange(index),
      singleDouble: value.singleDouble,
      weeks: value.weeks,
      hours: value.hours,
      credit: value.credit,
      smallClassFull: value.smallClassFull.isEmpty ? '' : '演示班级${index + 1}',
      smallClass: value.smallClass.isEmpty ? '' : '演示班级${index + 1}',
      smallClassNumber: value.smallClassNumber,
      noScheduledTime: value.noScheduledTime,
    );
  }

  static ExamRecord _exam(ExamRecord value, int index) {
    return ExamRecord(
      term: '演示学期1',
      courseName: _courseName(index),
      date: value.date.isEmpty ? '' : '演示第${index + 1}天',
      weekday: value.weekday,
      teachingClass: value.teachingClass.isEmpty ? '' : '演示班级${index + 1}',
      startTime: value.startTime,
      endTime: value.endTime,
      classroom: value.classroom.isEmpty ? '' : '演示教室${index + 1}',
      seatNumber: value.seatNumber.isEmpty ? '' : '演示座位${index + 1}',
      courseType: value.courseType,
      examWeek: value.examWeek,
      batch: value.batch,
      type: value.type,
    );
  }

  static ScoreRecord _score(ScoreRecord value, int index) {
    return ScoreRecord(
      term: '演示学期1',
      courseName: _courseName(index),
      credit: value.credit,
      courseCode: value.courseCode.isEmpty ? '' : _courseCode(index),
      courseType: value.courseType,
      examType: value.examType,
      examScore: value.examScore.isEmpty ? '' : _scoreValue(index),
      retestScore: value.retestScore.isEmpty ? '' : _scoreValue(index + 1),
      retakeScore: value.retakeScore.isEmpty ? '' : _scoreValue(index + 2),
      finalScore: value.finalScore.isEmpty ? '' : _scoreValue(index),
      finalScoreType: value.finalScoreType,
      autoIncluded: value.autoIncluded,
      includeOverride: value.includeOverride,
    );
  }

  static ScoreDetailRecord _scoreDetail(ScoreDetailRecord value, int index) {
    return ScoreDetailRecord(
      term: '演示学期1',
      courseName: _courseName(index),
      courseCode: value.courseCode.isEmpty ? '' : _courseCode(index),
      selectionType: value.selectionType,
      courseType: value.courseType,
      examType: value.examType,
      credit: value.credit,
      usualScore: value.usualScore.isEmpty ? '' : _scoreValue(index),
      usualWeight: value.usualWeight,
      finalExamScore: value.finalExamScore.isEmpty
          ? ''
          : _scoreValue(index + 1),
      finalScore: value.finalScore.isEmpty ? '' : _scoreValue(index),
      remark: value.remark,
    );
  }

  static CurriculumRecord _curriculum(CurriculumRecord value, int index) {
    return CurriculumRecord(
      courseName: _courseName(index),
      credit: value.credit,
      semesterIndex: value.semesterIndex,
      semesterIndexes: value.semesterIndexes,
      courseCode: value.courseCode.isEmpty ? '' : _courseCode(index),
      englishName: value.englishName.isEmpty ? '' : 'Demo Course ${index + 1}',
      platform: value.platform,
      module: value.module,
      examType: value.examType,
      courseType: value.courseType,
      totalHours: value.totalHours,
      inClassHours: value.inClassHours,
      experimentHours: value.experimentHours,
      computerHours: value.computerHours,
      otherHours: value.otherHours,
      status: value.status,
    );
  }

  static SmartWorkStudentProfile _profile(SmartWorkStudentProfile value) {
    return SmartWorkStudentProfile(
      studentId: studentId,
      name: '演示账号1',
      avatar: '',
      avatarUrl: '',
      sex: _demoField('性别', value.sex, 0),
      nation: _demoField('民族', value.nation, 0),
      nativePlace: _demoField('籍贯', value.nativePlace, 0),
      politicalStatus: _demoField('政治面貌', value.politicalStatus, 0),
      birthday: value.birthday.isEmpty ? '' : '演示第1天',
      identityNumber: value.identityNumber.isEmpty ? '' : '360***********8100',
      sourcePlace: _demoField('生源地', value.sourcePlace, 0),
      religiousBelief: _demoField('宗教信仰', value.religiousBelief, 0),
      enrollmentStatus: value.enrollmentStatus,
      admissionType: _demoField('录取类型', value.admissionType, 0),
      educationLevel: _demoField('学历', value.educationLevel, 0),
      formerName: _demoField('曾用名', value.formerName, 0),
      candidateNumber: value.candidateNumber.isEmpty ? '' : studentId,
      studyYears: value.studyYears,
      enrollmentNote: _demoField('入学情况', value.enrollmentNote, 0),
      phone: value.phone.isEmpty ? '' : '138****8100',
      email: value.email.isEmpty ? '' : 'demo@example.com',
      qq: value.qq.isEmpty ? '' : '演示数据1',
      emergencyPhone: value.emergencyPhone.isEmpty ? '' : '138****8100',
      familyPhone: value.familyPhone.isEmpty ? '' : '138****8100',
      postcode: value.postcode.isEmpty ? '' : '演示邮编100000',
      address: _demoField('地址', value.address, 0),
      householdAddress: _demoField('户籍地址', value.householdAddress, 0),
      graduationSchool: _demoField('毕业学校', value.graduationSchool, 0),
      familyMembers: [
        for (var index = 0; index < value.familyMembers.length; index++)
          SmartWorkFamilyMember(
            name: '演示账号${index + 2}',
            relation: value.familyMembers[index].relation,
            birthday: value.familyMembers[index].birthday.isEmpty
                ? ''
                : '演示第1天',
            age: value.familyMembers[index].age,
            phone: value.familyMembers[index].phone.isEmpty
                ? ''
                : '138****8100',
            workplace: value.familyMembers[index].workplace.isEmpty
                ? ''
                : '演示单位',
          ),
      ],
      dormitoryLabel: value.dormitoryLabel.isEmpty ? '' : '演示校区44-501',
      dormitoryMembers: [
        for (var index = 0; index < value.dormitoryMembers.length; index++)
          SmartWorkDormitoryMember(
            bed: value.dormitoryMembers[index].bed.isEmpty
                ? ''
                : '演示床位${index + 1}',
            name: '演示账号${index + 1}',
            sex: _demoField('性别', value.dormitoryMembers[index].sex, index),
            studentId: value.dormitoryMembers[index].studentId.isEmpty
                ? ''
                : studentId,
            college: value.dormitoryMembers[index].college.isEmpty
                ? ''
                : '演示学院',
            className: value.dormitoryMembers[index].className.isEmpty
                ? ''
                : '演示班级${index + 1}',
          ),
      ],
      enrollmentChanges: [
        for (var index = 0; index < value.enrollmentChanges.length; index++)
          {
            for (final entry in value.enrollmentChanges[index].entries)
              entry.key: _demoField(entry.key, entry.value, index),
          },
      ],
      sectionErrors: value.sectionErrors,
    );
  }

  static SmartWorkGenericRecords _generic(SmartWorkGenericRecords value) {
    return SmartWorkGenericRecords(
      name: value.name,
      url: value.url,
      source: value.source,
      apply: value.apply,
      updatedAt: value.updatedAt,
      records: [
        for (var index = 0; index < value.records.length; index++)
          {
            for (final entry in value.records[index].entries)
              entry.key: _demoField(entry.key, entry.value, index),
          },
      ],
    );
  }

  static String _courseName(int index) => const [
    '演示课程·计算机组成原理',
    '演示课程·计算机网络',
    '演示课程·数据库原理',
    '演示课程·概率与统计',
    '演示课程·程序设计',
  ][index.abs() % 5];

  static String _courseCode(int index) =>
      '演示课程号${(index.abs() + 1).toString().padLeft(2, '0')}';

  static String _scoreValue(int index) =>
      const ['86', '92', '78', '88', '81'][index.abs() % 5];

  static String _weekRange(int index) {
    final start = 1 + (index.abs() % 4) * 2;
    return '$start-${start + 7}';
  }

  static String _electricityOptionName(String type, int index) {
    final label =
        <String, String>{
          'bigArea': '演示校区',
          'area': '演示区域',
          'building': '演示楼栋',
          'unit': '演示单元',
          'level': '演示楼层',
          'room': '演示房间',
          'subArea': '演示分区',
        }[type] ??
        '演示选项';
    return '$label${index + 1}';
  }

  static String _demoField(String label, String value, int index) {
    if (value.trim().isEmpty) return value;
    if (RegExp(r'学号|考生号').hasMatch(label)) return studentId;
    if (label.contains('身份证')) return '360***********8100';
    if (RegExp(r'成绩|分数|排名|余额|金额|综合测评|综测|体测').hasMatch(label)) {
      return '演示${_scoreValue(index)}';
    }
    if (label.contains('姓名')) return '演示账号${index + 1}';
    if (RegExp(r'课程|科目').hasMatch(label)) return _courseName(index);
    if (RegExp(r'教师|老师|任课').hasMatch(label)) return '演示教师${index + 1}';
    if (RegExp(r'楼栋|宿舍|房间|床位|教室|地点').hasMatch(label)) {
      return '演示教室${index + 1}';
    }
    if (RegExp(r'班级|专业').hasMatch(label)) return '演示班级${index + 1}';
    if (RegExp(r'日期').hasMatch(label)) return '演示第${index + 1}天';
    if (RegExp(r'时间').hasMatch(label)) return '演示时间 10:00';
    if (RegExp(r'地址|籍贯|生源地|中学').hasMatch(label)) return '演示地址';
    return '演示数据${index + 1}';
  }
}

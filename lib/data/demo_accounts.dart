import '../features/workbench/notices_calendar_models.dart';
import 'dart:convert';
import 'dart:typed_data';
import 'package:pdf/widgets.dart' as pw;
import 'package:flutter/services.dart';
import '../features/workbench/smart_work_models.dart';
import '../features/workbench/smart_work_notifications.dart';
import '../features/arrangement/weixin_credit_client.dart';
import 'app_models.dart';
import '../features/arrangement/arrangement_models.dart';
import '../features/arrangement/score_models.dart';
import '../features/arrangement/curriculum_models.dart';
import '../features/arrangement/jwxt_experiment_client.dart';
import '../features/calendar/calendar_models.dart';
import '../features/workbench/mobile_messages_models.dart';

class DemoAccounts {
  static final updatedAt = DateTime(2026, 10, 5, 9);
  static const personalNames = [
    '学籍信息',
    '综测信息',
    '体测成绩',
    '我的奖学金',
    '我的处分',
    '我的荣誉',
    '学科竞赛',
    '体育竞赛',
    '文艺竞赛',
    '论文专著',
    '文艺作品',
    '专利发明',
    '课题项目',
    '媒体文章',
    '技能证书',
    '社会实践',
    '社会工作',
  ];
  static const ids = ['209900000001', '209900000002'];
  static const password = 'ECJTU-Demo';
  static bool contains(String? id) => ids.contains(id);
  static int index(String? id) => id == ids.last ? 2 : 1;
  static AccountIdentity identity(int index) => AccountIdentity(
    studentId: ids[index - 1],
    studentName: index == 1 ? '林同学' : '周同学',
    authMode: AuthMode.mobile,
    className: '计算机2099-$index',
    enrollmentStatus: index == 1 ? '正常|有学籍' : '正常|专业调整|有学籍',
  );
  static const courses = ['程序设计', '数据结构', '数据库原理', '计算机网络', '操作系统', '软件工程'];
  static ArrangementSnapshot arrangement(int index) => ArrangementSnapshot(
    currentTerm: '2026.1',
    currentWeek: 6,
    schedules: [
      for (var day = 1; day <= 5; day++)
        for (var slot = 0; slot < 2; slot++)
          ScheduleRecord(
            term: '2026.1',
            weekday: day,
            sectionStart: slot * 4 + 1,
            sectionEnd: slot * 4 + 2,
            courseName: courses[(day + slot + index) % courses.length],
            courseCode: 'DEMO-$index-${(day + slot + index) % courses.length}',
            courseType: '必修',
            examType: '考试',
            teacher: ['陈老师', '李老师', '张老师'][day % 3],
            classroom: '教${30 + index}-${day}02',
            weekRange: '1-16周',
            weeks: [for (var w = 1; w <= 16; w++) w],
            hours: 48,
            credit: 3,
            smallClassFull: '计算机2099-$index',
            smallClass: '小1班',
            smallClassNumber: '28',
          ),
    ],
    registrations: [
      for (var i = 0; i < courses.length; i++)
        RegistrationRecord(
          term: '2026.1',
          courseCode: 'DEMO-$index-$i',
          courseName: courses[i],
          courseType: '必修',
          examType: '考试',
          hours: 48,
          credit: 3,
          teachingClass: '计算机2099-$index',
          teacher: '陈老师',
          smallClassFull: '${courses[i]}【小1班】',
          smallClass: '小1班',
          smallClassNumber: '28',
          scheduleText: '1-16周 星期${i % 5 + 1} 5,6节',
        ),
    ],
    exams: [
      for (var i = 0; i < 4; i++)
        ExamRecord(
          term: i == 3 ? '2025.2' : '2026.1',
          courseName: courses[(i + index) % courses.length],
          date: i == 3 ? '2026-06-25' : '2026-10-02',
          startTime: ['10:20', '16:10', '19:00', '08:00'][i],
          endTime: ['12:00', '17:50', '20:40', '09:40'][i],
          classroom: '教31-202',
          weekday: i == 3 ? '星期四' : '星期五',
          teachingClass: '计算机2099-$index',
          courseType: '必修',
          examWeek: i == 3 ? '第18周' : '第5周',
          batch: '第1批',
          seatNumber: '${i + 12}',
          type: i == 1
              ? ExamArrangementType.retake
              : ExamArrangementType.regular,
        ),
    ],
  );
  static ScoreSnapshot scores(int index) => ScoreSnapshot(
    studentId: ids[index - 1],
    studentName: identity(index).studentName,
    className: '计算机2099-$index',
    enrollmentStatus: index == 1 ? '正常|有学籍' : '正常|专业调整|有学籍',

    creditRequirements: [
      CreditRequirement(
        name: '公共任选课学分',
        required: '4',
        completed: '${index + 2}',
        missing: '${2 - index}',
      ),
      CreditRequirement(
        name: '专业任选课学分',
        required: '18.5',
        completed: '${index * 4.5}',
        missing: '${18.5 - index * 4.5}',
      ),
    ],
    details: {
      for (final term in ['2025.2', '2026.1'])
        term: [
          for (var i = 0; i < courses.length; i++)
            if ((i < 3 ? '2025.2' : '2026.1') == term)
              ScoreDetailRecord(
                term: term,
                courseName: courses[i],
                courseCode: 'DEMO-$index-$i',
                selectionType: '主修',
                courseType: '必修',
                examType: '考试',
                credit: i == 0 ? '4' : '3',
                usualScore: '${75 + ((i * 3 + index * 4) % 22)}',
                usualWeight: '30%',
                finalExamScore: '${75 + ((i * 3 + index * 4) % 22)}',
                finalScore: '${75 + ((i * 3 + index * 4) % 22)}',
                remark: '正常考试',
              ),
        ],
    },
    records: [
      for (var i = 0; i < courses.length; i++)
        ScoreRecord(
          term: i < 3 ? '2025.2' : '2026.1',
          courseName: courses[i],
          courseCode: 'DEMO-${index}-$i',
          credit: i == 0 ? 4 : 3,
          courseType: '必修',
          examType: '考试',
          examScore: '${75 + ((i * 3 + index * 4) % 22)}',
          finalScoreType: '百分制',
          finalScore: '${75 + ((i * 3 + index * 4) % 22)}',
        ),
      for (var i = 0; i < 3; i++)
        ScoreRecord(
          term: '2026.1',
          courseName: ['人工智能基础', '软件测试', '编译原理'][i],
          courseCode: 'DEMO-$index-pending-$i',
          credit: 3,
          courseType: '必修',
          examType: '考试',
        ),
    ],
  );
  static CalendarReadResult calendar(
    int index,
    DateTime date, {
    CalendarResultSource source = CalendarResultSource.student,
  }) => CalendarReadResult(
    date:
        '${date.year}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}',
    term: '2026.1',
    teachingWeek: (date.difference(DateTime(2026, 8, 31)).inDays ~/ 7 + 1)
        .clamp(1, 20),
    weekday: date.weekday,
    source: source,
    courses: arrangement(index).schedules
        .where((s) => s.weekday == date.weekday)
        .map(CalendarCourse.fromScheduleRecord)
        .toList(),
  );
  static ExperimentCatalog experiments(int index, {String? term}) =>
      ExperimentCatalog(
        terms: ['2026.1', '2025.2'],
        selectedTerm: term == '2025.2' ? '2025.2' : '2026.1',
        records: [
          for (var i = 0; i < 5; i++)
            ExperimentRecord(
              term: i < 3 ? '2026.1' : '2025.2',
              course: courses[(i + index) % courses.length],
              courseType: '必修',
              name: ['排序算法', '数据库设计', '网络配置', '进程调度', '单元测试'][i],
              method: '实验',
              batch: '第${i + 1}批',
              time: '第${i + 5}周 星期三 3-4节',
              location: '教26-60${i + 1}',
              teacher: '陈老师',
              isCompleted: i >= 3,
            ),
        ],
      );
  static CurriculumSnapshot curriculum(int index) => CurriculumSnapshot(
    records: [
      for (var i = 0; i < courses.length; i++)
        CurriculumRecord(
          courseName: courses[i],
          credit: 3,
          semesterIndex: 4 + i % 2,
          semesterIndexes: [4 + i % 2],
          courseCode: 'DEMO-${index}-$i',
          courseType: '必修',
          englishName: [
            'Programming',
            'Data Structures',
            'Database Principles',
            'Computer Networks',
            'Operating Systems',
            'Software Engineering',
          ][i],
          platform: '专业教育',
          module: '专业基础课',
          examType: '考试',
          totalHours: 48,
          inClassHours: 32,
          experimentHours: 16,
          status: '已过',
        ),
      for (var i = 0; i < 3; i++)
        CurriculumRecord(
          courseName: ['人工智能基础', '软件测试', '编译原理'][i],
          credit: 3,
          semesterIndex: 6,
          semesterIndexes: const [6],
          courseCode: 'DEMO-$index-pending-$i',
          platform: '专业教育',
          module: '专业核心课',
          examType: '考试',
          courseType: '必修',
          totalHours: 48,
          inClassHours: 32,
          experimentHours: 16,
          status: '未过',
        ),
    ],
  );
  static List<MobilePortalContact> contacts(int index) => [
    for (var i = 0; i < 8; i++)
      MobilePortalContact(
        userId: '20990000${(index * 100 + i).toString().padLeft(4, '0')}',
        name: ['陈同学', '李同学', '张同学', '王同学', '赵同学', '孙同学', '郑同学', '吴同学'][i],
        organization: '计算机2099-$index',
        details: {'性别': i.isEven ? '男' : '女', '班级': '计算机2099-$index'},
      ),
  ];
  static MobilePortalDirectory directory(int index, String parent) =>
      parent == 'demo-class'
      ? MobilePortalDirectory(contacts: contacts(index))
      : MobilePortalDirectory(
          organizations: [
            MobilePortalOrganization(id: 'demo-class', name: '计算机2099-$index'),
          ],
        );
  static MobileMessagesResult messages(int index) => MobileMessagesResult(
    messages: [
      MobileMessage(
        id: 'in:demo-$index-1',
        title: index == 1 ? '实验课程安排' : '课程资料更新',
        body: '本周课程资料已经整理完成，请查看学习安排。',
        preview: '本周课程资料已经整理完成。',
        sender: '陈老师',
        timestamp: DateTime(2026, 10, 1, 9).millisecondsSinceEpoch,
      ),
      MobileMessage(
        id: 'in:demo-$index-2',
        title: '智慧学工—待办事项提醒',
        body: '待办类型：请假申请\n待办状态：审批通过\n待办内容：您的请假申请已审核通过。',
        preview: '待办事项提醒',
        appId: 'demo-work',
        appName: '智慧学工',
        messageType: 2,
        timestamp: DateTime(2026, 9, 30, 10).millisecondsSinceEpoch,
      ),
      MobileMessage(
        id: 'out:demo-$index-3',
        title: '学习小组讨论',
        body: '下午一起讨论课程实验。',
        preview: '下午一起讨论课程实验。',
        sent: true,
        timestamp: DateTime(2026, 10, 1, 10).millisecondsSinceEpoch,
        signatureTime: '2026-10-01 10:00',
        recipientIds: [contacts(index)[1].userId],
        sender: identity(index).studentName,
        recipient: '李同学',
        read: true,
      ),
    ],
  );
  static SmartWorkPersonalSnapshot smartWork(int index) =>
      SmartWorkPersonalSnapshot(
        studentProfile: SmartWorkStudentProfile(
          studentId: ids[index - 1],
          name: identity(index).studentName,
          sex: index == 1 ? '男' : '女',
          nation: '汉族',
          nativePlace: '江西',
          enrollmentStatus: scores(index).enrollmentStatus,
          educationLevel: '本科',
          studyYears: '4',
          politicalStatus: '共青团员',
          birthday: index == 1 ? '2006-03-12' : '2006-08-21',
          identityNumber: '360***********000$index',
          sourcePlace: '江西省南昌市',
          religiousBelief: '无',
          admissionType: '普通高考',
          candidateNumber: '20993601000$index',
          enrollmentNote: '正常入学',
          phone: '138****000$index',
          email: 'student$index@example.com',
          qq: '209900000$index',
          emergencyPhone: '139****000$index',
          familyPhone: '139****100$index',
          postcode: '330000',
          address: '江西省南昌市',
          householdAddress: '江西省南昌市',
          graduationSchool: '南昌市示例中学',
          familyMembers: [
            SmartWorkFamilyMember(
              name: index == 1 ? '林先生' : '周先生',
              relation: '父亲',
              birthday: '1978-05-16',
              age: '48',
              phone: '139****000$index',
              workplace: '示例公司',
            ),
            SmartWorkFamilyMember(
              name: index == 1 ? '陈女士' : '李女士',
              relation: '母亲',
              birthday: '1980-02-08',
              age: '46',
              phone: '139****100$index',
              workplace: '示例单位',
            ),
          ],
          formerName: '无',
          enrollmentChanges: index == 1
              ? const []
              : [
                  {
                    '异动操作': '专业调整',
                    '类型': '转专业',
                    '原专业班级': '软件2099-2',
                    '新专业班级': '计算机2099-2',
                    '异动时间': '2026-09-01',
                    '原因': '个人申请',
                  },
                ],
          dormitoryLabel: '北区${index + 20}-501',
          dormitoryMembers: [
            for (var bed = 1; bed <= 4; bed++)
              SmartWorkDormitoryMember(
                bed: '$bed号床',
                name: bed == 1
                    ? identity(index).studentName
                    : ['李同学', '陈同学', '王同学'][bed - 2],
                sex: index == 1 ? '男' : '女',
                studentId: bed == 1 ? ids[index - 1] : '20990000${index}00$bed',
                college: '信息工程学院',
                className: '计算机2099-$index',
              ),
          ],
        ),
        menuUpdatedAt: updatedAt,
        studentUpdatedAt: updatedAt,
        sportUpdatedAt: updatedAt,
        scholarshipUpdatedAt: updatedAt,
        evaluationUpdatedAt: updatedAt,
        serviceMenuUpdatedAt: updatedAt,
        menuItems: [
          for (final name in personalNames)
            SmartWorkPersonalMenuItem(name: name, url: 'demo:personal/$name'),
        ],
        serviceMenu: [
          for (final name in personalNames)
            SmartWorkServiceMenuItem(
              category: '学生服务',
              name: name,
              url: 'demo:personal/$name',
            ),
        ],
        genericRecords: {
          for (final name in personalNames.skip(4))
            name: genericRecords(index, name),
        },
        sportGrades: [
          for (final term in ['2026.1', '2025.2'])
            SmartWorkSportGrade(
              term: term,
              totalScore: '${85 + index * 3}',
              deferredScore: '0',
              retestScore: '0',
              correctionScore: '0',
              rewardScore: '2',
            ),
        ],
        scholarships: [
          SmartWorkScholarship(
            term: '2025.2',
            name: index == 1 ? '二等奖学金' : '一等奖学金',
            courseScore: '${82 + index * 5}',
          ),
        ],
        evaluations: [
          SmartWorkEvaluation(
            batchName: '2025-2026学年',
            score: '${84 + index * 4}',
            scholarship: '校级奖学金',
          ),
        ],
      );

  static SmartWorkGenericRecords genericRecords(
    int index,
    String name, {
    String url = '',
    String source = '',
  }) {
    final records = switch (name) {
      '我的处分' =>
        index == 1
            ? <Map<String, String>>[]
            : [
                {
                  '处分种类': '警告',
                  '原因': '考勤违纪',
                  '处分日期': '2025-03-20',
                  '状态': '已解除',
                  '解除日期': '2026-03-20',
                },
              ],
      '我的荣誉' => [
        {
          '姓名': identity(index).studentName,
          '学年': '2025-2026学年',
          '荣誉名称': '三好学生',
          '颁发日期': '2026-09-20',
        },
        {
          '姓名': identity(index).studentName,
          '学年': '2025-2026学年',
          '荣誉名称': '优秀学生干部',
          '颁发日期': '2026-09-20',
        },
      ],
      '社会工作' => [
        {
          '工作名称': '班级学习委员',
          '任职时间': '2025-09至2026-07',
          '工作单位': '信息工程学院',
          '审核状态': '已通过',
        },
      ],
      _ => [
        {
          '项目名称': switch (name) {
            '学科竞赛' => '大学生程序设计竞赛',
            '体育竞赛' => '校运会田径比赛',
            '文艺竞赛' => '校园歌手大赛',
            '论文专著' => '课程学习与实践研究',
            '文艺作品' => '校园摄影作品',
            '专利发明' => '智能实验装置',
            '课题项目' => '大学生创新训练项目',
            '媒体文章' => '校园志愿服务报道',
            '技能证书' => '全国计算机等级考试二级',
            '社会实践' => '暑期社会实践',
            _ => name,
          },
          '学年': '2025-2026',
          '日期': '2026-06-20',
          '审核状态': '已通过',
        },
      ],
    };
    return SmartWorkGenericRecords(
      name: name,
      records: records,
      url: url,
      source: source,
      updatedAt: updatedAt,
    );
  }

  static List<SmartWorkNotification> notifications(int module) => [
    SmartWorkNotification(
      content: switch (module) {
        6 => '个人资料已更新，请核对联系电话。',
        1 => '本周班会安排在星期五下午，请按时参加。',
        2 => '您的请假申请已审核通过。',
        3 => '本学期学习情况问卷已开放。',
        4 => '今日考勤已完成。',
        5 => '心理健康讲座将于下周开展。',
        8 => '近期课程安排有调整，请查看最新课表。',
        _ => '您收到一条新的消息。',
      },
      sentAt: '2026-10-02T09:00:00',
      href: '',
      sender: '智慧学工',
    ),
  ];

  static const noticeCategories = [
    NoticeCategory(id: 'campus', name: '校园通知'),
    NoticeCategory(id: 'academic', name: '教学通知'),
  ];

  static NoticePage notices(
    int index, {
    String keyword = '',
    String category = '',
    int page = 1,
  }) {
    final all = [
      for (var i = 0; i < 4; i++)
        if (category.isEmpty || category == (i.isEven ? 'academic' : 'campus'))
          NoticeItem(
            id: 'demo-$index-$i',
            title: ['课程资料领取通知', '图书馆开放安排', '实验课程安排', '校园志愿服务报名'][i],
            source: NoticeSource.mobile,
            issuer: i.isEven ? '教务处' : '校园服务中心',
            timestamp: DateTime(2026, 10, 2, 9 + i).millisecondsSinceEpoch,
            unread: i == 0,
            isTop: i == 0,
          ),
    ].where((item) => item.title.contains(keyword.trim())).toList();
    return NoticePage(
      source: NoticeSource.mobile,
      totalCount: all.length,
      items: page == 1 ? all : const [],
      page: page,
      updatedAt: updatedAt,
      unreadCount: all.where((item) => item.unread).length,
    );
  }

  static final collectionList = NoticeAttachment(
    name: '课程资料领取地点.csv',
    url: Uri.https('campus.invalid', '/samples/courses.csv'),
  );

  static Future<Uint8List> noticeAsset(Uri url) async {
    if (url != collectionList.url) throw StateError('未找到该附件');
    return Uint8List.fromList(utf8.encode(
      '课程,领取地点\r\n程序设计,教31-202\r\n数据库原理,教31-302\r\n',
    ));
  }

  static NoticeDetail noticeDetail(int index, String id) {
    final item = notices(index).items.firstWhere((item) => item.id == id);
    final content = switch (id.split('-').last) {
      '0' =>
        '<p>本学期课程资料已整理完成，请同学们按课程名称领取。</p><table><tr><th>课程</th><th>领取地点</th></tr><tr><td>程序设计</td><td>教31-202</td></tr><tr><td>数据库原理</td><td>教31-302</td></tr></table>',
      '1' => '<p>图书馆周一至周日开放，开放时间为8:00—22:00。</p><p>自习区请保持安静，离馆前带好个人物品。</p>',
      '2' =>
        '<p>本周实验课安排如下，请提前准备实验报告。</p><table><tr><th>实验</th><th>时间</th><th>地点</th></tr><tr><td>排序算法</td><td>星期三3、4节</td><td>教26-601</td></tr></table>',
      _ => '<p>校园志愿服务活动将于10月10日上午开展。</p><p>集合地点：图书馆前广场。报名截止时间：10月8日18:00。</p>',
    };
    return NoticeDetail(
      id: id,
      source: NoticeSource.mobile,
      title: item.title,
      issuer: item.issuer,
      time: '2026-10-02',
      content: content,
      attachments: [if (id.endsWith('-0')) collectionList],
    );
  }

  static SecondaryCreditSummary secondaryCredits(int index) =>
      SecondaryCreditSummary(
        name: identity(index).studentName,
        total: index == 1 ? 6 : 9,
        items: [
          SecondaryCreditItem(type: '文体艺术', credit: index == 1 ? 2 : 4),
          SecondaryCreditItem(type: '志愿服务与社会实践', credit: index == 1 ? 3 : 4),
          const SecondaryCreditItem(type: '社会工作', credit: 1),
        ],
      );

  static Future<({String fileName, Uint8List bytes})> enrollment(
    int index,
  ) async {
    final data = await rootBundle.load('assets/demo/enrollment-$index.docx');
    return (
      fileName: '${identity(index).studentName}入学登记表.docx',
      bytes: data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
    );
  }

  static SchoolCalendarCatalog schoolCalendars({String year = ''}) =>
      SchoolCalendarCatalog(
        selectedYear: year.isEmpty ? '2026-2027' : year,
        entries: [
          for (final value in ['2026-2027', '2025-2026'])
            SchoolCalendarEntry(
              academicYear: value,
              title: '$value 学年校历',
              detailUrl: Uri.parse('demo:calendar/$value'),
              fileUrl: Uri.parse('demo:calendar/$value'),
              format: 'pdf',
            ),
        ],
      );
  static Future<SchoolCalendarFile> schoolCalendarFile(String year) async {
    final font = pw.Font.ttf(
      await rootBundle.load('assets/fonts/NotoSansSC-Regular.ttf'),
    );
    final doc = pw.Document(theme: pw.ThemeData.withFont(base: font));
    doc.addPage(
      pw.Page(
        build: (_) => pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.Text('$year 学年校历', style: pw.TextStyle(fontSize: 24)),
            pw.SizedBox(height: 20),
            pw.TableHelper.fromTextArray(
              headers: ['教学周', '周一', '周五'],
              data: [
                for (var i = 0; i < 20; i++)
                  [
                    '第${i + 1}周',
                    DateTime(int.tryParse(year.split('-').first) ?? 2026, 8, 31)
                        .add(Duration(days: i * 7))
                        .toIso8601String()
                        .substring(0, 10),
                    DateTime(int.tryParse(year.split('-').first) ?? 2026, 9, 4)
                        .add(Duration(days: i * 7))
                        .toIso8601String()
                        .substring(0, 10),
                  ],
              ],
            ),
          ],
        ),
      ),
    );
    return SchoolCalendarFile(
      academicYear: year,
      fileName: '$year.pdf',
      bytes: await doc.save(),
      extension: 'pdf',
    );
  }
}

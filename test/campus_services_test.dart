import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:huazhu/services.dart';

const pages = [
  '学工服务',
  '学工信息',
  '学工通知',
  '物理实验',
  '增强插件',
  '移动应用',
  '交大应用',
  '通知',
  '校历',
  '智慧电表',
  '快速请假',
  '我的收藏',
];

Future<void> mount(
  WidgetTester t,
  String page, {
  double width = 380,
  double scale = 1,
  bool dark = false,
  double height = 750,
}) async {
  t.view.physicalSize = Size(width, height);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  await t.pumpWidget(
    MaterialApp(
      key: UniqueKey(),
      theme: ThemeData(
        useMaterial3: true,
        brightness: dark ? Brightness.dark : Brightness.light,
      ),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(
          context,
        ).copyWith(textScaler: TextScaler.linear(scale)),
        child: child!,
      ),
      home: Scaffold(
        body: Column(
          children: [
            const SizedBox(height: 54),
            Expanded(
              child: CampusServiceView(key: ValueKey(page), page: page),
            ),
          ],
        ),
      ),
    ),
  );
  await t.pumpAndSettle();
  expect(t.takeException(), isNull, reason: page);
}

Future<void> hit(WidgetTester t, String name) async {
  final findIt = find.text(name).last;
  expect(findIt, findsOneWidget, reason: name);
  await t.ensureVisible(findIt);
  await t.pumpAndSettle();
  await t.tap(findIt);
  await t.pumpAndSettle();
  expect(t.takeException(), isNull, reason: name);
}

Future<void> back(WidgetTester t) async {
  await t.binding.handlePopRoute();
  await t.pumpAndSettle();
  expect(t.takeException(), isNull);
}

void main() {
  for (final w in [320.0, 390.0, 740.0, 1280.0]) {
    for (final dark in [false, true]) {
      testWidgets('12 screens $w dark $dark', (t) async {
        for (final page in pages) {
          await mount(t, page, width: w, dark: dark, scale: w == 320 ? 2 : 1);
          expect(find.byType(SingleChildScrollView), findsWidgets);
          expect(find.byType(Text), findsWidgets, reason: page);
        }
      });
    }
  }
  testWidgets('notifications and favorites', (t) async {
    await mount(t, '通知');
    await hit(t, '下一页');
    await hit(t, '上一页');
    await t.enterText(find.byType(TextField), '周末');
    await t.pumpAndSettle();
    const title = '图书馆延长周末开放时间';
    await hit(t, title);
    expect(find.byType(SelectableText), findsOneWidget);
    await t.tap(find.byTooltip('加入收藏'));
    await t.pumpAndSettle();
    await back(t);
    await mount(t, '我的收藏');
    await hit(t, '通知');
    await hit(t, title);
    expect(find.byType(SelectableText), findsOneWidget);
    await back(t);
    await mount(t, '学工通知');
    await hit(t, '工作日程');
    await hit(t, '本周班会移至松影楼 201 室');
    expect(find.byType(SelectableText), findsOneWidget);
    await back(t);
    await back(t);
    expect(find.text('2 条未读'), findsOneWidget);
    await hit(t, '全部已读');
  });
  testWidgets('physics center and all numeric outputs', (t) async {
    await mount(t, '物理实验', width: 320, dark: true);
    await hit(t, '物理实验中心');
    await hit(t, '实验成绩');
    await hit(t, '霍尔效应测磁场');
    await hit(t, '打开计算器');
    await hit(t, '计算');
    expect(find.textContaining('0.0164'), findsOneWidget);
    await back(t);
    await back(t);
    await back(t);
    await hit(t, '物理实验计算器');
    for (final title in [
      '牛顿环测球面曲率半径',
      '电子比荷的测量',
      '灵敏电流计特性的研究',
      '静电场的描绘',
      '电学元件伏安特性的研究',
      '拉伸法测定金属丝的杨氏模量',
      '电位差计的原理和使用',
      '声速测量',
      '液体折射率的测量',
      '固体密度的测量',
      '单臂电桥法测电阻',
      '霍尔效应测磁场',
      '弗兰克-赫兹实验',
      '光电效应测普朗克常量',
      '密立根油滴实验',
      '金属电子逸出功',
      '刚体转动惯量的研究',
      '欧姆表的制作',
      '漆包线电阻率的测定',
      '滑线变阻器特性的研究',
    ]) {
      await hit(t, title);
      await hit(t, '计算');
      expect(find.textContaining('　'), findsWidgets, reason: title);
      if (title == '声速测量') {
        expect(find.textContaining('343.2'), findsOneWidget);
        await t.enterText(find.byType(TextField).last, '0');
        await hit(t, '计算');
        expect(find.textContaining('输入正数'), findsOneWidget);
        await hit(t, '重置');
      }
      await back(t);
    }
  });
  testWidgets('application details and tasks', (t) async {
    for (final (page, names) in [
      (
        '学工信息',
        [
          '学籍信息',
          '家庭信息',
          '宿舍成员',
          '入学登记表',
          '学籍异动',
          '体测成绩',
          '我的奖学金',
          '综测信息',
          '我的奖状',
          '学科竞赛',
          '技能证书',
          '社会实践',
          '社会工作',
        ],
      ),
      ('增强插件', ['快速评教', '快速辅导员评价', '快速学生互评', '快速请假', '电费充值', '校园网用量', '课程学习']),
      (
        '交大应用',
        [
          '校园卡',
          '图书借阅',
          '自习室预约',
          '场馆预约',
          '校车时刻',
          '智慧电表',
          '通知',
          '请假记录',
          '学工通知',
          '体育活动',
          '志愿服务',
          '活动报名',
          '创新项目',
        ],
      ),
      ('学工服务', ['勤工助学', '困难认定']),
    ]) {
      await mount(t, page, width: 320, scale: 2);
      for (final item in names) {
        await hit(t, item);
        expect(find.byType(Dialog), findsOneWidget, reason: item);
        if (item == '图书借阅') {
          await hit(t, '续借');
          expect(find.text('已续借'), findsOneWidget);
          await hit(t, '撤销');
        }
        if (item == '快速评教') {
          await hit(t, '全部设为 95 分');
          expect(find.text('已评 3 / 3'), findsOneWidget);
        }
        await back(t);
      }
    }
  });
  testWidgets('quick leave saves template and opens history', (t) async {
    await mount(t, '快速请假', width: 320);
    await hit(t, '保存请假单');
    expect(find.text('请填写请假事由'), findsOneWidget);
    await hit(t, '回家探亲');
    await hit(t, '保存模板');
    expect(find.text('请假模板 3'), findsOneWidget);
    await hit(t, '保存请假单');
    expect(find.text('请假单已保存'), findsOneWidget);
    await back(t);
    await hit(t, '请假记录');
    await hit(t, '事假 · 草稿');
    expect(find.text('晴岚市'), findsWidgets);
  });
  testWidgets('electricity and calendar selection', (t) async {
    await mount(t, '智慧电表', width: 320, scale: 2);
    await hit(t, '充值记录');
    await hit(t, '充值试算');
    await hit(t, '100 元');
    expect(find.text('137.26 元'), findsOneWidget);
    await mount(t, '校历', width: 1200);
    await hit(t, '第二学期');
    await hit(t, '大学生艺术节');
    expect(find.textContaining('第 11 周'), findsWidgets);
  });
}

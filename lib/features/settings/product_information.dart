class ProductInformation {
  const ProductInformation._();

  static const introduction = [
    '华助使用 Flutter 开发，Windows、Android 和 iOS 统一使用同一套客户端代码。',
  ];

  static List<({String heading, List<({String title, String body})> items})>
  releaseGroups({required bool desktop}) => [
    (
      heading: '',
      items: [
        (title: '日历和今日笺', body: '切换日期查看当天课程，在今日笺中记录想法。'),
        (title: '教务查询', body: '预览整学期的课程，查看考试安排，按课程规划绩点。'),
        (title: '工作台', body: '搜索服务、收藏常用入口，按分类浏览通知。'),
      ],
    ),
  ];
}

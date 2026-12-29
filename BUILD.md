# 华助开发指南

本仓库提供 Flutter 界面、数据模型、网络传输层和 Android、Windows、iOS 宿主工程。

## 试用

安装 Flutter 稳定版及对应平台的构建工具，在项目根目录运行

```sh
flutter pub get
flutter run
```

在日历里切换日期，打开「今日笺」写一篇日记。回到工作台可以查找服务、浏览通知和收藏入口。在「教务」里试试课表、成绩和绩点规划。手机使用底部导航，Windows 版可以从侧栏切换页面。

| 构建目标 | 开发环境 | 命令 |
| --- | --- | --- |
| Windows | Windows、Visual Studio 的 C++ 桌面工作负载 | `flutter build windows` |
| Android | Android SDK、JDK 17 | `flutter build apk --debug` |
| iOS | macOS、Xcode | `flutter build ios --simulator` |

项目使用 Dart 3.12 或更高的 3.x 版本。自行分发构建产物时，请配置自己的应用标识和签名。

## 数据如何流动

公开工程使用虚构的课程、成绩、通知和联系人。聊天和助手的示例回复在设备上生成。日记和偏好写入本机。校园身份认证、业务地址、私有请求参数和生产会话由配套发行环境管理，公开工程可以在断网时运行。

[请求传输层](lib/data/request_transport.dart) 保留调用方传入的目标地址。直连时请求发往相应服务，用户也可以选择系统或自定义代理。华助没有为校园业务请求设置统一的中转地址。自动重定向默认关闭，业务层可以逐次检查跳转目标。可以在 [传输测试](test/request_transport_test.dart) 中检查地址、请求体和代理选择。

| 模块 | 代码入口 |
| --- | --- |
| 主题和导航 | [启动与主题](lib/main.dart) · [应用导航](lib/app/app_shell.dart) · [共用控件](lib/widgets/) |
| 日历和日记 | [本地日历](lib/features/calendar/local_calendar.dart) · [日记存储](lib/features/calendar/diary_storage.dart) |
| 工作台与通知 | [工作台](lib/features/workbench/local_workbench.dart) · [物理实验](lib/features/physics/local_physics.dart) |
| 课程与教务 | [教务入口](lib/features/arrangement/local_arrangement.dart) · [教务页面](lib/features/arrangement/) |
| 通讯与助手 | [消息与联系人](lib/features/workbench/local_communication.dart) · [助手](lib/features/ai/local_chat.dart) |
| 设置 | [设置入口](lib/features/settings/local_settings.dart) · [界面字体](lib/theme/display_font.dart) |
| 示例数据 | [本地账号与数据](lib/data/demo_accounts.dart) |

## 华助浏览器

[华助浏览器](https://github.com/ADCharles/HuaZhu-Browser) 是独立维护的 Windows 浏览器。配套版中，华助负责选择网页入口、侧栏位置和当前会话，浏览器管理页面、标签、前进后退和下载。同一配置文件里的标签可以从侧栏移到独立窗口，也可以移回去，原有页面和导航记录随标签保留。

两份公开工程可以各自构建。单独运行的浏览器使用自己的配置文件，应用登录态和侧栏联动由配套环境提供。浏览器仓库里有[联动示例和构建说明](https://github.com/ADCharles/HuaZhu-Browser#和华助一起使用)。

## 参与项目

欢迎在 [Issues](https://github.com/ADCharles/HuaZhu/issues) 分享使用体验。提交代码前可以用 `flutter analyze` 和 `flutter test` 检查改动。详见[贡献指南](CONTRIBUTING.md)。

华助原创部分采用 [MITNC-1.0](LICENSE)。Flutter 工程模板、依赖及其资源沿用各自的[第三方许可](THIRD_PARTY_NOTICES.md)。

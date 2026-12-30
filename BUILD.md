# 华助开发指南

本仓库提供 Flutter 界面、数据模型、网络传输层和 Android、Windows、iOS 宿主工程。

[English](BUILD.en.md)

## 试用

使用包含 Dart 3.12 或更高 3.x 版本的 Flutter 稳定版。在工程根目录运行以下命令。首次启动会直接进入首页。退出后可使用本地示例账号 `209900000001` 或 `209900000002` 登录，密码均为 `ECJTU-Demo`。

```sh
flutter pub get
flutter run
```

## 构建

安装 PowerShell 7 和目标平台的构建工具。Android 使用 Android SDK 37.2 和 JDK 17，Windows 使用 Visual Studio 的 C++ 桌面开发工作负载，iOS 使用 macOS、Xcode 和 CocoaPods。

```powershell
./tools/releases/build-public.ps1 -Edition dev -Platform android
./tools/releases/build-public.ps1 -Edition test -TestRevision 2 -Platform windows
./tools/releases/build-public.ps1 -Edition stable -Platform ios
```

三个平台都支持开发版（`dev`）、测试版（`test`）和正式版（`stable`）。使用 `-Plan` 查看构建参数与产物路径。Android x64 模拟器请加 `-AndroidX64`。各渠道有独立的应用标识和数据目录，构建产物保存在 `build/public` 下。iOS 应用需要签名后才能安装。

## 数据如何流动

公开工程使用虚构的课程、成绩、通知和联系人。日记和偏好写入本机。可以从 [数据入口](lib/app/runtime_services.dart) 跟踪页面如何读取[本地数据](lib/data/demo_accounts.dart)。校园业务接口和真实账号会话不在本仓库中。

[请求传输层](lib/data/request_transport.dart) 保留调用方传入的目标地址。直连时请求发往相应服务，用户也可以选择系统或自定义代理。华助没有为校园业务请求设置统一的中转地址。自动重定向默认关闭，业务层可以逐次检查跳转目标。可以在 [传输测试](test/request_transport_test.dart) 中检查地址、请求体和代理选择。

| 模块 | 代码入口 |
| --- | --- |
| 主题和导航 | [启动与主题](lib/main.dart) · [应用导航](lib/app/app_shell.dart) · [共用控件](lib/widgets/) |
| 日历和日记 | [日历](lib/features/calendar/calendar_page.dart) · [日记存储](lib/features/calendar/diary_storage.dart) |
| 工作台与通知 | [工作台](lib/features/workbench/) · [附件预览](lib/features/workbench/notice_attachment_preview.dart) · [物理实验](lib/features/physics/) |
| 课程与教务 | [教务页面](lib/features/arrangement/) |
| 通讯与助手 | [通讯](lib/features/workbench/) · [助手](lib/features/ai/) |
| 设置 | [设置入口](lib/features/settings/settings_page.dart) · [界面字体](lib/theme/display_font.dart) |

## 华助浏览器

[华助浏览器](https://github.com/ADCharles/HuaZhu-Browser) 是独立维护的 Windows 浏览器。配套版中，华助负责选择网页入口、侧栏位置和当前会话，浏览器管理页面、标签、前进后退和下载。同一配置文件里的标签可以从侧栏移到独立窗口，也可以移回去，原有页面和导航记录随标签保留。

两份公开工程可以各自构建。单独运行的浏览器使用自己的配置文件，应用登录态和侧栏联动由配套环境提供。浏览器仓库里有[联动示例和构建说明](https://github.com/ADCharles/HuaZhu-Browser#和华助一起使用)。

## 参与项目

欢迎在 [Issues](https://github.com/ADCharles/HuaZhu/issues) 分享使用体验。提交代码前可以用 `flutter analyze` 和 `flutter test` 检查改动。详见[贡献指南](CONTRIBUTING.md)。

华助原创部分采用 [MITNC-1.0](LICENSE)。Flutter 工程模板、依赖及其资源沿用各自的[第三方许可](THIRD_PARTY_NOTICES.md)。

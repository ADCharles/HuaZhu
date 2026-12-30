# Building HuaZhu

[简体中文](BUILD.md)

Use a stable Flutter SDK with Dart 3.12 or newer in the 3.x series. Run these commands in the repository root. The app opens directly on the home screen. After signing out, use either sample account `209900000001` or `209900000002`. Both use the password `ECJTU-Demo`.

```sh
flutter pub get
flutter run
```

## Platform builds

Install PowerShell 7 and the tools for the target platform. Android needs Android SDK 37.2 and JDK 17. Windows needs the Visual Studio desktop development workload for C++. iOS needs macOS, Xcode and CocoaPods.

```powershell
./tools/releases/build-public.ps1 -Edition dev -Platform android
./tools/releases/build-public.ps1 -Edition test -TestRevision 2 -Platform windows
./tools/releases/build-public.ps1 -Edition stable -Platform ios
```

All three platforms support development (`dev`), test (`test`) and stable (`stable`) builds. Use `-Plan` to see the arguments and output directory. Add `-AndroidX64` for an Android x64 emulator. Each channel has its own app ID and storage. Builds go to `build/public`. Sign the iOS app before installing it on a device.

## Where to start

- [Startup](lib/main.dart), [navigation](lib/app/app_shell.dart) and [shared widgets](lib/widgets/)
- [Calendar](lib/features/calendar/calendar_page.dart), [notes](lib/features/calendar/diary_storage.dart) and [academic schedules](lib/features/arrangement/)
- [Campus services](lib/features/workbench/), [attachment preview](lib/features/workbench/notice_attachment_preview.dart) and [physics labs](lib/features/physics/)
- [Assistant](lib/features/ai/) and [settings](lib/features/settings/settings_page.dart)

The [data layer](lib/app/runtime_services.dart) loads [sample records](lib/data/demo_accounts.dart). Notes and preferences are stored locally. Campus endpoints and real account sessions are excluded from the public repository.

The [HTTP transport](lib/data/request_transport.dart) uses the destination provided by its caller. Users can choose direct connections, the system proxy or a custom proxy. [Transport tests](test/request_transport_test.dart) cover the destination, body and redirects.

[HuaZhu Browser](https://github.com/ADCharles/HuaZhu-Browser) is maintained separately. On Windows the app handles the sidebar and the browser manages tabs, navigation and downloads.

Run `flutter test` to exercise the local account and UI. See the [contribution guide](CONTRIBUTING.md), [MITNC-1.0 license](LICENSE) and [third-party notices](THIRD_PARTY_NOTICES.md).

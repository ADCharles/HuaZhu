# TDesign Flutter

[Tencent TDesign Flutter 0.2.7](https://pub.dev/packages/tdesign_flutter/versions/0.2.7) 的移动端组件子集。[上游仓库](https://github.com/Tencent/tdesign-flutter)使用 MIT 许可，原文见 [LICENSE](LICENSE)。

[发布包](https://pub.dev/api/archives/tdesign_flutter-0.2.7.tar.gz)的 SHA-256 为 `79c1ed3fc67836426a8a93e5e0dcd764befa1341eae13a904bcf9e7de996f05c`。

## 组件与修改

- 保留 `TDCell`、`TDBottomTabBar`、`TDTheme` 及其使用的文字、徽标、滑动单元格与主题资源。`TDCell.releaseFeedbackDelay` 控制松手后按压反馈的持续时间。
- `TDIcons` 直接使用 Flutter 的常量 `IconData`，保留两个组件使用的码点与字体包名。文字组件通过本地字体族排版。
- 入口按实际组件裁剪，依赖保留 Flutter、collection 和 flutter_slidable。底栏沿用当前 Flutter 的非空 Overlay 接口。

## 字体

两个字体文件均来自同一发布包，未经修改。[TDesign Icons](https://github.com/Tencent/tdesign-icons) 使用 MIT 许可。`TCloudNumberVF.ttf` 的字体元数据标明版权属于 TDesign，采用 [SIL Open Font License 1.1](https://openfontlicense.org/open-font-license-official-text/)。完整条款收录在 Flutter 使用的 [NOTICES](NOTICES) 中。

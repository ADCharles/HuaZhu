# Liquid Glass Widgets

[liquid_glass_widgets 1.30.0](https://pub.dev/packages/liquid_glass_widgets/versions/1.30.0) 的本地组件子集。[上游仓库](https://github.com/sdegenaar/liquid_glass_widgets)使用 MIT 许可，原文见 [LICENSE](LICENSE)。

[发布包](https://pub.dev/api/archives/liquid_glass_widgets-1.30.0.tar.gz)的 SHA-256 为 `013d252e7462618ef399e80b6af58f019f4d78275fc904a8088030777d66cccb`。

## 组件与修改

- 入口保留玻璃渲染、辅助功能、内容采样、搜索框、开关、菜单、弹窗和标签栏所需的组件。沿用上游 iOS 视图几何插件。
- 本地修改涉及光学参数、边缘发光、渲染对象、镜片采样、容器、交互控件、菜单与弹窗过渡，以及相应着色器。镜片使用 flutter_shaders 的 AnimatedSampler。
- `kyant_backdrop.dart` 提供局部背景与动态镜片控件。宿主支持 `huazhu/backdrop` 时可使用原生背景，其他情况沿用 Flutter 绘制路径。
- `lib/src/liquidum/`、`lib/utils/liquidum_spring.dart` 与 `lib/liquidum_bottom_bar.dart` 的弹簧、镜片、菜单和底栏动画改编自 [Liquidum 1.1.0](https://pub.dev/packages/liquidum/versions/1.1.0)，版权归 Mohammed AL-Samarraie 所有，见 [MIT 许可](assets/licenses/liquidum-MIT.txt)。
- 控件与背景着色器改编自 Kyant 的 [AndroidLiquidGlass 28df770f](https://github.com/Kyant0/AndroidLiquidGlass/tree/28df770f7a7b4e5aec58b3a27e4e242c72739625)，使用 Flutter 坐标与纹理采样，见 [Apache 2.0 许可](assets/licenses/Kyant-Backdrop-Apache-2.0.txt)。

上游渲染器和动画库的来源见 [引擎说明](lib/src/engine/ATTRIBUTION.md) 与 [第三方声明](THIRD_PARTY_NOTICES)。Flutter 读取的 [NOTICES](NOTICES) 汇集各项版权声明和许可正文。

import 'package:huazhu/widgets/ecjtu_text_field.dart';
import 'package:huazhu/widgets/ecjtu_text_context_menu.dart';
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:qr/qr.dart';

import '../../theme/ecjtu_theme.dart';
import '../../widgets/ecjtu_select_box.dart';
import 'electricity_models.dart';

class ElectricitySection extends StatelessWidget {
  const ElectricitySection({
    super.key,
    required this.title,
    required this.child,
  });

  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        color: EcjtuColors.surfaceFrom(
          context,
          dark ? const Color(0xFF101D31) : const Color(0xFFF8FBFD),
        ),
        border: Border.all(
          color: EcjtuColors.borderFrom(
            context,
            dark ? const Color(0xFF31546B) : const Color(0xFFD5E4EF),
          ),
        ),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: TextStyle(
              color: EcjtuColors.textFrom(
                context,
                dark ? const Color(0xFFE1EDFF) : const Color(0xFF223549),
              ),
              fontSize: EcjtuMetrics.fontBodyFor(size),
              fontWeight: FontWeight.w700,
              height: 1.3,
            ),
          ),
          const SizedBox(height: 12),
          child,
        ],
      ),
    );
  }
}

class ElectricityLocationField extends StatelessWidget {
  const ElectricityLocationField({
    super.key,
    required this.selector,
    required this.onChanged,
    this.enabled = true,
  });

  final ElectricityLocationSelector selector;
  final FutureOr<void> Function(ElectricityLocationOption) onChanged;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final ids = <String>['', ...selector.options.map((item) => item.id)];
    final uniqueIds = ids.toSet().toList(growable: false);
    final value = uniqueIds.contains(selector.selected)
        ? selector.selected
        : '';
    return Opacity(
      opacity: enabled ? 1 : 0.58,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            electricityLocationLabel(selector.type),
            style: TextStyle(
              color: EcjtuColors.mutedFrom(
                context,
                dark ? EcjtuColors.darkTextSecondary : const Color(0xFF667B8E),
              ),
              fontSize: EcjtuMetrics.fontCaptionFor(size),
              height: 1.3,
            ),
          ),
          const SizedBox(height: 5),
          IgnorePointer(
            ignoring: !enabled,
            child: EcjtuSelectBox<String>(
              compactMenu: true,
              value: value,
              items: uniqueIds,
              labelBuilder: (id) {
                if (id.isEmpty) {
                  return '请选择${electricityLocationLabel(selector.type)}';
                }
                return selector.options
                    .firstWhere(
                      (item) => item.id == id,
                      orElse: () =>
                          const ElectricityLocationOption(id: '', name: ''),
                    )
                    .name;
              },
              fontSize: EcjtuMetrics.fontSmallFor(size),
              onChanged: (id) async {
                final option = selector.options
                    .cast<ElectricityLocationOption?>()
                    .firstWhere((item) => item?.id == id, orElse: () => null);
                if (option != null) {
                  await onChanged(option);
                }
              },
            ),
          ),
        ],
      ),
    );
  }
}

class ElectricityAccountCard extends StatelessWidget {
  const ElectricityAccountCard({
    super.key,
    required this.roomName,
    required this.fields,
  });

  final String roomName;
  final List<ElectricityAccountField> fields;

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final visible = fields.where((item) => item.show).toList(growable: false);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
      decoration: BoxDecoration(
        color: EcjtuColors.surfaceFrom(
          context,
          dark ? const Color(0xFF14263A) : const Color(0xFFEEF7FC),
        ),
        border: Border.all(
          color: EcjtuColors.borderFrom(
            context,
            dark ? const Color(0xFF31546B) : const Color(0xFFC9DEEB),
          ),
        ),
        borderRadius: BorderRadius.circular(7),
      ),
      child: Wrap(
        spacing: 14,
        runSpacing: 7,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Text(
            roomName.isEmpty ? '已选择房间' : roomName,
            style: TextStyle(
              color: EcjtuColors.textFrom(
                context,
                dark ? const Color(0xFFE1EDFF) : const Color(0xFF223549),
              ),
              fontSize: EcjtuMetrics.fontSmallFor(size),
              fontWeight: FontWeight.w700,
              height: 1.4,
            ),
          ),
          for (final field in visible)
            Text(
              '${field.name}：${field.value.isEmpty ? '—' : field.value}${field.unit}',
              style: TextStyle(
                color: dark ? const Color(0xFFA8BAD0) : const Color(0xFF587086),
                fontSize: EcjtuMetrics.fontSmallFor(size),
                height: 1.4,
              ),
            ),
        ],
      ),
    );
  }
}

class ElectricityAmountChoice extends StatelessWidget {
  const ElectricityAmountChoice({
    super.key,
    required this.amount,
    required this.label,
    required this.selected,
    required this.onPressed,
    this.onDelete,
  });

  final String amount;
  final String label;
  final bool selected;
  final VoidCallback onPressed;
  final VoidCallback? onDelete;

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final button = OutlinedButton(
      onPressed: onPressed,
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(0, 36),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
        foregroundColor: selected
            ? Colors.white
            : (dark ? const Color(0xFFB9DBF2) : const Color(0xFF275B7A)),
        backgroundColor: selected
            ? (dark ? const Color(0xFF287FD0) : const Color(0xFF287AA8))
            : (EcjtuColors.surfaceFrom(
                context,
                dark ? const Color(0xFF14263A) : Colors.white,
              )),
        side: BorderSide(
          color: selected
              ? (dark ? const Color(0xFF287FD0) : const Color(0xFF287AA8))
              : (dark ? const Color(0xFF426B83) : const Color(0xFFA9C9DC)),
        ),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.horizontal(
            left: const Radius.circular(6),
            right: Radius.circular(onDelete == null ? 6 : 0),
          ),
        ),
        textStyle: EcjtuTheme.buttonTextStyle(
          fontSize: EcjtuMetrics.fontSmallFor(size),
          fontWeight: FontWeight.w600,
        ),
      ),
      child: Text(label),
    );
    if (onDelete == null) return button;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        button,
        SizedBox(
          width: 25,
          height: 36,
          child: IconButton(
            onPressed: onDelete,
            tooltip: '删除已保存金额 $amount 元',
            icon: const Text('×', style: TextStyle(fontSize: 18, height: 1)),
            padding: EdgeInsets.zero,
            style: IconButton.styleFrom(
              foregroundColor: EcjtuColors.mutedFrom(
                context,
                dark ? const Color(0xFF9EACC3) : const Color(0xFF7B91A3),
              ),
              backgroundColor: EcjtuColors.surfaceFrom(
                context,
                dark ? const Color(0xFF14263A) : Colors.white,
              ),
              side: BorderSide(
                color: dark ? const Color(0xFF426B83) : const Color(0xFFA9C9DC),
              ),
              shape: const RoundedRectangleBorder(
                borderRadius: BorderRadius.horizontal(
                  right: Radius.circular(6),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class ElectricityTextField extends StatefulWidget {
  const ElectricityTextField({
    super.key,
    required this.value,
    required this.label,
    required this.onChanged,
    this.hintText,
    this.enabled = true,
  });

  final String value;
  final String label;
  final ValueChanged<String> onChanged;
  final String? hintText;
  final bool enabled;

  @override
  State<ElectricityTextField> createState() => _ElectricityTextFieldState();
}

class _ElectricityTextFieldState extends State<ElectricityTextField> {
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.value);
  }

  @override
  void didUpdateWidget(covariant ElectricityTextField oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.value != widget.value && _controller.text != widget.value) {
      _controller.value = TextEditingValue(
        text: widget.value,
        selection: TextSelection.collapsed(offset: widget.value.length),
      );
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    return SizedBox(
      height: 38,
      child: EcjtuTextField(
        controller: _controller,
        enabled: widget.enabled,
        onChanged: widget.onChanged,
        textAlign: TextAlign.center,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        style: TextStyle(
          color: EcjtuColors.textFrom(
            context,
            dark ? const Color(0xFFE1EDFF) : const Color(0xFF223549),
          ),
          fontSize: EcjtuMetrics.fontSmallFor(size),
          height: 1.2,
        ),
        decoration: InputDecoration(
          isDense: true,
          hintText: widget.hintText,
          hintStyle: TextStyle(
            color: dark ? const Color(0xFF7891A7) : const Color(0xFF9AAEBC),
            fontSize: EcjtuMetrics.fontSmallFor(size),
          ),
          filled: true,
          fillColor: EcjtuColors.surfaceFrom(
            context,
            dark ? const Color(0xFF14263A) : Colors.white,
          ),
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 10,
            vertical: 9,
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(6),
            borderSide: BorderSide(
              color: dark ? const Color(0xFF426B83) : const Color(0xFFB9CFDD),
            ),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(6),
            borderSide: BorderSide(
              color: dark ? const Color(0xFF287FD0) : const Color(0xFF287AA8),
            ),
          ),
        ),

        contextMenuBuilder: buildEcjtuPlatformTextContextMenu,
      ),
    );
  }
}

class ElectricityLoadingBox extends StatelessWidget {
  const ElectricityLoadingBox({super.key});

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    return SizedBox(
      width: double.infinity,
      height: 220,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text(
            '正在读取房间和支付方式…',
            style: TextStyle(
              color: EcjtuColors.mutedFrom(
                context,
                Theme.of(context).brightness == Brightness.dark
                    ? EcjtuColors.darkTextSecondary
                    : const Color(0xFF667B8E),
              ),
              fontSize: EcjtuMetrics.fontSmallFor(size),
              height: 1.5,
            ),
          ),
        ],
      ),
    );
  }
}

class ElectricityErrorBox extends StatelessWidget {
  const ElectricityErrorBox({
    super.key,
    required this.message,
    required this.onRetry,
  });

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
      decoration: BoxDecoration(
        color: dark ? const Color(0xFF2A171C) : const Color(0xFFFFF7F7),
        border: Border.all(
          color: dark ? const Color(0xFF6F4148) : const Color(0xFFEDC9C9),
        ),
        borderRadius: BorderRadius.circular(7),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(
            child: Text(
              message,
              style: TextStyle(
                color: dark ? const Color(0xFFFFB5BD) : const Color(0xFF9C3D3D),
                fontSize: EcjtuMetrics.fontSmallFor(size),
                height: 1.45,
              ),
            ),
          ),
          const SizedBox(width: 10),
          TextButton(
            onPressed: onRetry,
            style: TextButton.styleFrom(
              foregroundColor: dark
                  ? const Color(0xFFB9DBF2)
                  : const Color(0xFF275B7A),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              minimumSize: const Size(0, 30),
              textStyle: EcjtuTheme.buttonTextStyle(
                fontSize: EcjtuMetrics.fontSmallFor(size),
              ),
            ),
            child: const Text('重新读取'),
          ),
        ],
      ),
    );
  }
}

class ElectricityQrCode extends StatelessWidget {
  const ElectricityQrCode({super.key, required this.value});

  final String value;

  @override
  Widget build(BuildContext context) {
    final image = QrImage(
      QrCode.fromData(data: value, errorCorrectLevel: QrErrorCorrectLevel.M),
    );
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      width: 280,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        border: Border.all(
          color: EcjtuColors.borderFrom(
            context,
            dark ? const Color(0xFF426B83) : const Color(0xFFD5E4EF),
          ),
        ),
        borderRadius: BorderRadius.circular(8),
      ),
      child: AspectRatio(
        aspectRatio: 1,
        child: CustomPaint(painter: _ElectricityQrPainter(image, value)),
      ),
    );
  }
}

class _ElectricityQrPainter extends CustomPainter {
  const _ElectricityQrPainter(this.image, this.value);

  final QrImage image;
  final String value;

  @override
  void paint(Canvas canvas, Size size) {
    const quietZone = 3;
    final module = size.shortestSide / (image.moduleCount + quietZone * 2);
    final origin = Offset(
      (size.width - image.moduleCount * module) / 2,
      (size.height - image.moduleCount * module) / 2,
    );
    final paint = Paint()
      ..color = Colors.black
      ..isAntiAlias = false;
    for (var row = 0; row < image.moduleCount; row++) {
      for (var column = 0; column < image.moduleCount; column++) {
        if (!image.isDark(row, column)) continue;
        canvas.drawRect(
          Rect.fromLTWH(
            origin.dx + column * module,
            origin.dy + row * module,
            module,
            module,
          ),
          paint,
        );
      }
    }
  }

  @override
  bool shouldRepaint(covariant _ElectricityQrPainter oldDelegate) =>
      oldDelegate.value != value;
}

String electricityLocationLabel(String type) => switch (type) {
  'bigArea' => '校区',
  'area' => '区域',
  'building' => '楼栋',
  'unit' => '单元',
  'level' => '楼层 / 单元',
  'room' => '房间',
  'subArea' => '分区',
  _ => '位置',
};

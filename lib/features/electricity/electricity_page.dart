import 'package:huazhu/widgets/ecjtu_feedback.dart';
import '../../widgets/ecjtu_pane_surface.dart';
import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../data/demo_mode_data.dart';
import '../../platform/ios_platform.dart';
import '../../theme/ecjtu_theme.dart';
import '../../widgets/ecjtu_dialog.dart';
import '../workbench/smart_work_widgets.dart';
import 'electricity_models.dart';
import 'electricity_widgets.dart';

typedef ElectricityStateLoader =
    Future<ElectricityRechargeState> Function(Map<String, String> location);
typedef ElectricityPaymentCreator =
    Future<ElectricityPaymentResult> Function({
      required Map<String, String> location,
      required String amount,
      required String payCode,
    });
typedef ElectricityPaymentStatusLoader =
    Future<ElectricityPaymentStatus> Function({
      required String payCode,
      required String partnerJourno,
    });

/// A semantic operation uses the same visible form and confirmation as a tap.
class ElectricityPageController {
  Object? _owner;
  String? _accountId;
  Future<Map<String, Object?>> Function(
    String,
    String,
    bool,
    bool,
    VoidCallback,
  )?
  _prepare;

  void _attach(
    Object owner,
    String accountId,
    Future<Map<String, Object?>> Function(
      String,
      String,
      bool,
      bool,
      VoidCallback,
    )
    prepare,
  ) {
    _owner = owner;
    _accountId = accountId;
    _prepare = prepare;
  }

  void _detach(Object owner) {
    if (!identical(_owner, owner)) return;
    _owner = null;
    _accountId = null;
    _prepare = null;
  }

  Future<Map<String, Object?>> prepare({
    required String accountId,
    required String amount,
    required String payCode,
    required bool createOrder,
    required bool openApplication,
    required VoidCallback check,
  }) async {
    check();
    final prepare = _prepare;
    if (_accountId != accountId || prepare == null) {
      throw StateError('电费页面尚未就绪，请重新打开电费充值');
    }
    return prepare(amount, payCode, createOrder, openApplication, check);
  }
}

class ElectricityPage extends StatefulWidget {
  const ElectricityPage({
    super.key,
    required this.onBack,
    this.controller,
    this.accountId = '',
    required this.loadState,
    required this.createPayment,
    required this.loadPaymentStatus,
    required this.readCustomAmounts,
    required this.saveCustomAmounts,
    required this.readPending,
    required this.savePending,
    required this.clearPending,
    this.demoMode = false,
  });

  final VoidCallback onBack;
  final ElectricityPageController? controller;
  final String accountId;
  final ElectricityStateLoader loadState;
  final ElectricityPaymentCreator createPayment;
  final ElectricityPaymentStatusLoader loadPaymentStatus;
  final Future<List<String>> Function() readCustomAmounts;
  final Future<void> Function(List<String> amounts) saveCustomAmounts;
  final Future<ElectricityPendingPayment?> Function() readPending;
  final Future<void> Function(ElectricityPendingPayment payment) savePending;
  final Future<void> Function() clearPending;
  final bool demoMode;

  @override
  State<ElectricityPage> createState() => _ElectricityPageState();
}

class _ElectricityPageState extends State<ElectricityPage>
    with WidgetsBindingObserver {
  late final Future<void> _initialLoad;
  bool _preparing = false;
  bool _lastApplicationOpened = false;
  ElectricityRechargeState? _state;
  ElectricityPaymentResult? _payment;
  ElectricityPaymentResult? _previousPayment;
  DateTime? _paymentCreatedAt, _previousCreatedAt;
  bool _resumable(
    ElectricityPaymentResult? payment,
    String status,
    DateTime? createdAt,
  ) =>
      payment != null &&
      createdAt != null &&
      payment
          .toPending(status: status, createdAt: createdAt)
          .canResumeAt(DateTime.now());
  String _previousStatus = 'idle';
  String _previousStatusMessage = '';
  bool _confirming = false;
  List<String> _customAmounts = const <String>[];
  Map<String, String> _location = <String, String>{};
  String _amount = '';
  String _payCode = '';
  String _paymentStatus = 'idle';
  String _paymentStatusMessage = '';
  String? _error;
  bool _loading = true;
  bool _generating = false;
  bool _polling = false;
  String? _copiedQrValue;
  String? _launchError;
  String? _savedAmount;
  int _loadGeneration = 0;
  int _pollGeneration = 0;

  // Use the native device idiom: an iPad remains an iPad in a narrow window.
  bool get _ipadPayment =>
      defaultTargetPlatform == TargetPlatform.iOS && IosPlatform.info.isPad;

  bool get _directPayment =>
      defaultTargetPlatform == TargetPlatform.android ||
      (defaultTargetPlatform == TargetPlatform.iOS && !_ipadPayment);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    widget.controller?._attach(this, widget.accountId, _prepareForAssistant);
    _initialLoad = _load();
  }

  @override
  void didUpdateWidget(covariant ElectricityPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller ||
        oldWidget.accountId != widget.accountId) {
      oldWidget.controller?._detach(this);
      widget.controller?._attach(this, widget.accountId, _prepareForAssistant);
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed ||
        _payment == null ||
        !_resumable(_payment, _paymentStatus, _paymentCreatedAt))
      return;
    // The callback means only that the app resumed, never that money was paid.
    unawaited(_refreshPaymentStatus());
  }

  Future<Map<String, Object?>> _prepareForAssistant(
    String amount,
    String payCode,
    bool createOrder,
    bool openApplication,
    VoidCallback check,
  ) async {
    if (_preparing || _confirming || _generating) {
      throw StateError('上一项充值操作仍在进行');
    }
    _preparing = true;
    final account = widget.accountId;
    void active() {
      check();
      if (!mounted || widget.accountId != account) {
        throw StateError('充值页面或账户已变更');
      }
    }

    try {
      await _initialLoad;
      active();
      if (_loading || _state == null) throw StateError(_error ?? '电费信息尚未读取完成');
      if (!_validAmount(amount)) throw StateError('请输入有效的充值金额');
      if (!_state!.paymentMethods.any((method) => method.code == payCode)) {
        throw StateError('该房间当前不支持所选支付方式');
      }
      if (_amount != amount || _payCode != payCode) _discardPayment();
      setState(() {
        _amount = amount;
        _payCode = payCode;
        _error = null;
      });
      await WidgetsBinding.instance.endOfFrame;
      active();
      if ((_location['room'] ?? '').isEmpty) {
        throw StateError('请先选择要充值的宿舍房间，尚未创建订单');
      }
      _lastApplicationOpened = false;
      final outcome = createOrder
          ? await _generatePayment(
              openApplication: openApplication,
              check: active,
            )
          : 'prepared';
      active();
      if (outcome == 'failed') throw StateError(_error ?? '电费订单创建失败');
      return {
        'outcome': outcome,
        'amount': _amount,
        'paymentMethod': _payCode == '02' ? 'wechat' : 'alipay',
        'room': _location['roomName'] ?? _location['room'],
        'orderCreated': outcome == 'created',
        'applicationOpened': _lastApplicationOpened,
        if (_launchError != null) 'launchError': _launchError,
        'paymentStatus': widget.demoMode ? 'demo' : _paymentStatus,
      };
    } finally {
      _preparing = false;
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    widget.controller?._detach(this);
    _loadGeneration++;
    _pollGeneration++;
    _polling = false;
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return WorkbenchSubpageColumn(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SmartWorkPageHeader(
            title: '电费充值',
            backTitle: '返回增强插件',
            onBack: widget.onBack,
          ),
          SizedBox(height: EcjtuMetrics.pageHeaderGapFor(context)),
          if (_error != null) ...[
            ElectricityErrorBox(message: _error!, onRetry: _load),
            const SizedBox(height: 14),
          ],
          if (_loading && _state == null)
            const ElectricityLoadingBox()
          else if (_state != null) ...[
            _buildLocationSection(),
            const SizedBox(height: 14),
            _buildPaymentSection(),
            if (_resumable(
                  _previousPayment,
                  _previousStatus,
                  _previousCreatedAt,
                ) &&
                _payment == null) ...[
              const SizedBox(height: 14),
              ElectricitySection(
                title: '上一次订单',
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${_previousPayment!.roomName} · ${_previousPayment!.amount} 元',
                    ),
                    Text(_previousStatusMessage),
                    TextButton(
                      onPressed: () {
                        setState(() {
                          _payment = _previousPayment;
                          _paymentCreatedAt = _previousCreatedAt;
                          _paymentStatus = _previousStatus;
                          _paymentStatusMessage = _previousStatusMessage;
                        });
                      },
                      child: const Text('查看上次订单'),
                    ),
                  ],
                ),
              ),
            ],
            if (_payment != null) ...[
              const SizedBox(height: 14),
              _buildPaymentResult(),
            ],
            if (widget.demoMode &&
                _payment == null &&
                _paymentStatus == 'success') ...[
              const SizedBox(height: 14),
              _buildDemoPaymentResult(),
            ],
          ],
        ],
      ),
    );
  }

  Widget _buildLocationSection() {
    final state = _state!;
    final size = MediaQuery.sizeOf(context);
    final selectors = state.selectors
        .where((selector) => selector.options.isNotEmpty)
        .toList(growable: false);
    return ElectricitySection(
      title: '选择房间',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          LayoutBuilder(
            builder: (context, constraints) {
              final columns = constraints.maxWidth < 520 ? 1 : 2;
              final width = columns == 1
                  ? constraints.maxWidth
                  : (constraints.maxWidth - 10) / 2;
              return Wrap(
                spacing: 10,
                runSpacing: 10,
                children: [
                  for (final selector in selectors)
                    SizedBox(
                      width: width,
                      child: ElectricityLocationField(
                        selector: selector,
                        enabled: !_loading && !_generating,
                        onChanged: (option) =>
                            _selectLocation(selector.type, option),
                      ),
                    ),
                ],
              );
            },
          ),
          if (state.accountFields.isNotEmpty) ...[
            const SizedBox(height: 10),
            ElectricityAccountCard(
              roomName: state.location['roomName'] ?? '',
              fields: state.accountFields,
            ),
          ] else if ((_location['room'] ?? '').isNotEmpty) ...[
            const SizedBox(height: 10),
            Text(
              '房间账户信息暂未读取',
              style: TextStyle(
                color: EcjtuColors.mutedFrom(
                  context,
                  Theme.of(context).brightness == Brightness.dark
                      ? const Color(0xFF9EACC3)
                      : const Color(0xFF667B8E),
                ),
                fontSize: EcjtuMetrics.fontCaptionFor(size),
                height: 1.45,
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildPaymentSection() {
    final state = _state!;
    final size = MediaQuery.sizeOf(context);
    final amounts = _amountOptions();
    final dark = Theme.of(context).brightness == Brightness.dark;
    final canGenerate =
        (_location['room'] ?? '').isNotEmpty && !_loading && !_generating;
    return ElectricitySection(
      title: '充值金额',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final option in amounts)
                ElectricityAmountChoice(
                  amount: option.amount,
                  label: option.name.isEmpty
                      ? '${option.amount}元'
                      : option.name,
                  selected: option.amount == _amount,
                  onPressed: () {
                    _setAmount(option.amount);
                  },
                  onDelete: _customAmounts.contains(option.amount)
                      ? () => _deleteCustomAmount(option.amount)
                      : null,
                ),
            ],
          ),
          const SizedBox(height: 10),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 240),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Expanded(
                  child: ElectricityTextField(
                    value: _amount,
                    label: '其他金额',
                    hintText: '请输入充值金额',
                    enabled: !_generating,
                    onChanged: (value) {
                      _amount = value;
                      if (_savedAmount != value) {
                        setState(() => _savedAmount = null);
                      }
                      _discardPayment();
                    },
                  ),
                ),
                const SizedBox(width: 8),
                TextButton(
                  onPressed: _generating ? null : _saveCustomAmount,
                  style: TextButton.styleFrom(
                    minimumSize: const Size(0, 36),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 7,
                    ),
                    foregroundColor: dark
                        ? const Color(0xFFB9DBF2)
                        : const Color(0xFF275B7A),
                    backgroundColor: EcjtuColors.surfaceFrom(
                      context,
                      dark ? const Color(0xFF14263A) : Colors.white,
                    ),
                    side: BorderSide(
                      color: dark
                          ? const Color(0xFF426B83)
                          : const Color(0xFFA9C9DC),
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(6),
                    ),
                    textStyle: EcjtuTheme.buttonTextStyle(
                      fontSize: EcjtuMetrics.fontCaptionFor(size),
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  child: Text(_savedAmount == _amount ? '金额已保存' : '保存此金额'),
                ),
              ],
            ),
          ),
          const SizedBox(height: 15),
          Text(
            '支付方式',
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
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final method in state.paymentMethods)
                _PaymentMethodChoice(
                  method: method,
                  selected: method.code == _payCode,
                  onPressed: () {
                    if (_payCode == method.code) return;
                    setState(() => _payCode = method.code);
                    _discardPayment();
                  },
                ),
            ],
          ),
          const SizedBox(height: 12),
          _buildPaymentAction(
            label: _generating
                ? (_directPayment ? '正在发起支付…' : '正在生成支付…')
                : (_directPayment ? '立即充值' : '生成支付二维码'),
            onPressed: canGenerate ? () => _generatePayment() : null,
          ),
          if (_ipadPayment) ...[
            const SizedBox(height: 9),
            _buildPaymentAction(
              label: _payCode == '02' ? '打开微信充值' : '打开支付宝充值',
              onPressed: canGenerate
                  ? () =>
                        _resumable(_payment, _paymentStatus, _paymentCreatedAt)
                        ? _launchPaymentApp()
                        : _generatePayment(openApplication: true)
                  : null,
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildPaymentAction({
    required String label,
    required VoidCallback? onPressed,
  }) {
    final size = MediaQuery.sizeOf(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    return SizedBox(
      width: double.infinity,
      child: TextButton(
        onPressed: onPressed,
        style: TextButton.styleFrom(
          minimumSize: const Size(0, 40),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
          foregroundColor: Colors.white,
          backgroundColor: dark
              ? const Color(0xFF287FD0)
              : const Color(0xFF287AA8),
          disabledBackgroundColor: EcjtuColors.borderFrom(
            context,
            dark ? const Color(0xFF31546B) : const Color(0xFFB9CFDD),
          ),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
          textStyle: EcjtuTheme.buttonTextStyle(
            fontSize: EcjtuMetrics.fontSmallFor(size),
            fontWeight: FontWeight.w700,
          ),
        ),
        child: Text(label),
      ),
    );
  }

  /// Phones hand the order to WeChat / Alipay and offer a re-open button.
  Widget _buildDirectPaymentResult() {
    final payment = _payment!;
    final size = MediaQuery.sizeOf(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final wechat = payment.provider == 'wechat';
    final statusVisible = _paymentStatus != 'idle';
    return ElectricitySection(
      title: wechat ? '微信支付' : '支付宝支付',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            '请核对房间 ${payment.roomName} 和金额 ${payment.amount} 元，'
            '点击下方按钮跳转${wechat ? '微信' : '支付宝'}完成付款。',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: EcjtuColors.mutedFrom(
                context,
                dark ? const Color(0xFF9EACC3) : const Color(0xFF667B8E),
              ),
              fontSize: EcjtuMetrics.fontCaptionFor(size),
              height: 1.5,
            ),
          ),
          if (_launchError != null) ...[
            const SizedBox(height: 9),
            Text(
              _launchError!,
              textAlign: TextAlign.center,
              style: TextStyle(
                color: dark ? const Color(0xFFFFB5BD) : const Color(0xFF9C3D3D),
                fontSize: EcjtuMetrics.fontCaptionFor(size),
                fontWeight: FontWeight.w600,
                height: 1.45,
              ),
            ),
          ],
          const SizedBox(height: 12),
          _buildLaunchPaymentButton(),
          const SizedBox(height: 9),
          TextButton(
            onPressed: () => unawaited(_copyQrValue(payment.paymentUrl)),
            style: TextButton.styleFrom(
              minimumSize: const Size(0, 32),
              padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
              foregroundColor: dark
                  ? const Color(0xFFB9DBF2)
                  : const Color(0xFF275B7A),
              backgroundColor: EcjtuColors.surfaceFrom(
                context,
                dark ? const Color(0xFF14263A) : const Color(0xFFF2F8FC),
              ),
              side: BorderSide(
                color: dark ? const Color(0xFF426B83) : const Color(0xFFA9C9DC),
              ),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(6),
              ),
              textStyle: EcjtuTheme.buttonTextStyle(
                fontSize: EcjtuMetrics.fontSmallFor(size),
                fontWeight: FontWeight.w600,
              ),
            ),
            child: Text(
              _copiedQrValue == payment.paymentUrl ? '链接已复制' : '复制支付链接',
            ),
          ),
          if (statusVisible) ...[
            const SizedBox(height: 9),
            Text(
              _paymentStatusMessage.isEmpty
                  ? '正在读取支付结果…'
                  : _paymentStatusMessage,
              textAlign: TextAlign.center,
              style: TextStyle(
                color: _statusColor(dark),
                fontSize: EcjtuMetrics.fontCaptionFor(size),
                fontWeight: FontWeight.w600,
                height: 1.45,
              ),
            ),
            if (_paymentStatus != 'success') ...[
              const SizedBox(height: 5),
              TextButton(
                onPressed: _polling ? null : _refreshPaymentStatus,
                child: const Text('刷新支付状态'),
              ),
            ],
          ],
        ],
      ),
    );
  }

  Widget _buildLaunchPaymentButton() {
    final wechat = _payment!.provider == 'wechat';
    final size = MediaQuery.sizeOf(context);
    return SizedBox(
      width: double.infinity,
      child: TextButton(
        onPressed: () => unawaited(_launchPaymentApp()),
        style: TextButton.styleFrom(
          minimumSize: const Size(0, 40),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
          foregroundColor: Colors.white,
          backgroundColor: wechat
              ? const Color(0xFF1AAD19)
              : const Color(0xFF1677FF),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
          textStyle: EcjtuTheme.buttonTextStyle(
            fontSize: EcjtuMetrics.fontSmallFor(size),
            fontWeight: FontWeight.w700,
          ),
        ),
        child: Text(wechat ? '打开微信' : '打开支付宝'),
      ),
    );
  }

  Widget _buildPaymentResult() {
    if (_directPayment) return _buildDirectPaymentResult();
    final payment = _payment!;
    final size = MediaQuery.sizeOf(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final qrValue = _qrValue(payment);
    final scanHint = payment.provider == 'wechat'
        ? (_paymentQrMode == _PaymentQrMode.official
              ? '请使用微信扫码后点击右上角，在浏览器中打开，再点击继续支付。'
              : '请使用手机系统相机或支持微信支付链接的扫码应用扫码；请勿使用微信扫一扫。')
        : '可使用手机相机或支付宝扫码。';
    final statusVisible = _paymentStatus != 'idle';
    return ElectricitySection(
      title: payment.provider == 'wechat' ? '微信支付' : '支付宝扫码支付',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (payment.provider == 'wechat' &&
              payment.officialBridgeUrl.isNotEmpty)
            Wrap(
              alignment: WrapAlignment.center,
              spacing: 6,
              runSpacing: 6,
              children: [
                _PaymentModeButton(
                  label: '系统相机或支持付款链接的扫码应用',
                  selected: _paymentQrMode == _PaymentQrMode.native,
                  onPressed: () =>
                      setState(() => _paymentQrMode = _PaymentQrMode.native),
                ),
                _PaymentModeButton(
                  label: '微信扫码后用浏览器打开',
                  selected: _paymentQrMode == _PaymentQrMode.official,
                  onPressed: () =>
                      setState(() => _paymentQrMode = _PaymentQrMode.official),
                ),
              ],
            ),
          if (payment.provider == 'wechat' &&
              payment.officialBridgeUrl.isNotEmpty)
            const SizedBox(height: 10),
          if (_ipadPayment) ...[
            _buildLaunchPaymentButton(),
            if (_launchError != null) ...[
              const SizedBox(height: 9),
              Text(
                _launchError!,
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: dark
                      ? const Color(0xFFFFB5BD)
                      : const Color(0xFF9C3D3D),
                  fontSize: EcjtuMetrics.fontCaptionFor(size),
                ),
              ),
            ],
            const SizedBox(height: 12),
          ],
          Center(child: ElectricityQrCode(value: qrValue)),
          const SizedBox(height: 10),
          Text(
            '请核对房间 ${payment.roomName} 和金额 ${payment.amount} 元。$scanHint',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: EcjtuColors.mutedFrom(
                context,
                dark ? const Color(0xFF9EACC3) : const Color(0xFF667B8E),
              ),
              fontSize: EcjtuMetrics.fontCaptionFor(size),
              height: 1.5,
            ),
          ),
          const SizedBox(height: 9),
          TextButton(
            onPressed: () => unawaited(_copyQrValue(qrValue)),
            style: TextButton.styleFrom(
              minimumSize: const Size(0, 32),
              padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
              foregroundColor: dark
                  ? const Color(0xFFB9DBF2)
                  : const Color(0xFF275B7A),
              backgroundColor: EcjtuColors.surfaceFrom(
                context,
                dark ? const Color(0xFF14263A) : const Color(0xFFF2F8FC),
              ),
              side: BorderSide(
                color: dark ? const Color(0xFF426B83) : const Color(0xFFA9C9DC),
              ),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(6),
              ),
              textStyle: EcjtuTheme.buttonTextStyle(
                fontSize: EcjtuMetrics.fontSmallFor(size),
                fontWeight: FontWeight.w600,
              ),
            ),
            child: Text(
              _copiedQrValue == qrValue
                  ? '链接已复制'
                  : payment.provider == 'wechat'
                  ? '复制微信支付链接'
                  : '复制支付链接',
            ),
          ),
          if (statusVisible) ...[
            const SizedBox(height: 9),
            Text(
              _paymentStatusMessage.isEmpty
                  ? '正在读取支付结果…'
                  : _paymentStatusMessage,
              textAlign: TextAlign.center,
              style: TextStyle(
                color: _statusColor(dark),
                fontSize: EcjtuMetrics.fontCaptionFor(size),
                fontWeight: FontWeight.w600,
                height: 1.45,
              ),
            ),
            if (_paymentStatus != 'success') ...[
              const SizedBox(height: 5),
              TextButton(
                onPressed: _polling ? null : _refreshPaymentStatus,
                child: const Text('刷新支付状态'),
              ),
            ],
          ],
        ],
      ),
    );
  }

  Widget _buildDemoPaymentResult() {
    final size = MediaQuery.sizeOf(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    return ElectricitySection(
      title: '演示支付',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Text(
            '演示房间 ${_state?.location['roomName'] ?? '演示房间'}，金额 $_amount 元。',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: EcjtuColors.mutedFrom(
                context,
                dark ? const Color(0xFF9EACC3) : const Color(0xFF667B8E),
              ),
              fontSize: EcjtuMetrics.fontCaptionFor(size),
              height: 1.5,
            ),
          ),
          const SizedBox(height: 9),
          Text(
            _paymentStatusMessage,
            textAlign: TextAlign.center,
            style: TextStyle(
              color: dark ? const Color(0xFF7ED6A0) : const Color(0xFF217A49),
              fontSize: EcjtuMetrics.fontCaptionFor(size),
              fontWeight: FontWeight.w600,
              height: 1.45,
            ),
          ),
        ],
      ),
    );
  }

  List<ElectricityAmountOption> _amountOptions() {
    final values = <String, ElectricityAmountOption>{};
    void add(String amount, {String name = ''}) {
      final value = amount.trim();
      if (!_validAmount(value)) return;
      values.putIfAbsent(
        value,
        () => ElectricityAmountOption(
          id: value,
          amount: value,
          name: name.trim().isEmpty ? '$value元' : name.trim(),
        ),
      );
    }

    for (final amount in const ['10', '20', '50']) {
      add(amount);
    }
    for (final amount in _state!.amounts) {
      add(amount.amount, name: amount.name);
    }
    for (final amount in _customAmounts) {
      add(amount);
    }
    return values.values.toList(growable: false);
  }

  Future<void> _selectLocation(
    String type,
    ElectricityLocationOption option,
  ) async {
    final next = <String, String>{
      ..._location,
      type: option.id,
      '${type}Name': option.name,
    };
    final selectors =
        _state?.selectors ?? const <ElectricityLocationSelector>[];
    final index = selectors.indexWhere((selector) => selector.type == type);
    if (index >= 0) {
      for (final selector in selectors.skip(index + 1)) {
        next.remove(selector.type);
        next.remove('${selector.type}Name');
      }
    }
    _location = next;
    _discardPayment();
    await _load(location: next);
  }

  void _setAmount(String value) {
    if (_amount == value) return;
    setState(() => _amount = value);
    _discardPayment();
  }

  Future<void> _load({Map<String, String>? location}) async {
    final generation = ++_loadGeneration;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final customFuture = widget.readCustomAmounts();
      final pendingFuture = widget.readPending();
      final custom = await customFuture;
      final storedPending = await pendingFuture;
      final pending = storedPending?.canResumeAt(DateTime.now()) == true
          ? storedPending
          : null;
      if (!mounted || generation != _loadGeneration) return;
      final pendingLocation = pending?.location ?? const <String, String>{};
      final requestedLocation =
          location ??
          (pendingLocation.isNotEmpty ? pendingLocation : _location);
      if (!widget.demoMode &&
          pending != null &&
          pending.paymentUrl.isNotEmpty) {
        _payment = ElectricityPaymentResult.fromPending(pending);
        _paymentCreatedAt = pending.createdAt;
        _paymentStatus = pending.status;
        _paymentStatusMessage = pending.statusMessage;
        _paymentQrMode = _PaymentQrMode.native;
      }
      if (widget.demoMode && pending != null) {
        await widget.clearPending();
      }
      _customAmounts = custom;
      _location = <String, String>{...requestedLocation};
      final state = await widget.loadState(_location);
      if (!mounted || generation != _loadGeneration) return;
      final displayState = widget.demoMode
          ? DemoModeData.electricity(state)
          : state;
      final amount = _amount.isEmpty
          ? (displayState.amounts.isNotEmpty
                ? displayState.amounts.first.amount
                : '10')
          : _amount;
      final availableCodes = displayState.paymentMethods
          .map((item) => item.code)
          .toSet();
      final payCode = availableCodes.contains(_payCode)
          ? _payCode
          : (availableCodes.contains('02')
                ? '02'
                : (displayState.paymentMethods.isEmpty
                      ? ''
                      : displayState.paymentMethods.first.code));
      setState(() {
        _state = displayState;
        _location = state.location;
        _amount = amount;
        _payCode = payCode;
        _loading = false;
      });
      if (_payment != null &&
          _payment!.partnerJourno.isNotEmpty &&
          _paymentStatus != 'success' &&
          _paymentStatus != 'failed') {
        unawaited(_pollPayment(_payment!));
      }
    } catch (error) {
      if (!mounted || generation != _loadGeneration) return;
      setState(() {
        _loading = false;
        _error = _errorText(error, '电费充值信息读取失败');
      });
    }
  }

  Future<String> _generatePayment({
    bool? openApplication,
    VoidCallback? check,
  }) async {
    final launchApplication = openApplication ?? _directPayment;
    if (_generating || _confirming) return 'busy';
    final location = _location;
    if ((location['room'] ?? '').isEmpty) return 'unavailable';
    if (widget.demoMode) {
      _discardPayment();
      await widget.clearPending();
      if (!mounted) return 'cancelled';
      setState(() {
        _paymentStatus = 'success';
        _paymentStatusMessage = '演示支付已生成，不会创建真实订单。';
        _error = null;
      });
      return 'demo';
    }
    final previous = _resumable(_payment, _paymentStatus, _paymentCreatedAt)
        ? _payment
        : _resumable(_previousPayment, _previousStatus, _previousCreatedAt)
        ? _previousPayment
        : null;
    final previousStatus = previous == _payment
        ? _paymentStatus
        : _previousStatus;
    final previousMessage = previous == _payment
        ? _paymentStatusMessage
        : _previousStatusMessage;
    _confirming = true;
    final confirmed = await showEcjtuDialog<String>(
      context: context,
      builder: (context) => EcjtuDialog(
        maxWidth: 480,
        title: const Text('确认电费充值'),
        content: Text(
          '房间：${location['roomName'] ?? location['room']}\n'
          '金额：$_amount 元\n'
          '支付方式：${_payCode == '02' ? '微信' : '支付宝'}'
          '${previous == null ? '' : '\n\n上一次订单：${previous.roomName} · ${previous.amount} 元\n${previousMessage.isEmpty ? '尚未确认支付结果' : previousMessage}'}',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, 'cancelled'),
            child: const Text('取消'),
          ),
          if (previous != null &&
              previousStatus != 'success' &&
              previousStatus != 'failed')
            TextButton(
              onPressed: () => Navigator.pop(context, 'resume'),
              child: const Text('继续上次支付'),
            ),
          FilledButton(
            onPressed: () => Navigator.pop(context, 'create'),
            child: Text(previous == null ? '确认充值' : '创建新订单'),
          ),
        ],
      ),
    );
    _confirming = false;
    if (!mounted || _generating) return 'cancelled';
    check?.call();
    if (confirmed == 'resume' && previous != null) {
      setState(() {
        if (_payment != previous) _paymentCreatedAt = _previousCreatedAt;
        _payment = previous;
        _paymentStatus = previousStatus;
        _paymentStatusMessage = previousMessage;
      });
      if (launchApplication) await _launchPaymentApp();
      return 'resumed';
    }
    if (confirmed != 'create') return 'cancelled';
    setState(() {
      _generating = true;
      _error = null;
    });
    try {
      check?.call();
      final result = await widget.createPayment(
        location: location,
        amount: _amount,
        payCode: _payCode,
      );
      if (!mounted) return 'cancelled';
      final pending = result.toPending();
      _pollGeneration++;
      _polling = false;
      setState(() {
        _payment = result;
        _paymentCreatedAt = pending.createdAt;
        _previousPayment = null;
        _previousCreatedAt = null;
        _paymentStatus = 'pending';
        _paymentStatusMessage = '正在等待支付结果…';
        _generating = false;
        _paymentQrMode = _PaymentQrMode.native;
      });
      await widget.savePending(pending);
      if (launchApplication) {
        check?.call();
        await _launchPaymentApp();
      }
      if (result.partnerJourno.isNotEmpty) unawaited(_pollPayment(result));
      return 'created';
    } catch (error) {
      if (!mounted) return 'cancelled';
      setState(() {
        _generating = false;
        _error = _errorText(error, '支付地址生成失败');
      });
      return 'failed';
    }
  }

  Future<void> _pollPayment(ElectricityPaymentResult payment) async {
    if (!mounted || _polling) return;
    final generation = ++_pollGeneration;
    _polling = true;
    setState(() {
      _paymentStatus = 'pending';
      _paymentStatusMessage = '正在等待支付结果…';
    });
    try {
      await _persistPayment(
        payment,
        status: 'pending',
        message: _paymentStatusMessage,
      );
      for (var attempt = 0; attempt < 7; attempt++) {
        if (attempt > 0) {
          await Future<void>.delayed(const Duration(seconds: 3));
        }
        if (!mounted || generation != _pollGeneration || _payment != payment) {
          return;
        }
        try {
          final result = await widget.loadPaymentStatus(
            payCode: payment.payCode,
            partnerJourno: payment.partnerJourno,
          );
          if (!mounted ||
              generation != _pollGeneration ||
              _payment != payment) {
            return;
          }
          if (result.isFailed) {
            setState(() {
              _paymentStatus = 'failed';
              _paymentStatusMessage = result.message.isEmpty
                  ? '支付失败'
                  : result.message;
            });
            await _persistPayment(
              payment,
              status: _paymentStatus,
              message: _paymentStatusMessage,
            );
            await widget.clearPending();
            return;
          }
          if (result.isSuccess) {
            setState(() {
              _paymentStatus = 'success';
              _paymentStatusMessage = result.message.isEmpty
                  ? '支付成功'
                  : result.message;
            });
            await _persistPayment(
              payment,
              status: _paymentStatus,
              message: _paymentStatusMessage,
            );
            await widget.clearPending();
            return;
          }
          setState(() {
            _paymentStatus = 'pending';
            _paymentStatusMessage = result.message.isEmpty
                ? '支付处理中…'
                : result.message;
          });
          await _persistPayment(
            payment,
            status: 'pending',
            message: _paymentStatusMessage,
          );
        } catch (error) {
          if (!mounted || generation != _pollGeneration) return;
          setState(() {
            _paymentStatus = 'error';
            _paymentStatusMessage = _errorText(error, '支付状态读取失败');
          });
          await _persistPayment(
            payment,
            status: 'error',
            message: _paymentStatusMessage,
          );
          return;
        }
      }
      if (!mounted || generation != _pollGeneration || _payment != payment) {
        return;
      }
      setState(() {
        _paymentStatus = 'timeout';
        _paymentStatusMessage = '暂未收到支付结果，请稍后刷新订单状态。';
      });
      await _persistPayment(
        payment,
        status: 'timeout',
        message: _paymentStatusMessage,
      );
    } finally {
      if (generation == _pollGeneration) _polling = false;
      if (mounted) setState(() {});
    }
  }

  Future<void> _refreshPaymentStatus() async {
    final payment = _payment;
    if (payment == null || payment.partnerJourno.isEmpty || _polling) return;
    unawaited(_pollPayment(payment));
  }

  Future<void> _persistPayment(
    ElectricityPaymentResult payment, {
    required String status,
    required String message,
  }) {
    return widget.savePending(
      payment.toPending(
        status: status,
        statusMessage: message,
        createdAt: _paymentCreatedAt,
      ),
    );
  }

  void _discardPayment() {
    _pollGeneration++;
    _polling = false;
    if (_payment == null && _paymentStatus == 'idle') return;
    if (mounted) {
      setState(() {
        if (_resumable(_payment, _paymentStatus, _paymentCreatedAt)) {
          _previousPayment = _payment;
          _previousCreatedAt = _paymentCreatedAt;
          _previousStatus = _paymentStatus;
          _previousStatusMessage = _paymentStatusMessage;
        } else {
          _previousPayment = null;
          _previousCreatedAt = null;
        }
        _payment = null;
        _paymentCreatedAt = null;
        _paymentStatus = 'idle';
        _paymentStatusMessage = '';
        _launchError = null;
      });
    }
  }

  Future<void> _saveCustomAmount() async {
    if (!_validAmount(_amount)) {
      _showMessage('请输入有效的充值金额');
      return;
    }
    final values = <String>{..._customAmounts, _amount}.toList(growable: false);
    await widget.saveCustomAmounts(values);
    if (!mounted) return;
    setState(() {
      _customAmounts = values;
      _savedAmount = _amount;
    });
  }

  Future<void> _deleteCustomAmount(String amount) async {
    final values = _customAmounts
        .where((item) => item != amount)
        .toList(growable: false);
    await widget.saveCustomAmounts(values);
    if (!mounted) return;
    setState(() => _customAmounts = values);
  }

  Future<void> _copyQrValue(String value) async {
    await Clipboard.setData(ClipboardData(text: value));
    if (mounted) setState(() => _copiedQrValue = value);
  }

  /// Hand the generated payment URL to WeChat / Alipay through the system.
  Future<bool> _openPaymentApplication(ElectricityPaymentResult payment) async {
    final candidates = <Uri>[];
    if (payment.provider == 'wechat') {
      final pay = Uri.tryParse(payment.paymentUrl.trim());
      if (pay != null && pay.scheme == 'weixin') candidates.add(pay);
    } else {
      final cashier = Uri.tryParse(payment.paymentUrl.trim());
      if (cashier != null && const {'https', 'http'}.contains(cashier.scheme)) {
        candidates.add(
          Uri.parse(
            'alipays://platformapi/startapp?appId=20000067&url='
            '${Uri.encodeComponent(payment.paymentUrl.trim())}',
          ),
        );
      } else if (cashier != null && cashier.scheme == 'alipays') {
        candidates.add(cashier);
      }
    }
    for (final uri in candidates) {
      try {
        if (await launchUrl(uri, mode: LaunchMode.externalApplication)) {
          return true;
        }
      } catch (_) {
        // A blocked scheme must not stop the remaining candidates.
      }
    }
    return false;
  }

  Future<void> _launchPaymentApp() async {
    final payment = _payment;
    if (!_resumable(payment, _paymentStatus, _paymentCreatedAt)) {
      if (mounted) setState(() => _launchError = '此订单已结束或放置过久，请重新发起充值');
      return;
    }
    final opened = await _openPaymentApplication(payment!);
    _lastApplicationOpened = opened;
    if (!mounted) return;
    setState(() {
      _launchError = opened
          ? null
          : (payment.provider == 'wechat'
                ? '未找到可打开微信支付的应用，请先安装微信'
                : '未找到可打开支付宝支付的应用，请先安装支付宝');
    });
  }

  void _showMessage(String message) {
    showEcjtuFeedback(context, message);
  }

  String _qrValue(ElectricityPaymentResult payment) {
    if (payment.provider == 'wechat' &&
        _paymentQrMode == _PaymentQrMode.official &&
        payment.officialBridgeUrl.isNotEmpty) {
      return payment.officialBridgeUrl;
    }
    return payment.paymentUrl.isNotEmpty
        ? payment.paymentUrl
        : payment.browserUrl;
  }

  Color _statusColor(bool dark) {
    if (_paymentStatus == 'success') {
      return dark ? const Color(0xFF6FD39A) : const Color(0xFF268C61);
    }
    if (_paymentStatus == 'failed') {
      return dark ? const Color(0xFFFF9A9A) : const Color(0xFFB14A4A);
    }
    return EcjtuColors.mutedFrom(
      context,
      dark ? const Color(0xFF9EACC3) : const Color(0xFF667B8E),
    );
  }

  bool _validAmount(String value) =>
      RegExp(r'^\d{1,4}(?:\.\d{1,2})?$').hasMatch(value.trim()) &&
      (double.tryParse(value.trim()) ?? 0) > 0;

  String _errorText(Object error, String fallback) {
    final value = error.toString().replaceFirst('Bad state: ', '');
    return value.isEmpty ? fallback : value;
  }

  _PaymentQrMode _paymentQrMode = _PaymentQrMode.native;
}

enum _PaymentQrMode { native, official }

class _PaymentMethodChoice extends StatelessWidget {
  const _PaymentMethodChoice({
    required this.method,
    required this.selected,
    required this.onPressed,
  });

  final ElectricityPaymentMethod method;
  final bool selected;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    return OutlinedButton(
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
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
        textStyle: EcjtuTheme.buttonTextStyle(
          fontSize: EcjtuMetrics.fontSmallFor(size),
          fontWeight: FontWeight.w600,
        ),
      ),
      child: Text(method.name.isEmpty ? method.code : method.name),
    );
  }
}

class _PaymentModeButton extends StatelessWidget {
  const _PaymentModeButton({
    required this.label,
    required this.selected,
    required this.onPressed,
  });

  final String label;
  final bool selected;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    return OutlinedButton(
      onPressed: onPressed,
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(0, 32),
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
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
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
        textStyle: EcjtuTheme.buttonTextStyle(
          fontSize: EcjtuMetrics.fontCaptionFor(size),
          fontWeight: FontWeight.w600,
        ),
      ),
      child: Text(label),
    );
  }
}

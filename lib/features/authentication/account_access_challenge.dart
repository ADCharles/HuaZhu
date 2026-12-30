import '../../data/campus_data.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../widgets/ecjtu_dialog.dart';
import '../../widgets/ecjtu_text_field.dart';

export '../../data/campus_data.dart' show restrictedAccountIds;

Future<bool> showAccountAccessChallenge(BuildContext context) async =>
    await showEcjtuDialog<bool>(
      context: context,
      builder: (_) => const _AccountAccessChallenge(),
    ) ??
    false;

class _AccountAccessChallenge extends StatefulWidget {
  const _AccountAccessChallenge();
  @override
  State<_AccountAccessChallenge> createState() =>
      _AccountAccessChallengeState();
}

class _AccountAccessChallengeState extends State<_AccountAccessChallenge> {
  final _code = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  void _submit() {
    final value = _code.text.trim();
    if (value == CampusData.verificationCode) {
      Navigator.of(context).pop(true);
    } else {
      setState(() => _error = CampusData.verificationError(value));
    }
  }

  @override
  Widget build(BuildContext context) => EcjtuDialog(
    title: const Text('额外验证码'),
    maxWidth: 420,
    content: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text(
          CampusData.promptCode,
          style: TextStyle(fontSize: 28, fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 16),
        EcjtuTextField(
          controller: _code,
          keyboardType: TextInputType.number,
          textInputAction: TextInputAction.done,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          maxLength: 4,
          decoration: InputDecoration(
            labelText: '验证码',
            errorText: _error,
            counterText: '',
          ),
          onSubmitted: (_) => _submit(),
        ),
      ],
    ),
    actions: [
      EcjtuDialogAction(
        label: '取消',
        onPressed: () => Navigator.of(context).pop(false),
      ),
      EcjtuDialogAction(label: '确认', onPressed: _submit),
    ],
  );
}

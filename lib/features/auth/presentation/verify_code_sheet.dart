import 'dart:async';

import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/theme/brand_colors.dart';
import '../../../core/widgets/aurora.dart';
import '../email_code.dart';

/// "Enter the code we emailed" sheet. Pops with whatever [onVerify] returns
/// (tokens, the new patient, …), or null if closed.
Future<T?> showVerifyCodeSheet<T>({
  required BuildContext context,
  required CodeChallenge challenge,
  required String title,
  required Future<T> Function(String token, String code) onVerify,
  required Future<CodeChallenge> Function(String token) onResend,
}) {
  return showAuroraSheet<T>(
    context: context,
    title: title,
    subtitle: 'We sent a 6-digit code to ${challenge.email}. It expires in 10 minutes.',
    children: [_VerifyCodeForm<T>(challenge: challenge, onVerify: onVerify, onResend: onResend)],
  );
}

class _VerifyCodeForm<T> extends StatefulWidget {
  const _VerifyCodeForm({required this.challenge, required this.onVerify, required this.onResend});

  final CodeChallenge challenge;
  final Future<T> Function(String token, String code) onVerify;
  final Future<CodeChallenge> Function(String token) onResend;

  @override
  State<_VerifyCodeForm<T>> createState() => _VerifyCodeFormState<T>();
}

class _VerifyCodeFormState<T> extends State<_VerifyCodeForm<T>> {
  final TextEditingController _controller = TextEditingController();
  late String _token = widget.challenge.token;
  bool _busy = false;
  bool _resending = false;
  String? _error;
  String? _info;
  int _wait = 0;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _startCountdown(widget.challenge.resendAfterSeconds);
  }

  @override
  void dispose() {
    _timer?.cancel();
    _controller.dispose();
    super.dispose();
  }

  void _startCountdown(int seconds) {
    _timer?.cancel();
    setState(() => _wait = seconds);
    _timer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) return t.cancel();
      setState(() => _wait--);
      if (_wait <= 0) t.cancel();
    });
  }

  Future<void> _verify() async {
    final code = _controller.text.replaceAll(RegExp(r'\D'), '');
    if (code.length != 6) {
      setState(() => _error = 'Enter all 6 digits');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
      _info = null;
    });
    try {
      final result = await widget.onVerify(_token, code);
      if (mounted) Navigator.of(context).pop(result);
    } catch (e) {
      if (mounted) setState(() => _error = e.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _resend() async {
    setState(() {
      _resending = true;
      _error = null;
    });
    try {
      final next = await widget.onResend(_token);
      if (!mounted) return;
      _token = next.token;
      _controller.clear();
      setState(() => _info = 'A new code is on its way to ${next.email}.');
      _startCountdown(next.resendAfterSeconds);
    } catch (e) {
      if (mounted) setState(() => _error = e.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _resending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AuroraTextField(
          controller: _controller,
          hint: '000000',
          keyboardType: TextInputType.number,
          maxLength: 6,
          autofocus: true,
          textAlign: TextAlign.center,
          enabled: !_busy,
          style: AppText.heading(28, weight: FontWeight.w700).copyWith(letterSpacing: 8),
          onChanged: (v) {
            if (v.replaceAll(RegExp(r'\D'), '').length == 6 && !_busy) _verify();
          },
          onSubmitted: (_) => _verify(),
        ),
        if (_error != null) ...[
          const SizedBox(height: 10),
          ErrorBanner(message: _error!, margin: EdgeInsets.zero),
        ],
        if (_info != null) ...[
          const SizedBox(height: 10),
          Text(_info!, textAlign: TextAlign.center, style: AppText.text(13, weight: FontWeight.w600, color: BrandColors.success)),
        ],
        const SizedBox(height: 16),
        PrimaryButton(
          label: 'Verify',
          icon: Icons.verified_rounded,
          loading: _busy,
          loadingLabel: 'Checking…',
          onPressed: _verify,
        ),
        const SizedBox(height: 8),
        TextButton(
          onPressed: _wait > 0 || _resending || _busy ? null : _resend,
          child: Text(
            _resending ? 'Sending…' : _wait > 0 ? 'Send a new code in ${_wait}s' : 'Send a new code',
            style: AppText.text(14, weight: FontWeight.w700, color: _wait > 0 ? BrandColors.hint : BrandColors.blue),
          ),
        ),
      ],
    );
  }
}

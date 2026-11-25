import 'dart:async';

import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/theme/brand_colors.dart';
import '../../../core/widgets/aurora.dart';
import '../auth_service.dart';
import '../email_code.dart';

/// Forgot password: ask for the email, then the emailed code plus a new password.
/// Returns the signed-in session, or null if the user closed a sheet.
Future<AuthTokens?> showResetPasswordFlow({
  required BuildContext context,
  required AuthService authService,
  String initialEmail = '',
}) async {
  final challenge = await showAuroraSheet<CodeChallenge>(
    context: context,
    title: 'Forgot password?',
    subtitle: "Enter your account email and we'll send you a 6-digit code.",
    children: [_EmailForm(authService: authService, initialEmail: initialEmail)],
  );
  if (challenge == null || !context.mounted) return null;

  return showAuroraSheet<AuthTokens>(
    context: context,
    title: 'Set a new password',
    subtitle: 'We sent a 6-digit code to ${challenge.email}. It expires in 10 minutes.',
    children: [_NewPasswordForm(authService: authService, challenge: challenge)],
  );
}

String _message(Object error) => error.toString().replaceFirst('Exception: ', '');

/// Step 1. Pops with the [CodeChallenge] once the code is sent.
class _EmailForm extends StatefulWidget {
  const _EmailForm({required this.authService, required this.initialEmail});

  final AuthService authService;
  final String initialEmail;

  @override
  State<_EmailForm> createState() => _EmailFormState();
}

class _EmailFormState extends State<_EmailForm> {
  late final TextEditingController _controller = TextEditingController(text: widget.initialEmail);
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final email = _controller.text.trim();
    if (email.isEmpty || !email.contains('@')) {
      setState(() => _error = 'Enter a valid email');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final challenge = await widget.authService.forgotPassword(email);
      if (mounted) Navigator.of(context).pop(challenge);
    } catch (e) {
      if (mounted) setState(() => _error = _message(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AuroraTextField(
          controller: _controller,
          hint: 'you@example.com',
          icon: Icons.mail_outline_rounded,
          keyboardType: TextInputType.emailAddress,
          autofocus: widget.initialEmail.isEmpty,
          enabled: !_busy,
          onSubmitted: (_) => _send(),
        ),
        if (_error != null) ...[
          const SizedBox(height: 10),
          ErrorBanner(message: _error!, margin: EdgeInsets.zero),
        ],
        const SizedBox(height: 16),
        PrimaryButton(
          label: 'Send code',
          icon: Icons.send_rounded,
          loading: _busy,
          loadingLabel: 'Sending…',
          onPressed: _send,
        ),
      ],
    );
  }
}

/// Step 2. Pops with the new session once the password is changed.
class _NewPasswordForm extends StatefulWidget {
  const _NewPasswordForm({required this.authService, required this.challenge});

  final AuthService authService;
  final CodeChallenge challenge;

  @override
  State<_NewPasswordForm> createState() => _NewPasswordFormState();
}

class _NewPasswordFormState extends State<_NewPasswordForm> {
  final TextEditingController _codeController = TextEditingController();
  final TextEditingController _passController = TextEditingController();
  final TextEditingController _confirmController = TextEditingController();
  late String _token = widget.challenge.token;
  bool _busy = false;
  bool _resending = false;
  bool _obscure = true;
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
    _codeController.dispose();
    _passController.dispose();
    _confirmController.dispose();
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

  Future<void> _reset() async {
    final code = _codeController.text.replaceAll(RegExp(r'\D'), '');
    final password = _passController.text;
    String? problem;
    if (code.length != 6) {
      problem = 'Enter all 6 digits of the code';
    } else if (password.length < 6) {
      problem = 'Use at least 6 characters for the new password';
    } else if (password != _confirmController.text) {
      problem = "The two passwords don't match";
    }
    if (problem != null) {
      setState(() => _error = problem);
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
      _info = null;
    });
    try {
      final tokens = await widget.authService.resetPassword(
        verificationToken: _token,
        code: code,
        newPassword: password,
      );
      if (mounted) Navigator.of(context).pop(tokens);
    } catch (e) {
      if (mounted) setState(() => _error = _message(e));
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
      final next = await widget.authService.resendCode(_token);
      if (!mounted) return;
      _token = next.token;
      _codeController.clear();
      setState(() => _info = 'A new code is on its way to ${next.email}.');
      _startCountdown(next.resendAfterSeconds);
    } catch (e) {
      if (mounted) setState(() => _error = _message(e));
    } finally {
      if (mounted) setState(() => _resending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final eye = IconButton(
      icon: Icon(
        _obscure ? Icons.visibility_outlined : Icons.visibility_off_outlined,
        size: 19,
        color: BrandColors.hint,
      ),
      onPressed: () => setState(() => _obscure = !_obscure),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AuroraTextField(
          controller: _codeController,
          hint: '000000',
          keyboardType: TextInputType.number,
          maxLength: 6,
          autofocus: true,
          textAlign: TextAlign.center,
          enabled: !_busy,
          style: AppText.heading(28, weight: FontWeight.w700).copyWith(letterSpacing: 8),
        ),
        const SizedBox(height: 12),
        AuroraTextField(
          controller: _passController,
          hint: 'New password',
          icon: Icons.lock_outline_rounded,
          obscure: _obscure,
          enabled: !_busy,
          suffix: eye,
        ),
        const SizedBox(height: 12),
        AuroraTextField(
          controller: _confirmController,
          hint: 'Confirm new password',
          icon: Icons.lock_outline_rounded,
          obscure: _obscure,
          enabled: !_busy,
          onSubmitted: (_) => _reset(),
        ),
        Padding(
          padding: const EdgeInsets.only(top: 8, left: 4),
          child: Text('Use at least 6 characters', style: AppText.muted(12.5)),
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
          label: 'Reset password',
          icon: Icons.lock_reset_rounded,
          loading: _busy,
          loadingLabel: 'Saving…',
          onPressed: _reset,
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

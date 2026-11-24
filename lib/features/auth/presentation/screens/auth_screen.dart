import 'package:flutter/material.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/theme/brand_colors.dart';
import '../../../../core/widgets/aurora.dart';
import '../../auth_service.dart';
import '../../email_code.dart';
import '../reset_password_sheet.dart';
import '../verify_code_sheet.dart';

enum AuthMode { login, signup }

class AuthScreen extends StatefulWidget {
  const AuthScreen({
    super.key,
    required this.authService,
    required this.onLoggedIn,
  });

  final AuthService authService;
  final Future<void> Function(AuthTokens tokens, bool rememberMe) onLoggedIn;

  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> {
  final _formKey         = GlobalKey<FormState>();
  final _nameController  = TextEditingController();
  final _emailController = TextEditingController();
  final _passController  = TextEditingController();

  AuthMode _mode      = AuthMode.login;
  bool     _isLoading = false;
  bool     _obscure   = true;
  bool     _rememberMe = true;
  String?  _errorMsg;

  @override
  void dispose() {
    _nameController.dispose();
    _emailController.dispose();
    _passController.dispose();
    super.dispose();
  }

  bool get _isSignup => _mode == AuthMode.signup;

  void _toggleMode() {
    if (_isLoading) return;
    setState(() {
      _mode     = _isSignup ? AuthMode.login : AuthMode.signup;
      _errorMsg = null;
    });
  }

  /// Emailed code + new password; signs in once the password is changed.
  Future<void> _onForgotPassword() async {
    final messenger = ScaffoldMessenger.of(context);
    final tokens = await showResetPasswordFlow(
      context: context,
      authService: widget.authService,
      initialEmail: _emailController.text.trim(),
    );
    if (tokens == null) return;
    messenger.showSnackBar(const SnackBar(content: Text("Password changed. You're signed in.")));
    await widget.onLoggedIn(tokens, _rememberMe);
  }

  Future<void> _submit() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    setState(() { _isLoading = true; _errorMsg = null; });

    try {
      final email    = _emailController.text.trim();
      final password = _passController.text;

      if (_isSignup) {
        final challenge = await widget.authService.register(
          name: _nameController.text.trim(),
          email: email,
          password: password,
        );
        if (challenge != null) {
          await _verifyEmailCode(challenge, 'Confirm your email');
          return;
        }
      }

      final result = await widget.authService.login(
        email: email,
        password: password,
      );
      if (result.challenge != null) {
        await _verifyEmailCode(result.challenge!, 'Check your email');
        return;
      }

      await widget.onLoggedIn(result.tokens!, _rememberMe);
    } catch (e) {
      setState(() => _errorMsg = e.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  /// Sign up / login step 2: the code the server emailed. Signs in once it's right.
  Future<void> _verifyEmailCode(CodeChallenge challenge, String title) async {
    final tokens = await showVerifyCodeSheet<AuthTokens>(
      context: context,
      challenge: challenge,
      title: title,
      onVerify: (token, code) => widget.authService.verifyCode(verificationToken: token, code: code),
      onResend: widget.authService.resendCode,
    );
    if (tokens != null) await widget.onLoggedIn(tokens, _rememberMe);
  }

  Future<void> _joinWithCode() async {
    final tokens = await showAuroraSheet<AuthTokens>(
      context: context,
      title: 'Join with a code',
      subtitle: 'Type the 6-digit code your caretaker gave you.',
      children: [_JoinCodeForm(authService: widget.authService)],
    );
    if (tokens != null) await widget.onLoggedIn(tokens, true);
  }

  @override
  Widget build(BuildContext context) {
    return AuroraPage(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 440),
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(24, 12, 24, 28),
            child: Form(
              key: _formKey,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Center(child: _OrbitLogo()),
                  const SizedBox(height: 6),
                  Text(
                    _isSignup ? 'Create your memory' : 'Welcome back',
                    textAlign: TextAlign.center,
                    style: AppText.heading(30),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    _isSignup
                        ? 'Save thoughts by text or voice. Ask anytime.'
                        : 'Sign in to your memory assistant.',
                    textAlign: TextAlign.center,
                    style: AppText.muted(14.5),
                  ),
                  const SizedBox(height: 22),

                  _ModeTabs(isSignup: _isSignup, onChanged: (signup) {
                    if (signup != _isSignup) _toggleMode();
                  }),
                  const SizedBox(height: 18),

                  // ── Error ────────────────────────────────────────────
                  if (_errorMsg != null) ...[
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: BrandColors.dangerSoft,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: BrandColors.danger.withValues(alpha: 0.5)),
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Icon(Icons.error_outline_rounded, size: 19, color: BrandColors.danger),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  _isSignup ? "Couldn't create your account" : "Couldn't sign you in",
                                  style: AppText.text(13.5, weight: FontWeight.w700, color: BrandColors.danger),
                                ),
                                const SizedBox(height: 2),
                                Text(_errorMsg!, style: AppText.text(13, color: BrandColors.navy)),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),
                  ],

                  // ── Fields ───────────────────────────────────────────
                  AnimatedSize(
                    duration: const Duration(milliseconds: 220),
                    curve: Curves.easeInOut,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (_isSignup) ...[
                          _buildField(
                            controller: _nameController,
                            hint: 'Your full name',
                            icon: Icons.person_outline_rounded,
                            action: TextInputAction.next,
                            validator: (v) {
                              if (!_isSignup) return null;
                              if (v == null || v.trim().isEmpty) return 'Name is required';
                              return null;
                            },
                          ),
                          const SizedBox(height: 12),
                        ],
                        _buildField(
                          controller: _emailController,
                          hint: 'you@example.com',
                          icon: Icons.mail_outline_rounded,
                          type: TextInputType.emailAddress,
                          action: TextInputAction.next,
                          validator: (v) {
                            final val = v?.trim() ?? '';
                            if (val.isEmpty) return 'Email is required';
                            if (!val.contains('@')) return 'Enter a valid email';
                            return null;
                          },
                        ),
                        const SizedBox(height: 12),
                        _buildField(
                          controller: _passController,
                          hint: 'Password',
                          icon: Icons.lock_outline_rounded,
                          obscure: _obscure,
                          action: TextInputAction.done,
                          onSubmitted: (_) => _submit(),
                          suffix: IconButton(
                            icon: Icon(
                              _obscure ? Icons.visibility_outlined : Icons.visibility_off_outlined,
                              size: 19,
                              color: BrandColors.hint,
                            ),
                            onPressed: () => setState(() => _obscure = !_obscure),
                          ),
                          validator: (v) {
                            if (v == null || v.isEmpty) return 'Password is required';
                            if (_isSignup && v.length < 6) return 'Use at least 6 characters';
                            return null;
                          },
                        ),
                        if (_isSignup)
                          Padding(
                            padding: const EdgeInsets.only(top: 8, left: 4),
                            child: Text('Use at least 6 characters', style: AppText.muted(12.5)),
                          ),
                      ],
                    ),
                  ),

                  // ── Remember me / forgot ─────────────────────────────
                  if (!_isSignup)
                    Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: Row(
                        children: [
                          SizedBox(
                            width: 28,
                            child: Checkbox(
                              value: _rememberMe,
                              onChanged: _isLoading ? null : (value) => setState(() => _rememberMe = value ?? false),
                            ),
                          ),
                          const SizedBox(width: 6),
                          Text('Remember me', style: AppText.muted(13.5)),
                          const Spacer(),
                          TextButton(
                            onPressed: _isLoading ? null : _onForgotPassword,
                            child: Text('Forgot password?', style: AppText.text(13.5, weight: FontWeight.w700, color: BrandColors.blue)),
                          ),
                        ],
                      ),
                    ),

                  const SizedBox(height: 18),
                  PrimaryButton(
                    label: _isSignup ? 'Create account' : 'Sign In',
                    icon: Icons.arrow_forward_rounded,
                    loading: _isLoading,
                    loadingLabel: _isSignup ? 'Creating account…' : 'Signing in…',
                    onPressed: _submit,
                  ),
                  const SizedBox(height: 22),

                  // ── Toggle login / register ──────────────────────────
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        _isSignup ? 'Already have an account? ' : "Don't have an account? ",
                        style: AppText.muted(14),
                      ),
                      GestureDetector(
                        onTap: _toggleMode,
                        child: Text(
                          _isSignup ? 'Sign In' : 'Register',
                          style: AppText.text(14, weight: FontWeight.w700, color: BrandColors.blue),
                        ),
                      ),
                    ],
                  ),
                  if (!_isSignup) ...[
                    const SizedBox(height: 18),
                    // for patients whose caretaker made their account (no email or password)
                    GhostButton(
                      label: 'Join with a code',
                      icon: Icons.pin_outlined,
                      onPressed: _isLoading ? null : _joinWithCode,
                    ),
                    const SizedBox(height: 6),
                    Text('Got a 6-digit code from your caretaker? Use it here.',
                        textAlign: TextAlign.center, style: AppText.muted(12.5)),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildField({
    required TextEditingController controller,
    required String hint,
    required IconData icon,
    TextInputType type = TextInputType.text,
    TextInputAction action = TextInputAction.next,
    bool obscure = false,
    Widget? suffix,
    void Function(String)? onSubmitted,
    String? Function(String?)? validator,
  }) {
    OutlineInputBorder border(Color color, [double width = 1.2]) => OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: color, width: width),
        );

    return TextFormField(
      controller: controller,
      enabled: !_isLoading,
      keyboardType: type,
      textInputAction: action,
      obscureText: obscure,
      onFieldSubmitted: onSubmitted,
      style: AppText.text(15, weight: FontWeight.w500),
      decoration: InputDecoration(
        hintText: hint,
        hintStyle: AppText.text(15, color: BrandColors.hint),
        prefixIcon: Icon(icon, size: 20, color: BrandColors.hint),
        suffixIcon: suffix,
        filled: true,
        fillColor: BrandColors.surface,
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 17),
        border: border(BrandColors.grey),
        enabledBorder: border(BrandColors.grey),
        disabledBorder: border(BrandColors.grey),
        focusedBorder: border(BrandColors.blue, 1.6),
        errorBorder: border(BrandColors.danger),
        focusedErrorBorder: border(BrandColors.danger, 1.6),
        errorStyle: AppText.text(12.5, color: BrandColors.danger),
      ),
      validator: validator,
    );
  }
}

/// Body of the "Join with a code" sheet. Pops with the new session.
class _JoinCodeForm extends StatefulWidget {
  const _JoinCodeForm({required this.authService});

  final AuthService authService;

  @override
  State<_JoinCodeForm> createState() => _JoinCodeFormState();
}

class _JoinCodeFormState extends State<_JoinCodeForm> {
  final TextEditingController _controller = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _join() async {
    final code = _controller.text.replaceAll(RegExp(r'\D'), '');
    if (code.length != 6) {
      setState(() => _error = 'Enter all 6 digits');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final tokens = await widget.authService.joinWithCode(code);
      if (mounted) Navigator.of(context).pop(tokens);
    } catch (e) {
      if (mounted) setState(() => _error = e.toString().replaceFirst('Exception: ', ''));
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
          hint: '000 000',
          keyboardType: TextInputType.number,
          maxLength: 7,
          autofocus: true,
          textAlign: TextAlign.center,
          enabled: !_busy,
          style: AppText.heading(28, weight: FontWeight.w700).copyWith(letterSpacing: 6),
          onSubmitted: (_) => _join(),
        ),
        if (_error != null) ...[
          const SizedBox(height: 10),
          ErrorBanner(message: _error!, margin: EdgeInsets.zero),
        ],
        const SizedBox(height: 16),
        PrimaryButton(label: 'Join', icon: Icons.arrow_forward_rounded, loading: _busy, loadingLabel: 'Joining…', onPressed: _join),
      ],
    );
  }
}

/// "Sign In | Register" segmented tabs.
class _ModeTabs extends StatelessWidget {
  const _ModeTabs({required this.isSignup, required this.onChanged});

  final bool isSignup;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    Widget tab(String label, bool selected, bool value) => Expanded(
          child: GestureDetector(
            onTap: () => onChanged(value),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              padding: const EdgeInsets.symmetric(vertical: 11),
              decoration: BoxDecoration(
                color: selected ? BrandColors.surface : BrandColors.transparent,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: selected ? BrandColors.chatInputBorder : BrandColors.transparent),
                boxShadow: selected ? const [BoxShadow(color: BrandColors.shadow, blurRadius: 8, offset: Offset(0, 2))] : null,
              ),
              child: Text(
                label,
                textAlign: TextAlign.center,
                style: AppText.heading(14, weight: FontWeight.w700, color: selected ? BrandColors.navy : BrandColors.textMuted),
              ),
            ),
          ),
        );

    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: BrandColors.fill,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: BrandColors.grey),
      ),
      child: Row(children: [tab('Sign In', !isSignup, false), tab('Register', isSignup, true)]),
    );
  }
}

/// Logo inside two orbit rings with small coloured dots.
class _OrbitLogo extends StatelessWidget {
  const _OrbitLogo();

  @override
  Widget build(BuildContext context) {
    Widget ring(double inset, Color color) => Positioned.fill(
          left: inset,
          top: inset,
          right: inset,
          bottom: inset,
          child: Container(
            decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: color)),
          ),
        );
    Widget dot(double size, Color color) => Container(
          width: size,
          height: size,
          decoration: BoxDecoration(
            color: color,
            shape: BoxShape.circle,
            boxShadow: [BoxShadow(color: color.withValues(alpha: 0.5), blurRadius: 10)],
          ),
        );

    return SizedBox(
      width: 176,
      height: 176,
      child: Stack(
        children: [
          ring(0, BrandColors.chatInputBorder),
          ring(26, BrandColors.grey),
          Center(
            child: Container(
              width: 78,
              height: 78,
              decoration: BoxDecoration(
                color: BrandColors.surface,
                shape: BoxShape.circle,
                border: Border.all(color: BrandColors.chatInputBorder),
                boxShadow: const [BoxShadow(color: BrandColors.glow, blurRadius: 40)],
              ),
              padding: const EdgeInsets.all(15),
              child: Image.asset('assets/images/logo.png', filterQuality: FilterQuality.high),
            ),
          ),
          Positioned(left: 82, top: -1, child: dot(12, BrandColors.blue)),
          Positioned(right: 6, bottom: 44, child: dot(11, BrandColors.catStudy)),
          Positioned(left: 22, bottom: 28, child: dot(8, BrandColors.cyan)),
        ],
      ),
    );
  }
}

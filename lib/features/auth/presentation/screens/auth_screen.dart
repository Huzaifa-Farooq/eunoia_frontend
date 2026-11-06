import 'package:flutter/material.dart';

import '../../../../core/theme/brand_colors.dart';
import '../../auth_service.dart';

enum AuthMode { login, signup }

// ── Brand colours ─────────────────────────────────────────────────────────────
const _kNavy = BrandColors.navy;
const _kBlue = BrandColors.blue;
const _kGrey = BrandColors.grey;
const _kHint = BrandColors.hint;
const _kFill = BrandColors.fill;
const _kError = BrandColors.error;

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

  void _onForgotPassword() {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Forgot password flow is not implemented yet.')),
    );
  }

  Future<void> _submit() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    setState(() { _isLoading = true; _errorMsg = null; });

    try {
      final email    = _emailController.text.trim();
      final password = _passController.text;

      if (_isSignup) {
        await widget.authService.register(
          name: _nameController.text.trim(),
          email: email,
          password: password,
        );
      }

      final tokens = await widget.authService.login(
        email: email,
        password: password,
      );

      await widget.onLoggedIn(tokens, _rememberMe);
    } catch (e) {
      setState(() => _errorMsg = e.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 430),
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 32),
              child: Form(
                key: _formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // ── Logo ───────────────────────────────────────────
                    _EunoiaLogo(),
                    const SizedBox(height: 36),

                    // ── Fields ─────────────────────────────────────────
                    AnimatedSize(
                      duration: const Duration(milliseconds: 220),
                      curve: Curves.easeInOut,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (_isSignup) ...[
                            _FieldLabel('Name'),
                            const SizedBox(height: 6),
                            _buildField(
                              controller: _nameController,
                              hint: 'Your full name',
                              action: TextInputAction.next,
                              validator: (v) {
                                if (!_isSignup) return null;
                                if (v == null || v.trim().isEmpty) return 'Name is required';
                                return null;
                              },
                            ),
                            const SizedBox(height: 18),
                          ],
                          _FieldLabel('Email'),
                          const SizedBox(height: 6),
                          _buildField(
                            controller: _emailController,
                            hint: 'you@example.com',
                            type: TextInputType.emailAddress,
                            action: TextInputAction.next,
                            validator: (v) {
                              final val = v?.trim() ?? '';
                              if (val.isEmpty)        return 'Email is required';
                              if (!val.contains('@')) return 'Enter a valid email';
                              return null;
                            },
                          ),
                          const SizedBox(height: 18),
                          _FieldLabel('Password'),
                          const SizedBox(height: 6),
                          _buildField(
                            controller: _passController,
                            hint: '••••••••',
                            obscure: _obscure,
                            action: TextInputAction.done,
                            onSubmitted: (_) => _submit(),
                            suffix: IconButton(
                              icon: Icon(
                                _obscure
                                    ? Icons.visibility_outlined
                                    : Icons.visibility_off_outlined,
                                size: 18,
                                color: _kHint,
                              ),
                              onPressed: () => setState(() => _obscure = !_obscure),
                            ),
                            validator: (v) {
                              if (v == null || v.isEmpty)     return 'Password is required';
                              if (_isSignup && v.length < 6)  return 'Use at least 6 characters';
                              return null;
                            },
                          ),
                        ],
                      ),
                    ),

                    // ── Error banner ───────────────────────────────────
                    if (_errorMsg != null) ...[
                      const SizedBox(height: 10),
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.symmetric(
                            horizontal: 12, vertical: 9),
                        decoration: BoxDecoration(
                          color: const Color(0xFFFFE8E8),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          _errorMsg!,
                          style: const TextStyle(color: _kError, fontSize: 13),
                        ),
                      ),
                    ],

                    if (!_isSignup) ...[
                      const SizedBox(height: 8),
                      CheckboxListTile(
                        contentPadding: EdgeInsets.zero,
                        controlAffinity: ListTileControlAffinity.leading,
                        dense: true,
                        title: const Text(
                          'Remember me',
                          style: TextStyle(
                            fontSize: 13,
                            color: _kNavy,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                        value: _rememberMe,
                        onChanged: _isLoading
                            ? null
                            : (value) => setState(() => _rememberMe = value ?? false),
                      ),
                    ],

                    const SizedBox(height: 22),

                    // ── Primary button ─────────────────────────────────
                    SizedBox(
                      width: double.infinity,
                      height: 50,
                      child: ElevatedButton(
                        onPressed: _isLoading ? null : _submit,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: _kNavy,
                          foregroundColor: Colors.white,
                          disabledBackgroundColor: _kNavy.withOpacity(0.55),
                          elevation: 0,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                        ),
                        child: _isLoading
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Colors.white,
                                ),
                              )
                            : Text(
                                _isSignup ? 'Register' : 'Sign In',
                                style: const TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w600,
                                  letterSpacing: 0.2,
                                ),
                              ),
                      ),
                    ),

                    // ── Forgot password ────────────────────────────────
                    if (!_isSignup) ...[
                      const SizedBox(height: 16),
                      GestureDetector(
                        onTap: _onForgotPassword,
                        child: const Text(
                          'Forgot password?',
                          style: TextStyle(
                            fontSize: 13,
                            color: _kNavy,
                            decoration: TextDecoration.underline,
                            decorationColor: _kNavy,
                          ),
                        ),
                      ),
                    ],

                    const SizedBox(height: 32),

                    // ── Toggle login / register ────────────────────────
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(
                          _isSignup
                              ? 'Already have an account?  '
                              : "Don't have an account?  ",
                          style: const TextStyle(
                            fontSize: 13,
                            color: _kHint,
                          ),
                        ),
                        GestureDetector(
                          onTap: _toggleMode,
                          child: Text(
                            _isSignup ? 'Sign In' : 'Register',
                            style: const TextStyle(
                              fontSize: 13,
                              color: _kBlue,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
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
    TextInputType type = TextInputType.text,
    TextInputAction action = TextInputAction.next,
    bool obscure = false,
    Widget? suffix,
    void Function(String)? onSubmitted,
    String? Function(String?)? validator,
  }) {
    return TextFormField(
      controller: controller,
      enabled: !_isLoading,
      keyboardType: type,
      textInputAction: action,
      obscureText: obscure,
      onFieldSubmitted: onSubmitted,
      style: const TextStyle(fontSize: 14, color: _kNavy),
      decoration: InputDecoration(
        hintText: hint,
        hintStyle: const TextStyle(color: _kHint, fontSize: 14),
        suffixIcon: suffix,
        filled: true,
        fillColor: _kFill,
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: const BorderSide(color: _kGrey),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: const BorderSide(color: _kGrey),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: const BorderSide(color: _kBlue, width: 1.5),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: const BorderSide(color: _kError),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: const BorderSide(color: _kError, width: 1.5),
        ),
      ),
      validator: validator,
    );
  }
}

class _FieldLabel extends StatelessWidget {
  const _FieldLabel(this.text);
  final String text;

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: const TextStyle(
        fontSize: 13,
        fontWeight: FontWeight.w500,
        color: _kNavy,
        letterSpacing: 0.1,
      ),
    );
  }
}

class _EunoiaLogo extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Image.asset(
          'assets/images/logo.png',
          width: 48,
          height: 48,
          filterQuality: FilterQuality.high,
        ),
        const SizedBox(width: 10),
        const Text(
          'Eunoia',
          style: TextStyle(
            fontSize: 28,
            fontWeight: FontWeight.w700,
            color: _kNavy,
            letterSpacing: -0.4,
          ),
        ),
      ],
    );
  }
}
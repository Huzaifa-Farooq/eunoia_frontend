import 'package:flutter/material.dart';
import '../../../auth/presentation/verify_code_sheet.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/theme/brand_colors.dart';
import '../../../../core/widgets/aurora.dart';
import '../../../auth/auth_service.dart';
import '../../care_service.dart';

const _relationships = ['Son / Daughter', 'Spouse', 'Nurse', 'Other'];

enum _Way { link, create }

/// Two ways to add someone you look after. Pops with the new [CareLink].
class AddPatientScreen extends StatefulWidget {
  const AddPatientScreen({super.key, required this.tokens});

  final AuthTokens tokens;

  @override
  State<AddPatientScreen> createState() => _AddPatientScreenState();
}

class _AddPatientScreenState extends State<AddPatientScreen> {
  final CareService _careService = CareService();
  final TextEditingController _codeController = TextEditingController();
  final TextEditingController _nameController = TextEditingController();
  final TextEditingController _emailController = TextEditingController();
  final TextEditingController _passwordController = TextEditingController();
  bool _obscure = true;

  _Way _way = _Way.link;
  String _relationship = _relationships.first;
  bool _busy = false;
  String? _error;

  // after creating an account: show its sign-in code
  CareLink? _created;
  LinkCode? _joinCode;
  String? _createdEmail;

  @override
  void dispose() {
    _codeController.dispose();
    _nameController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    setState(() => _error = null);
    final token = widget.tokens.accessToken;

    if (_way == _Way.link) {
      final code = _codeController.text.replaceAll(RegExp(r'\D'), '');
      if (code.length != 6) {
        setState(() => _error = 'Enter all 6 digits of the code from their phone');
        return;
      }
      setState(() => _busy = true);
      try {
        final link = await _careService.linkWithCode(accessToken: token, code: code, relationshipType: _relationship);
        if (mounted) Navigator.of(context).pop(link);
      } catch (e) {
        if (mounted) setState(() => _error = e.toString().replaceFirst('Exception: ', ''));
      } finally {
        if (mounted) setState(() => _busy = false);
      }
      return;
    }

    final name = _nameController.text.trim();
    final email = _emailController.text.trim().toLowerCase();
    final password = _passwordController.text;
    final error = name.isEmpty
        ? 'Enter their name'
        : email.isEmpty
            ? 'Enter an email for their account'
            : !RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(email)
                ? 'Enter a valid email'
                : password.length < 6
                    ? 'Use at least 6 characters for the password'
                    : null;
    if (error != null) {
      setState(() => _error = error);
      return;
    }
    setState(() => _busy = true);
    try {
      final result = await _careService.createPatient(
        accessToken: token,
        name: name,
        email: email,
        password: password,
        relationshipType: _relationship,
      );
      if (!mounted) return;
      var created = result.challenge == null ? (result.link!, result.joinCode!) : null;
      if (result.challenge != null) {
        // A code went to the patient's email; the account is made once it's entered.
        created = await showVerifyCodeSheet<(CareLink, LinkCode)>(
          context: context,
          challenge: result.challenge!,
          title: "Confirm $name's email",
          onVerify: (verificationToken, code) => _careService.verifyPatient(
            accessToken: token,
            verificationToken: verificationToken,
            code: code,
          ),
          onResend: AuthService().resendCode,
        );
        if (created == null || !mounted) return;
      }
      final (link, code) = created!;
      FocusScope.of(context).unfocus();
      setState(() {
        _created = link;
        _joinCode = code;
        _createdEmail = email;
      });
    } catch (e) {
      if (mounted) setState(() => _error = e.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AuroraPage(
      child: ListView(
        padding: EdgeInsets.only(bottom: 32 + MediaQuery.viewInsetsOf(context).bottom),
        children: [
          PageHeader(
            title: _created == null ? 'Add patient' : 'Account created',
            titleSize: 22,
            leading: SquareIconButton(
              icon: Icons.arrow_back_rounded,
              tooltip: 'Back',
              onPressed: () => Navigator.of(context).pop(_created),
            ),
          ),
          if (_created != null) _buildCreated() else _buildForm(),
        ],
      ),
    );
  }

  Widget _buildForm() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _WayCard(
            icon: Icons.phonelink_ring_rounded,
            title: 'They already use Eunoia',
            subtitle: 'Type the 6-digit code from their phone (Settings → Share my account)',
            selected: _way == _Way.link,
            onTap: () => setState(() {
              _way = _Way.link;
              _error = null;
            }),
          ),
          const SizedBox(height: 10),
          _WayCard(
            icon: Icons.person_add_alt_1_rounded,
            title: 'Create an account for them',
            subtitle: 'Best for someone with memory loss. You set their email and password.',
            selected: _way == _Way.create,
            onTap: () => setState(() {
              _way = _Way.create;
              _error = null;
            }),
          ),
          const SizedBox(height: 18),
          if (_way == _Way.link)
            AuroraTextField(
              controller: _codeController,
              hint: '000 000',
              keyboardType: TextInputType.number,
              maxLength: 7,
              textAlign: TextAlign.center,
              enabled: !_busy,
              style: AppText.heading(26, weight: FontWeight.w700).copyWith(letterSpacing: 6),
            )
          else ...[
            AuroraTextField(
              controller: _nameController,
              hint: 'Their name, e.g. Fatima Khan',
              icon: Icons.person_outline_rounded,
              enabled: !_busy,
            ),
            const SizedBox(height: 12),
            AuroraTextField(
              controller: _emailController,
              hint: 'Their email, e.g. fatima@example.com',
              icon: Icons.mail_outline_rounded,
              keyboardType: TextInputType.emailAddress,
              enabled: !_busy,
            ),
            const SizedBox(height: 12),
            AuroraTextField(
              controller: _passwordController,
              hint: 'Password for their account',
              icon: Icons.lock_outline_rounded,
              obscure: _obscure,
              enabled: !_busy,
              onSubmitted: (_) => _submit(),
              suffix: IconButton(
                tooltip: _obscure ? 'Show password' : 'Hide password',
                icon: Icon(
                  _obscure ? Icons.visibility_outlined : Icons.visibility_off_outlined,
                  size: 19,
                  color: BrandColors.hint,
                ),
                onPressed: () => setState(() => _obscure = !_obscure),
              ),
            ),
            Padding(
              padding: const EdgeInsets.only(top: 8, left: 4),
              child: Text('Use at least 6 characters. Share it with them so they can sign in.',
                  style: AppText.muted(12.5)),
            ),
          ],
          const SizedBox(height: 16),
          Text('YOU ARE THEIR', style: AppText.eyebrow()),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: _relationships.map((r) {
              final selected = r == _relationship;
              return GestureDetector(
                onTap: () => setState(() => _relationship = r),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 150),
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
                  decoration: BoxDecoration(
                    color: selected ? BrandColors.navy : BrandColors.surface,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: selected ? BrandColors.navy : BrandColors.grey),
                  ),
                  child: Text(r,
                      style: AppText.text(13, weight: FontWeight.w700, color: selected ? BrandColors.onAccent : BrandColors.textMuted)),
                ),
              );
            }).toList(),
          ),
          if (_error != null) ...[
            const SizedBox(height: 14),
            ErrorBanner(message: _error!, margin: EdgeInsets.zero),
          ],
          const SizedBox(height: 18),
          PrimaryButton(
            label: _way == _Way.link ? 'Link account' : 'Create account',
            icon: _way == _Way.link ? Icons.link_rounded : Icons.arrow_forward_rounded,
            loading: _busy,
            loadingLabel: _way == _Way.link ? 'Linking…' : 'Creating…',
            onPressed: _submit,
          ),
        ],
      ),
    );
  }

  Widget _buildCreated() {
    final name = displayLabel(_created!.name);
    final code = _joinCode!;
    final hoursLeft = code.expiresAt.difference(DateTime.now()).inHours.clamp(1, 24);

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AuroraCard(
            radius: 26,
            padding: const EdgeInsets.fromLTRB(20, 22, 20, 20),
            child: Column(
              children: [
                Container(
                  width: 60,
                  height: 60,
                  decoration: BoxDecoration(color: BrandColors.successSoft, borderRadius: BorderRadius.circular(20)),
                  child: const Icon(Icons.check_rounded, size: 30, color: BrandColors.success),
                ),
                const SizedBox(height: 12),
                Text('$name\'s account is ready', textAlign: TextAlign.center, style: AppText.heading(20)),
                const SizedBox(height: 16),
                Text('SIGN-IN CODE FOR THEIR PHONE', style: AppText.eyebrow()),
                const SizedBox(height: 6),
                Text(code.pretty, style: AppText.heading(44, color: BrandColors.blue).copyWith(letterSpacing: 4)),
                const SizedBox(height: 8),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  decoration: BoxDecoration(color: BrandColors.warningSoft, borderRadius: BorderRadius.circular(999)),
                  child: Text('Works for $hoursLeft hours, one time',
                      style: AppText.text(13, weight: FontWeight.w700, color: BrandColors.warning)),
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),
          Text('ON THEIR PHONE', style: AppText.eyebrow()),
          const SizedBox(height: 8),
          const _Step(number: '1', text: 'Install and open Eunoia'),
          if (_createdEmail != null)
            _Step(number: '2', text: 'Sign in with $_createdEmail and the password you set'),
          _Step(
            number: _createdEmail != null ? '3' : '2',
            text: _createdEmail != null
                ? 'Or tap "Join with a code" and type ${code.pretty}'
                : 'On the Sign in screen, tap "Join with a code" and type ${code.pretty}',
          ),
          const SizedBox(height: 18),
          PrimaryButton(
            label: 'Open $name\'s account',
            icon: Icons.arrow_forward_rounded,
            onPressed: () => Navigator.of(context).pop(_created),
          ),
        ],
      ),
    );
  }
}

class _WayCard extends StatelessWidget {
  const _WayCard({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.selected,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: BrandColors.surface,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: selected ? BrandColors.blue : BrandColors.grey, width: selected ? 1.6 : 1.2),
          boxShadow: selected ? const [BoxShadow(color: BrandColors.glow, blurRadius: 16, offset: Offset(0, 6))] : null,
        ),
        child: Row(
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(color: BrandColors.catPersonalSoft, borderRadius: BorderRadius.circular(14)),
              child: Icon(icon, size: 22, color: BrandColors.catPersonal),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: AppText.text(15, weight: FontWeight.w700)),
                  const SizedBox(height: 2),
                  Text(subtitle, style: AppText.muted(12.5)),
                ],
              ),
            ),
            const SizedBox(width: 8),
            AnimatedContainer(
              duration: const Duration(milliseconds: 160),
              width: 22,
              height: 22,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(color: selected ? BrandColors.blue : BrandColors.grey, width: selected ? 6.5 : 2),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Step extends StatelessWidget {
  const _Step({required this.number, required this.text});

  final String number;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        children: [
          Container(
            width: 28,
            height: 28,
            decoration: const BoxDecoration(color: BrandColors.blueSoft, shape: BoxShape.circle),
            alignment: Alignment.center,
            child: Text(number, style: AppText.text(13, weight: FontWeight.w800, color: BrandColors.blue)),
          ),
          const SizedBox(width: 12),
          Expanded(child: Text(text, style: AppText.text(14.5, weight: FontWeight.w500))),
        ],
      ),
    );
  }
}

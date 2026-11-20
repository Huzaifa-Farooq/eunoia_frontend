import 'package:flutter/material.dart';

import '../../../../core/settings/app_preferences.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/theme/brand_colors.dart';
import '../../../../core/widgets/aurora.dart';
import '../../settings_service.dart';

class SettingsSectionTitle extends StatelessWidget {
  const SettingsSectionTitle(this.title, {super.key});

  final String title;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 24, 20, 10),
      child: Text(title.toUpperCase(), style: AppText.eyebrow()),
    );
  }
}

/// White card holding a list of [SettingsTile]s separated by thin lines.
class SettingsGroup extends StatelessWidget {
  const SettingsGroup({super.key, required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: AuroraCard(
        padding: EdgeInsets.zero,
        child: Column(
          children: [
            for (var i = 0; i < children.length; i++) ...[
              if (i > 0) const Divider(height: 1, indent: 64, color: BrandColors.grey),
              children[i],
            ],
          ],
        ),
      ),
    );
  }
}

class SettingsTile extends StatelessWidget {
  const SettingsTile({
    super.key,
    required this.icon,
    required this.iconColor,
    required this.iconBg,
    required this.title,
    this.subtitle,
    this.trailingText,
    this.titleColor = BrandColors.navy,
    this.showChevron = true,
    this.onTap,
    this.trailing,
  });

  final IconData icon;
  final Color iconColor;
  final Color iconBg;
  final String title;
  final String? subtitle;
  final String? trailingText;
  final Color titleColor;
  final bool showChevron;
  final VoidCallback? onTap;

  /// e.g. a Switch; shown instead of the chevron.
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
        child: Row(
          children: [
            Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(color: iconBg, borderRadius: BorderRadius.circular(12)),
              child: Icon(icon, size: 20, color: iconColor),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: AppText.text(15, weight: FontWeight.w700, color: titleColor)),
                  if (subtitle != null) ...[
                    const SizedBox(height: 2),
                    Text(subtitle!, style: AppText.muted(12.5)),
                  ],
                ],
              ),
            ),
            if (trailingText != null) Text(trailingText!, style: AppText.muted(13)),
            if (trailing != null)
              trailing!
            else if (showChevron)
              const Icon(Icons.chevron_right_rounded, color: BrandColors.hint),
          ],
        ),
      ),
    );
  }
}

/// Avatar, name, email and account type at the top of Settings.
class ProfileCard extends StatelessWidget {
  const ProfileCard({super.key, required this.name, required this.email, required this.role, this.onEdit});

  final String name;
  final String email;
  final String role;
  final VoidCallback? onEdit;

  @override
  Widget build(BuildContext context) {
    final (label, color, soft) = switch (role) {
      'caretaker' => ('Caretaker', BrandColors.catPersonal, BrandColors.catPersonalSoft),
      'patient' => ('Cared for', BrandColors.catHealth, BrandColors.catHealthSoft),
      _ => ('Personal account', BrandColors.catWork, BrandColors.catWorkSoft),
    };
    final display = name.trim().isEmpty ? 'Your name' : displayLabel(name.trim());
    final showEmail = email.isNotEmpty && !email.endsWith('@patients.eunoia.local');

    return AuroraCard(
      radius: 24,
      padding: const EdgeInsets.all(16),
      onTap: onEdit,
      child: Row(
        children: [
          Container(
            width: 58,
            height: 58,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(18),
              gradient: const LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [BrandColors.blue, BrandColors.cyan],
              ),
            ),
            alignment: Alignment.center,
            child: Text(display[0].toUpperCase(), style: AppText.heading(24, color: BrandColors.onAccent)),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(display, maxLines: 1, overflow: TextOverflow.ellipsis, style: AppText.heading(18, weight: FontWeight.w700)),
                if (showEmail) ...[
                  const SizedBox(height: 2),
                  Text(email, maxLines: 1, overflow: TextOverflow.ellipsis, style: AppText.muted(13)),
                ],
                const SizedBox(height: 8),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3.5),
                  decoration: BoxDecoration(color: soft, borderRadius: BorderRadius.circular(8)),
                  child: Text(label, style: AppText.text(11.5, weight: FontWeight.w700, color: color)),
                ),
              ],
            ),
          ),
          if (onEdit != null)
            Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(color: BrandColors.chatAgentBubble, borderRadius: BorderRadius.circular(12)),
              child: const Icon(Icons.edit_outlined, size: 18, color: BrandColors.blue),
            ),
        ],
      ),
    );
  }
}

class ProfileCardSkeleton extends StatelessWidget {
  const ProfileCardSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    return const AuroraCard(
      radius: 24,
      padding: EdgeInsets.all(16),
      child: Row(
        children: [
          SkeletonBox(width: 58, height: 58, radius: 18),
          SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SkeletonBox(width: 140, height: 16),
                SizedBox(height: 8),
                SkeletonBox(width: 180, height: 11),
                SizedBox(height: 10),
                SkeletonBox(width: 110, height: 18),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Normal / Large / Extra large, with a live preview.
class TextSizePicker extends StatelessWidget {
  const TextSizePicker({super.key, required this.value, required this.onChanged});

  final TextSizeOption value;
  final ValueChanged<TextSizeOption> onChanged;

  @override
  Widget build(BuildContext context) {
    return AuroraCard(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(color: BrandColors.catStudySoft, borderRadius: BorderRadius.circular(12)),
                child: const Icon(Icons.text_fields_rounded, size: 20, color: BrandColors.catStudy),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Text size', style: AppText.text(15, weight: FontWeight.w700)),
                    const SizedBox(height: 2),
                    Text('Bigger text is easier to read', style: AppText.muted(12.5)),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              for (final option in TextSizeOption.values) ...[
                Expanded(
                  child: GestureDetector(
                    onTap: () => onChanged(option),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 160),
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      decoration: BoxDecoration(
                        color: option == value ? BrandColors.blueSoft : BrandColors.fill,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: option == value ? BrandColors.blue : BrandColors.grey),
                      ),
                      child: Column(
                        children: [
                          // shown at a fixed size so the buttons themselves do not grow
                          MediaQuery.withNoTextScaling(
                            child: Text(
                              'Aa',
                              style: AppText.heading(
                                14 * option.scale + 2,
                                color: option == value ? BrandColors.blue : BrandColors.navy,
                              ),
                            ),
                          ),
                          const SizedBox(height: 2),
                          MediaQuery.withNoTextScaling(
                            child: Text(
                              option.label,
                              style: AppText.text(
                                11.5,
                                weight: FontWeight.w700,
                                color: option == value ? BrandColors.blue : BrandColors.textMuted,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                if (option != TextSizeOption.values.last) const SizedBox(width: 8),
              ],
            ],
          ),
        ],
      ),
    );
  }
}

/// Body of the "Edit name" sheet. Pops with the updated [UserProfile].
class EditNameForm extends StatefulWidget {
  const EditNameForm({super.key, required this.initialName, required this.onSave});

  final String initialName;
  final Future<UserProfile> Function(String name) onSave;

  @override
  State<EditNameForm> createState() => _EditNameFormState();
}

class _EditNameFormState extends State<EditNameForm> {
  late final TextEditingController _controller = TextEditingController(text: widget.initialName);
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final name = _controller.text.trim();
    if (name.isEmpty) {
      setState(() => _error = 'Name is required');
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final profile = await widget.onSave(name);
      if (mounted) Navigator.of(context).pop(profile);
    } catch (e) {
      if (mounted) setState(() => _error = e.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AuroraTextField(
          controller: _controller,
          hint: 'Your name',
          icon: Icons.person_outline_rounded,
          autofocus: true,
          enabled: !_saving,
          onSubmitted: (_) => _save(),
        ),
        if (_error != null) ...[
          const SizedBox(height: 10),
          ErrorBanner(message: _error!, margin: EdgeInsets.zero),
        ],
        const SizedBox(height: 18),
        PrimaryButton(label: 'Save', loading: _saving, loadingLabel: 'Saving…', onPressed: _save),
      ],
    );
  }
}

/// Body of the "Change password" sheet. Pops with `true` when changed.
class ChangePasswordForm extends StatefulWidget {
  const ChangePasswordForm({super.key, required this.onSave});

  final Future<void> Function(String current, String next) onSave;

  @override
  State<ChangePasswordForm> createState() => _ChangePasswordFormState();
}

class _ChangePasswordFormState extends State<ChangePasswordForm> {
  final _current = TextEditingController();
  final _next = TextEditingController();
  final _confirm = TextEditingController();
  bool _obscure = true;
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _current.dispose();
    _next.dispose();
    _confirm.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    String? problem;
    if (_current.text.isEmpty) {
      problem = 'Enter your current password';
    } else if (_next.text.length < 6) {
      problem = 'New password needs at least 6 characters';
    } else if (_next.text != _confirm.text) {
      problem = 'The new passwords do not match';
    }
    if (problem != null) {
      setState(() => _error = problem);
      return;
    }

    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await widget.onSave(_current.text, _next.text);
      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      if (mounted) setState(() => _error = e.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final eye = IconButton(
      icon: Icon(_obscure ? Icons.visibility_outlined : Icons.visibility_off_outlined, size: 19, color: BrandColors.hint),
      onPressed: () => setState(() => _obscure = !_obscure),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AuroraTextField(
          controller: _current,
          hint: 'Current password',
          icon: Icons.lock_outline_rounded,
          obscure: _obscure,
          enabled: !_saving,
          suffix: eye,
        ),
        const SizedBox(height: 10),
        AuroraTextField(
          controller: _next,
          hint: 'New password',
          icon: Icons.key_outlined,
          obscure: _obscure,
          enabled: !_saving,
        ),
        const SizedBox(height: 10),
        AuroraTextField(
          controller: _confirm,
          hint: 'Repeat new password',
          icon: Icons.key_outlined,
          obscure: _obscure,
          enabled: !_saving,
          onSubmitted: (_) => _save(),
        ),
        if (_error != null) ...[
          const SizedBox(height: 10),
          ErrorBanner(message: _error!, margin: EdgeInsets.zero),
        ],
        const SizedBox(height: 18),
        PrimaryButton(label: 'Change password', loading: _saving, loadingLabel: 'Saving…', onPressed: _save),
      ],
    );
  }
}

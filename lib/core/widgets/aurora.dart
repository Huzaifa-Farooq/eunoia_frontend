import 'dart:ui';

import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import '../theme/brand_colors.dart';

/// Space each page leaves at the bottom so content is not hidden by the floating nav bar.
double navClearance(BuildContext context) => 100 + MediaQuery.paddingOf(context).bottom;

/// Soft blue glow drawn behind page headers.
class AuroraGlow extends StatelessWidget {
  const AuroraGlow({super.key, this.height = 320, this.opacity = 0.30});

  final double height;
  final double opacity;

  @override
  Widget build(BuildContext context) {
    Widget blob(double size, Color color) => Container(
          width: size,
          height: size,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: RadialGradient(colors: [color, color.withValues(alpha: 0)]),
          ),
        );

    return IgnorePointer(
      child: SizedBox(
        height: height,
        width: double.infinity,
        child: Opacity(
          opacity: opacity,
          child: ImageFiltered(
            imageFilter: ImageFilter.blur(sigmaX: 30, sigmaY: 30),
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                Positioned(left: -80, top: -150, child: blob(340, BrandColors.haloA)),
                Positioned(right: -90, top: -120, child: blob(300, BrandColors.haloB)),
                Positioned(left: 110, top: -60, child: blob(220, BrandColors.haloC)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Page background with the aurora glow at the top.
class AuroraPage extends StatelessWidget {
  const AuroraPage({super.key, required this.child, this.resizeToAvoidBottomInset = true});

  final Widget child;
  final bool resizeToAvoidBottomInset;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: BrandColors.chatBackground,
      resizeToAvoidBottomInset: resizeToAvoidBottomInset,
      body: Stack(
        children: [
          const Positioned(top: 0, left: 0, right: 0, child: AuroraGlow()),
          SafeArea(bottom: false, child: child),
        ],
      ),
    );
  }
}

/// Header used on the main tabs: small label, big title, square action buttons.
class PageHeader extends StatelessWidget {
  const PageHeader({
    super.key,
    required this.title,
    this.eyebrow,
    this.subtitle,
    this.leading,
    this.actions = const [],
    this.titleSize = 26,
    this.updating = false,
  });

  /// Saved data is on screen while the latest is being fetched: a thin moving line shows
  /// under the header (inside its bottom spacing, so nothing on the page shifts).
  final bool updating;
  final String title;
  final String? eyebrow;
  final Widget? subtitle;
  final Widget? leading;
  final List<Widget> actions;
  final double titleSize;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 10, 20, 0),
          child: Row(
            children: [
              if (leading != null) ...[leading!, const SizedBox(width: 12)],
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (eyebrow != null) ...[
                      Text(eyebrow!, style: AppText.eyebrow()),
                      const SizedBox(height: 4),
                    ],
                    Text(title, style: AppText.heading(titleSize), maxLines: 2, overflow: TextOverflow.ellipsis),
                    if (subtitle != null) ...[const SizedBox(height: 3), subtitle!],
                  ],
                ),
              ),
              for (final action in actions) ...[const SizedBox(width: 8), action],
            ],
          ),
        ),
        SizedBox(height: 12, child: updating ? const UpdatingBar() : null),
      ],
    );
  }
}

/// Thin moving line: the page shows saved data and is asking the server for the latest.
class UpdatingBar extends StatelessWidget {
  const UpdatingBar({super.key});

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'Updating',
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20),
        child: Center(
          child: ClipRRect(
            borderRadius: BorderRadius.circular(2),
            child: const LinearProgressIndicator(
              minHeight: 3,
              color: BrandColors.blue,
              backgroundColor: BrandColors.blueSoft,
            ),
          ),
        ),
      ),
    );
  }
}

/// Small coloured dot followed by text, e.g. "● Memorize mode".
class StatusLine extends StatelessWidget {
  const StatusLine({super.key, required this.text, this.color = BrandColors.success});

  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(width: 7, height: 7, decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
        const SizedBox(width: 6),
        Text(text, style: AppText.muted(12.5, weight: FontWeight.w600)),
      ],
    );
  }
}

/// 42×42 rounded square icon button.
class SquareIconButton extends StatelessWidget {
  const SquareIconButton({super.key, required this.icon, this.onPressed, this.tooltip});

  final IconData icon;
  final VoidCallback? onPressed;
  final String? tooltip;

  @override
  Widget build(BuildContext context) {
    final button = Material(
      color: BrandColors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: const BorderSide(color: BrandColors.chatInputBorder),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onPressed,
        child: SizedBox(
          width: 42,
          height: 42,
          child: Icon(icon, size: 20, color: onPressed == null ? BrandColors.hint : BrandColors.navy),
        ),
      ),
    );
    return tooltip == null ? button : Tooltip(message: tooltip!, child: button);
  }
}

/// White rounded card with a light border.
class AuroraCard extends StatelessWidget {
  const AuroraCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.margin = EdgeInsets.zero,
    this.radius = 20,
    this.borderColor = BrandColors.grey,
    this.onTap,
    this.onLongPress,
  });

  final Widget child;
  final EdgeInsets padding;
  final EdgeInsets margin;
  final double radius;
  final Color borderColor;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: margin,
      child: Material(
        color: BrandColors.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(radius),
          side: BorderSide(color: borderColor),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          onLongPress: onLongPress,
          child: Padding(padding: padding, child: child),
        ),
      ),
    );
  }
}

/// Main call-to-action: blue gradient, white text, soft glow.
class PrimaryButton extends StatelessWidget {
  const PrimaryButton({
    super.key,
    required this.label,
    this.onPressed,
    this.icon,
    this.loading = false,
    this.loadingLabel,
    this.height = 56,
  });

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final bool loading;
  final String? loadingLabel;
  final double height;

  @override
  Widget build(BuildContext context) {
    final enabled = onPressed != null && !loading;
    return Opacity(
      opacity: enabled || loading ? 1 : 0.6,
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16),
          gradient: const LinearGradient(colors: [BrandColors.blue, BrandColors.blueBright]),
          boxShadow: const [BoxShadow(color: BrandColors.glow, blurRadius: 24, offset: Offset(0, 10))],
        ),
        child: Material(
          color: BrandColors.transparent,
          child: InkWell(
            borderRadius: BorderRadius.circular(16),
            onTap: enabled ? onPressed : null,
            child: SizedBox(
              height: height,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  if (loading) ...[
                    const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(
                        strokeWidth: 2.5,
                        color: BrandColors.onAccent,
                        backgroundColor: BrandColors.spinTrack,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Text(loadingLabel ?? label, style: AppText.heading(16, weight: FontWeight.w700, color: BrandColors.onAccent)),
                  ] else ...[
                    Text(label, style: AppText.heading(16, weight: FontWeight.w700, color: BrandColors.onAccent)),
                    if (icon != null) ...[
                      const SizedBox(width: 10),
                      Icon(icon, size: 19, color: BrandColors.onAccent),
                    ],
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Secondary button: white with a border.
class GhostButton extends StatelessWidget {
  const GhostButton({super.key, required this.label, this.onPressed, this.icon, this.height = 50});

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final double height;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: BrandColors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: const BorderSide(color: BrandColors.chatInputBorder, width: 1.2),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onPressed,
        child: SizedBox(
          height: height,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (icon != null) ...[Icon(icon, size: 18, color: BrandColors.navy), const SizedBox(width: 8)],
              Text(label, style: AppText.heading(15, weight: FontWeight.w700)),
            ],
          ),
        ),
      ),
    );
  }
}

/// Colour pair for a memory category label from the backend (e.g. "work", "Finance").
class CategoryStyle {
  const CategoryStyle(this.color, this.soft);

  final Color color;
  final Color soft;

  static CategoryStyle of(String label) {
    switch (label.trim().toLowerCase()) {
      case 'work':
        return const CategoryStyle(BrandColors.catWork, BrandColors.catWorkSoft);
      case 'study':
        return const CategoryStyle(BrandColors.catStudy, BrandColors.catStudySoft);
      case 'personal':
      case 'entertainment':
        return const CategoryStyle(BrandColors.catPersonal, BrandColors.catPersonalSoft);
      case 'finance':
        return const CategoryStyle(BrandColors.catFinance, BrandColors.catFinanceSoft);
      case 'health':
        return const CategoryStyle(BrandColors.catHealth, BrandColors.catHealthSoft);
      case 'social':
        return const CategoryStyle(BrandColors.catSocial, BrandColors.catSocialSoft);
      case 'shopping':
        return const CategoryStyle(BrandColors.warning, BrandColors.warningSoft);
      default:
        return const CategoryStyle(BrandColors.catOther, BrandColors.catOtherSoft);
    }
  }
}

/// "work" → "Work".
String displayLabel(String raw) {
  final t = raw.trim();
  return t.isEmpty ? t : t[0].toUpperCase() + t.substring(1);
}

/// Splits the backend's comma-separated labels into display names ("finance" → "Finance").
List<String> parseLabels(String? raw) {
  if (raw == null || raw.trim().isEmpty) return const [];
  return raw
      .split(',')
      .map((e) => e.trim())
      .where((e) => e.isNotEmpty)
      .map((e) => e[0].toUpperCase() + e.substring(1).toLowerCase())
      .toList();
}

/// Small coloured category tag.
class CategoryTag extends StatelessWidget {
  const CategoryTag(this.label, {super.key, this.background});

  final String label;

  /// Overrides the soft background, e.g. white when the tag sits on a tinted bubble.
  final Color? background;

  @override
  Widget build(BuildContext context) {
    final style = CategoryStyle.of(label);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3.5),
      decoration: BoxDecoration(color: background ?? style.soft, borderRadius: BorderRadius.circular(8)),
      child: Text(displayLabel(label), style: AppText.text(11.5, weight: FontWeight.w700, color: style.color)),
    );
  }
}

/// Floating bottom navigation bar.
class FloatingNavBar extends StatelessWidget {
  const FloatingNavBar({super.key, required this.currentIndex, required this.onTap, required this.items});

  final int currentIndex;
  final ValueChanged<int> onTap;
  final List<({IconData icon, IconData activeIcon, String label})> items;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        child: Container(
          height: 66,
          padding: const EdgeInsets.all(6),
          decoration: BoxDecoration(
            color: BrandColors.surface,
            borderRadius: BorderRadius.circular(22),
            border: Border.all(color: BrandColors.grey),
            boxShadow: const [BoxShadow(color: BrandColors.shadow, blurRadius: 30, offset: Offset(0, 12))],
          ),
          child: Row(
            children: [
              for (var i = 0; i < items.length; i++)
                Expanded(
                  child: _NavItem(
                    icon: i == currentIndex ? items[i].activeIcon : items[i].icon,
                    label: items[i].label,
                    selected: i == currentIndex,
                    onTap: () => onTap(i),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _NavItem extends StatelessWidget {
  const _NavItem({required this.icon, required this.label, required this.selected, required this.onTap});

  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = selected ? BrandColors.blue : BrandColors.hint;
    return Material(
      color: selected ? BrandColors.chatAgentBubble : BrandColors.transparent,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 22, color: color),
            const SizedBox(height: 3),
            Text(label, style: AppText.text(11, weight: FontWeight.w600, color: color)),
          ],
        ),
      ),
    );
  }
}

/// Round illustration used in empty and error states.
class EmptyArt extends StatelessWidget {
  const EmptyArt({super.key, required this.icon, this.color = BrandColors.blue});

  final IconData icon;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 140,
      height: 140,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Container(
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(color: BrandColors.chatInputBorder),
            ),
          ),
          Container(
            width: 104,
            height: 104,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: RadialGradient(colors: [BrandColors.blueSoft, BrandColors.blueSoft.withValues(alpha: 0)]),
            ),
          ),
          Container(
            width: 68,
            height: 68,
            decoration: BoxDecoration(
              color: BrandColors.surface,
              borderRadius: BorderRadius.circular(24),
              border: Border.all(color: BrandColors.chatInputBorder),
              boxShadow: const [BoxShadow(color: BrandColors.glow, blurRadius: 40)],
            ),
            child: Icon(icon, size: 32, color: color),
          ),
        ],
      ),
    );
  }
}

/// Centered empty / error state with art, title, message and optional action.
class EmptyState extends StatelessWidget {
  const EmptyState({
    super.key,
    required this.icon,
    required this.title,
    required this.message,
    this.iconColor = BrandColors.blue,
    this.action,
    this.extra,
  });

  final IconData icon;
  final String title;
  final String message;
  final Color iconColor;
  final Widget? action;
  final Widget? extra;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 36, vertical: 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            EmptyArt(icon: icon, color: iconColor),
            const SizedBox(height: 22),
            Text(title, textAlign: TextAlign.center, style: AppText.heading(22)),
            const SizedBox(height: 8),
            Text(message, textAlign: TextAlign.center, style: AppText.muted(14.5).copyWith(height: 1.5)),
            if (extra != null) ...[const SizedBox(height: 20), extra!],
            if (action != null) ...[const SizedBox(height: 22), action!],
          ],
        ),
      ),
    );
  }
}

/// Red banner for errors.
class ErrorBanner extends StatelessWidget {
  const ErrorBanner({super.key, required this.message, this.onClose, this.margin = const EdgeInsets.fromLTRB(16, 0, 16, 10)});

  final String message;
  final VoidCallback? onClose;
  final EdgeInsets margin;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: margin,
      padding: const EdgeInsets.fromLTRB(14, 12, 8, 12),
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
          Expanded(child: Text(message, style: AppText.text(13.5, color: BrandColors.danger, weight: FontWeight.w500))),
          if (onClose != null)
            GestureDetector(
              onTap: onClose,
              child: const Padding(
                padding: EdgeInsets.symmetric(horizontal: 6),
                child: Icon(Icons.close_rounded, size: 18, color: BrandColors.danger),
              ),
            ),
        ],
      ),
    );
  }
}

/// Grey placeholder block for loading skeletons.
class SkeletonBox extends StatelessWidget {
  const SkeletonBox({super.key, this.width, required this.height, this.radius = 8});

  final double? width;
  final double height;
  final double radius;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(color: BrandColors.skeleton, borderRadius: BorderRadius.circular(radius)),
    );
  }
}

/// Round play / pause button for voice notes.
class PlayButton extends StatelessWidget {
  const PlayButton({super.key, required this.playing, this.onTap, this.size = 34});

  final bool playing;
  final VoidCallback? onTap;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: BrandColors.blue,
      shape: const CircleBorder(),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: SizedBox(
          width: size,
          height: size,
          child: Icon(playing ? Icons.pause_rounded : Icons.play_arrow_rounded, color: BrandColors.onAccent, size: size * 0.56),
        ),
      ),
    );
  }
}

/// Decorative "voice wave" bars.
class VoiceWave extends StatelessWidget {
  const VoiceWave({super.key, this.bars = 22, this.seed = 2, this.maxHeight = 18, this.color = BrandColors.blue});

  final int bars;
  final int seed;
  final double maxHeight;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: maxHeight + 4,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var i = 0; i < bars; i++)
            Container(
              width: 3,
              height: 4 + ((((i * 7 + seed * 13) % 11) / 10) * maxHeight * (0.45 + (i % 3) * 0.22)),
              margin: const EdgeInsets.symmetric(horizontal: 1.2),
              decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(2)),
            ),
        ],
      ),
    );
  }
}

/// Bottom sheet frame matching the design (grab handle, title, close button).
Future<T?> showAuroraSheet<T>({
  required BuildContext context,
  required String title,
  String? subtitle,
  required List<Widget> children,
}) {
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: true,
    backgroundColor: BrandColors.surface,
    barrierColor: BrandColors.scrim,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
    builder: (context) => SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.8),
        child: SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(20, 12, 20, 20 + MediaQuery.viewInsetsOf(context).bottom),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Center(
                child: Container(
                  width: 42,
                  height: 5,
                  decoration: BoxDecoration(color: BrandColors.grey, borderRadius: BorderRadius.circular(3)),
                ),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(child: Text(title, style: AppText.heading(21))),
                  SquareIconButton(icon: Icons.close_rounded, onPressed: () => Navigator.of(context).pop()),
                ],
              ),
              if (subtitle != null) ...[
                const SizedBox(height: 6),
                Text(subtitle, style: AppText.muted(13.5).copyWith(height: 1.45)),
              ],
              const SizedBox(height: 16),
              ...children,
            ],
          ),
        ),
      ),
    ),
  );
}

/// Confirmation dialog (used for delete).
Future<bool?> showAuroraConfirm({
  required BuildContext context,
  required IconData icon,
  required String title,
  required String message,
  required String confirmLabel,
  String cancelLabel = 'Cancel',
  bool destructive = true,
}) {
  return showDialog<bool>(
    context: context,
    barrierColor: BrandColors.scrim,
    builder: (context) => Dialog(
      backgroundColor: BrandColors.surface,
      insetPadding: const EdgeInsets.symmetric(horizontal: 28),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(26)),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(22, 24, 22, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 60,
              height: 60,
              decoration: BoxDecoration(
                color: destructive ? BrandColors.dangerSoft : BrandColors.blueSoft,
                borderRadius: BorderRadius.circular(20),
              ),
              child: Icon(icon, size: 28, color: destructive ? BrandColors.danger : BrandColors.blue),
            ),
            const SizedBox(height: 14),
            Text(title, textAlign: TextAlign.center, style: AppText.heading(20)),
            const SizedBox(height: 8),
            Text(message, textAlign: TextAlign.center, style: AppText.muted(14).copyWith(height: 1.5)),
            const SizedBox(height: 20),
            Row(
              children: [
                Expanded(child: GhostButton(label: cancelLabel, onPressed: () => Navigator.of(context).pop(false))),
                const SizedBox(width: 10),
                Expanded(
                  child: Material(
                    color: destructive ? BrandColors.danger : BrandColors.blue,
                    borderRadius: BorderRadius.circular(14),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(14),
                      onTap: () => Navigator.of(context).pop(true),
                      child: SizedBox(
                        height: 50,
                        child: Center(
                          child: Text(confirmLabel, style: AppText.heading(15, weight: FontWeight.w700, color: BrandColors.onAccent)),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    ),
  );
}

/// Text field in the Aurora style (white, rounded, leading icon).
class AuroraTextField extends StatelessWidget {
  const AuroraTextField({
    super.key,
    required this.controller,
    required this.hint,
    this.icon,
    this.obscure = false,
    this.enabled = true,
    this.autofocus = false,
    this.suffix,
    this.keyboardType,
    this.maxLength,
    this.textAlign = TextAlign.start,
    this.style,
    this.onChanged,
    this.onSubmitted,
  });

  final TextEditingController controller;
  final String hint;
  final IconData? icon;
  final bool obscure;
  final bool enabled;
  final bool autofocus;
  final Widget? suffix;
  final TextInputType? keyboardType;
  final int? maxLength;
  final TextAlign textAlign;
  final TextStyle? style;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;

  @override
  Widget build(BuildContext context) {
    OutlineInputBorder border(Color color, [double width = 1.2]) => OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: color, width: width),
        );

    return TextField(
      controller: controller,
      obscureText: obscure,
      enabled: enabled,
      autofocus: autofocus,
      keyboardType: keyboardType,
      maxLength: maxLength,
      textAlign: textAlign,
      onChanged: onChanged,
      onSubmitted: onSubmitted,
      style: style ?? AppText.text(15, weight: FontWeight.w500),
      decoration: InputDecoration(
        hintText: hint,
        hintStyle: (style ?? AppText.text(15)).copyWith(color: BrandColors.hint, fontWeight: FontWeight.w400),
        prefixIcon: icon == null ? null : Icon(icon, size: 20, color: BrandColors.hint),
        suffixIcon: suffix,
        counterText: '',
        filled: true,
        fillColor: BrandColors.surface,
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
        border: border(BrandColors.grey),
        enabledBorder: border(BrandColors.grey),
        disabledBorder: border(BrandColors.grey),
        focusedBorder: border(BrandColors.blue, 1.6),
      ),
    );
  }
}

import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import '../theme/brand_colors.dart';
import '../utils/item_status.dart';
import 'aurora.dart';

/// Colour, soft background and icon for a status.
({Color color, Color soft, IconData icon}) statusLook(ItemStatus status) => switch (status) {
      ItemStatus.completed => (
          color: BrandColors.statusCompleted,
          soft: BrandColors.statusCompletedSoft,
          icon: Icons.check_circle_rounded,
        ),
      ItemStatus.inProgress => (
          color: BrandColors.statusInProgress,
          soft: BrandColors.statusInProgressSoft,
          icon: Icons.timelapse_rounded,
        ),
      ItemStatus.notStarted => (
          color: BrandColors.statusNotStarted,
          soft: BrandColors.statusNotStartedSoft,
          icon: Icons.radio_button_unchecked_rounded,
        ),
    };

/// Pill showing Completed / In progress / Not started. Tap it to change.
///
/// Updates straight away and goes back if saving fails.
class ProgressStatusChip extends StatefulWidget {
  const ProgressStatusChip({super.key, required this.status, required this.onChange});

  final ItemStatus status;
  final Future<void> Function(ItemStatus status) onChange;

  @override
  State<ProgressStatusChip> createState() => _ProgressStatusChipState();
}

class _ProgressStatusChipState extends State<ProgressStatusChip> {
  late ItemStatus _status = widget.status;
  bool _saving = false;

  @override
  void didUpdateWidget(ProgressStatusChip oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.status != widget.status) _status = widget.status;
  }

  Future<void> _pick() async {
    final picked = await showAuroraSheet<ItemStatus>(
      context: context,
      title: 'Update status',
      children: [
        for (final s in ItemStatus.values)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: _StatusOption(
              status: s,
              selected: s == _status,
              onTap: () => Navigator.of(context).pop(s),
            ),
          ),
      ],
    );
    if (picked == null || picked == _status || !mounted) return;

    final previous = _status;
    setState(() {
      _status = picked;
      _saving = true;
    });
    try {
      await widget.onChange(picked);
    } catch (e) {
      if (!mounted) return;
      setState(() => _status = previous);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.toString().replaceFirst('Exception: ', ''))),
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final look = statusLook(_status);
    return Semantics(
      button: true,
      label: 'Status: ${_status.label}. Tap to change.',
      child: GestureDetector(
        onTap: _saving ? null : _pick,
        child: AnimatedOpacity(
          opacity: _saving ? 0.6 : 1,
          duration: const Duration(milliseconds: 150),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
            decoration: BoxDecoration(color: look.soft, borderRadius: BorderRadius.circular(999)),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(look.icon, size: 13, color: look.color),
                const SizedBox(width: 4),
                Text(_status.label, style: AppText.text(11.5, weight: FontWeight.w800, color: look.color)),
                const SizedBox(width: 2),
                Icon(Icons.expand_more_rounded, size: 14, color: look.color),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _StatusOption extends StatelessWidget {
  const _StatusOption({required this.status, required this.selected, required this.onTap});

  final ItemStatus status;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final look = statusLook(status);
    return AuroraCard(
      radius: 16,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      borderColor: selected ? look.color : BrandColors.grey,
      onTap: onTap,
      child: Row(
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(color: look.soft, borderRadius: BorderRadius.circular(10)),
            child: Icon(look.icon, size: 20, color: look.color),
          ),
          const SizedBox(width: 12),
          Expanded(child: Text(status.label, style: AppText.text(15, weight: FontWeight.w700))),
          if (selected) Icon(Icons.check_rounded, color: look.color),
        ],
      ),
    );
  }
}

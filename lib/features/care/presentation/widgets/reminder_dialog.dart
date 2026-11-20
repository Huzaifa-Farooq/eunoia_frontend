import 'package:flutter/material.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/theme/brand_colors.dart';
import '../../../../core/utils/format.dart';
import '../../../../core/widgets/aurora.dart';
import '../../../auth/auth_service.dart';
import '../../../notifications/notification_service.dart';
import '../../care_service.dart';
import '../../domain/care_models.dart';
import 'care_widgets.dart';

/// Bumped whenever a reminder occurrence is marked done or snoozed, so open screens reload.
final ValueNotifier<int> careReminderChanges = ValueNotifier(0);

/// The reminder screen: opened by tapping a reminder on Home or its notification.
/// "Mark as done" only marks this day's occurrence; a daily reminder is fresh again tomorrow.
///
/// Returns the updated occurrence when the user marked it done or snoozed it, otherwise null.
Future<ReminderOccurrence?> showCareReminderDialog({
  required BuildContext context,
  required AuthTokens tokens,
  required ReminderOccurrence occurrence,
}) async {
  final updated = await showDialog<ReminderOccurrence>(
    context: context,
    barrierColor: BrandColors.scrim,
    builder: (_) => CareReminderDialog(tokens: tokens, occurrence: occurrence),
  );

  final notifications = UpcomingNotificationService.instance;
  // Stop the alarm if it is ringing (or done early). Just looking at a reminder that is
  // still to come must not cancel its pending alarm.
  final ringsAt = occurrence.snoozedUntil ?? occurrence.scheduledFor;
  if (updated != null || !ringsAt.isAfter(DateTime.now())) {
    await notifications.cancelCareReminder(occurrence.reminderId, occurrence.scheduledFor);
  }
  if (updated != null) {
    // re-plan: drops today's alarm once done, or sets the snooze alarm
    careReminderChanges.value++;
    notifications.sync(tokens);
  }
  return updated;
}

class CareReminderDialog extends StatefulWidget {
  const CareReminderDialog({super.key, required this.tokens, required this.occurrence, this.careService});

  final AuthTokens tokens;
  final ReminderOccurrence occurrence;
  final CareService? careService;

  @override
  State<CareReminderDialog> createState() => _CareReminderDialogState();
}

class _CareReminderDialogState extends State<CareReminderDialog> {
  late final CareService _careService = widget.careService ?? CareService();
  ReminderResponseAction? _sending;
  String? _error;

  ReminderOccurrence get _o => widget.occurrence;

  Future<void> _respond(ReminderResponseAction action) async {
    setState(() {
      _sending = action;
      _error = null;
    });
    try {
      final updated = await _careService.respondToReminder(
        accessToken: widget.tokens.accessToken,
        reminderId: _o.reminderId,
        scheduledFor: _o.scheduledFor,
        action: action,
      );
      if (mounted) Navigator.of(context).pop(updated);
    } catch (e) {
      if (mounted) {
        setState(() {
          _sending = null;
          _error = e.toString().replaceFirst('Exception: ', '');
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final (icon, color, soft) = switch (_o.status) {
      OccurrenceStatus.done => (Icons.check_circle_rounded, BrandColors.success, BrandColors.successSoft),
      OccurrenceStatus.missed => (Icons.alarm_off_rounded, BrandColors.danger, BrandColors.dangerSoft),
      OccurrenceStatus.snoozed => (Icons.snooze_rounded, BrandColors.catStudy, BrandColors.catStudySoft),
      _ => (Icons.alarm_rounded, BrandColors.blue, BrandColors.blueSoft),
    };
    final busy = _sending != null;

    final note = switch (_o.status) {
      OccurrenceStatus.done when _o.respondedAt != null => 'Done at ${formatTime(_o.respondedAt!)}. It will remind you again next time.',
      OccurrenceStatus.done => 'Done for today.',
      OccurrenceStatus.missed => 'This was missed, but you can still mark it as done.',
      OccurrenceStatus.snoozed when _o.snoozedUntil != null => 'Snoozed until ${formatTime(_o.snoozedUntil!)}.',
      OccurrenceStatus.upcoming => 'Coming up later today.',
      _ => null,
    };

    return Dialog(
      backgroundColor: BrandColors.surface,
      insetPadding: const EdgeInsets.symmetric(horizontal: 24),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(26)),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(22, 24, 22, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 68,
              height: 68,
              decoration: BoxDecoration(color: soft, borderRadius: BorderRadius.circular(22)),
              child: Icon(icon, size: 34, color: color),
            ),
            const SizedBox(height: 12),
            StatusChip(_o.status),
            const SizedBox(height: 12),
            Text(_o.title, textAlign: TextAlign.center, style: AppText.heading(22)),
            if (_o.details != null && _o.details!.trim().isNotEmpty) ...[
              const SizedBox(height: 6),
              Text(_o.details!, textAlign: TextAlign.center, style: AppText.muted(15).copyWith(height: 1.45)),
            ],
            const SizedBox(height: 12),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Icon(Icons.schedule_rounded, size: 16, color: BrandColors.textMuted),
                const SizedBox(width: 5),
                Text(formatTime(_o.scheduledFor), style: AppText.text(15, weight: FontWeight.w700)),
                if (_o.createdByName != null && _o.createdByName!.trim().isNotEmpty) ...[
                  Text('  ·  ', style: AppText.muted(14)),
                  Flexible(
                    child: Text('from ${_o.createdByName}',
                        overflow: TextOverflow.ellipsis, style: AppText.muted(14)),
                  ),
                ],
              ],
            ),
            if (note != null) ...[
              const SizedBox(height: 14),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                decoration: BoxDecoration(color: soft, borderRadius: BorderRadius.circular(14)),
                child: Text(note, textAlign: TextAlign.center, style: AppText.text(13.5, weight: FontWeight.w600, color: color)),
              ),
            ],
            if (!_o.requiresConfirmation) ...[
              const SizedBox(height: 14),
              Text('No need to confirm this one.', textAlign: TextAlign.center, style: AppText.muted(13.5)),
            ],
            if (_error != null) ...[
              const SizedBox(height: 14),
              ErrorBanner(message: _error!),
            ],
            const SizedBox(height: 20),
            if (_o.canMarkDone) ...[
              PrimaryButton(
                label: 'Mark as done',
                icon: Icons.check_rounded,
                loading: _sending == ReminderResponseAction.taken,
                onPressed: busy ? null : () => _respond(ReminderResponseAction.taken),
              ),
              const SizedBox(height: 10),
            ],
            if (_o.canSnooze) ...[
              GhostButton(
                label: 'Remind me in 10 min',
                icon: Icons.snooze_rounded,
                onPressed: busy ? null : () => _respond(ReminderResponseAction.snooze),
              ),
              const SizedBox(height: 10),
            ],
            GhostButton(label: 'Close', onPressed: busy ? null : () => Navigator.of(context).pop()),
          ],
        ),
      ),
    );
  }
}

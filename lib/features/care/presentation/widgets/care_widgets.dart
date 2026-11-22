import 'package:flutter/material.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/theme/brand_colors.dart';
import '../../../../core/utils/format.dart';
import '../../../../core/widgets/aurora.dart';
import '../../../timeline/timeline_service.dart';
import '../../domain/care_models.dart';
import '../../../../core/utils/item_status.dart';
import '../../../../core/widgets/status_chip.dart';

/// Round initial avatar. Pink for people you care for, blue gradient for you.
class PersonAvatar extends StatelessWidget {
  const PersonAvatar({super.key, required this.name, this.size = 44, this.isSelf = false});

  final String name;
  final double size;
  final bool isSelf;

  @override
  Widget build(BuildContext context) {
    final letter = name.trim().isEmpty ? '?' : name.trim()[0].toUpperCase();
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: isSelf ? null : BrandColors.catPersonalSoft,
        gradient: isSelf
            ? const LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [BrandColors.blue, BrandColors.cyan],
              )
            : null,
      ),
      alignment: Alignment.center,
      child: Text(
        letter,
        style: AppText.heading(size * 0.42, color: isSelf ? BrandColors.onAccent : BrandColors.catPersonal),
      ),
    );
  }
}

/// Red count bubble (open alerts).
class CountBadge extends StatelessWidget {
  const CountBadge(this.count, {super.key});

  final int count;

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: const BoxConstraints(minWidth: 22),
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(color: BrandColors.danger, borderRadius: BorderRadius.circular(999)),
      child: Text('$count',
          textAlign: TextAlign.center, style: AppText.text(12, weight: FontWeight.w800, color: BrandColors.onAccent)),
    );
  }
}

/// Coloured label for a reminder's status today.
class StatusChip extends StatelessWidget {
  const StatusChip(this.status, {super.key});

  final OccurrenceStatus status;

  @override
  Widget build(BuildContext context) {
    final (label, color, soft) = switch (status) {
      OccurrenceStatus.done => ('Done', BrandColors.success, BrandColors.successSoft),
      OccurrenceStatus.missed => ('Missed', BrandColors.danger, BrandColors.dangerSoft),
      OccurrenceStatus.due => ('Waiting', BrandColors.warning, BrandColors.warningSoft),
      OccurrenceStatus.snoozed => ('Snoozed', BrandColors.catStudy, BrandColors.catStudySoft),
      OccurrenceStatus.upcoming => ('Later', BrandColors.blue, BrandColors.blueSoft),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(color: soft, borderRadius: BorderRadius.circular(999)),
      child: Text(label, style: AppText.text(12, weight: FontWeight.w800, color: color)),
    );
  }
}

/// One reminder occurrence row (icon, title, time, status).
class OccurrenceRow extends StatelessWidget {
  const OccurrenceRow({super.key, required this.occurrence});

  final ReminderOccurrence occurrence;

  @override
  Widget build(BuildContext context) {
    final (icon, color, soft) = switch (occurrence.status) {
      OccurrenceStatus.done => (Icons.check_rounded, BrandColors.success, BrandColors.successSoft),
      OccurrenceStatus.missed => (Icons.close_rounded, BrandColors.danger, BrandColors.dangerSoft),
      OccurrenceStatus.due => (Icons.hourglass_bottom_rounded, BrandColors.warning, BrandColors.warningSoft),
      OccurrenceStatus.snoozed => (Icons.snooze_rounded, BrandColors.catStudy, BrandColors.catStudySoft),
      OccurrenceStatus.upcoming => (Icons.schedule_rounded, BrandColors.blue, BrandColors.blueSoft),
    };
    final when = formatTime(occurrence.scheduledFor);
    final detail = occurrence.status == OccurrenceStatus.done && occurrence.respondedAt != null
        ? '$when · confirmed ${formatTime(occurrence.respondedAt!)}'
        : when;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 9),
      child: Row(
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(color: soft, borderRadius: BorderRadius.circular(11)),
            child: Icon(icon, size: 18, color: color),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(occurrence.title, style: AppText.text(14.5, weight: FontWeight.w700)),
                Text(detail, style: AppText.muted(12)),
              ],
            ),
          ),
          StatusChip(occurrence.status),
        ],
      ),
    );
  }
}

/// A memory card in the caretaker's view, marking ones they added.
class PatientMemoryCard extends StatelessWidget {
  const PatientMemoryCard({super.key, required this.memory, this.myUserId, this.onStatusChange});

  final MemoryEntry memory;
  final int? myUserId;
  final Future<void> Function(ItemStatus status)? onStatusChange;

  @override
  Widget build(BuildContext context) {
    final addedByMe = memory.addedByUserId != null && memory.addedByUserId == myUserId;
    final addedByCaretaker = memory.addedByUserId != null && !addedByMe;

    return AuroraCard(
      radius: 18,
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '${formatShortDate(memory.createdAt)} · ${formatTime(memory.createdAt)} · ${memory.isAudio ? 'VOICE' : 'TEXT'}',
            style: AppText.eyebrow().copyWith(fontSize: 11, letterSpacing: 0.4),
          ),
          const SizedBox(height: 6),
          Text(memory.content, style: AppText.text(14.5, height: 1.45)),
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              if (addedByMe || addedByCaretaker)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3.5),
                  decoration: BoxDecoration(color: BrandColors.catPersonalSoft, borderRadius: BorderRadius.circular(8)),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.favorite_rounded, size: 11, color: BrandColors.catPersonal),
                      const SizedBox(width: 4),
                      Text(addedByMe ? 'Added by you' : 'Added by a caretaker',
                          style: AppText.text(11.5, weight: FontWeight.w700, color: BrandColors.catPersonal)),
                    ],
                  ),
                ),
              ...memory.tags.map(CategoryTag.new),
              if (onStatusChange != null)
                ProgressStatusChip(
                  key: ValueKey('memory-status-${memory.id}'),
                  status: memory.status,
                  onChange: onStatusChange!,
                ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Section label in the caretaker screens.
class CareSectionTitle extends StatelessWidget {
  const CareSectionTitle(this.title, {super.key, this.action, this.onAction});

  final String title;
  final String? action;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 22, 20, 10),
      child: Row(
        children: [
          Expanded(child: Text(title, style: AppText.heading(17, weight: FontWeight.w700))),
          if (action != null)
            GestureDetector(
              onTap: onAction,
              child: Text(action!, style: AppText.text(13, weight: FontWeight.w700, color: BrandColors.blue)),
            ),
        ],
      ),
    );
  }
}


/// One reminder as set up: time, title, details and how it repeats.
/// [onDelete] is null when the viewer did not create it (they cannot delete it).
class ReminderSetupCard extends StatelessWidget {
  const ReminderSetupCard({super.key, required this.reminder, this.onDelete, this.setBy});

  final CareReminder reminder;
  final VoidCallback? onDelete;

  /// e.g. "Set by Sara", shown for reminders someone else set for you.
  final String? setBy;

  @override
  Widget build(BuildContext context) {
    final r = reminder;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 10),
      child: AuroraCard(
        radius: 18,
        padding: EdgeInsets.fromLTRB(14, 12, onDelete == null ? 14 : 6, 12),
        child: Row(
          children: [
            Container(
              width: 54,
              padding: const EdgeInsets.symmetric(vertical: 8),
              decoration: BoxDecoration(color: BrandColors.blueSoft, borderRadius: BorderRadius.circular(14)),
              child: Column(
                children: [
                  FittedBox(
                    child: Text(formatClock(r.hour, r.minute).split(' ').first,
                        style: AppText.heading(16, color: BrandColors.blue)),
                  ),
                  Text(r.hour >= 12 ? 'PM' : 'AM',
                      style: AppText.text(10.5, weight: FontWeight.w800, color: BrandColors.blue)),
                ],
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(r.title, style: AppText.text(15, weight: FontWeight.w700)),
                  if (r.details != null && r.details!.isNotEmpty) Text(r.details!, style: AppText.muted(12.5)),
                  const SizedBox(height: 4),
                  Text(
                    [
                      r.isOneTime ? 'Once · ${formatDayDate(r.scheduledDate!)}' : formatRepeatDays(r.repeatDays),
                      if (r.requiresConfirmation) 'asks to confirm',
                      if (r.alertIfMissed) 'alert after ${r.alertAfterMinutes} min',
                      if (setBy != null) setBy!,
                    ].join(' · '),
                    style: AppText.muted(12),
                  ),
                ],
              ),
            ),
            if (onDelete != null)
              IconButton(
                tooltip: 'Delete',
                onPressed: onDelete,
                icon: const Icon(Icons.delete_outline_rounded, color: BrandColors.danger),
              ),
          ],
        ),
      ),
    );
  }
}

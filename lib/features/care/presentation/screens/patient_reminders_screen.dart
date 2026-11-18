import 'package:flutter/material.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/theme/brand_colors.dart';
import '../../../../core/utils/format.dart';
import '../../../../core/widgets/aurora.dart';
import '../../../../core/widgets/status_chip.dart';
import '../../../auth/auth_service.dart';
import '../../care_service.dart';
import '../../domain/care_models.dart';
import '../widgets/care_widgets.dart';
import 'patient_shell.dart';

/// Today's schedule and every repeating reminder, with add and delete.
class PatientRemindersScreen extends StatefulWidget {
  const PatientRemindersScreen({
    super.key,
    required this.tokens,
    required this.header,
    required this.changes,
    required this.onNewReminder,
  });

  final AuthTokens tokens;
  final PatientHeaderData header;
  final ValueNotifier<int> changes;
  final VoidCallback onNewReminder;

  @override
  State<PatientRemindersScreen> createState() => _PatientRemindersScreenState();
}

class _PatientRemindersScreenState extends State<PatientRemindersScreen> {
  final CareService _careService = CareService();

  List<ReminderOccurrence> _today = const [];
  List<CareReminder> _reminders = const [];
  bool _isLoading = true;
  String? _error;

  int get _patientId => widget.header.link.userId;

  @override
  void initState() {
    super.initState();
    widget.changes.addListener(_load);
    _load();
  }

  @override
  void dispose() {
    widget.changes.removeListener(_load);
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });
    try {
      final token = widget.tokens.accessToken;
      final results = await Future.wait([
        _careService.getSchedule(accessToken: token, patientId: _patientId),
        _careService.listReminders(accessToken: token, patientId: _patientId),
      ]);
      if (!mounted) return;
      setState(() {
        _today = results[0] as List<ReminderOccurrence>;
        _reminders = results[1] as List<CareReminder>;
      });
    } catch (e) {
      if (mounted) setState(() => _error = e.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _delete(CareReminder reminder) async {
    final confirmed = await showAuroraConfirm(
      context: context,
      icon: Icons.delete_outline_rounded,
      title: 'Delete reminder?',
      message: '"${reminder.title}" will stop for ${widget.header.name}.',
      confirmLabel: 'Delete',
    );
    if (confirmed != true) return;
    try {
      await _careService.deleteReminder(accessToken: widget.tokens.accessToken, reminderId: reminder.id);
      widget.changes.value++;
    } catch (e) {
      if (mounted) setState(() => _error = e.toString().replaceFirst('Exception: ', ''));
    }
  }

  @override
  Widget build(BuildContext context) {
    return AuroraPage(
      child: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: EdgeInsets.only(bottom: navClearance(context)),
          children: [
            PatientPageHeader(data: widget.header, title: 'Reminders'),
            if (_error != null) ErrorBanner(message: _error!, margin: const EdgeInsets.fromLTRB(20, 0, 20, 12)),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: PrimaryButton(label: 'New reminder', icon: Icons.add_alarm_rounded, onPressed: widget.onNewReminder),
            ),
            if (_isLoading && _reminders.isEmpty)
              const Padding(padding: EdgeInsets.all(20), child: SkeletonBox(height: 120, radius: 20))
            else if (_reminders.isEmpty)
              const Padding(
                padding: EdgeInsets.only(top: 30),
                child: EmptyState(
                  icon: Icons.alarm_add_rounded,
                  title: 'No reminders yet',
                  message: 'Add medicines, meals or appointments. They pop up on their phone with a big "I\'ve done it" button.',
                ),
              )
            else ...[
              const CareSectionTitle('Today'),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: AuroraCard(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                  child: _today.isEmpty
                      ? Padding(
                          padding: const EdgeInsets.symmetric(vertical: 14),
                          child: Text('Nothing scheduled for today.', style: AppText.muted(13.5)),
                        )
                      : Column(children: _today.map((o) => OccurrenceRow(occurrence: o)).toList()),
                ),
              ),
              const CareSectionTitle('All reminders'),
              ..._reminders.map(
                (r) => Padding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 10),
                  child: AuroraCard(
                    radius: 18,
                    padding: const EdgeInsets.fromLTRB(14, 12, 6, 12),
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
                              if (r.details != null && r.details!.isNotEmpty)
                                Text(r.details!, style: AppText.muted(12.5)),
                              const SizedBox(height: 4),
                              Text(
                                [
                                  formatRepeatDays(r.repeatDays),
                                  if (r.requiresConfirmation) 'asks to confirm',
                                  if (r.alertIfMissed) 'alert after ${r.alertAfterMinutes} min',
                                ].join(' · '),
                                style: AppText.muted(12),
                              ),
                              const SizedBox(height: 8),
                              ProgressStatusChip(
                                key: ValueKey('reminder-status-${r.id}'),
                                status: r.status,
                                onChange: (s) => _careService.updateReminderStatus(
                                  accessToken: widget.tokens.accessToken,
                                  reminderId: r.id,
                                  status: s,
                                ),
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          tooltip: 'Delete',
                          onPressed: () => _delete(r),
                          icon: const Icon(Icons.delete_outline_rounded, color: BrandColors.danger),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

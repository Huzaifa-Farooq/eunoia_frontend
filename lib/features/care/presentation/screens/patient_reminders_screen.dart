import 'package:flutter/material.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/offline/cached_load.dart';
import '../../../../core/widgets/aurora.dart';
import '../../../../core/widgets/offline_banner.dart';
import '../../../auth/auth_service.dart';
import '../../care_service.dart';
import '../../domain/care_models.dart';
import '../widgets/care_widgets.dart';
import 'patient_shell.dart';

/// Today's schedule and every reminder this caretaker set for the patient, with add and delete.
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

  /// Asking the server for the latest; what is on screen meanwhile is the saved data.
  bool _refreshing = false;
  bool _loaded = false;
  String? _error;

  /// The server could not be reached: the reminders shown are the saved ones.
  bool _offline = false;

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
      _isLoading = !_loaded; // the skeleton is only for the very first load
      _refreshing = true;
      _error = null;
    });
    try {
      final token = widget.tokens.accessToken;
      // saved reminders show straight away (and while offline), then the server's replace them
      final offline = await loadCachedThenFresh<(List<ReminderOccurrence>, List<CareReminder>)>(
        fetch: ({required cacheOnly}) async => (
          await _careService.getSchedule(accessToken: token, patientId: _patientId, cacheOnly: cacheOnly),
          await _careService.listReminders(accessToken: token, patientId: _patientId, cacheOnly: cacheOnly),
        ),
        onData: (data, {required fromCache}) {
          if (!mounted) return;
          setState(() {
            _today = data.$1;
            _reminders = data.$2;
            _isLoading = false;
            _loaded = true;
          });
        },
      );
      if (mounted) setState(() => _offline = offline);
    } catch (e) {
      if (mounted) setState(() => _error = e.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) {
        setState(() {
          _isLoading = false;
          _refreshing = false;
        });
      }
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
            PatientPageHeader(data: widget.header, title: 'Reminders', updating: _refreshing && !_isLoading),
            if (_offline)
              OfflineBanner(
                hasData: _reminders.isNotEmpty,
                onRetry: _load,
                margin: const EdgeInsets.fromLTRB(20, 0, 20, 12),
              ),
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
              ..._reminders.map((r) => ReminderSetupCard(reminder: r, onDelete: () => _delete(r))),
            ],
          ],
        ),
      ),
    );
  }
}

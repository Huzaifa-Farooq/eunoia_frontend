import 'package:flutter/material.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/offline/cached_load.dart';
import '../../../../core/widgets/aurora.dart';
import '../../../../core/widgets/offline_banner.dart';
import '../../../auth/auth_service.dart';
import '../../../notifications/notification_service.dart';
import '../../../settings/settings_service.dart';
import '../../care_service.dart';
import '../../domain/care_models.dart';
import '../widgets/care_widgets.dart';
import '../widgets/reminder_dialog.dart';
import 'add_reminder_screen.dart';

/// Your own reminders: the ones you set for yourself (add and delete here) and the ones
/// your caretakers set for you (shown, but only they can delete them).
class MyRemindersScreen extends StatefulWidget {
  const MyRemindersScreen({super.key, required this.tokens});

  final AuthTokens tokens;

  @override
  State<MyRemindersScreen> createState() => _MyRemindersScreenState();
}

class _MyRemindersScreenState extends State<MyRemindersScreen> {
  final CareService _careService = CareService();

  int? _myId;
  List<CareReminder> _reminders = const [];
  bool _isLoading = true;

  /// Asking the server for the latest; what is on screen meanwhile is the saved data.
  bool _refreshing = false;
  bool _loaded = false;
  String? _error;

  /// The server could not be reached: the reminders shown are the saved ones.
  bool _offline = false;

  List<CareReminder> get _mine => _reminders.where((r) => r.createdById == _myId).toList();
  List<CareReminder> get _fromCaretakers => _reminders.where((r) => r.createdById != _myId).toList();

  @override
  void initState() {
    super.initState();
    _load();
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
      final offline = await loadCachedThenFresh<(UserProfile, List<CareReminder>)>(
        fetch: ({required cacheOnly}) async => (
          await SettingsService().getMe(accessToken: token, cacheOnly: cacheOnly),
          await _careService.listReminders(accessToken: token, cacheOnly: cacheOnly),
        ),
        onData: (data, {required fromCache}) {
          if (!mounted) return;
          setState(() {
            _myId = data.$1.id;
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

  /// Home and the phone's alarms follow reminder changes.
  void _changed() {
    careReminderChanges.value++;
    UpcomingNotificationService.instance.sync(widget.tokens);
    _load();
  }

  Future<void> _add() async {
    final myId = _myId;
    if (myId == null) return;
    final saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => AddReminderScreen(tokens: widget.tokens, patientId: myId)),
    );
    if (saved == true) _changed();
  }

  Future<void> _delete(CareReminder reminder) async {
    final confirmed = await showAuroraConfirm(
      context: context,
      icon: Icons.delete_outline_rounded,
      title: 'Delete reminder?',
      message: '"${reminder.title}" will stop.',
      confirmLabel: 'Delete',
    );
    if (confirmed != true) return;
    try {
      await _careService.deleteReminder(accessToken: widget.tokens.accessToken, reminderId: reminder.id);
      _changed();
    } catch (e) {
      if (mounted) setState(() => _error = e.toString().replaceFirst('Exception: ', ''));
    }
  }

  @override
  Widget build(BuildContext context) {
    final fromCaretakers = _fromCaretakers;
    return AuroraPage(
      child: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.only(bottom: 32),
          children: [
            PageHeader(
              eyebrow: 'FOR YOU',
              title: 'My reminders',
              titleSize: 22,
              updating: _refreshing && !_isLoading,
              leading: SquareIconButton(
                icon: Icons.arrow_back_rounded,
                tooltip: 'Back',
                onPressed: () => Navigator.of(context).pop(),
              ),
            ),
            if (_offline)
              OfflineBanner(
                hasData: _reminders.isNotEmpty,
                onRetry: _load,
                margin: const EdgeInsets.fromLTRB(20, 0, 20, 12),
              ),
            if (_error != null) ErrorBanner(message: _error!, margin: const EdgeInsets.fromLTRB(20, 0, 20, 12)),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: PrimaryButton(
                label: 'New reminder',
                icon: Icons.add_alarm_rounded,
                onPressed: _myId == null || _offline ? null : _add,
              ),
            ),
            if (_isLoading && _reminders.isEmpty)
              const Padding(padding: EdgeInsets.all(20), child: SkeletonBox(height: 120, radius: 20))
            else if (_reminders.isEmpty)
              const Padding(
                padding: EdgeInsets.only(top: 30),
                child: EmptyState(
                  icon: Icons.alarm_add_rounded,
                  title: 'No reminders yet',
                  message: 'Add medicines, meals or appointments for yourself. Your phone reminds you at the time.',
                ),
              )
            else ...[
              const CareSectionTitle('Set by me'),
              if (_mine.isEmpty)
                Padding(
                  padding: const EdgeInsets.fromLTRB(22, 0, 20, 10),
                  child: Text('You have not added any reminders yet.', style: AppText.muted(13.5)),
                )
              else
                ..._mine.map((r) => ReminderSetupCard(reminder: r, onDelete: () => _delete(r))),
              if (fromCaretakers.isNotEmpty) ...[
                const CareSectionTitle('Set by my caretakers'),
                ...fromCaretakers.map(
                  (r) => ReminderSetupCard(
                    reminder: r,
                    setBy: (r.createdByName ?? '').trim().isEmpty ? null : 'set by ${r.createdByName!.trim()}',
                  ),
                ),
              ],
            ],
          ],
        ),
      ),
    );
  }
}

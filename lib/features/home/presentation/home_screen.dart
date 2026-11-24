import 'package:just_audio/just_audio.dart';
import 'package:flutter/material.dart';

import '../../auth/auth_service.dart';
import '../../chat/chat_service.dart';
import '../../chat/data/audio_cache_service.dart';
import '../../chat/domain/chat_message.dart';
import '../../care/care_service.dart';
import '../../care/domain/care_models.dart';
import '../../care/presentation/widgets/care_widgets.dart';
import '../../care/presentation/widgets/reminder_dialog.dart';
import '../../care/presentation/screens/my_reminders_screen.dart';
import '../../../core/utils/format.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/brand_colors.dart';
import '../../../core/offline/cached_load.dart';
import '../../../core/widgets/aurora.dart';
import '../../../core/widgets/offline_banner.dart';
import '../../../core/widgets/status_chip.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({
    super.key,
    required this.tokens,
    this.conversationId,
    required this.onLogout,
    required this.onOpenAccounts,
    this.opened,
  });

  /// Fires each time this tab is opened: the page then asks the server for the latest.
  final Listenable? opened;

  final AuthTokens tokens;

  /// The user's conversation, when already known (needed to show saved data offline).
  final int? conversationId;
  final VoidCallback onLogout;
  final VoidCallback onOpenAccounts;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final ChatService _chatService = ChatService();
  final AudioCacheService _audioCacheService = AudioCacheService();
  final CareService _careService = CareService();
  late final AudioPlayer _audioPlayer;
  bool _isLoading = true;

  /// Asking the server for the latest; what is on screen meanwhile is the saved data.
  bool _refreshing = false;
  bool _loaded = false;
  bool _isPlayingAudio = false;
  int? _playingAudioMessageId;
  String? _error;

  /// The server could not be reached: what is shown is the saved data.
  bool _offline = false;
  List<ChatMessage> _upcomingTasks = const [];

  /// Today's care reminders, each with today's status only.
  List<ReminderOccurrence> _reminders = const [];

  @override
  void initState() {
    super.initState();
    _audioPlayer = AudioPlayer();
    _audioPlayer.playerStateStream.listen((state) {
      if (!mounted) {
        return;
      }

      if (state.processingState == ProcessingState.completed) {
        setState(() {
          _isPlayingAudio = false;
          _playingAudioMessageId = null;
        });
      }
    });
    _loadUpcomingTasks();
    _audioCacheService.initialize();
    careReminderChanges.addListener(_loadReminders);
    widget.opened?.addListener(_onOpened);
  }

  void _onOpened() {
    if (!_refreshing) _loadUpcomingTasks();
  }

  @override
  void dispose() {
    careReminderChanges.removeListener(_loadReminders);
    widget.opened?.removeListener(_onOpened);
    _audioPlayer.dispose();
    super.dispose();
  }

  Future<void> _loadUpcomingTasks() async {
    setState(() {
      _isLoading = !_loaded; // the skeleton is only for the very first load
      _refreshing = true;
      _error = null;
    });

    _loadReminders();

    try {
      final conversationId =
          widget.conversationId ??
          await _chatService.createConversation(
            accessToken: widget.tokens.accessToken,
          );

      const limit = 20;
      // saved tasks show straight away (and while offline), then the server's replace them
      final offline = await loadCachedThenFresh<List<ChatMessage>>(
        fetch: ({required cacheOnly}) => _chatService.getMessages(
          accessToken: widget.tokens.accessToken,
          conversationId: conversationId,
          limit: limit,
          offset: 0,
          cacheOnly: cacheOnly,
        ),
        onData: (messages, {required fromCache}) {
          if (!mounted) return;
          setState(() {
            _upcomingTasks = _upcomingFrom(messages);
            _isLoading = false;
            _loaded = true;
          });
        },
      );
      if (mounted) setState(() => _offline = offline);
    } catch (e) {
      if (mounted) {
        setState(() {
          _offline = isNetworkError(e);
          _error = _offline
              ? null
              : e.toString().replaceFirst('Exception: ', '');
        });
      }
    } finally {
      if (mounted) {
        setState(() {
          _isLoading = false;
          _refreshing = false;
        });
      }
    }
  }

  /// Memories whose date is today or later, soonest first.
  List<ChatMessage> _upcomingFrom(List<ChatMessage> messages) {
    final today = DateTime.now();
    final todayOnly = DateTime(today.year, today.month, today.day);

    final upcoming =
        messages.where((message) {
          final start = message.actionDateStart;
          if (start == null) {
            return false;
          }

          final startDay = DateTime(start.year, start.month, start.day);
          return !startDay.isBefore(todayOnly);
        }).toList()..sort((a, b) {
          final aStart = a.actionDateStart ?? a.createdAt;
          final bStart = b.actionDateStart ?? b.createdAt;
          final compare = aStart.compareTo(bStart);
          if (compare != 0) {
            return compare;
          }
          return a.createdAt.compareTo(b.createdAt);
        });
    return upcoming;
  }

  /// Today's reminders with today's status; a failure here shouldn't hide the rest of home.
  Future<void> _loadReminders() async {
    try {
      final offline = await loadCachedThenFresh<List<ReminderOccurrence>>(
        fetch: ({required cacheOnly}) => _careService.getSchedule(
          accessToken: widget.tokens.accessToken,
          cacheOnly: cacheOnly,
        ),
        onData: (today, {required fromCache}) {
          today.sort((a, b) => a.scheduledFor.compareTo(b.scheduledFor));
          if (mounted) setState(() => _reminders = today);
        },
      );
      if (mounted && offline) setState(() => _offline = true);
    } catch (_) {
      // keep whatever was shown before
    }
  }

  void _openMyReminders() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => MyRemindersScreen(tokens: widget.tokens),
      ),
    );
  }

  /// Reminders are confirmed from the reminder screen, never changed in place.
  Future<void> _openReminder(ReminderOccurrence occurrence) async {
    final updated = await showCareReminderDialog(
      context: context,
      tokens: widget.tokens,
      occurrence: occurrence,
    );
    if (updated == null || !mounted) return;
    setState(() {
      _reminders = [
        for (final r in _reminders)
          r.reminderId == updated.reminderId &&
                  r.scheduledFor == updated.scheduledFor
              ? updated
              : r,
      ];
    });
  }

  Future<void> _playTaskAudio(ChatMessage task) async {
    if (!task.isAudio || task.audioFileId == null) {
      return;
    }

    if (_playingAudioMessageId == task.id) {
      await _audioPlayer.stop();
      if (mounted) {
        setState(() {
          _isPlayingAudio = false;
          _playingAudioMessageId = null;
        });
      }
      return;
    }

    try {
      if (mounted) {
        setState(() {
          _isPlayingAudio = true;
          _playingAudioMessageId = task.id;
          _error = null;
        });
      }

      final audioUri = _chatService.buildAudioMessageUri(task.id);
      final filePath = await _audioCacheService.getOrDownloadAudio(
        task.id,
        audioUri,
        headers: _chatService.authHeaders(widget.tokens.accessToken),
      );

      await _audioPlayer.setFilePath(filePath);
      await _audioPlayer.play();
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = e.toString().replaceFirst('Exception: ', '');
          _isPlayingAudio = false;
          _playingAudioMessageId = null;
        });
      }
    }
  }

  // ── Helpers for the new layout ─────────────────────────────────────────────

  static const _months = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];
  static const _weekdays = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
  static const _weekdaysLong = [
    'Monday',
    'Tuesday',
    'Wednesday',
    'Thursday',
    'Friday',
    'Saturday',
    'Sunday',
  ];

  DateTime _dayOf(DateTime d) => DateTime(d.year, d.month, d.day);

  int _daysFromToday(DateTime d) =>
      _dayOf(d).difference(_dayOf(DateTime.now())).inDays;

  String _greeting() {
    final hour = DateTime.now().hour;
    if (hour < 12) return 'Good morning';
    if (hour < 17) return 'Good afternoon';
    return 'Good evening';
  }

  String _timeLabel(DateTime d) {
    if (d.hour == 0 && d.minute == 0) return 'All day';
    final hour = d.hour % 12 == 0 ? 12 : d.hour % 12;
    final minute = d.minute.toString().padLeft(2, '0');
    return '$hour:$minute ${d.hour >= 12 ? 'PM' : 'AM'}';
  }

  String _whenLabel(DateTime d) {
    final days = _daysFromToday(d);
    final day = days == 0
        ? 'Today'
        : days == 1
        ? 'Tomorrow'
        : _weekdays[d.weekday - 1];
    return '$day · ${_timeLabel(d)}';
  }

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final name = widget.tokens.userName.trim();
    final firstName = name.isEmpty
        ? 'there'
        : displayLabel(name.split(' ').first);

    return AuroraPage(
      child: RefreshIndicator(
        onRefresh: _loadUpcomingTasks,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: EdgeInsets.only(bottom: navClearance(context)),
          children: [
            PageHeader(
              eyebrow:
                  '${_weekdaysLong[now.weekday - 1].toUpperCase()} · ${now.day} ${_months[now.month - 1].toUpperCase()}',
              title: _greeting(),
              titleSize: 20,
              updating: _refreshing && !_isLoading,
              subtitle: Text(
                firstName,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppText.heading(
                  17,
                  weight: FontWeight.w700,
                  color: BrandColors.blue,
                ),
              ),
              // tap your avatar to switch to someone you care for
              leading: GestureDetector(
                onTap: widget.onOpenAccounts,
                child: _Avatar(
                  initial: name.isEmpty ? 'E' : name[0].toUpperCase(),
                ),
              ),
              actions: [
                SquareIconButton(
                  icon: Icons.refresh_rounded,
                  tooltip: 'Refresh',
                  onPressed: _refreshing ? null : _loadUpcomingTasks,
                ),
              ],
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: _TodayCard(
                loading: _isLoading,
                tasks: _upcomingTasks,
                daysFromToday: _daysFromToday,
              ),
            ),
            if (_offline) ...[
              const SizedBox(height: 14),
              OfflineBanner(
                hasData: _upcomingTasks.isNotEmpty || _reminders.isNotEmpty,
                onRetry: _loadUpcomingTasks,
                margin: const EdgeInsets.symmetric(horizontal: 20),
              ),
            ],
            if (_error != null) ...[
              const SizedBox(height: 14),
              ErrorBanner(
                message: _error!,
                margin: const EdgeInsets.symmetric(horizontal: 20),
              ),
            ],
            _SectionTitle(
              title: 'Upcoming',
              trailing: _upcomingTasks.isEmpty
                  ? null
                  : '${_upcomingTasks.length} planned',
            ),
            if (_isLoading)
              ...List.generate(3, (_) => const _EventSkeleton())
            else if (_upcomingTasks.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: AuroraCard(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 20,
                    vertical: 24,
                  ),
                  child: Column(
                    children: [
                      const Icon(
                        Icons.event_available_rounded,
                        size: 34,
                        color: BrandColors.blue,
                      ),
                      const SizedBox(height: 10),
                      Text(
                        'Nothing coming up',
                        style: AppText.heading(16, weight: FontWeight.w700),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'Memories with a date, like “dentist on Friday at 5”, show up here.',
                        textAlign: TextAlign.center,
                        style: AppText.muted(13.5).copyWith(height: 1.5),
                      ),
                    ],
                  ),
                ),
              )
            else
              ..._upcomingTasks.map((task) {
                final when = task.actionDateStart ?? task.createdAt;
                final labels = parseLabels(task.labels);
                final style = CategoryStyle.of(
                  labels.isEmpty ? 'other' : labels.first,
                );
                final playing =
                    _playingAudioMessageId == task.id && _isPlayingAudio;
                return AuroraCard(
                  margin: const EdgeInsets.fromLTRB(20, 0, 20, 10),
                  padding: const EdgeInsets.all(12),
                  radius: 18,
                  onTap: task.isAudio ? () => _playTaskAudio(task) : null,
                  child: Row(
                    children: [
                      Container(
                        width: 52,
                        height: 54,
                        decoration: BoxDecoration(
                          color: style.soft,
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Text(
                              _months[when.month - 1].toUpperCase(),
                              style: AppText.text(
                                10,
                                weight: FontWeight.w800,
                                color: style.color,
                              ).copyWith(letterSpacing: 0.8),
                            ),
                            Text(
                              '${when.day}'.padLeft(2, '0'),
                              style: AppText.heading(19, color: style.color),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              task.content,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: AppText.text(
                                14.5,
                                weight: FontWeight.w600,
                                height: 1.3,
                              ),
                            ),
                            const SizedBox(height: 6),
                            Wrap(
                              spacing: 8,
                              runSpacing: 4,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    const Icon(
                                      Icons.schedule_rounded,
                                      size: 13,
                                      color: BrandColors.textMuted,
                                    ),
                                    const SizedBox(width: 4),
                                    Text(
                                      _whenLabel(when),
                                      style: AppText.muted(12),
                                    ),
                                  ],
                                ),
                                if (labels.isNotEmpty)
                                  CategoryTag(labels.first),
                                ProgressStatusChip(
                                  key: ValueKey('memory-status-${task.id}'),
                                  status: task.status,
                                  onChange: (s) =>
                                      _careService.updateMemoryStatus(
                                        accessToken: widget.tokens.accessToken,
                                        messageId: task.id,
                                        status: s,
                                      ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                      if (task.isAudio) ...[
                        const SizedBox(width: 8),
                        PlayButton(
                          playing: playing,
                          onTap: () => _playTaskAudio(task),
                        ),
                      ],
                    ],
                  ),
                );
              }),
            if (!_isLoading && _reminders.isNotEmpty) ...[
              _SectionTitle(
                title: "Today's reminders",
                trailing:
                    '${_reminders.where((r) => r.isDone).length} of ${_reminders.length} done',
                onTrailingTap: _openMyReminders,
              ),
              ..._reminders.map(
                (r) => _ReminderCard(
                  key: ValueKey(
                    'reminder-${r.reminderId}-${r.scheduledFor.toIso8601String()}',
                  ),
                  occurrence: r,
                  onTap: () => _openReminder(r),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// One of today's reminders: time, title and today's status. Tap to open the reminder screen.
class _ReminderCard extends StatelessWidget {
  const _ReminderCard({
    super.key,
    required this.occurrence,
    required this.onTap,
  });

  final ReminderOccurrence occurrence;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final r = occurrence;
    final at = r.scheduledFor;
    final (color, soft) = switch (r.status) {
      OccurrenceStatus.done => (BrandColors.success, BrandColors.successSoft),
      OccurrenceStatus.missed => (BrandColors.danger, BrandColors.dangerSoft),
      OccurrenceStatus.due => (BrandColors.warning, BrandColors.warningSoft),
      OccurrenceStatus.snoozed => (
        BrandColors.catStudy,
        BrandColors.catStudySoft,
      ),
      OccurrenceStatus.upcoming => (BrandColors.blue, BrandColors.blueSoft),
    };
    final hint = switch (r.status) {
      OccurrenceStatus.done when r.respondedAt != null =>
        'Done at ${formatTime(r.respondedAt!)}',
      OccurrenceStatus.missed => 'Missed · tap to mark as done',
      OccurrenceStatus.due => 'Tap to mark as done',
      OccurrenceStatus.snoozed when r.snoozedUntil != null =>
        'Snoozed until ${formatTime(r.snoozedUntil!)}',
      _ => null,
    };

    return AuroraCard(
      margin: const EdgeInsets.fromLTRB(20, 0, 20, 10),
      padding: const EdgeInsets.all(12),
      radius: 18,
      onTap: onTap,
      child: Row(
        children: [
          Container(
            width: 52,
            height: 54,
            decoration: BoxDecoration(
              color: soft,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                FittedBox(
                  child: Text(
                    formatClock(at.hour, at.minute).split(' ').first,
                    style: AppText.heading(16, color: color),
                  ),
                ),
                Text(
                  at.hour >= 12 ? 'PM' : 'AM',
                  style: AppText.text(
                    10.5,
                    weight: FontWeight.w800,
                    color: color,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  r.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: AppText.text(
                    14.5,
                    weight: FontWeight.w600,
                    height: 1.3,
                  ),
                ),
                if (r.details != null && r.details!.isNotEmpty)
                  Text(
                    r.details!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppText.muted(12.5),
                  ),
                if (hint != null) ...[
                  const SizedBox(height: 4),
                  Text(
                    hint,
                    style: AppText.text(
                      12,
                      weight: FontWeight.w700,
                      color: color,
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: 8),
          StatusChip(r.status),
        ],
      ),
    );
  }
}

class _Avatar extends StatelessWidget {
  const _Avatar({required this.initial});

  final String initial;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 44,
      height: 44,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(14),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [BrandColors.blue, BrandColors.cyan],
        ),
      ),
      alignment: Alignment.center,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Text(
            initial,
            style: AppText.heading(18, color: BrandColors.onAccent),
          ),
          Positioned(
            right: -14,
            bottom: -14,
            child: Container(
              width: 20,
              height: 20,
              decoration: BoxDecoration(
                color: BrandColors.surface,
                shape: BoxShape.circle,
                border: Border.all(color: BrandColors.chatInputBorder),
              ),
              child: const Icon(
                Icons.swap_horiz_rounded,
                size: 13,
                color: BrandColors.blue,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle({required this.title, this.trailing, this.onTrailingTap});

  final String title;
  final String? trailing;
  final VoidCallback? onTrailingTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 24, 20, 12),
      child: Row(
        children: [
          Expanded(
            child: Text(
              title,
              style: AppText.heading(17, weight: FontWeight.w700),
            ),
          ),
          if (trailing != null)
            GestureDetector(
              onTap: onTrailingTap,
              child: Text(
                onTrailingTap == null ? trailing! : '${trailing!} ›',
                style: AppText.text(
                  13,
                  weight: FontWeight.w700,
                  color: BrandColors.blue,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Big card at the top: next memory and quick counts.
class _TodayCard extends StatelessWidget {
  const _TodayCard({
    required this.loading,
    required this.tasks,
    required this.daysFromToday,
  });

  final bool loading;
  final List<ChatMessage> tasks;
  final int Function(DateTime) daysFromToday;

  @override
  Widget build(BuildContext context) {
    final dates = tasks.map((t) => t.actionDateStart ?? t.createdAt).toList();
    final today = dates.where((d) => daysFromToday(d) == 0).length;
    final week = dates.where((d) => daysFromToday(d) < 7).length;

    Widget headline;
    String? detail;
    if (loading) {
      headline = const Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SkeletonBox(width: 220, height: 20),
          SizedBox(height: 8),
          SkeletonBox(width: 150, height: 14),
        ],
      );
    } else if (tasks.isEmpty) {
      headline = Text(
        'A quiet week. Nothing scheduled.',
        style: AppText.heading(23),
      );
    } else {
      final days = daysFromToday(dates.first);
      final base = AppText.heading(23);
      final accent = base.copyWith(color: BrandColors.blue);
      headline = Text.rich(
        days == 0
            ? TextSpan(
                children: [
                  TextSpan(text: 'Something is planned for ', style: base),
                  TextSpan(text: 'today', style: accent),
                  TextSpan(text: '.', style: base),
                ],
              )
            : days == 1
            ? TextSpan(
                children: [
                  TextSpan(text: 'Next up is ', style: base),
                  TextSpan(text: 'tomorrow', style: accent),
                  TextSpan(text: '.', style: base),
                ],
              )
            : TextSpan(
                children: [
                  TextSpan(text: 'Next up in ', style: base),
                  TextSpan(text: '$days days', style: accent),
                  TextSpan(text: '.', style: base),
                ],
              ),
      );
      detail = tasks.first.content;
    }

    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: BrandColors.surface,
        borderRadius: BorderRadius.circular(26),
        border: Border.all(color: BrandColors.chatInputBorder),
        boxShadow: const [
          BoxShadow(
            color: BrandColors.shadow,
            blurRadius: 24,
            offset: Offset(0, 10),
          ),
        ],
      ),
      child: Stack(
        children: [
          Positioned(
            right: -70,
            top: -70,
            child: _glow(220, BrandColors.haloC),
          ),
          Positioned(
            left: -60,
            bottom: -90,
            child: _glow(200, BrandColors.blueSoft),
          ),
          Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(
                      Icons.auto_awesome_rounded,
                      size: 14,
                      color: BrandColors.blue,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      'TODAY',
                      style: AppText.eyebrow(color: BrandColors.blue),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                headline,
                if (detail != null) ...[
                  const SizedBox(height: 6),
                  Text(
                    detail,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppText.muted(14),
                  ),
                ],
                const SizedBox(height: 16),
                IntrinsicHeight(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _Kpi(
                        value: loading ? '–' : '${tasks.length}',
                        label: 'Upcoming',
                      ),
                      const SizedBox(width: 8),
                      _Kpi(value: loading ? '–' : '$today', label: 'Today'),
                      const SizedBox(width: 8),
                      _Kpi(value: loading ? '–' : '$week', label: 'This week'),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _glow(double size, Color color) => Container(
    width: size,
    height: size,
    decoration: BoxDecoration(
      shape: BoxShape.circle,
      gradient: RadialGradient(colors: [color, color.withValues(alpha: 0)]),
    ),
  );
}

class _Kpi extends StatelessWidget {
  const _Kpi({required this.value, required this.label});

  final String value;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: BrandColors.chatAgentBubble,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: BrandColors.grey),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            // shrink rather than break words when the text size is large
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(value, style: AppText.heading(20)),
            ),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                label,
                maxLines: 1,
                style: AppText.muted(11.5, weight: FontWeight.w600),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _EventSkeleton extends StatelessWidget {
  const _EventSkeleton();

  @override
  Widget build(BuildContext context) {
    return const AuroraCard(
      margin: EdgeInsets.fromLTRB(20, 0, 20, 10),
      padding: EdgeInsets.all(12),
      radius: 18,
      child: Row(
        children: [
          SkeletonBox(width: 52, height: 54, radius: 14),
          SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SkeletonBox(height: 13),
                SizedBox(height: 9),
                SkeletonBox(width: 120, height: 10),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

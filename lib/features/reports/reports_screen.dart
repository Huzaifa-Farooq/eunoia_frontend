import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import '../../core/theme/brand_colors.dart';
import '../../core/utils/format.dart';
import '../../core/utils/item_status.dart';
import '../../core/offline/cached_load.dart';
import '../../core/widgets/aurora.dart';
import '../../core/widgets/offline_banner.dart';
import '../../core/widgets/status_chip.dart';
import '../auth/auth_service.dart';
import '../care/care_service.dart';
import 'report_models.dart';

const _months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
const _monthsLong = [
  'January', 'February', 'March', 'April', 'May', 'June',
  'July', 'August', 'September', 'October', 'November', 'December',
];
const _weekdays = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];

/// Daily, weekly and monthly reports of events and reminders: completed or not.
class ReportsScreen extends StatefulWidget {
  const ReportsScreen({super.key, required this.tokens, this.patientId, this.opened});

  /// Fires each time this tab is opened: the page then asks the server for the latest.
  final Listenable? opened;

  final AuthTokens tokens;

  /// Set when a caretaker views a patient's reports.
  final int? patientId;

  @override
  State<ReportsScreen> createState() => _ReportsScreenState();
}

class _ReportsScreenState extends State<ReportsScreen> {
  final CareService _careService = CareService();

  ReportPeriod _period = ReportPeriod.weekly;
  int _offset = 0;
  ProgressReport? _report;

  /// False while the report on screen is still the one for the day/week/month just left.
  bool _reportIsCurrent = false;
  bool _isLoading = true;
  String? _error;
  int _requestId = 0;

  /// The server could not be reached: the report shown is the saved one.
  bool _offline = false;

  @override
  void initState() {
    super.initState();
    _load();
    widget.opened?.addListener(_onOpened);
  }

  @override
  void dispose() {
    widget.opened?.removeListener(_onOpened);
    super.dispose();
  }

  void _onOpened() {
    if (!_isLoading) _load();
  }

  Future<void> _load() async {
    final request = ++_requestId;
    setState(() {
      _isLoading = true;
      _error = null;
    });
    try {
      // the saved report shows straight away (and while offline), then the server's replaces it
      final offline = await loadCachedThenFresh<ProgressReport>(
        fetch: ({required cacheOnly}) => _careService.getReport(
          accessToken: widget.tokens.accessToken,
          period: _period,
          offset: _offset,
          patientId: widget.patientId,
          cacheOnly: cacheOnly,
        ),
        onData: (report, {required fromCache}) {
          if (mounted && request == _requestId) {
            setState(() {
              _report = report;
              _reportIsCurrent = true;
            });
          }
        },
      );
      if (mounted && request == _requestId) setState(() => _offline = offline);
    } catch (e) {
      if (mounted && request == _requestId) {
        setState(() => _error = e.toString().replaceFirst('Exception: ', ''));
      }
    } finally {
      if (mounted && request == _requestId) setState(() => _isLoading = false);
    }
  }

  void _setPeriod(ReportPeriod period) {
    if (period == _period) return;
    setState(() {
      _period = period;
      _offset = 0;
      _report = null;
    });
    _load();
  }

  void _shift(int delta) {
    final next = _offset + delta;
    if (next > 0) return;
    setState(() {
      _offset = next;
      _reportIsCurrent = false;
    });
    _load();
  }

  String _rangeLabel() {
    final report = _report;
    if (_period == ReportPeriod.daily) {
      if (_offset == 0) return 'Today';
      if (_offset == -1) return 'Yesterday';
    }
    if (_period == ReportPeriod.weekly && _offset == 0) return 'This week';
    if (_period == ReportPeriod.monthly && _offset == 0) return 'This month';
    if (report == null) return '…';
    final s = report.start;
    final e = report.end;
    return switch (_period) {
      ReportPeriod.daily => '${_weekdays[s.weekday - 1]}, ${formatShortDate(s)}',
      ReportPeriod.weekly => s.month == e.month
          ? '${s.day} – ${e.day} ${_months[e.month - 1]}'
          : '${formatShortDate(s)} – ${formatShortDate(e)}',
      ReportPeriod.monthly => '${_monthsLong[s.month - 1]} ${s.year}',
    };
  }

  String? _rangeDetail() {
    final report = _report;
    if (report == null) return null;
    final s = report.start;
    final e = report.end;
    return switch (_period) {
      ReportPeriod.daily => _offset >= -1 ? '${_weekdays[s.weekday - 1]}, ${formatShortDate(s)}' : null,
      ReportPeriod.weekly => _offset == 0 ? '${formatShortDate(s)} – ${formatShortDate(e)}' : null,
      ReportPeriod.monthly => _offset == 0 ? '${_monthsLong[s.month - 1]} ${s.year}' : null,
    };
  }

  @override
  Widget build(BuildContext context) {
    final report = _report;
    return AuroraPage(
      child: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: EdgeInsets.only(bottom: navClearance(context)),
          children: [
            PageHeader(
              eyebrow: 'PROGRESS',
              title: 'Reports',
              updating: _isLoading && report != null && _reportIsCurrent,
              actions: [
                SquareIconButton(
                  icon: Icons.refresh_rounded,
                  tooltip: 'Refresh',
                  onPressed: _isLoading ? null : _load,
                ),
              ],
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: _PeriodTabs(value: _period, onChanged: _setPeriod),
            ),
            const SizedBox(height: 12),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: _RangeNavigator(
                label: _rangeLabel(),
                detail: _rangeDetail(),
                onPrevious: () => _shift(-1),
                onNext: _offset == 0 ? null : () => _shift(1),
              ),
            ),
            if (_offline && !_isLoading)
              OfflineBanner(
                hasData: report != null,
                onRetry: _load,
                margin: const EdgeInsets.fromLTRB(20, 14, 20, 0),
              ),
            if (_error != null)
              ErrorBanner(
                message: _error!,
                margin: const EdgeInsets.fromLTRB(20, 14, 20, 0),
                onClose: () => setState(() => _error = null),
              ),
            const SizedBox(height: 14),
            if (_isLoading && report == null)
              const _ReportSkeleton()
            else if (report == null)
              const SizedBox.shrink()
            else if (report.isEmpty)
              const Padding(
                padding: EdgeInsets.only(top: 24),
                child: EmptyState(
                  icon: Icons.insights_rounded,
                  title: 'Nothing to report',
                  message: 'No events or reminders fall in this period. Try another day, week or month.',
                ),
              )
            else
              AnimatedOpacity(
                opacity: _reportIsCurrent ? 1 : 0.5,
                duration: const Duration(milliseconds: 150),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 20),
                      child: _SummaryCard(report: report),
                    ),
                    const SizedBox(height: 12),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 20),
                      child: _BreakdownCard(
                        icon: Icons.event_rounded,
                        title: 'Events',
                        total: report.eventsTotal,
                        parts: [
                          (label: 'Completed', count: report.eventsCompleted, color: BrandColors.statusCompleted),
                          (label: 'In progress', count: report.eventsInProgress, color: BrandColors.statusInProgress),
                          (label: 'Not started', count: report.eventsNotStarted, color: BrandColors.statusNotStarted),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 20),
                      child: _BreakdownCard(
                        icon: Icons.alarm_rounded,
                        title: 'Reminders',
                        total: report.remindersTotal,
                        parts: [
                          (label: 'Completed', count: report.remindersCompleted, color: BrandColors.statusCompleted),
                          (label: 'Missed', count: report.remindersMissed, color: BrandColors.statusMissed),
                          (label: 'Pending', count: report.remindersPending, color: BrandColors.statusPending),
                        ],
                      ),
                    ),
                    if (_period != ReportPeriod.daily) ...[
                      const _SectionTitle('Day by day'),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 20),
                        child: _DayBars(days: report.days, monthly: _period == ReportPeriod.monthly),
                      ),
                    ],
                    if (report.events.isNotEmpty) ...[
                      _SectionTitle('Events', trailing: '${report.eventsCompleted}/${report.eventsTotal} done'),
                      ...report.events.map(
                        (e) => _EventRow(
                          event: e,
                          onStatusChange: (s) async {
                            await _careService.updateMemoryStatus(
                              accessToken: widget.tokens.accessToken,
                              messageId: e.id,
                              status: s,
                            );
                            _load();
                          },
                        ),
                      ),
                    ],
                    if (report.reminders.isNotEmpty) ...[
                      _SectionTitle('Reminders', trailing: '${report.remindersCompleted}/${report.remindersTotal} done'),
                      if (_period == ReportPeriod.daily)
                        ...report.reminders.map((r) => _ReminderOccurrenceRow(item: r))
                      else
                        ..._groupReminders(report.reminders).map((g) => _ReminderGroupRow(group: g)),
                    ],
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}

typedef _ReminderGroup = ({String title, int completed, int missed, int pending});

List<_ReminderGroup> _groupReminders(List<ReportReminder> items) {
  final byId = <int, List<ReportReminder>>{};
  for (final r in items) {
    byId.putIfAbsent(r.reminderId, () => []).add(r);
  }
  return byId.values
      .map((list) => (
            title: list.first.title,
            completed: list.where((r) => r.result == ReminderResult.completed).length,
            missed: list.where((r) => r.result == ReminderResult.missed).length,
            pending: list.where((r) => r.result == ReminderResult.pending).length,
          ))
      .toList();
}

class _PeriodTabs extends StatelessWidget {
  const _PeriodTabs({required this.value, required this.onChanged});

  final ReportPeriod value;
  final ValueChanged<ReportPeriod> onChanged;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: BrandColors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: BrandColors.grey),
      ),
      child: Row(
        children: [
          for (final p in ReportPeriod.values)
            Expanded(
              child: Semantics(
                selected: p == value,
                button: true,
                child: GestureDetector(
                  onTap: () => onChanged(p),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 180),
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    decoration: BoxDecoration(
                      color: p == value ? BrandColors.blue : BrandColors.transparent,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    alignment: Alignment.center,
                    child: Text(
                      p.label,
                      style: AppText.text(
                        13.5,
                        weight: FontWeight.w700,
                        color: p == value ? BrandColors.onAccent : BrandColors.textMuted,
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _RangeNavigator extends StatelessWidget {
  const _RangeNavigator({required this.label, required this.detail, required this.onPrevious, required this.onNext});

  final String label;
  final String? detail;
  final VoidCallback? onPrevious;
  final VoidCallback? onNext;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        SquareIconButton(icon: Icons.chevron_left_rounded, tooltip: 'Previous', onPressed: onPrevious),
        Expanded(
          child: Column(
            children: [
              Text(label, textAlign: TextAlign.center, style: AppText.heading(17, weight: FontWeight.w700)),
              if (detail != null) Text(detail!, style: AppText.muted(12.5)),
            ],
          ),
        ),
        SquareIconButton(icon: Icons.chevron_right_rounded, tooltip: 'Next', onPressed: onNext),
      ],
    );
  }
}

class _SummaryCard extends StatelessWidget {
  const _SummaryCard({required this.report});

  final ProgressReport report;

  @override
  Widget build(BuildContext context) {
    final rate = report.total == 0 ? 0.0 : report.completed / report.total;
    final percent = (rate * 100).round();
    return AuroraCard(
      padding: const EdgeInsets.all(18),
      child: Row(
        children: [
          SizedBox(
            width: 84,
            height: 84,
            child: Stack(
              fit: StackFit.expand,
              children: [
                CircularProgressIndicator(
                  value: rate,
                  strokeWidth: 9,
                  strokeCap: StrokeCap.round,
                  backgroundColor: BrandColors.reportBarTrack,
                  valueColor: const AlwaysStoppedAnimation(BrandColors.statusCompleted),
                ),
                Center(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text('$percent%', style: AppText.heading(20)),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('COMPLETED', style: AppText.eyebrow(color: BrandColors.statusCompleted)),
                const SizedBox(height: 4),
                Text(
                  '${report.completed} of ${report.total} done',
                  style: AppText.heading(20),
                ),
                const SizedBox(height: 4),
                Text(
                  '${report.eventsTotal} events · ${report.remindersTotal} reminders',
                  style: AppText.muted(13),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _BreakdownCard extends StatelessWidget {
  const _BreakdownCard({required this.icon, required this.title, required this.total, required this.parts});

  final IconData icon;
  final String title;
  final int total;
  final List<({String label, int count, Color color})> parts;

  @override
  Widget build(BuildContext context) {
    return AuroraCard(
      padding: const EdgeInsets.all(16),
      radius: 20,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 18, color: BrandColors.blue),
              const SizedBox(width: 8),
              Expanded(child: Text(title, style: AppText.heading(16, weight: FontWeight.w700))),
              Text('$total total', style: AppText.muted(12.5, weight: FontWeight.w600)),
            ],
          ),
          const SizedBox(height: 12),
          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: SizedBox(
              height: 10,
              child: total == 0
                  ? const ColoredBox(color: BrandColors.reportBarTrack)
                  : Row(
                      children: [
                        for (final p in parts)
                          if (p.count > 0) Expanded(flex: p.count, child: ColoredBox(color: p.color)),
                      ],
                    ),
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              for (final p in parts)
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('${p.count}', style: AppText.heading(18, color: p.color)),
                      Row(
                        children: [
                          Container(
                            width: 8,
                            height: 8,
                            decoration: BoxDecoration(color: p.color, shape: BoxShape.circle),
                          ),
                          const SizedBox(width: 5),
                          Flexible(
                            child: Text(
                              p.label,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: AppText.muted(12, weight: FontWeight.w600),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

/// One bar per day: full height = everything that day, green = what got done.
class _DayBars extends StatelessWidget {
  const _DayBars({required this.days, required this.monthly});

  final List<ReportDay> days;
  final bool monthly;

  @override
  Widget build(BuildContext context) {
    final maxTotal = days.fold<int>(0, (m, d) => d.total > m ? d.total : m);
    const barArea = 110.0;
    final today = DateTime.now();
    return AuroraCard(
      padding: const EdgeInsets.fromLTRB(12, 16, 12, 12),
      radius: 20,
      child: Column(
        children: [
          SizedBox(
            height: barArea + 22,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                for (final d in days)
                  Expanded(
                    child: Tooltip(
                      message: '${formatShortDate(d.day)}: ${d.completed} of ${d.total} done',
                      child: Padding(
                        padding: EdgeInsets.symmetric(horizontal: monthly ? 1 : 5),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.end,
                          children: [
                            _Bar(
                              height: maxTotal == 0 ? 0 : barArea * d.total / maxTotal,
                              doneHeight: maxTotal == 0 ? 0 : barArea * d.completed / maxTotal,
                              radius: monthly ? 3 : 7,
                            ),
                            const SizedBox(height: 6),
                            SizedBox(
                              height: 16,
                              child: FittedBox(
                                fit: BoxFit.scaleDown,
                                child: Text(
                                  monthly
                                      ? (d.day.day == 1 || d.day.day % 5 == 0 ? '${d.day.day}' : '')
                                      : _weekdays[d.day.weekday - 1].substring(0, 1),
                                  style: AppText.text(
                                    11,
                                    weight: FontWeight.w700,
                                    color: _sameDay(d.day, today) ? BrandColors.blue : BrandColors.hint,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          const Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              _Legend(color: BrandColors.statusCompleted, label: 'Completed'),
              SizedBox(width: 16),
              _Legend(color: BrandColors.reportBarTrack, label: 'Not completed'),
            ],
          ),
        ],
      ),
    );
  }

  static bool _sameDay(DateTime a, DateTime b) => a.year == b.year && a.month == b.month && a.day == b.day;
}

class _Bar extends StatelessWidget {
  const _Bar({required this.height, required this.doneHeight, required this.radius});

  final double height;
  final double doneHeight;
  final double radius;

  @override
  Widget build(BuildContext context) {
    if (height == 0) {
      return Container(
        height: 3,
        decoration: BoxDecoration(color: BrandColors.reportBarTrack, borderRadius: BorderRadius.circular(radius)),
      );
    }
    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: Container(
        height: height,
        color: BrandColors.reportBarTrack,
        alignment: Alignment.bottomCenter,
        child: Container(height: doneHeight, color: BrandColors.statusCompleted),
      ),
    );
  }
}

class _Legend extends StatelessWidget {
  const _Legend({required this.color, required this.label});

  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(width: 10, height: 10, decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(3))),
        const SizedBox(width: 6),
        Text(label, style: AppText.muted(12, weight: FontWeight.w600)),
      ],
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.title, {this.trailing});

  final String title;
  final String? trailing;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 22, 20, 10),
      child: Row(
        children: [
          Expanded(child: Text(title, style: AppText.heading(17, weight: FontWeight.w700))),
          if (trailing != null)
            Text(trailing!, style: AppText.text(13, weight: FontWeight.w700, color: BrandColors.blue)),
        ],
      ),
    );
  }
}

class _EventRow extends StatelessWidget {
  const _EventRow({required this.event, required this.onStatusChange});

  final ReportEvent event;
  final Future<void> Function(ItemStatus) onStatusChange;

  @override
  Widget build(BuildContext context) {
    final e = event;
    final timeText = e.start.hour == 0 && e.start.minute == 0 ? 'All day' : formatTime(e.start);
    return AuroraCard(
      margin: const EdgeInsets.fromLTRB(20, 0, 20, 8),
      padding: const EdgeInsets.all(12),
      radius: 16,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(e.content, maxLines: 2, overflow: TextOverflow.ellipsis, style: AppText.text(14.5, weight: FontWeight.w600, height: 1.3)),
          const SizedBox(height: 6),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text('${_weekdays[e.start.weekday - 1]} ${formatShortDate(e.start)} · $timeText', style: AppText.muted(12)),
              ProgressStatusChip(key: ValueKey('report-event-${e.id}'), status: e.status, onChange: onStatusChange),
            ],
          ),
        ],
      ),
    );
  }
}

({Color color, Color soft, IconData icon}) _resultLook(ReminderResult r) => switch (r) {
      ReminderResult.completed => (
          color: BrandColors.statusCompleted,
          soft: BrandColors.statusCompletedSoft,
          icon: Icons.check_circle_rounded,
        ),
      ReminderResult.missed => (
          color: BrandColors.statusMissed,
          soft: BrandColors.statusMissedSoft,
          icon: Icons.cancel_rounded,
        ),
      ReminderResult.pending => (
          color: BrandColors.statusPending,
          soft: BrandColors.statusPendingSoft,
          icon: Icons.schedule_rounded,
        ),
    };

class _ReminderOccurrenceRow extends StatelessWidget {
  const _ReminderOccurrenceRow({required this.item});

  final ReportReminder item;

  @override
  Widget build(BuildContext context) {
    final look = _resultLook(item.result);
    return AuroraCard(
      margin: const EdgeInsets.fromLTRB(20, 0, 20, 8),
      padding: const EdgeInsets.all(12),
      radius: 16,
      child: Row(
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(color: look.soft, borderRadius: BorderRadius.circular(11)),
            child: Icon(look.icon, size: 20, color: look.color),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(item.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: AppText.text(14.5, weight: FontWeight.w600)),
                Text(formatTime(item.scheduledFor), style: AppText.muted(12)),
              ],
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
            decoration: BoxDecoration(color: look.soft, borderRadius: BorderRadius.circular(999)),
            child: Text(item.result.label, style: AppText.text(11.5, weight: FontWeight.w800, color: look.color)),
          ),
        ],
      ),
    );
  }
}

class _ReminderGroupRow extends StatelessWidget {
  const _ReminderGroupRow({required this.group});

  final _ReminderGroup group;

  @override
  Widget build(BuildContext context) {
    final g = group;
    final total = g.completed + g.missed + g.pending;
    return AuroraCard(
      margin: const EdgeInsets.fromLTRB(20, 0, 20, 8),
      padding: const EdgeInsets.all(12),
      radius: 16,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(g.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: AppText.text(14.5, weight: FontWeight.w600)),
              ),
              Text('${g.completed}/$total done', style: AppText.text(12.5, weight: FontWeight.w800, color: BrandColors.statusCompleted)),
            ],
          ),
          const SizedBox(height: 8),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: SizedBox(
              height: 7,
              child: Row(
                children: [
                  if (g.completed > 0) Expanded(flex: g.completed, child: const ColoredBox(color: BrandColors.statusCompleted)),
                  if (g.missed > 0) Expanded(flex: g.missed, child: const ColoredBox(color: BrandColors.statusMissed)),
                  if (g.pending > 0) Expanded(flex: g.pending, child: const ColoredBox(color: BrandColors.statusPending)),
                ],
              ),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            [
              '${g.completed} completed',
              if (g.missed > 0) '${g.missed} missed',
              if (g.pending > 0) '${g.pending} pending',
            ].join(' · '),
            style: AppText.muted(12),
          ),
        ],
      ),
    );
  }
}

class _ReportSkeleton extends StatelessWidget {
  const _ReportSkeleton();

  @override
  Widget build(BuildContext context) {
    return const Padding(
      padding: EdgeInsets.symmetric(horizontal: 20),
      child: Column(
        children: [
          SkeletonBox(height: 120, radius: 24),
          SizedBox(height: 12),
          SkeletonBox(height: 110, radius: 20),
          SizedBox(height: 12),
          SkeletonBox(height: 110, radius: 20),
          SizedBox(height: 12),
          SkeletonBox(height: 160, radius: 20),
        ],
      ),
    );
  }
}

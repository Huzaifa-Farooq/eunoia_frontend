import 'package:flutter/material.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/theme/brand_colors.dart';
import '../../../../core/utils/format.dart';
import '../../../../core/offline/cached_load.dart';
import '../../../../core/widgets/aurora.dart';
import '../../../../core/widgets/offline_banner.dart';
import '../../../auth/auth_service.dart';
import '../../care_service.dart';
import '../../domain/care_models.dart';
import '../widgets/care_widgets.dart';
import 'patient_shell.dart';

/// Dashboard: last activity, open alerts, today's reminders, recent memories.
class PatientOverviewScreen extends StatefulWidget {
  const PatientOverviewScreen({
    super.key,
    required this.tokens,
    required this.header,
    required this.changes,
    required this.myUserId,
    required this.onOpenTab,
    required this.onNewReminder,
  });

  final AuthTokens tokens;
  final PatientHeaderData header;
  final ValueNotifier<int> changes;
  final int? myUserId;
  final ValueChanged<int> onOpenTab;
  final VoidCallback onNewReminder;

  @override
  State<PatientOverviewScreen> createState() => _PatientOverviewScreenState();
}

class _PatientOverviewScreenState extends State<PatientOverviewScreen> {
  final CareService _careService = CareService();

  PatientOverview? _overview;
  bool _isLoading = true;

  /// Asking the server for the latest; what is on screen meanwhile is the saved data.
  bool _refreshing = false;
  bool _loaded = false;
  String? _error;

  /// The server could not be reached: what is shown is the saved data.
  bool _offline = false;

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
      // saved data shows straight away (and while offline), then the server's replaces it
      final offline = await loadCachedThenFresh<PatientOverview>(
        fetch: ({required cacheOnly}) => _careService.getOverview(
          accessToken: widget.tokens.accessToken,
          patientId: widget.header.link.userId,
          cacheOnly: cacheOnly,
        ),
        onData: (data, {required fromCache}) {
          if (!mounted) return;
          setState(() {
            _overview = data;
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

  @override
  Widget build(BuildContext context) {
    final o = _overview;
    final active = o?.lastActiveAt;

    return AuroraPage(
      child: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: EdgeInsets.only(bottom: navClearance(context)),
          children: [
            PatientPageHeader(
              data: widget.header,
              title: widget.header.name,
              updating: _refreshing && !_isLoading,
              subtitle: StatusLine(
                text: active == null ? 'No activity yet' : 'Active ${formatAgo(active)}',
                color: active != null && DateTime.now().difference(active).inHours < 6
                    ? BrandColors.success
                    : BrandColors.hint,
              ),
            ),
            if (_offline)
              OfflineBanner(hasData: _overview != null, onRetry: _load, margin: const EdgeInsets.fromLTRB(20, 0, 20, 12)),
            if (_error != null) ErrorBanner(message: _error!, margin: const EdgeInsets.fromLTRB(20, 0, 20, 12)),

            // ── Open alerts ───────────────────────────────────────────
            if (o != null && o.openAlerts > 0 && o.latestAlerts.isNotEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
                child: Material(
                  color: BrandColors.dangerSoft,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(18),
                    side: const BorderSide(color: BrandColors.danger),
                  ),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(18),
                    onTap: () => widget.onOpenTab(3),
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Row(
                        children: [
                          Container(
                            width: 40,
                            height: 40,
                            decoration: BoxDecoration(color: BrandColors.danger, borderRadius: BorderRadius.circular(12)),
                            child: Icon(
                              o.latestAlerts.first.isHelp ? Icons.sos_rounded : Icons.medication_outlined,
                              color: BrandColors.onAccent,
                              size: 21,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(o.latestAlerts.first.message,
                                    style: AppText.text(14.5, weight: FontWeight.w700, color: BrandColors.danger)),
                                Text(
                                  o.openAlerts == 1
                                      ? formatAgo(o.latestAlerts.first.createdAt)
                                      : '${formatAgo(o.latestAlerts.first.createdAt)} · ${o.openAlerts} open alerts',
                                  style: AppText.muted(12.5),
                                ),
                              ],
                            ),
                          ),
                          const Icon(Icons.chevron_right_rounded, color: BrandColors.danger),
                        ],
                      ),
                    ),
                  ),
                ),
              ),

            // ── Today's reminders ─────────────────────────────────────
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: AuroraCard(
                radius: 22,
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text("Today's reminders", style: AppText.heading(17, weight: FontWeight.w700)),
                              Text(
                                o == null
                                    ? '…'
                                    : o.remindersTotal == 0
                                        ? 'Nothing scheduled today'
                                        : '${o.remindersDone} of ${o.remindersTotal} done',
                                style: AppText.muted(13),
                              ),
                            ],
                          ),
                        ),
                        if (o != null && o.remindersTotal > 0)
                          SizedBox(
                            width: 50,
                            height: 50,
                            child: Stack(
                              alignment: Alignment.center,
                              children: [
                                CircularProgressIndicator(
                                  value: o.remindersDone / o.remindersTotal,
                                  strokeWidth: 5,
                                  color: BrandColors.success,
                                  backgroundColor: BrandColors.grey,
                                ),
                                Text('${(o.remindersDone * 100 / o.remindersTotal).round()}%',
                                    style: AppText.text(11.5, weight: FontWeight.w800)),
                              ],
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    if (_isLoading && o == null)
                      const Padding(padding: EdgeInsets.symmetric(vertical: 10), child: SkeletonBox(height: 40))
                    else if (o != null && o.todayReminders.isEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 6, bottom: 10),
                        child: GhostButton(label: 'Add a reminder', icon: Icons.add_rounded, onPressed: widget.onNewReminder),
                      )
                    else if (o != null)
                      ...o.todayReminders.map((r) => OccurrenceRow(occurrence: r)),
                  ],
                ),
              ),
            ),

            // ── Quick actions ─────────────────────────────────────────
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
              child: Row(
                children: [
                  Expanded(child: GhostButton(label: 'Reminder', icon: Icons.add_alarm_rounded, onPressed: widget.onNewReminder)),
                  const SizedBox(width: 10),
                  Expanded(
                    child: GhostButton(label: 'Memory', icon: Icons.add_comment_outlined, onPressed: () => widget.onOpenTab(2)),
                  ),
                ],
              ),
            ),

            // ── Recent memories ───────────────────────────────────────
            CareSectionTitle('Recent memories', action: 'See all', onAction: () => widget.onOpenTab(2)),
            if (o != null && o.recentMemories.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: Text('${widget.header.name} has not saved any memories yet.', style: AppText.muted(13.5)),
              )
            else if (o != null)
              ...o.recentMemories.map(
                (m) => Padding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 10),
                  child: PatientMemoryCard(
                    memory: m,
                    myUserId: widget.myUserId,
                    onStatusChange: (s) => _careService.updateMemoryStatus(
                      accessToken: widget.tokens.accessToken,
                      messageId: m.id,
                      status: s,
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

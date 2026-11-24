import 'package:flutter/material.dart';
import 'package:just_audio/just_audio.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/theme/brand_colors.dart';
import '../../../../core/utils/item_status.dart';
import '../../../../core/offline/cached_load.dart';
import '../../../../core/widgets/aurora.dart';
import '../../../../core/widgets/offline_banner.dart';
import '../../../../core/widgets/status_chip.dart';
import '../../../care/care_service.dart';
import '../../../auth/auth_service.dart';
import '../../../chat/data/audio_cache_service.dart';
import '../../timeline_service.dart';

class TimelineScreen extends StatefulWidget {
  const TimelineScreen({
    super.key,
    required this.tokens,
    required this.conversationId,
    this.opened,
  });

  /// Fires each time this tab is opened: the page then asks the server for the latest.
  final Listenable? opened;

  final AuthTokens tokens;
  final int? conversationId;

  @override
  State<TimelineScreen> createState() => _TimelineScreenState();
}

class _TimelineScreenState extends State<TimelineScreen> {
  static const int _pageSize = 20;

  final TimelineService _timelineService = TimelineService();
  final AudioCacheService _audioCacheService = AudioCacheService();
  final ScrollController _scrollController = ScrollController();

  late AudioPlayer _audioPlayer;

  int? _conversationId;
  bool _isLoading = true;

  /// Asking the server for the latest; what is on screen meanwhile is the saved data.
  bool _refreshing = false;
  bool _loaded = false;
  bool _isLoadingMore = false;
  bool _hasMore = true;
  String? _error;

  /// The server could not be reached: the memories shown are the saved ones.
  bool _offline = false;

  List<MemoryEntry> _allMemories = const [];
  String? _activeTag;
  int? _expandedId;
  int? _playingAudioMemoryId;

  @override
  void initState() {
    super.initState();
    _audioPlayer = AudioPlayer();
    _audioPlayer.playerStateStream.listen((state) {
      if (state.processingState == ProcessingState.completed && mounted) {
        setState(() => _playingAudioMemoryId = null);
      }
    });
    _scrollController.addListener(_onScroll);
    _audioCacheService.initialize();
    _conversationId = widget.conversationId;
    _bootstrap();
    widget.opened?.addListener(_onOpened);
  }

  void _onOpened() {
    if (!_refreshing && !_isLoadingMore) _loadMemories(reset: true);
  }

  @override
  void dispose() {
    widget.opened?.removeListener(_onOpened);
    _scrollController.removeListener(_onScroll);
    _scrollController.dispose();
    _audioPlayer.dispose();
    super.dispose();
  }

  Future<void> _bootstrap() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });

    try {
      if (_conversationId == null) {
        throw Exception('Conversation is not available.');
      }
      await _loadMemories(reset: true);
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = e.toString().replaceFirst('Exception: ', '');
        });
      }
    } finally {
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
      }
    }
  }

  Future<void> _loadMemories({bool reset = false}) async {
    if (_conversationId == null) return;
    if (_isLoadingMore) return;
    if (!reset && !_hasMore) return;

    setState(() {
      if (reset) {
        _isLoading = !_loaded; // the skeleton is only for the very first load
        _refreshing = true;
      } else {
        _isLoadingMore = true;
      }
      _error = null;
    });

    try {
      final offset = reset ? 0 : _allMemories.length;
      // saved memories show straight away (and while offline), then the server's replace them
      final offline = await loadCachedThenFresh<List<MemoryEntry>>(
        fetch: ({required cacheOnly}) => _timelineService.getMemories(
          accessToken: widget.tokens.accessToken,
          conversationId: _conversationId!,
          limit: _pageSize,
          offset: offset,
          cacheOnly: cacheOnly,
        ),
        onData: (fetched, {required fromCache}) {
          if (!mounted) return;
          setState(() {
            if (reset) {
              _allMemories = fetched;
              if (!fromCache) _expandedId = null;
              _isLoading = false;
              _loaded = true;
            } else {
              final fresh = {for (final m in fetched) m.id: m};
              final existingIds = _allMemories.map((e) => e.id).toSet();
              _allMemories = [
                for (final m in _allMemories) fresh[m.id] ?? m,
                ...fetched.where((m) => !existingIds.contains(m.id)),
              ];
            }
            _hasMore = fetched.length == _pageSize;
          });
        },
      );
      if (mounted) setState(() => _offline = offline);
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = e.toString().replaceFirst('Exception: ', '');
        });
      }
    } finally {
      if (mounted) {
        setState(() {
          _isLoading = false;
          _isLoadingMore = false;
          if (reset) _refreshing = false;
        });
      }
    }
  }

  void _onScroll() {
    if (!_scrollController.hasClients || _isLoadingMore || !_hasMore) return;
    final threshold = _scrollController.position.maxScrollExtent - 200;
    if (_scrollController.position.pixels >= threshold) {
      _loadMemories();
    }
  }

  Future<void> _playAudio(MemoryEntry memory) async {
    if (_playingAudioMemoryId == memory.id) {
      await _audioPlayer.stop();
      if (mounted) {
        setState(() => _playingAudioMemoryId = null);
      }
      return;
    }

    try {
      if (mounted) {
        setState(() => _playingAudioMemoryId = memory.id);
      }

      final audioUri = _timelineService.buildAudioMessageUri(memory.id);
      final filePath = await _audioCacheService.getOrDownloadAudio(
        memory.id,
        audioUri,
        headers: _timelineService.authHeaders(widget.tokens.accessToken),
      );

      await _audioPlayer.setFilePath(filePath);
      await _audioPlayer.play();
    } catch (e) {
      if (mounted) {
        setState(() {
          _playingAudioMemoryId = null;
          _error = e.toString().replaceFirst('Exception: ', '');
        });
      }
    }
  }

  void _onTapMemory(MemoryEntry entry) {
    setState(() {
      _expandedId = (_expandedId == entry.id) ? null : entry.id;
    });
  }

  List<String> get _allTags {
    final tags = <String>{};
    for (final m in _allMemories) {
      tags.addAll(m.tags);
    }
    final sorted = tags.toList()..sort();
    return sorted;
  }

  List<MemoryEntry> get _filtered {
    if (_activeTag == null) return _allMemories;
    return _allMemories.where((m) => m.tags.contains(_activeTag)).toList();
  }

  /// Memories grouped by calendar day, keeping the order the API returned them in.
  Map<DateTime, List<MemoryEntry>> get _groupedByDay {
    final map = <DateTime, List<MemoryEntry>>{};
    for (final memory in _filtered) {
      final day = DateTime(memory.createdAt.year, memory.createdAt.month, memory.createdAt.day);
      map.putIfAbsent(day, () => []).add(memory);
    }
    return map;
  }

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final count = _allMemories.length;
    final eyebrow = _isLoading
        ? '${_monthsLong[now.month - 1].toUpperCase()} ${now.year}'
        : count == 0
            ? 'NO MEMORIES YET'
            : '${_monthsLong[now.month - 1].toUpperCase()} ${now.year} · $count${_hasMore ? '+' : ''} MEMORIES';

    return AuroraPage(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          PageHeader(
            eyebrow: eyebrow,
            title: 'Timeline',
            titleSize: 28,
            updating: _refreshing && !_isLoading,
            actions: [
              SquareIconButton(
                icon: Icons.refresh_rounded,
                tooltip: 'Refresh',
                onPressed: _refreshing ? null : () => _loadMemories(reset: true),
              ),
            ],
          ),
          if (!_isLoading && _allMemories.isNotEmpty)
            _TagFilterBar(
              tags: _allTags,
              active: _activeTag,
              onSelect: (tag) => setState(() {
                _activeTag = _activeTag == tag ? null : tag;
                _expandedId = null;
              }),
              onClear: () => setState(() {
                _activeTag = null;
                _expandedId = null;
              }),
            ),
          if (_offline)
            OfflineBanner(
              hasData: _allMemories.isNotEmpty,
              onRetry: () => _loadMemories(reset: true),
              margin: const EdgeInsets.fromLTRB(20, 10, 20, 0),
            ),
          if (_error != null)
            ErrorBanner(
              message: _error!,
              margin: const EdgeInsets.fromLTRB(20, 10, 20, 0),
              onClose: () => setState(() => _error = null),
            ),
          Expanded(
            child: _isLoading
                ? const _LoadingSkeleton()
                : _filtered.isEmpty
                    ? Padding(
                        padding: EdgeInsets.only(bottom: navClearance(context) - 40),
                        child: _activeTag != null
                            ? EmptyState(
                                icon: Icons.filter_alt_outlined,
                                title: 'No memories tagged “${displayLabel(_activeTag!)}”',
                                message: 'Try a different tag or clear the filter.',
                                action: SizedBox(
                                  width: 200,
                                  child: GhostButton(
                                    label: 'Clear filter',
                                    onPressed: () => setState(() => _activeTag = null),
                                  ),
                                ),
                              )
                            : const EmptyState(
                                icon: Icons.inbox_outlined,
                                title: 'No memories yet',
                                message: 'Start chatting to log your first memory. Everything you save shows up here, by day.',
                              ),
                      )
                    : RefreshIndicator(
                        onRefresh: () => _loadMemories(reset: true),
                        child: _TimelineList(
                          grouped: _groupedByDay,
                          expandedId: _expandedId,
                          playingMemoryId: _playingAudioMemoryId,
                          loadingMore: _isLoadingMore,
                          onTap: _onTapMemory,
                          onPlayAudio: _playAudio,
                          onStatusChange: (m, s) => CareService().updateMemoryStatus(
                            accessToken: widget.tokens.accessToken,
                            messageId: m.id,
                            status: s,
                          ),
                          scrollController: _scrollController,
                        ),
                      ),
          ),
        ],
      ),
    );
  }
}

const _monthsShort = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
const _monthsLong = [
  'January', 'February', 'March', 'April', 'May', 'June',
  'July', 'August', 'September', 'October', 'November', 'December',
];
const _weekdaysShort = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];

class _TagFilterBar extends StatelessWidget {
  const _TagFilterBar({
    required this.tags,
    required this.active,
    required this.onSelect,
    required this.onClear,
  });

  final List<String> tags;
  final String? active;
  final void Function(String) onSelect;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 40,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 20),
        children: [
          _FilterPill(label: 'All', isActive: active == null, onTap: onClear),
          ...tags.map(
            (tag) => Padding(
              padding: const EdgeInsets.only(left: 8),
              child: _FilterPill(
                label: tag,
                dotColor: CategoryStyle.of(tag).color,
                isActive: active == tag,
                onTap: () => onSelect(tag),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _FilterPill extends StatelessWidget {
  const _FilterPill({required this.label, required this.isActive, required this.onTap, this.dotColor});

  final String label;
  final bool isActive;
  final VoidCallback onTap;
  final Color? dotColor;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: const EdgeInsets.symmetric(horizontal: 14),
        decoration: BoxDecoration(
          color: isActive ? BrandColors.navy : BrandColors.surface,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: isActive ? BrandColors.navy : BrandColors.grey),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (dotColor != null) ...[
              Container(
                width: 7,
                height: 7,
                decoration: BoxDecoration(color: isActive ? BrandColors.onAccent : dotColor, shape: BoxShape.circle),
              ),
              const SizedBox(width: 7),
            ],
            Text(
              displayLabel(label),
              style: AppText.text(13, weight: FontWeight.w700, color: isActive ? BrandColors.onAccent : BrandColors.textMuted),
            ),
          ],
        ),
      ),
    );
  }
}

class _TimelineList extends StatelessWidget {
  const _TimelineList({
    required this.grouped,
    required this.expandedId,
    required this.playingMemoryId,
    required this.loadingMore,
    required this.onTap,
    required this.onPlayAudio,
    required this.onStatusChange,
    required this.scrollController,
  });

  final Map<DateTime, List<MemoryEntry>> grouped;
  final int? expandedId;
  final int? playingMemoryId;
  final bool loadingMore;
  final void Function(MemoryEntry) onTap;
  final void Function(MemoryEntry) onPlayAudio;
  final Future<void> Function(MemoryEntry, ItemStatus) onStatusChange;
  final ScrollController scrollController;

  @override
  Widget build(BuildContext context) {
    final days = grouped.entries.toList();

    return ListView.builder(
      controller: scrollController,
      physics: const AlwaysScrollableScrollPhysics(),
      padding: EdgeInsets.fromLTRB(20, 14, 20, navClearance(context)),
      itemCount: days.length + (loadingMore ? 1 : 0),
      itemBuilder: (context, index) {
        if (index == days.length) {
          return const Padding(
            padding: EdgeInsets.symmetric(vertical: 16),
            child: Center(child: SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2))),
          );
        }
        final day = days[index];
        return Padding(
          padding: const EdgeInsets.only(bottom: 14),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _DayColumn(day: day.key),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  children: day.value
                      .map(
                        (memory) => Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: _MemoryCard(
                            memory: memory,
                            isExpanded: expandedId == memory.id,
                            isPlaying: playingMemoryId == memory.id,
                            onTap: () => onTap(memory),
                            onPlayAudio: () => onPlayAudio(memory),
                            onStatusChange: (s) => onStatusChange(memory, s),
                          ),
                        ),
                      )
                      .toList(),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

/// Big day number on the left of each day's memories.
class _DayColumn extends StatelessWidget {
  const _DayColumn({required this.day});

  final DateTime day;

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final diff = today.difference(day).inDays;
    final isToday = diff == 0;
    final label = isToday
        ? 'TODAY'
        : diff == 1
            ? 'YDAY'
            : _weekdaysShort[day.weekday - 1].toUpperCase();
    final showMonth = day.month != now.month || day.year != now.year;

    return SizedBox(
      width: 46,
      child: Padding(
        padding: const EdgeInsets.only(top: 4),
        child: Column(
          children: [
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                day.day.toString().padLeft(2, '0'),
                style: AppText.heading(26, color: isToday ? BrandColors.blue : BrandColors.navy),
              ),
            ),
            const SizedBox(height: 2),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(label, maxLines: 1, style: AppText.eyebrow(color: BrandColors.hint).copyWith(fontSize: 10.5)),
            ),
            if (showMonth)
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(_monthsShort[day.month - 1].toUpperCase(),
                    maxLines: 1, style: AppText.eyebrow(color: BrandColors.hint).copyWith(fontSize: 10.5)),
              ),
          ],
        ),
      ),
    );
  }
}

class _MemoryCard extends StatelessWidget {
  const _MemoryCard({
    required this.memory,
    required this.isExpanded,
    required this.isPlaying,
    required this.onTap,
    required this.onPlayAudio,
    required this.onStatusChange,
  });

  final MemoryEntry memory;
  final bool isExpanded;
  final bool isPlaying;
  final VoidCallback onTap;
  final VoidCallback onPlayAudio;
  final Future<void> Function(ItemStatus) onStatusChange;

  @override
  Widget build(BuildContext context) {
    return AuroraCard(
      radius: 18,
      padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
      borderColor: isExpanded ? BrandColors.blue : BrandColors.grey,
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                '${_formatTime(memory.createdAt)} · ${memory.isAudio ? 'VOICE' : 'TEXT'}',
                style: AppText.eyebrow().copyWith(fontSize: 11, letterSpacing: 0.4),
              ),
              const Spacer(),
              AnimatedRotation(
                turns: isExpanded ? 0.5 : 0,
                duration: const Duration(milliseconds: 220),
                child: Icon(
                  Icons.keyboard_arrow_down_rounded,
                  size: 20,
                  color: isExpanded ? BrandColors.blue : BrandColors.hint,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          if (memory.isAudio) ...[
            Container(
              padding: const EdgeInsets.fromLTRB(6, 6, 12, 6),
              decoration: BoxDecoration(color: BrandColors.blueSoft, borderRadius: BorderRadius.circular(12)),
              child: Row(
                children: [
                  PlayButton(playing: isPlaying, onTap: onPlayAudio, size: 30),
                  const SizedBox(width: 10),
                  Expanded(child: ClipRect(child: VoiceWave(bars: 24, seed: memory.id, maxHeight: 14))),
                  Text(isPlaying ? 'Playing' : 'Voice',
                      style: AppText.text(11.5, weight: FontWeight.w800, color: BrandColors.blue)),
                ],
              ),
            ),
            const SizedBox(height: 8),
          ],
          Text(
            memory.content,
            maxLines: isExpanded ? null : 3,
            overflow: isExpanded ? null : TextOverflow.ellipsis,
            style: AppText.text(14.5, height: 1.45),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              ProgressStatusChip(
                key: ValueKey('memory-status-${memory.id}'),
                status: memory.status,
                onChange: onStatusChange,
              ),
              ...memory.tags.map(CategoryTag.new),
            ],
          ),
          if (isExpanded) ...[
            const SizedBox(height: 12),
            const Divider(height: 1, color: BrandColors.grey),
            const SizedBox(height: 10),
            _DetailRow(icon: Icons.schedule_rounded, label: 'Recorded', value: _formatFullDateTime(memory.createdAt)),
            const SizedBox(height: 6),
            _DetailRow(
              icon: memory.isAudio ? Icons.mic_none_rounded : Icons.notes_rounded,
              label: 'Type',
              value: memory.isAudio ? 'Voice memo' : 'Text entry',
            ),
          ],
        ],
      ),
    );
  }
}

class _DetailRow extends StatelessWidget {
  const _DetailRow({required this.icon, required this.label, required this.value});

  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 15, color: BrandColors.hint),
        const SizedBox(width: 6),
        Text('$label  ', style: AppText.muted(12.5, weight: FontWeight.w600)),
        Expanded(child: Text(value, style: AppText.text(12.5, weight: FontWeight.w500))),
      ],
    );
  }
}

class _LoadingSkeleton extends StatelessWidget {
  const _LoadingSkeleton();

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 14, 20, 20),
      physics: const NeverScrollableScrollPhysics(),
      children: List.generate(
        4,
        (_) => const Padding(
          padding: EdgeInsets.only(bottom: 12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: 46,
                child: Column(children: [SkeletonBox(width: 32, height: 26), SizedBox(height: 6), SkeletonBox(width: 30, height: 9)]),
              ),
              SizedBox(width: 12),
              Expanded(child: SkeletonBox(height: 96, radius: 18)),
            ],
          ),
        ),
      ),
    );
  }
}

String _formatTime(DateTime dt) {
  final h = dt.hour % 12 == 0 ? 12 : dt.hour % 12;
  final m = dt.minute.toString().padLeft(2, '0');
  final ap = dt.hour < 12 ? 'AM' : 'PM';
  return '$h:$m $ap';
}

String _formatFullDateTime(DateTime dt) {
  return '${_monthsLong[dt.month - 1]} ${dt.day}, ${dt.year} at ${_formatTime(dt)}';
}

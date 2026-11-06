import 'package:flutter/material.dart';
import 'package:just_audio/just_audio.dart';

import '../../../auth/auth_service.dart';
import '../../../chat/data/audio_cache_service.dart';
import '../../timeline_service.dart';

const _kNavy = Color(0xFF0D2240);
const _kBlue = Color(0xFF1B6EC2);
const _kSky = Color(0xFF4BA3E3);
const _kBg = Color(0xFFF5F8FF);
const _kBorder = Color(0xFFD0E4F5);
const _kHint = Color(0xFF8BA3C0);
const _kWhite = Color(0xFFFFFFFF);

const _kTagColors = <String, _TagStyle>{
  'Study': _TagStyle(bg: Color(0xFFE6F1FB), fg: Color(0xFF0C447C)),
  'Work': _TagStyle(bg: Color(0xFFEDF7F0), fg: Color(0xFF2A7A44)),
  'Health': _TagStyle(bg: Color(0xFFFFF3E0), fg: Color(0xFFB05A00)),
  'Personal': _TagStyle(bg: Color(0xFFF3EEFF), fg: Color(0xFF5B2D8E)),
  'Finance': _TagStyle(bg: Color(0xFFE8F5E9), fg: Color(0xFF1B5E20)),
  'Other': _TagStyle(bg: Color(0xFFF0F0F0), fg: Color(0xFF555555)),
};

_TagStyle _tagStyle(String tag) =>
    _kTagColors[tag] ?? const _TagStyle(bg: Color(0xFFF0F0F0), fg: Color(0xFF555555));

@immutable
class _TagStyle {
  const _TagStyle({required this.bg, required this.fg});
  final Color bg;
  final Color fg;
}

class TimelineScreen extends StatefulWidget {
  const TimelineScreen({
    super.key,
    required this.tokens,
    required this.conversationId,
  });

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
  bool _isLoadingMore = false;
  bool _hasMore = true;
  String? _error;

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
  }

  @override
  void dispose() {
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
        _isLoading = true;
      } else {
        _isLoadingMore = true;
      }
      _error = null;
    });

    try {
      final offset = reset ? 0 : _allMemories.length;
      final fetched = await _timelineService.getMemories(
        accessToken: widget.tokens.accessToken,
        conversationId: _conversationId!,
        limit: _pageSize,
        offset: offset,
      );

      if (!mounted) return;

      setState(() {
        if (reset) {
          _allMemories = fetched;
          _expandedId = null;
        } else {
          final existingIds = _allMemories.map((e) => e.id).toSet();
          final merged = List<MemoryEntry>.from(_allMemories);
          for (final item in fetched) {
            if (!existingIds.contains(item.id)) {
              merged.add(item);
            }
          }
          _allMemories = merged;
        }
        _hasMore = fetched.length == _pageSize;
      });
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

  Map<String, List<MemoryEntry>> get _grouped {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final map = <String, List<MemoryEntry>>{};

    for (final memory in _filtered) {
      final d = DateTime(
        memory.createdAt.year,
        memory.createdAt.month,
        memory.createdAt.day,
      );
      final diff = today.difference(d).inDays;
      final label = diff == 0
          ? 'Today'
          : diff == 1
          ? 'Yesterday'
          : _formatDateHeader(memory.createdAt);
      map.putIfAbsent(label, () => []).add(memory);
    }

    return map;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _kBg,
      appBar: _buildAppBar(),
      body: Column(
        children: [
          if (_error != null) _ErrorBanner(message: _error!),
          if (!_isLoading && _allMemories.isNotEmpty)
            _TagFilterBar(
              tags: _allTags,
              active: _activeTag,
              onSelect: (tag) => setState(() {
                _activeTag = _activeTag == tag ? null : tag;
                _expandedId = null;
              }),
            ),
          Expanded(
            child: _isLoading
                ? const _LoadingShimmer()
                : _filtered.isEmpty
                ? _EmptyState(tag: _activeTag)
                : _TimelineList(
                    grouped: _grouped,
                    expandedId: _expandedId,
                    playingMemoryId: _playingAudioMemoryId,
                    onTap: _onTapMemory,
                    onPlayAudio: _playAudio,
                    scrollController: _scrollController,
                  ),
          ),
          if (_isLoadingMore)
            const Padding(
              padding: EdgeInsets.only(bottom: 12),
              child: SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            ),
        ],
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: _isLoading ? null : () => _loadMemories(reset: true),
        backgroundColor: _kBlue,
        foregroundColor: _kWhite,
        elevation: 2,
        child: const Icon(Icons.refresh_rounded),
      ),
    );
  }

  AppBar _buildAppBar() {
    return AppBar(
      backgroundColor: _kNavy,
      foregroundColor: _kWhite,
      elevation: 0,
      title: Row(
        children: [
          Image.asset(
            'assets/images/logo.png',
            width: 26,
            height: 26,
            errorBuilder: (_, __, ___) => const Icon(Icons.psychology, color: _kSky, size: 24),
          ),
          const SizedBox(width: 8),
          const Text(
            'Timeline',
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w600,
              color: _kWhite,
              letterSpacing: -0.2,
            ),
          ),
        ],
      ),
      actions: [
        if (_filtered.isNotEmpty)
          Center(
            child: Container(
              margin: const EdgeInsets.only(right: 16),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: _kBlue.withOpacity(0.35),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                '${_filtered.length} memories',
                style: const TextStyle(
                  fontSize: 11,
                  color: _kWhite,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
          ),
        IconButton(
          icon: const Icon(Icons.refresh_rounded, size: 20),
          onPressed: _isLoading ? null : () => _loadMemories(reset: true),
          tooltip: 'Refresh',
        ),
      ],
    );
  }
}

class _TagFilterBar extends StatelessWidget {
  const _TagFilterBar({
    required this.tags,
    required this.active,
    required this.onSelect,
  });

  final List<String> tags;
  final String? active;
  final void Function(String) onSelect;

  @override
  Widget build(BuildContext context) {
    return Container(
      color: _kWhite,
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: Row(
          children: [
            _FilterChip(
              label: 'All',
              isActive: active == null,
              color: _kBlue,
              onTap: () {
                if (active != null) onSelect(active!);
              },
            ),
            const SizedBox(width: 8),
            ...tags.map((tag) {
              final style = _tagStyle(tag);
              return Padding(
                padding: const EdgeInsets.only(right: 8),
                child: _FilterChip(
                  label: tag,
                  isActive: active == tag,
                  color: style.fg,
                  onTap: () => onSelect(tag),
                ),
              );
            }),
          ],
        ),
      ),
    );
  }
}

class _FilterChip extends StatelessWidget {
  const _FilterChip({
    required this.label,
    required this.isActive,
    required this.color,
    required this.onTap,
  });

  final String label;
  final bool isActive;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
        decoration: BoxDecoration(
          color: isActive ? color : _kWhite,
          border: Border.all(color: isActive ? color : _kBorder, width: 1.5),
          borderRadius: BorderRadius.circular(20),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w500,
            color: isActive ? _kWhite : color,
          ),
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
    required this.onTap,
    required this.onPlayAudio,
    required this.scrollController,
  });

  final Map<String, List<MemoryEntry>> grouped;
  final int? expandedId;
  final int? playingMemoryId;
  final void Function(MemoryEntry) onTap;
  final void Function(MemoryEntry) onPlayAudio;
  final ScrollController scrollController;

  @override
  Widget build(BuildContext context) {
    final sections = grouped.entries.toList();

    return ListView.builder(
      controller: scrollController,
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 100),
      itemCount: sections.length,
      itemBuilder: (context, sectionIndex) {
        final section = sections[sectionIndex];
        final label = section.key;
        final memories = section.value;
        final isLast = sectionIndex == sections.length - 1;

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _DateHeader(label: label),
            const SizedBox(height: 8),
            ...memories.asMap().entries.map((e) {
              final idx = e.key;
              final memory = e.value;
              final isLastInSection = idx == memories.length - 1;

              return _TimelineRow(
                memory: memory,
                isExpanded: expandedId == memory.id,
                isPlaying: playingMemoryId == memory.id,
                showLine: !(isLastInSection && isLast),
                onTap: () => onTap(memory),
                onPlayAudio: () => onPlayAudio(memory),
              );
            }),
            const SizedBox(height: 8),
          ],
        );
      },
    );
  }
}

class _DateHeader extends StatelessWidget {
  const _DateHeader({required this.label});
  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
          decoration: BoxDecoration(
            color: _kNavy,
            borderRadius: BorderRadius.circular(20),
          ),
          child: Text(
            label,
            style: const TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: _kWhite,
              letterSpacing: 0.3,
            ),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(child: Divider(color: _kBorder, thickness: 1)),
      ],
    );
  }
}

class _TimelineRow extends StatelessWidget {
  const _TimelineRow({
    required this.memory,
    required this.isExpanded,
    required this.isPlaying,
    required this.showLine,
    required this.onTap,
    required this.onPlayAudio,
  });

  final MemoryEntry memory;
  final bool isExpanded;
  final bool isPlaying;
  final bool showLine;
  final VoidCallback onTap;
  final VoidCallback onPlayAudio;

  @override
  Widget build(BuildContext context) {
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            width: 28,
            child: Column(
              children: [
                Container(
                  width: 12,
                  height: 12,
                  margin: const EdgeInsets.only(top: 14),
                  decoration: BoxDecoration(
                    color: isExpanded ? _kBlue : _kWhite,
                    border: Border.all(
                      color: isExpanded ? _kBlue : _kSky,
                      width: 2,
                    ),
                    shape: BoxShape.circle,
                  ),
                ),
                if (showLine)
                  Expanded(
                    child: Center(child: Container(width: 2, color: _kBorder)),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: _MemoryCard(
                memory: memory,
                isExpanded: isExpanded,
                isPlaying: isPlaying,
                onTap: onTap,
                onPlayAudio: onPlayAudio,
              ),
            ),
          ),
        ],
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
  });

  final MemoryEntry memory;
  final bool isExpanded;
  final bool isPlaying;
  final VoidCallback onTap;
  final VoidCallback onPlayAudio;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 240),
        curve: Curves.easeInOut,
        decoration: BoxDecoration(
          color: _kWhite,
          border: Border.all(
            color: isExpanded ? _kBlue : _kBorder,
            width: isExpanded ? 1.5 : 1,
          ),
          borderRadius: BorderRadius.circular(14),
          boxShadow: isExpanded
              ? [
                  BoxShadow(
                    color: _kBlue.withOpacity(0.08),
                    blurRadius: 12,
                    offset: const Offset(0, 4),
                  ),
                ]
              : [
                  BoxShadow(
                    color: _kNavy.withOpacity(0.04),
                    blurRadius: 4,
                    offset: const Offset(0, 2),
                  ),
                ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 12, 12, 0),
              child: Row(
                children: [
                  Text(
                    _formatTime(memory.createdAt),
                    style: const TextStyle(
                      fontSize: 11,
                      color: _kHint,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  const SizedBox(width: 6),
                  Text(
                    _formatShortDate(memory.createdAt),
                    style: TextStyle(
                      fontSize: 10,
                      color: _kHint.withOpacity(0.7),
                    ),
                  ),
                  const Spacer(),
                  if (memory.isAudio) ...[
                    Icon(Icons.mic_rounded, size: 14, color: _kSky),
                    const SizedBox(width: 6),
                  ],
                  AnimatedRotation(
                    turns: isExpanded ? 0.5 : 0,
                    duration: const Duration(milliseconds: 220),
                    child: Icon(
                      Icons.keyboard_arrow_down_rounded,
                      size: 18,
                      color: isExpanded ? _kBlue : _kHint,
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 6, 14, 0),
              child: Text(
                memory.content,
                maxLines: isExpanded ? null : 2,
                overflow: isExpanded ? null : TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 13,
                  height: 1.55,
                  color: _kNavy.withOpacity(0.85),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 8, 14, 12),
              child: Wrap(
                spacing: 6,
                runSpacing: 4,
                children: memory.tags.map((tag) => _TagChip(tag: tag)).toList(),
              ),
            ),
            if (isExpanded) ...[
              Divider(height: 1, color: _kBorder),
              _ExpandedDetail(
                memory: memory,
                isPlaying: isPlaying,
                onPlayAudio: onPlayAudio,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _ExpandedDetail extends StatelessWidget {
  const _ExpandedDetail({
    required this.memory,
    required this.isPlaying,
    required this.onPlayAudio,
  });

  final MemoryEntry memory;
  final bool isPlaying;
  final VoidCallback onPlayAudio;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _DetailRow(
            icon: Icons.access_time_rounded,
            label: 'Recorded',
            value: _formatFullDateTime(memory.createdAt),
          ),
          const SizedBox(height: 8),
          _DetailRow(
            icon: memory.isAudio ? Icons.mic_rounded : Icons.text_fields_rounded,
            label: 'Type',
            value: memory.isAudio ? 'Voice memo' : 'Text entry',
          ),
          const SizedBox(height: 8),
          _DetailRow(
            icon: Icons.label_outline_rounded,
            label: 'Categories',
            value: memory.tags.join(', '),
          ),
          if (memory.isAudio) ...[
            const SizedBox(height: 14),
            _ActionButton(
              icon: isPlaying ? Icons.pause_rounded : Icons.play_arrow_rounded,
              label: isPlaying ? 'Pause voice' : 'Play voice',
              color: _kBlue,
              onTap: onPlayAudio,
            ),
          ],
        ],
      ),
    );
  }
}

class _DetailRow extends StatelessWidget {
  const _DetailRow({
    required this.icon,
    required this.label,
    required this.value,
  });

  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 14, color: _kHint),
        const SizedBox(width: 6),
        Text(
          '$label:  ',
          style: const TextStyle(
            fontSize: 12,
            color: _kHint,
            fontWeight: FontWeight.w500,
          ),
        ),
        Expanded(
          child: Text(
            value,
            style: const TextStyle(fontSize: 12, color: _kNavy),
          ),
        ),
      ],
    );
  }
}

class _ActionButton extends StatelessWidget {
  const _ActionButton({
    required this.icon,
    required this.label,
    required this.color,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: color.withOpacity(0.08),
          border: Border.all(color: color.withOpacity(0.3)),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 14, color: color),
            const SizedBox(width: 5),
            Text(
              label,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w500,
                color: color,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _TagChip extends StatelessWidget {
  const _TagChip({required this.tag});
  final String tag;

  @override
  Widget build(BuildContext context) {
    final style = _tagStyle(tag);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: style.bg,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        tag,
        style: TextStyle(
          fontSize: 10,
          fontWeight: FontWeight.w600,
          color: style.fg,
          letterSpacing: 0.2,
        ),
      ),
    );
  }
}

class _LoadingShimmer extends StatefulWidget {
  const _LoadingShimmer();

  @override
  State<_LoadingShimmer> createState() => _LoadingShimmerState();
}

class _LoadingShimmerState extends State<_LoadingShimmer>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;
  late final Animation<double> _anim;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1200),
    )..repeat(reverse: true);
    _anim = CurvedAnimation(parent: _ctrl, curve: Curves.easeInOut);
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _anim,
      builder: (_, __) {
        final opacity = 0.4 + _anim.value * 0.4;
        return ListView.builder(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
          itemCount: 5,
          itemBuilder: (_, i) => Opacity(
            opacity: opacity,
            child: Container(
              height: 90,
              margin: const EdgeInsets.only(bottom: 12),
              decoration: BoxDecoration(
                color: _kBorder,
                borderRadius: BorderRadius.circular(14),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState({this.tag});
  final String? tag;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.layers_clear_outlined,
            size: 48,
            color: _kHint.withOpacity(0.5),
          ),
          const SizedBox(height: 16),
          Text(
            tag != null ? 'No memories tagged "$tag"' : 'No memories yet',
            style: const TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w500,
              color: _kHint,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            tag != null
                ? 'Try a different tag or clear the filter.'
                : 'Start chatting to log your first memory.',
            style: TextStyle(fontSize: 13, color: _kHint.withOpacity(0.7)),
          ),
        ],
      ),
    );
  }
}

class _ErrorBanner extends StatelessWidget {
  const _ErrorBanner({required this.message});
  final String message;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      color: const Color(0xFFFFE8E8),
      child: Text(
        message,
        style: const TextStyle(color: Color(0xFFB00020), fontSize: 13),
      ),
    );
  }
}

String _formatDateHeader(DateTime dt) {
  const days = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
  const months = [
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
  return '${days[dt.weekday - 1]}, ${months[dt.month - 1]} ${dt.day}';
}

String _formatShortDate(DateTime dt) {
  const months = [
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
  return '${months[dt.month - 1]} ${dt.day}, ${dt.year}';
}

String _formatTime(DateTime dt) {
  final h = dt.hour % 12 == 0 ? 12 : dt.hour % 12;
  final m = dt.minute.toString().padLeft(2, '0');
  final ap = dt.hour < 12 ? 'AM' : 'PM';
  return '$h:$m $ap';
}

String _formatFullDateTime(DateTime dt) {
  const months = [
    'January',
    'February',
    'March',
    'April',
    'May',
    'June',
    'July',
    'August',
    'September',
    'October',
    'November',
    'December',
  ];
  final h = dt.hour % 12 == 0 ? 12 : dt.hour % 12;
  final m = dt.minute.toString().padLeft(2, '0');
  final ap = dt.hour < 12 ? 'AM' : 'PM';
  return '${months[dt.month - 1]} ${dt.day}, ${dt.year} at $h:$m $ap';
}

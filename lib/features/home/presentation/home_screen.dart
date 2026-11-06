import 'package:just_audio/just_audio.dart';
import 'package:flutter/material.dart';

import '../../auth/auth_service.dart';
import '../../chat/chat_service.dart';
import '../../chat/data/audio_cache_service.dart';
import '../../chat/domain/chat_message.dart';
import '../../../core/theme/brand_colors.dart';
import '../../notifications/daily_reminder_card.dart';
import '../../notifications/event_time.dart';
import '../../notifications/notification_service.dart';
import '../../timeline/timeline_service.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({
    super.key,
    required this.tokens,
    required this.onLogout,
  });

  final AuthTokens tokens;
  final VoidCallback onLogout;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final ChatService _chatService = ChatService();
  final AudioCacheService _audioCacheService = AudioCacheService();
  late final AudioPlayer _audioPlayer;
  bool _isLoading = true;
  bool _isPlayingAudio = false;
  int? _playingAudioMessageId;
  String? _error;
  List<ChatMessage> _upcomingTasks = const [];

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
  }

  @override
  void dispose() {
    _audioPlayer.dispose();
    super.dispose();
  }

  Future<void> _loadUpcomingTasks() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });

    try {
      final conversationId = await _chatService.createConversation(
        accessToken: widget.tokens.accessToken,
      );

      const limit = 20;
      final messages = await _chatService.getMessages(
        accessToken: widget.tokens.accessToken,
        conversationId: conversationId,
        limit: limit,
        offset: 0,
      );

      final today = DateTime.now();
      final todayOnly = DateTime(today.year, today.month, today.day);

      final upcoming = messages.where((message) {
        final start = message.actionDateStart;
        if (start == null) {
          return false;
        }

        final startDay = DateTime(start.year, start.month, start.day);
        return !startDay.isBefore(todayOnly);
      }).toList()
        ..sort((a, b) {
          final aStart = a.actionDateStart ?? a.createdAt;
          final bStart = b.actionDateStart ?? b.createdAt;
          final compare = aStart.compareTo(bStart);
          if (compare != 0) {
            return compare;
          }
          return a.createdAt.compareTo(b.createdAt);
        });

      if (!mounted) {
        return;
      }

      setState(() {
        _upcomingTasks = upcoming;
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
        });
      }
    }
  }

  String _formatDate(DateTime dateTime) {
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
    return '${months[dateTime.month - 1]} ${dateTime.day}, ${dateTime.year}';
  }

  String _formatTaskDate(ChatMessage task) {
    final dateTime = task.actionDateStart ?? task.createdAt;
    final hour = dateTime.hour % 12 == 0 ? 12 : dateTime.hour % 12;
    final minute = dateTime.minute.toString().padLeft(2, '0');
    final period = dateTime.hour >= 12 ? 'PM' : 'AM';
    return '${_formatDate(dateTime)} • $hour:$minute $period';
  }

  AppBar _buildAppBar() {
    return AppBar(
      backgroundColor: BrandColors.navy,
      foregroundColor: Colors.white,
      elevation: 0,
      title: Row(
        children: [
          Image.asset(
            'assets/images/logo.png',
            width: 26,
            height: 26,
            errorBuilder: (_, __, ___) => const Icon(
              Icons.psychology,
              color: BrandColors.blue,
              size: 24,
            ),
          ),
          const SizedBox(width: 8),
          const Text(
            'Home',
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w600,
              color: Colors.white,
              letterSpacing: -0.2,
            ),
          ),
        ],
      ),
      actions: [
        if (_upcomingTasks.isNotEmpty)
          Center(
            child: Container(
              margin: const EdgeInsets.only(right: 8),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: BrandColors.blue.withOpacity(0.35),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                '${_upcomingTasks.length} upcoming',
                style: const TextStyle(
                  fontSize: 11,
                  color: Colors.white,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
          ),
        IconButton(
          icon: const Icon(Icons.refresh_rounded, size: 20),
          onPressed: _isLoading ? null : _loadUpcomingTasks,
          tooltip: 'Refresh',
        ),
      ],
    );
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

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: BrandColors.chatBackground,
      appBar: _buildAppBar(),
      body: RefreshIndicator(
        onRefresh: _loadUpcomingTasks,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.all(20),
          children: [
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(18),
                boxShadow: const [
                  BoxShadow(
                    color: Color(0x12000000),
                    blurRadius: 24,
                    offset: Offset(0, 10),
                  ),
                ],
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Welcome back, ${widget.tokens.userName.isEmpty ? 'there' : widget.tokens.userName}.',
                    style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                          color: BrandColors.navy,
                          fontWeight: FontWeight.w700,
                        ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Here are your upcoming memories for today and beyond.',
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          color: BrandColors.hint,
                        ),
                  ),
                  const SizedBox(height: 16),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: OutlinedButton(
                      onPressed: widget.onLogout,
                      child: const Text('Logout'),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            DailyReminderCard(tokens: widget.tokens),
            const SizedBox(height: 20),
            Text(
              'Upcoming Memories',
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    color: BrandColors.navy,
                    fontWeight: FontWeight.w700,
                  ),
            ),
            const SizedBox(height: 12),
            if (_isLoading)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 40),
                child: Center(child: CircularProgressIndicator()),
              )
            else if (_error != null)
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: const Color(0xFFFFE8E8),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  _error!,
                  style: const TextStyle(color: BrandColors.error),
                ),
              )
            else if (_upcomingTasks.isEmpty)
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: BrandColors.chatInputBorder),
                ),
                child: const Text(
                  'No upcoming memories found for today and beyond.',
                  style: TextStyle(color: BrandColors.hint),
                ),
              )
            else
              ..._upcomingTasks.map(
                (task) => Container(
                  margin: const EdgeInsets.only(bottom: 12),
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: BrandColors.chatInputBorder),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (task.isAudio)
                        Row(
                          children: [
                            GestureDetector(
                              onTap: () => _playTaskAudio(task),
                              child: Container(
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: BrandColors.blue.withOpacity(0.12),
                                ),
                                padding: const EdgeInsets.all(8),
                                child: Icon(
                                  _playingAudioMessageId == task.id && _isPlayingAudio
                                      ? Icons.pause
                                      : Icons.play_arrow,
                                  color: BrandColors.blue,
                                  size: 20,
                                ),
                              ),
                            ),
                            const SizedBox(width: 10),
                            const Text(
                              'Original voice',
                              style: TextStyle(
                                color: BrandColors.navy,
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      if (task.isAudio) const SizedBox(height: 10),
                      Text(
                        task.content,
                        style: const TextStyle(
                          color: BrandColors.navy,
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      if (task.isAudio) ...[
                        const SizedBox(height: 6),
                        const Text(
                          'Transcript',
                          style: TextStyle(
                            color: BrandColors.hint,
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 4),
                      ],
                      const SizedBox(height: 8),
                      Text(
                        _formatTaskDate(task),
                        style: const TextStyle(
                          color: BrandColors.hint,
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:just_audio/just_audio.dart';
import 'package:record/record.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/theme/brand_colors.dart';
import '../../../../core/offline/cached_load.dart';
import '../../../../core/widgets/aurora.dart';
import '../../../../core/widgets/offline_banner.dart';
import '../../../auth/auth_service.dart';
import '../../chat_service.dart';
import '../../data/audio_cache_service.dart';
import '../../data/message_queue.dart';
import '../../domain/chat_message.dart';
import '../widgets/message_bubble.dart';
import '../widgets/pending_message_bubble.dart';
import '../widgets/waiting_bubble.dart';
import '../../../../core/utils/item_status.dart';
import '../../../../core/widgets/status_chip.dart';
import '../../../care/care_service.dart';
import '../../../care/presentation/widgets/reminder_dialog.dart';
import '../../../notifications/notification_service.dart';

class ChatScreen extends StatefulWidget {
  const ChatScreen({
    super.key,
    required this.tokens,
    required this.conversationId,
    required this.onLogout,
    this.opened,
  });

  /// Fires each time this tab is opened: the page then asks the server for the latest.
  final Listenable? opened;

  final AuthTokens tokens;
  final int? conversationId;
  final VoidCallback onLogout;

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  static const double _cancelSlideThreshold = -70;
  static const int _pageSize = 10;
  String _selectedOperation = 'memorize';
  final CareService _careService = CareService();

  final ChatService _chatService = ChatService();
  final AudioRecorder _audioRecorder = AudioRecorder();
  final AudioCacheService _audioCacheService = AudioCacheService();
  final TextEditingController _messageController = TextEditingController();

  int? _conversationId;
  bool _isLoading = true;

  /// Asking the server for the latest; what is on screen meanwhile is the saved data.
  bool _refreshing = false;
  bool _loaded = false;
  bool _isSending = false;
  bool _isWaitingForResponse = false;
  bool _isRecording = false;
  bool _cancelRecordingOnRelease = false;
  bool _isLoadingMore = false;
  bool _hasMore = true;
  String? _pendingTextMessage;
  String? _error;

  /// The server could not be reached: the messages shown are the saved ones.
  bool _offline = false;
  List<ChatMessage> _messages = const [];
  int? _playingAudioMessageId;
  Timer? _recordTicker;
  Duration _recordElapsed = Duration.zero;
  late AudioPlayer _audioPlayer;
  final ScrollController _scrollController = ScrollController();
  final MessageQueue _queue = MessageQueue.instance;
  StreamSubscription<void>? _queueSentSub;

  @override
  void initState() {
    super.initState();
    _audioPlayer = AudioPlayer();
    _audioPlayer.playerStateStream.listen((state) {
      if (state.processingState == ProcessingState.completed) {
        if (mounted) {
          setState(() {
            _playingAudioMessageId = null;
          });
        }
      }
    });
    _scrollController.addListener(_onScroll);
    _conversationId = widget.conversationId;
    _bootstrapChat();
    widget.opened?.addListener(_onOpened);
    _audioCacheService.initialize();
    _queue.items.addListener(_onQueueChanged);
    _queue.lastError.addListener(_onQueueError);
    _queueSentSub = _queue.onSent.listen((_) {
      if (mounted) _refreshMessages();
      _syncReminders();
    });
  }

  void _onOpened() {
    if (_refreshing || _isLoadingMore || _isSending || _isWaitingForResponse || _isRecording) return;
    _refreshMessages();
  }

  /// A memory like "call mom every sunday at 5PM" also creates a reminder on the server:
  /// reload Home's reminders and re-plan the phone's alarms.
  void _syncReminders() {
    careReminderChanges.value++;
    unawaited(UpcomingNotificationService.instance.sync(widget.tokens));
  }

  void _onQueueChanged() {
    if (mounted) setState(() {});
  }

  void _onQueueError() {
    final message = _queue.lastError.value;
    if (message != null && mounted) setState(() => _error = message);
  }

  /// Messages waiting in the offline queue for this conversation, oldest first.
  List<QueuedMessage> get _queued =>
      _queue.items.value.where((m) => m.conversationId == _conversationId).toList();

  @override
  void dispose() {
    widget.opened?.removeListener(_onOpened);
    _queue.items.removeListener(_onQueueChanged);
    _queue.lastError.removeListener(_onQueueError);
    _queueSentSub?.cancel();
    _recordTicker?.cancel();
    _scrollController.removeListener(_onScroll);
    _scrollController.dispose();
    _messageController.dispose();
    _audioPlayer.dispose();
    _audioRecorder.dispose();
    super.dispose();
  }

  Future<void> _bootstrapChat() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });

    try {
      if (_conversationId == null) {
        throw Exception('Conversation is not available.');
      }
      await _loadMessages(reset: true);
    } catch (e) {
      setState(() {
        _error = _describeLoadError(e);
      });
    } finally {
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
      }
    }
  }

  Future<void> _loadMessages({bool reset = false}) async {
    if (_conversationId == null) {
      return;
    }

    if (_isLoadingMore) {
      return;
    }

    if (!reset && !_hasMore) {
      return;
    }

    setState(() {
      if (reset) {
        _isLoading = !_loaded; // the spinner is only for the very first load
        _refreshing = true;
      } else {
        _isLoadingMore = true;
      }
      _error = null;
    });

    try {
      final offset = reset ? 0 : _messages.length;
      // saved messages show straight away (and while offline), then the server's replace them
      final offline = await loadCachedThenFresh<List<ChatMessage>>(
        fetch: ({required cacheOnly}) => _chatService.getMessages(
          accessToken: widget.tokens.accessToken,
          conversationId: _conversationId!,
          limit: _pageSize,
          offset: offset,
          cacheOnly: cacheOnly,
        ),
        onData: (messages, {required fromCache}) {
          if (!mounted) return;
          setState(() {
            if (reset) {
              _messages = messages;
              _isLoading = false;
              _loaded = true;
            } else {
              final fresh = {for (final m in messages) m.id: m};
              final existingIds = _messages.map((m) => m.id).toSet();
              _messages = [
                for (final m in _messages) fresh[m.id] ?? m,
                ...messages.where((m) => !existingIds.contains(m.id)),
              ];
            }
            _hasMore = messages.length == _pageSize;
          });
        },
      );
      if (mounted) setState(() => _offline = offline);
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = _describeLoadError(e);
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

  String _describeLoadError(Object e) => isNetworkError(e)
      ? "Can't reach the server right now. New messages will be sent when you're back online."
      : e.toString().replaceFirst('Exception: ', '');

  Future<void> _refreshMessages() async {
    await _loadMessages(reset: true);
  }

  Future<List<ChatMessage>> _fetchAllConversationMessages() async {
    if (_conversationId == null) {
      return const [];
    }

    const batchSize = 50;
    var offset = 0;
    final all = <ChatMessage>[];
    final seenIds = <int>{};

    while (true) {
      final page = await _chatService.getMessages(
        accessToken: widget.tokens.accessToken,
        conversationId: _conversationId!,
        limit: batchSize,
        offset: offset,
      );

      if (page.isEmpty) {
        break;
      }

      for (final message in page) {
        if (seenIds.add(message.id)) {
          all.add(message);
        }
      }

      if (page.length < batchSize) {
        break;
      }

      offset += page.length;
    }

    return all;
  }

  Future<List<ChatMessage>> _resolveReferencedMessages(ChatMessage agentMessage) async {
    final ids = agentMessage.referencedUserMessageIds ?? const <int>[];
    if (ids.isEmpty) {
      return const [];
    }

    final loadedById = {for (final message in _messages) message.id: message};
    final missingIds = ids.where((id) => !loadedById.containsKey(id)).toList();

    if (missingIds.isNotEmpty) {
      final allMessages = await _fetchAllConversationMessages();
      for (final message in allMessages) {
        loadedById.putIfAbsent(message.id, () => message);
      }
    }

    return ids
        .map((id) => loadedById[id])
        .whereType<ChatMessage>()
        .toList();
  }

  String _formatPopupDate(DateTime dt) {
    final time = TimeOfDay.fromDateTime(dt).format(context);
    final date = MaterialLocalizations.of(context).formatMediumDate(dt);
    return '$date at $time';
  }

  Future<void> _updateMemoryStatus(int messageId, ItemStatus status) =>
      _careService.updateMemoryStatus(
        accessToken: widget.tokens.accessToken,
        messageId: messageId,
        status: status,
      );

  Future<void> _showSourcesForAgentMessage(ChatMessage agentMessage) async {
    final referencedIds = agentMessage.referencedUserMessageIds ?? const <int>[];
    if (referencedIds.isEmpty) {
      return;
    }

    setState(() {
      _error = null;
    });

    try {
      final sourceMessages = await _resolveReferencedMessages(agentMessage);
      final foundIds = sourceMessages.map((message) => message.id).toSet();
      final missingIds = referencedIds.where((id) => !foundIds.contains(id)).toList();

      if (!mounted) {
        return;
      }

      await showAuroraSheet<void>(
        context: context,
        title: 'Answer sources',
        subtitle: 'The memories used for this answer.',
        children: [
          if (sourceMessages.isEmpty)
            Text('No source messages were found for this response.', style: AppText.muted(14)),
          ...sourceMessages.map(
            (source) => Container(
              width: double.infinity,
              margin: const EdgeInsets.only(bottom: 10),
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: BrandColors.fill,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: BrandColors.grey),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Text('MESSAGE #${source.id}', style: AppText.eyebrow().copyWith(fontSize: 11)),
                      const Spacer(),
                      Flexible(
                        child: Text(_formatPopupDate(source.createdAt),
                            overflow: TextOverflow.ellipsis, style: AppText.muted(12)),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(source.content, style: AppText.text(14.5, height: 1.45)),
                  const SizedBox(height: 8),
                  ProgressStatusChip(
                    key: ValueKey('source-status-${source.id}'),
                    status: source.status,
                    onChange: (s) => _updateMemoryStatus(source.id, s),
                  ),
                  if (parseLabels(source.labels).isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Wrap(spacing: 6, runSpacing: 6, children: parseLabels(source.labels).map(CategoryTag.new).toList()),
                  ],
                ],
              ),
            ),
          ),
          if (missingIds.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Text('Could not load source IDs: ${missingIds.join(', ')}', style: AppText.muted(12)),
            ),
          const SizedBox(height: 4),
          GhostButton(label: 'Close', onPressed: () => Navigator.of(context).pop()),
        ],
      );
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = e.toString().replaceFirst('Exception: ', '');
        });
      }
    }
  }

  void _onScroll() {
    if (!_scrollController.hasClients || _isLoadingMore || !_hasMore) {
      return;
    }

    final threshold = _scrollController.position.maxScrollExtent - 200;
    if (_scrollController.position.pixels >= threshold) {
      _loadMessages();
    }
  }

  List<_ChatFeedItem> _buildFeedItems() {
    final sortedMessages = List<ChatMessage>.from(_messages)
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));

    final items = <_ChatFeedItem>[];

    for (int i = 0; i < sortedMessages.length; i++) {
      final message = sortedMessages[i];
      final currentDate = DateTime(
        message.createdAt.year,
        message.createdAt.month,
        message.createdAt.day,
      );

      items.add(_ChatFeedItem.message(message));

    // Check next message's date
    final isLastMessage = i == sortedMessages.length - 1;

    if (isLastMessage) {
      items.add(_ChatFeedItem.date(_formatDateHeader(message.createdAt)));
    } else {
      final nextMessage = sortedMessages[i + 1];
      final nextDate = DateTime(
        nextMessage.createdAt.year,
        nextMessage.createdAt.month,
        nextMessage.createdAt.day,
      );

      if (currentDate != nextDate) {
        items.add(_ChatFeedItem.date(_formatDateHeader(message.createdAt)));
      }
    }

    }

    return items;
  }

  String _formatDateHeader(DateTime dateTime) {
    return MaterialLocalizations.of(context).formatMediumDate(dateTime);
  }

  Future<void> _sendText() async {
    final text = _messageController.text.trim();
    if (text.isEmpty || _conversationId == null || _isSending || _isRecording) {
      return;
    }

    setState(() {
      _isSending = true;
      _isWaitingForResponse = true;
      _pendingTextMessage = text;
      _error = null;
    });

    try {
      _messageController.clear();
      // Keep the order: while older messages are still queued, this one waits behind them.
      if (!_queue.isEmpty) {
        await _queue.addText(conversationId: _conversationId!, operation: _selectedOperation, text: text);
        unawaited(_queue.flush());
        return;
      }
      await _chatService.sendTextMessage(
        accessToken: widget.tokens.accessToken,
        conversationId: _conversationId!,
        text: text,
        operation: _selectedOperation,
      );
      await _refreshMessages();
      _syncReminders();
    } on OfflineException {
      await _queue.addText(conversationId: _conversationId!, operation: _selectedOperation, text: text);
    } catch (e) {
      setState(() {
        _error = e.toString().replaceFirst('Exception: ', '');
      });
    } finally {
      if (mounted) {
        setState(() {
          _isSending = false;
          _isWaitingForResponse = false;
          _pendingTextMessage = null;
        });
      }
    }
  }

  Future<void> _startRecording() async {
    if (_conversationId == null || _isSending || _isRecording) {
      return;
    }

    setState(() {
      _error = null;
      _cancelRecordingOnRelease = false;
    });

    try {
      final hasPermission = await _audioRecorder.hasPermission();
      if (!hasPermission) {
        throw Exception(
          'Microphone permission is required for voice recording.',
        );
      }

      final recordingPath = _buildRecordingPath();
      await _audioRecorder.start(
        const RecordConfig(encoder: AudioEncoder.wav),
        path: recordingPath,
      );

      if (mounted) {
        setState(() {
          _isRecording = true;
          _cancelRecordingOnRelease = false;
          _recordElapsed = Duration.zero;
        });
        _recordTicker?.cancel();
        _recordTicker = Timer.periodic(const Duration(seconds: 1), (_) {
          if (mounted) setState(() => _recordElapsed += const Duration(seconds: 1));
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = e.toString().replaceFirst('Exception: ', '');
        });
      }
    }
  }

  String _buildRecordingPath() {
    final tempDir = Directory.systemTemp.path;
    final fileName = 'voice_${DateTime.now().millisecondsSinceEpoch}.wav';
    return '$tempDir/$fileName';
  }

  void _onRecordLongPressMoveUpdate(LongPressMoveUpdateDetails details) {
    if (!_isRecording) {
      return;
    }

    final shouldCancel = details.offsetFromOrigin.dx <= _cancelSlideThreshold;
    if (shouldCancel != _cancelRecordingOnRelease && mounted) {
      setState(() {
        _cancelRecordingOnRelease = shouldCancel;
      });
    }
  }

  Future<void> _onRecordLongPressEnd(LongPressEndDetails details) async {
    if (!_isRecording) {
      return;
    }

    await _stopRecording(shouldSend: !_cancelRecordingOnRelease);
  }

  Future<void> _stopRecording({required bool shouldSend}) async {
    if (!_isRecording || _conversationId == null || _isSending) {
      return;
    }

    setState(() {
      _isSending = true;
      _isWaitingForResponse = shouldSend;
      _pendingTextMessage = null;
      _error = null;
    });

    _recordTicker?.cancel();
    try {
      final recordedFilePath = await _audioRecorder.stop();

      if (mounted) {
        setState(() {
          _isRecording = false;
          _cancelRecordingOnRelease = false;
        });
      }

      if (!shouldSend) {
        if (mounted) {
          setState(() {
            _isWaitingForResponse = false;
          });
        }
        return;
      }

      if (recordedFilePath == null || recordedFilePath.isEmpty) {
        throw Exception('Recording failed. No audio file was produced.');
      }

      if (!_queue.isEmpty) {
        await _queue.addVoice(conversationId: _conversationId!, operation: _selectedOperation, audioPath: recordedFilePath);
        unawaited(_queue.flush());
        return;
      }
      try {
        await _chatService.sendVoiceMessage(
          accessToken: widget.tokens.accessToken,
          conversationId: _conversationId!,
          audioFilePath: recordedFilePath,
          operation: _selectedOperation,
        );
      } on OfflineException {
        await _queue.addVoice(conversationId: _conversationId!, operation: _selectedOperation, audioPath: recordedFilePath);
        return;
      }
      await _refreshMessages();
      _syncReminders();
    } catch (e) {
      setState(() {
        _error = e.toString().replaceFirst('Exception: ', '');
        _isRecording = false;
        _cancelRecordingOnRelease = false;
      });
    } finally {
      if (mounted) {
        setState(() {
          _isSending = false;
          _isWaitingForResponse = false;
          _pendingTextMessage = null;
        });
      }
    }
  }

  Future<void> _playAudio(int messageId, ChatMessage message) async {
    if (_playingAudioMessageId == messageId) {
      // Stop if already playing
      await _audioPlayer.stop();
      if (mounted) {
        setState(() {
          _playingAudioMessageId = null;
        });
      }
      return;
    }

    try {
      if (mounted) {
        setState(() {
          _playingAudioMessageId = messageId;
        });
      }

      final audioUri = _chatService.buildAudioMessageUri(message.id);

      // Get or download audio file and cache it
      final filePath = await _audioCacheService.getOrDownloadAudio(
        messageId,
        audioUri,
        headers: _chatService.authHeaders(widget.tokens.accessToken),
      );

      await _audioPlayer.setFilePath(filePath);
      await _audioPlayer.play();
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = e.toString().replaceFirst('Exception: ', '');
          _playingAudioMessageId = null;
        });
      }
    }
  }

  Future<void> _deleteMessage(ChatMessage message) async {
    if (_conversationId == null || _isSending) {
      return;
    }

    final confirmed = await showAuroraConfirm(
      context: context,
      icon: Icons.delete_outline_rounded,
      title: 'Delete message?',
      message: "This will permanently delete the message and its memory. This can't be undone.",
      confirmLabel: 'Delete',
    );

    if (confirmed != true) {
      return;
    }

    try {
      if (mounted) {
        setState(() {
          _isSending = true;
          _error = null;
        });
      }

      await _chatService.deleteMessage(
        accessToken: widget.tokens.accessToken,
        conversationId: _conversationId!,
        messageId: message.id,
      );

      // Optimistic local update so the UI reflects deletion immediately.
      if (mounted) {
        setState(() {
          _messages = _messages.where((m) => m.id != message.id).toList();
        });
      }

      if (message.isAudio) {
        await _audioCacheService.clearAudio(message.id);
      }

      if (_playingAudioMessageId == message.id) {
        await _audioPlayer.stop();
        if (mounted) {
          setState(() {
            _playingAudioMessageId = null;
          });
        }
      }
      await _refreshMessages();
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = e.toString().replaceFirst('Exception: ', '');
        });
      }
    } finally {
      if (mounted) {
        setState(() {
          _isSending = false;
        });
      }
    }
  }

  static const _modes = [
    (value: 'memorize', label: 'Memorize', icon: Icons.bookmark_border_rounded, hint: 'Type a memory…'),
    (value: 'recall', label: 'Recall', icon: Icons.search_rounded, hint: 'Ask about your memories…'),
    (value: 'summarize', label: 'Summarize', icon: Icons.layers_outlined, hint: 'What should I summarize?'),
  ];

  ({String value, String label, IconData icon, String hint}) get _mode =>
      _modes.firstWhere((m) => m.value == _selectedOperation, orElse: () => _modes.first);

  String get _waitingLabel {
    switch (_selectedOperation) {
      case 'recall':
        return 'Searching your memories…';
      case 'summarize':
        return 'Summarizing…';
      default:
        return 'Saving your memory…';
    }
  }

  String _formatElapsed(Duration d) =>
      '${d.inMinutes}:${(d.inSeconds % 60).toString().padLeft(2, '0')}';

  void _useSuggestion(String operation, String text) {
    setState(() => _selectedOperation = operation);
    _messageController.text = text;
    _messageController.selection = TextSelection.collapsed(offset: text.length);
  }

  @override
  Widget build(BuildContext context) {
    final keyboardOpen = MediaQuery.viewInsetsOf(context).bottom > 0;

    return AuroraPage(
      child: Column(
        children: [
          PageHeader(
            title: 'Chat',
            subtitle: StatusLine(text: '${_mode.label} mode'),
            updating: _refreshing && !_isLoading,
            actions: [
              SquareIconButton(
                icon: Icons.refresh_rounded,
                tooltip: 'Refresh',
                onPressed: _refreshing ? null : _refreshMessages,
              ),
            ],
          ),
          if (_offline) OfflineBanner(hasData: _messages.isNotEmpty, onRetry: _refreshMessages),
          if (_error != null)
            ErrorBanner(message: _error!, onClose: () => setState(() => _error = null)),
          Expanded(
            child: _isLoading
                ? const Center(child: CircularProgressIndicator())
                : (_messages.isEmpty && !_isWaitingForResponse && _pendingTextMessage == null && _queued.isEmpty)
                    ? EmptyState(
                        icon: Icons.auto_awesome_rounded,
                        title: 'Start your first memory',
                        message: 'Type or hold the mic to save a thought. Switch to Recall to ask about anything you have saved.',
                        extra: Column(
                          children: [
                            _SuggestionTile(
                              text: '“Meeting with Ali on Monday at 10”',
                              onTap: () => _useSuggestion('memorize', 'Meeting with Ali on Monday at 10'),
                            ),
                            const SizedBox(height: 8),
                            _SuggestionTile(
                              text: '“What did I do last week?”',
                              onTap: () => _useSuggestion('recall', 'What did I do last week?'),
                            ),
                          ],
                        ),
                      )
                    : ListView.builder(
                        reverse: true,
                        controller: _scrollController,
                        padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                        itemCount: _buildFeedItems().length +
                            (_isWaitingForResponse ? 1 : 0) +
                            (_pendingTextMessage != null ? 1 : 0) +
                            _queued.length,
                        itemBuilder: (context, index) {
                          var injectedItems = 0;

                          if (_isWaitingForResponse) {
                            if (index == 0) {
                              return WaitingBubble(label: _waitingLabel);
                            }
                            injectedItems += 1;
                          }

                          if (_pendingTextMessage != null) {
                            if (index == injectedItems) {
                              return PendingMessageBubble(text: _pendingTextMessage!);
                            }
                            injectedItems += 1;
                          }

                          final queued = _queued;
                          if (index < injectedItems + queued.length) {
                            // reversed list: newest queued message sits at the bottom
                            final item = queued[queued.length - 1 - (index - injectedItems)];
                            return PendingMessageBubble(
                              text: item.isVoice ? 'Voice message' : (item.text ?? ''),
                              isVoice: item.isVoice,
                              queued: true,
                            );
                          }
                          injectedItems += queued.length;

                          final feedItems = _buildFeedItems();
                          final feedItem = feedItems[index - injectedItems];

                          if (feedItem.kind == _ChatFeedItemKind.date) {
                            return _DateSeparator(label: feedItem.label!);
                          }

                          final adjustedMessage = feedItem.message!;
                          return MessageBubble(
                            message: adjustedMessage,
                            isPlaying: _playingAudioMessageId == adjustedMessage.id,
                            onPlayAudio: (messageId) => _playAudio(messageId, adjustedMessage),
                            onTap: () {
                              if (!adjustedMessage.isUser &&
                                  (adjustedMessage.referencedUserMessageIds?.isNotEmpty ?? false)) {
                                _showSourcesForAgentMessage(adjustedMessage);
                              }
                            },
                            onLongPress: () => _deleteMessage(adjustedMessage),
                            onStatusChange: _updateMemoryStatus,
                          );
                        },
                      ),
          ),
          if (_queued.isNotEmpty) _buildQueueBanner(),
          Padding(
            padding: EdgeInsets.fromLTRB(14, 4, 14, keyboardOpen ? 10 : navClearance(context)),
            child: _buildComposer(),
          ),
        ],
      ),
    );
  }

  /// "You're offline · 2 messages will be sent when you're back online  [Send now]"
  Widget _buildQueueBanner() {
    final count = _queued.length;
    return Container(
      margin: const EdgeInsets.fromLTRB(14, 4, 14, 0),
      padding: const EdgeInsets.fromLTRB(12, 6, 4, 6),
      decoration: BoxDecoration(color: BrandColors.warningSoft, borderRadius: BorderRadius.circular(14)),
      child: Row(
        children: [
          const Icon(Icons.cloud_off_rounded, size: 18, color: BrandColors.warning),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              "You're offline · $count ${count == 1 ? 'message' : 'messages'} will be sent when you're back online",
              style: AppText.text(12.5, weight: FontWeight.w700, color: BrandColors.warning),
            ),
          ),
          TextButton(
            onPressed: () => _queue.flush(),
            style: TextButton.styleFrom(foregroundColor: BrandColors.warning, visualDensity: VisualDensity.compact),
            child: Text('Send now', style: AppText.text(12.5, weight: FontWeight.w800, color: BrandColors.warning)),
          ),
        ],
      ),
    );
  }

  Widget _buildComposer() {
    final busy = _isRecording || _isWaitingForResponse;

    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: BrandColors.surface,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: BrandColors.chatInputBorder),
        boxShadow: const [BoxShadow(color: BrandColors.shadow, blurRadius: 24, offset: Offset(0, 8))],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (_isRecording)
            _RecordingPanel(
              elapsed: _formatElapsed(_recordElapsed),
              cancelling: _cancelRecordingOnRelease,
            )
          else
            Row(
              children: [
                for (final mode in _modes) ...[
                  Expanded(
                    child: _ModeChip(
                      label: mode.label,
                      icon: mode.icon,
                      selected: mode.value == _selectedOperation,
                      onTap: busy ? null : () => setState(() => _selectedOperation = mode.value),
                    ),
                  ),
                  if (mode != _modes.last) const SizedBox(width: 6),
                ],
              ],
            ),
          const SizedBox(height: 10),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: TextField(
                  controller: _messageController,
                  enabled: !busy,
                  minLines: 1,
                  maxLines: 4,
                  textInputAction: TextInputAction.send,
                  onSubmitted: (_) => _sendText(),
                  style: AppText.text(15),
                  decoration: InputDecoration(
                    hintText: _mode.hint,
                    hintStyle: AppText.text(15, color: BrandColors.hint),
                    filled: true,
                    fillColor: BrandColors.fill,
                    isDense: true,
                    contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: const BorderSide(color: BrandColors.grey),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: const BorderSide(color: BrandColors.grey),
                    ),
                    disabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: const BorderSide(color: BrandColors.grey),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: const BorderSide(color: BrandColors.blue, width: 1.5),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              _ComposerButton(
                icon: Icons.send_rounded,
                tooltip: 'Send text',
                filled: false,
                onTap: (_isSending || _isRecording) ? null : _sendText,
              ),
              const SizedBox(width: 8),
              GestureDetector(
                onLongPressStart: _isSending ? null : (details) => _startRecording(),
                onLongPressMoveUpdate: _isSending ? null : _onRecordLongPressMoveUpdate,
                onLongPressEnd: _isSending ? null : _onRecordLongPressEnd,
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 150),
                  width: 48,
                  height: 48,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(14),
                    gradient: LinearGradient(
                      colors: _isRecording
                          ? const [BrandColors.danger, BrandColors.danger]
                          : const [BrandColors.blue, BrandColors.blueBright],
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: _isRecording ? BrandColors.dangerSoft : BrandColors.glow,
                        blurRadius: _isRecording ? 0 : 16,
                        spreadRadius: _isRecording ? 6 : 0,
                        offset: _isRecording ? Offset.zero : const Offset(0, 6),
                      ),
                    ],
                  ),
                  child: const Icon(Icons.mic_rounded, color: BrandColors.onAccent),
                ),
              ),
            ],
          ),
          if (!_isRecording && !busy)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text('Hold the mic to record a voice note', style: AppText.muted(11.5)),
            ),
        ],
      ),
    );
  }
}

enum _ChatFeedItemKind { message, date }

class _ChatFeedItem {
  const _ChatFeedItem.message(this.message)
      : kind = _ChatFeedItemKind.message,
        label = null;

  const _ChatFeedItem.date(this.label)
      : kind = _ChatFeedItemKind.date,
        message = null;

  final _ChatFeedItemKind kind;
  final ChatMessage? message;
  final String? label;
}

class _DateSeparator extends StatelessWidget {
  const _DateSeparator({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Center(
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
          decoration: BoxDecoration(
            color: BrandColors.surface,
            borderRadius: BorderRadius.circular(999),
            border: Border.all(color: BrandColors.grey),
          ),
          child: Text(label, style: AppText.muted(11.5, weight: FontWeight.w700)),
        ),
      ),
    );
  }
}

class _ModeChip extends StatelessWidget {
  const _ModeChip({required this.label, required this.icon, required this.selected, this.onTap});

  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final color = selected ? BrandColors.blue : BrandColors.textMuted;
    final largeText = MediaQuery.textScalerOf(context).scale(10) > 10.5;
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        height: 36,
        decoration: BoxDecoration(
          color: selected ? BrandColors.blueSoft : BrandColors.fill,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: selected ? BrandColors.blue : BrandColors.transparent),
        ),
        padding: const EdgeInsets.symmetric(horizontal: 6),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (!largeText) ...[
              Icon(icon, size: 15, color: color),
              const SizedBox(width: 5),
            ],
            Flexible(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(label, maxLines: 1, style: AppText.text(12.5, weight: FontWeight.w700, color: color)),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ComposerButton extends StatelessWidget {
  const _ComposerButton({required this.icon, required this.tooltip, required this.filled, this.onTap});

  final IconData icon;
  final String tooltip;
  final bool filled;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Material(
        color: BrandColors.chatAgentBubble,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: const BorderSide(color: BrandColors.chatInputBorder),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: onTap,
          child: SizedBox(
            width: 48,
            height: 48,
            child: Icon(icon, size: 21, color: onTap == null ? BrandColors.hint : BrandColors.navy),
          ),
        ),
      ),
    );
  }
}

class _RecordingPanel extends StatelessWidget {
  const _RecordingPanel({required this.elapsed, required this.cancelling});

  final String elapsed;
  final bool cancelling;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(6, 4, 6, 0),
      child: Column(
        children: [
          Row(
            children: [
              Container(
                width: 9,
                height: 9,
                decoration: const BoxDecoration(color: BrandColors.danger, shape: BoxShape.circle),
              ),
              const SizedBox(width: 8),
              Text(cancelling ? 'RELEASE TO CANCEL' : 'RECORDING', style: AppText.eyebrow(color: BrandColors.danger)),
              const Spacer(),
              Text(elapsed, style: AppText.heading(20, color: BrandColors.danger)),
            ],
          ),
          const SizedBox(height: 8),
          VoiceWave(bars: 34, seed: 5, maxHeight: 22, color: cancelling ? BrandColors.hint : BrandColors.danger),
          const SizedBox(height: 6),
          Row(
            children: [
              const Icon(Icons.chevron_left_rounded, size: 18, color: BrandColors.textMuted),
              Text('Slide left to cancel', style: AppText.muted(12.5)),
              const Spacer(),
              Text('Release to send', style: AppText.muted(12.5)),
            ],
          ),
        ],
      ),
    );
  }
}

class _SuggestionTile extends StatelessWidget {
  const _SuggestionTile({required this.text, required this.onTap});

  final String text;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return AuroraCard(
      radius: 14,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      onTap: onTap,
      child: Row(
        children: [
          Expanded(child: Text(text, style: AppText.text(14))),
          const Icon(Icons.arrow_forward_rounded, size: 17, color: BrandColors.blue),
        ],
      ),
    );
  }
}

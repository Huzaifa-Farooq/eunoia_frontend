import 'dart:io';

import 'package:flutter/material.dart';
import 'package:just_audio/just_audio.dart';
import 'package:record/record.dart';

import '../../../../core/theme/brand_colors.dart';
import '../../../auth/auth_service.dart';
import '../../chat_service.dart';
import '../../data/audio_cache_service.dart';
import '../../domain/chat_message.dart';
import '../widgets/message_bubble.dart';
import '../widgets/pending_message_bubble.dart';
import '../widgets/waiting_bubble.dart';

class ChatScreen extends StatefulWidget {
  const ChatScreen({
    super.key,
    required this.tokens,
    required this.conversationId,
    required this.onLogout,
  });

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

  final ChatService _chatService = ChatService();
  final AudioRecorder _audioRecorder = AudioRecorder();
  final AudioCacheService _audioCacheService = AudioCacheService();
  final TextEditingController _messageController = TextEditingController();

  int? _conversationId;
  bool _isLoading = true;
  bool _isSending = false;
  bool _isWaitingForResponse = false;
  bool _isRecording = false;
  bool _cancelRecordingOnRelease = false;
  bool _isLoadingMore = false;
  bool _hasMore = true;
  String? _pendingTextMessage;
  String? _error;
  List<ChatMessage> _messages = const [];
  int? _playingAudioMessageId;
  late AudioPlayer _audioPlayer;
  final ScrollController _scrollController = ScrollController();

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
    _audioCacheService.initialize();
  }

  @override
  void dispose() {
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
        _error = e.toString().replaceFirst('Exception: ', '');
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
        _isLoading = true;
      } else {
        _isLoadingMore = true;
      }
      _error = null;
    });

    try {
      final messages = await _chatService.getMessages(
        accessToken: widget.tokens.accessToken,
        conversationId: _conversationId!,
        limit: _pageSize,
        offset: reset ? 0 : _messages.length,
      );

      if (mounted) {
        setState(() {
          if (reset) {
            _messages = messages;
          } else {
            final existingIds = _messages.map((message) => message.id).toSet();
            _messages = [
              ..._messages,
              ...messages.where((message) => !existingIds.contains(message.id)),
            ];
          }
          _hasMore = messages.length == _pageSize;
        });
      }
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

      await showDialog<void>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Recall/Summary Sources'),
          content: SizedBox(
            width: double.maxFinite,
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (sourceMessages.isEmpty)
                    const Text('No source messages were found for this response.'),
                  ...sourceMessages.map(
                    (source) => Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: BrandColors.fill,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: BrandColors.chatInputBorder),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Message #${source.id} • ${_formatPopupDate(source.createdAt)}',
                              style: const TextStyle(
                                fontSize: 12,
                                color: BrandColors.hint,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              source.content,
                              style: const TextStyle(
                                fontSize: 14,
                                color: BrandColors.navy,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  if (missingIds.isNotEmpty)
                    Text(
                      'Could not load source IDs: ${missingIds.join(', ')}',
                      style: const TextStyle(
                        color: BrandColors.hint,
                        fontSize: 12,
                      ),
                    ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Close'),
            ),
          ],
        ),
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
            'Chat',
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
        if (_messages.isNotEmpty)
          Center(
            child: Container(
              margin: const EdgeInsets.only(right: 8),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: BrandColors.blue.withOpacity(0.35),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                '${_messages.length} messages',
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
          onPressed: _isLoading ? null : _refreshMessages,
          tooltip: 'Refresh',
        ),
      ],
    );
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
      await _chatService.sendTextMessage(
        accessToken: widget.tokens.accessToken,
        conversationId: _conversationId!,
        text: text,
        operation: _selectedOperation,
      );
      await _refreshMessages();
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

      await _chatService.sendVoiceMessage(
        accessToken: widget.tokens.accessToken,
        conversationId: _conversationId!,
        audioFilePath: recordedFilePath,
        operation: _selectedOperation,
      );
      await _refreshMessages();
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

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete message?'),
        content: const Text(
          'This will permanently delete the message and its memory.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            style: FilledButton.styleFrom(backgroundColor: Colors.red),
            child: const Text('Delete'),
          ),
        ],
      ),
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

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: BrandColors.chatBackground,
      appBar: _buildAppBar(),
      body: Column(
        children: [
          if (_error != null)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(10),
              color: const Color(0xFFFFE8E8),
              child: Text(
                _error!,
                style: const TextStyle(color: BrandColors.error),
              ),
            ),
          if (_isRecording)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              color: const Color(0xFFE8F7EC),
              child: Text(
                _cancelRecordingOnRelease
                    ? 'Release to cancel voice message.'
                    : 'Recording... slide left to cancel, release to send.',
                style: const TextStyle(color: Color(0xFF126A30)),
              ),
            ),
          Expanded(
            child: _isLoading
                ? const Center(child: CircularProgressIndicator())
                : (_messages.isEmpty && !_isWaitingForResponse)
                ? const Center(
                    child: Text(
                      'Start chatting by sending text or voice.',
                      style: TextStyle(color: BrandColors.hint),
                    ),
                  )
                : ListView.builder(
                    reverse: true,
                    controller: _scrollController,
                    padding: const EdgeInsets.all(12),
                    itemCount:
                        _buildFeedItems().length +
                        (_isWaitingForResponse ? 1 : 0) +
                        (_pendingTextMessage != null ? 1 : 0),
                    itemBuilder: (context, index) {
                      var injectedItems = 0;

                      if (_isWaitingForResponse) {
                        if (index == 0) {
                          return const WaitingBubble();
                        }
                        injectedItems += 1;
                      }

                      if (_pendingTextMessage != null) {
                        if (index == injectedItems) {
                          return PendingMessageBubble(
                            text: _pendingTextMessage!,
                          );
                        }
                        injectedItems += 1;
                      }

                      final feedItems = _buildFeedItems();
                      final feedIndex = index - injectedItems;
                      final feedItem = feedItems[feedIndex];

                      if (feedItem.kind == _ChatFeedItemKind.date) {
                        return _DateSeparator(label: feedItem.label!);
                      }

                      final adjustedMessage = feedItem.message!;
                      return MessageBubble(
                        message: adjustedMessage,
                        isPlaying: _playingAudioMessageId == adjustedMessage.id,
                        onPlayAudio: (messageId) {
                          _playAudio(messageId, adjustedMessage);
                        },
                        onTap: () {
                          if (!adjustedMessage.isUser &&
                              (adjustedMessage.referencedUserMessageIds?.isNotEmpty ?? false)) {
                            _showSourcesForAgentMessage(adjustedMessage);
                          }
                        },
                        onLongPress: () {
                          _deleteMessage(adjustedMessage);
                        },
                      );
                    },
                  ),
          ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(10, 8, 10, 10),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Operation dropdown
                  DropdownButtonHideUnderline(
                    child: DropdownButton<String>(
                      value: _selectedOperation,
                      isDense: true,
                      dropdownColor: Colors.white,
                      style: const TextStyle(
                        color: BrandColors.navy,
                        fontWeight: FontWeight.w600,
                      ),
                      items: const [
                        DropdownMenuItem(
                          value: 'memorize',
                          child: Text('Memorize'),
                        ),
                        DropdownMenuItem(
                          value: 'recall',
                          child: Text('Recall'),
                        ),
                        DropdownMenuItem(
                          value: 'summarize',
                          child: Text('Summarize'),
                        ),
                      ],
                      onChanged: (_isRecording || _isWaitingForResponse)
                          ? null
                          : (value) {
                              if (value != null) {
                                setState(() => _selectedOperation = value);
                              }
                            },
                    ),
                  ),
                  const SizedBox(height: 4),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _messageController,
                          enabled: !_isRecording && !_isWaitingForResponse,
                          minLines: 1,
                          maxLines: 4,
                          textInputAction: TextInputAction.send,
                          onSubmitted: (_) => _sendText(),
                          decoration: InputDecoration(
                            hintText: 'Type a message',
                            hintStyle: const TextStyle(color: BrandColors.hint),
                            filled: true,
                            fillColor: BrandColors.fill,
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12),
                              borderSide: const BorderSide(color: BrandColors.chatInputBorder),
                            ),
                            enabledBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12),
                              borderSide: const BorderSide(color: BrandColors.chatInputBorder),
                            ),
                            focusedBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12),
                              borderSide: const BorderSide(color: BrandColors.blue, width: 1.4),
                            ),
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 12,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      GestureDetector(
                        onLongPressStart: _isSending
                            ? null
                            : (details) => _startRecording(),
                        onLongPressMoveUpdate: _isSending
                            ? null
                            : _onRecordLongPressMoveUpdate,
                        onLongPressEnd: _isSending
                            ? null
                            : _onRecordLongPressEnd,
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 150),
                          width: 48,
                          height: 48,
                          decoration: BoxDecoration(
                            color: _isRecording
                                ? BrandColors.chatRecording
                                : BrandColors.navy,
                            borderRadius: BorderRadius.circular(24),
                          ),
                          child: const Icon(Icons.mic, color: Colors.white),
                        ),
                      ),
                      const SizedBox(width: 6),
                      IconButton.filled(
                        onPressed: (_isSending || _isRecording)
                            ? null
                            : _sendText,
                        style: IconButton.styleFrom(
                          backgroundColor: BrandColors.blue,
                          foregroundColor: Colors.white,
                        ),
                        icon: const Icon(Icons.send),
                        tooltip: 'Send text',
                      ),
                    ],
                  ),
                ],
              ),
            ),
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
      padding: const EdgeInsets.symmetric(vertical: 14),
      child: Row(
        children: [
          const Expanded(child: Divider(color: BrandColors.hint)),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10),
            child: Text(
              label,
              style: const TextStyle(
                color: BrandColors.hint,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          const Expanded(child: Divider(color: BrandColors.hint)),
        ],
      ),
    );
  }
}

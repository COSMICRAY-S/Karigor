import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:web_socket_channel/web_socket_channel.dart';
import '../../models/chat_model.dart';
import '../../models/provider_model.dart';
import '../../services/api_service.dart';
import '../../services/auth_provider.dart';
import '../../services/language_provider.dart';
import '../../theme/app_theme.dart';
import '../../widgets/app_components.dart';
import '../../widgets/profile_avatar.dart';

class KarigorDirectChatScreen extends StatefulWidget {
  final ProviderModel? karigor;
  final int? participantId;
  final String? participantName;
  final String? participantAvatarUrl;
  final int? initialConversationId;
  final int? serviceRequestId;
  final int? bookingId;

  const KarigorDirectChatScreen({
    super.key,
    this.karigor,
    this.participantId,
    this.participantName,
    this.participantAvatarUrl,
    this.initialConversationId,
    this.serviceRequestId,
    this.bookingId,
  });

  @override
  State<KarigorDirectChatScreen> createState() =>
      _KarigorDirectChatScreenState();
}

class _KarigorDirectChatScreenState extends State<KarigorDirectChatScreen> {
  final _textController = TextEditingController();
  final _scrollController = ScrollController();

  int? _conversationId;
  List<DirectMessageModel> _messages = [];
  int _loadedPage = 1;
  bool _hasOlder = false;
  bool _isLoading = true;
  bool _isLoadingOlder = false;
  bool _isWsConnected = false;
  String? _error;

  WebSocketChannel? _channel;
  StreamSubscription? _wsSub;
  Timer? _pollTimer;
  Timer? _reconnectTimer;
  int _clientSeq = 0;

  String get _peerName =>
      widget.karigor?.name ?? widget.participantName ?? 'User';
  String? get _peerAvatar =>
      widget.karigor?.avatarUrl ?? widget.participantAvatarUrl;

  @override
  void initState() {
    super.initState();
    _conversationId = widget.initialConversationId;
    _initConversation();
  }

  @override
  void dispose() {
    _pollTimer?.cancel();
    _reconnectTimer?.cancel();
    _wsSub?.cancel();
    _channel?.sink.close();
    _textController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _initConversation() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });

    try {
      if (_conversationId == null) {
        final peerId = widget.karigor?.id ?? widget.participantId;
        if (peerId == null) throw Exception('Missing chat participant.');
        final conv = await ApiService.startConversation(
          karigorId: widget.karigor?.id,
          participantId: widget.karigor == null ? peerId : null,
          serviceRequestId: widget.serviceRequestId,
          bookingId: widget.bookingId,
        );
        _conversationId =
            conv['id'] is int ? conv['id'] : int.tryParse('${conv['id']}');
      }

      if (_conversationId == null) {
        throw Exception('Could not open conversation.');
      }

      final pageRes = await ApiService.getConversationMessagesPaged(
        _conversationId!,
        page: 1,
        pageSize: 25,
      );
      await ApiService.markConversationRead(_conversationId!);

      if (!mounted) return;
      setState(() {
        _messages = pageRes.results;
        _loadedPage = 1;
        _hasOlder = pageRes.hasNext;
        _isLoading = false;
      });
      _scrollToBottom();
      _connectWebSocket();
      _startPollingFallback();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString().replaceAll('Exception: ', '');
        _isLoading = false;
      });
    }
  }

  void _connectWebSocket() {
    if (_conversationId == null) return;
    _wsSub?.cancel();
    _channel?.sink.close();

    final uri =
        ApiService.buildWebSocketUri('/ws/conversations/$_conversationId/');
    if (uri == null) return;

    try {
      _channel = WebSocketChannel.connect(uri);
      setState(() => _isWsConnected = true);
      _wsSub = _channel!.stream.listen(
        (raw) {
          try {
            final data = jsonDecode(raw.toString());
            if (data is! Map<String, dynamic>) return;
            final type = data['type'];
            if (type == 'chat_message' &&
                data['message'] is Map<String, dynamic>) {
              final incoming = DirectMessageModel.fromJson(
                data['message'] as Map<String, dynamic>,
              );
              _mergeIncomingMessage(incoming);
            } else if (type == 'read_receipt') {
              if (!mounted) return;
              final readerId = data['reader_id'];
              final myId = context.read<AuthProvider>().currentUser?.id;
              if (readerId != myId) {
                setState(() {
                  _messages = _messages
                      .map((m) =>
                          m.senderId == myId ? m.copyWith(isRead: true) : m)
                      .toList();
                });
              }
            }
          } catch (_) {}
        },
        onError: (_) => _handleWsDisconnect(),
        onDone: _handleWsDisconnect,
      );
    } catch (_) {
      _handleWsDisconnect();
    }
  }

  void _handleWsDisconnect() {
    if (!mounted) return;
    if (_isWsConnected) {
      setState(() => _isWsConnected = false);
    }
    _reconnectTimer?.cancel();
    _reconnectTimer = Timer(const Duration(seconds: 5), () {
      if (mounted && _conversationId != null) {
        _connectWebSocket();
      }
    });
  }

  void _startPollingFallback() {
    _pollTimer?.cancel();
    _pollTimer = Timer.periodic(const Duration(seconds: 3), (_) async {
      if (!mounted || _conversationId == null || _isWsConnected) return;
      await _pollNewMessages();
    });
  }

  Future<void> _pollNewMessages() async {
    if (_conversationId == null) return;
    final serverMessages = _messages.where((m) => m.id > 0);
    final afterId = serverMessages.isNotEmpty
        ? serverMessages.map((m) => m.id).reduce((a, b) => a > b ? a : b)
        : 0;
    try {
      final fresh =
          await ApiService.getNewConversationMessages(_conversationId!, afterId);
      if (fresh.isNotEmpty && mounted) {
        for (final msg in fresh) {
          _mergeIncomingMessage(msg);
        }
      }
    } catch (_) {}
  }

  void _mergeIncomingMessage(DirectMessageModel incoming) {
    if (!mounted) return;
    final myId = context.read<AuthProvider>().currentUser?.id;
    var merged = false;

    setState(() {
      final next = List<DirectMessageModel>.of(_messages);
      final idxById = next.indexWhere((m) => m.id > 0 && m.id == incoming.id);
      if (idxById != -1) {
        next[idxById] = incoming;
        merged = true;
      } else if (incoming.clientMessageId.isNotEmpty) {
        final idxByClient = next.indexWhere(
          (m) => m.clientMessageId == incoming.clientMessageId,
        );
        if (idxByClient != -1) {
          next[idxByClient] = incoming;
          merged = true;
        }
      }
      if (!merged) {
        next.add(incoming);
      }
      _messages = next;
    });

    if (!merged) {
      _scrollToBottom();
    }
    if (incoming.senderId != myId && _conversationId != null) {
      ApiService.markConversationRead(_conversationId!);
    }
  }

  Future<void> _loadOlderMessages() async {
    if (_conversationId == null || _isLoadingOlder || !_hasOlder) return;
    setState(() => _isLoadingOlder = true);
    try {
      final nextPage = _loadedPage + 1;
      final res = await ApiService.getConversationMessagesPaged(
        _conversationId!,
        page: nextPage,
        pageSize: 25,
      );
      if (!mounted) return;
      final existingIds =
          _messages.where((m) => m.id > 0).map((m) => m.id).toSet();
      final older =
          res.results.where((m) => !existingIds.contains(m.id)).toList();
      setState(() {
        _messages = [...older, ..._messages];
        _loadedPage = nextPage;
        _hasOlder = res.hasNext;
        _isLoadingOlder = false;
      });
    } catch (_) {
      if (mounted) setState(() => _isLoadingOlder = false);
    }
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollController.hasClients) {
        final disableAnimations = MediaQuery.disableAnimationsOf(context);
        if (disableAnimations) {
          _scrollController
              .jumpTo(_scrollController.position.maxScrollExtent + 80);
        } else {
          _scrollController.animateTo(
            _scrollController.position.maxScrollExtent + 80,
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOut,
          );
        }
      }
    });
  }

  Future<void> _send([String? preset]) async {
    final text = (preset ?? _textController.text).trim();
    if (text.isEmpty || _conversationId == null) return;
    _textController.clear();

    final myId = context.read<AuthProvider>().currentUser?.id ?? 0;
    final clientId =
        'msg_${DateTime.now().microsecondsSinceEpoch}_${_clientSeq++}';
    final optimistic = DirectMessageModel(
      id: -(_clientSeq + 1),
      conversationId: _conversationId!,
      senderId: myId,
      text: text,
      clientMessageId: clientId,
      createdAt: DateTime.now(),
      isSending: true,
    );

    setState(() => _messages.add(optimistic));
    _scrollToBottom();
    await _dispatchSend(optimistic);
  }

  Future<void> _dispatchSend(DirectMessageModel msg) async {
    try {
      final res = await ApiService.sendConversationMessage(
        _conversationId!,
        msg.text,
        clientMessageId: msg.clientMessageId,
      );
      final saved = DirectMessageModel.fromJson(res);
      _mergeIncomingMessage(saved);
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _messages = _messages
            .map(
              (m) => m.clientMessageId == msg.clientMessageId
                  ? m.copyWith(isSending: false, isFailed: true)
                  : m,
            )
            .toList();
      });
    }
  }

  Future<void> _retryMessage(DirectMessageModel failed) async {
    setState(() {
      _messages = _messages
          .map(
            (m) => m.clientMessageId == failed.clientMessageId
                ? m.copyWith(isSending: true, isFailed: false)
                : m,
          )
          .toList();
    });
    await _dispatchSend(failed);
  }

  String _formatTime(DateTime? dt) {
    if (dt == null) return '';
    final local = dt.toLocal();
    return '${local.hour.toString().padLeft(2, '0')}:${local.minute.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    final lang = context.watch<LanguageProvider>();
    final currentUserId = context.watch<AuthProvider>().currentUser?.id;

    final quickChips = lang.isEnglish
        ? [
            'When can you arrive?',
            'What is the estimated cost?',
            'Sharing my location',
          ]
        : ['আপনি কখন আসতে পারবেন?', 'খরচ কেমন হবে?', 'ঠিকানা পাঠাচ্ছি'];

    return Scaffold(
      backgroundColor: AppColors.clayBg,
      appBar: AppBar(
        backgroundColor: AppColors.slate,
        foregroundColor: Colors.white,
        elevation: 0,
        titleSpacing: 0,
        title: Row(
          children: [
            ProfileAvatar(
              imageUrl: _peerAvatar,
              name: _peerName,
              size: 36,
              borderRadius: AppRadius.sm + 2,
              fallbackGradient: AppColors.brassGradient,
            ),
            const SizedBox(width: AppSpacing.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    _peerName,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 15.5,
                      fontWeight: FontWeight.w700,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  Row(
                    children: [
                      Icon(
                        Icons.circle,
                        size: 8,
                        color: _isWsConnected
                            ? const Color(0xFF81E6A8)
                            : Colors.white60,
                      ),
                      const SizedBox(width: 5),
                      Text(
                        _isWsConnected
                            ? lang.t('connection_live')
                            : (widget.karigor != null
                                ? (widget.karigor!.isOnline
                                    ? lang.t('online')
                                    : lang.t('offline'))
                                : lang.t('connection_syncing')),
                        style: TextStyle(
                          color: Colors.white.withValues(alpha: 0.85),
                          fontSize: 11.5,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh_rounded),
            tooltip: lang.t('retry'),
            onPressed: _initConversation,
          ),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: _isLoading
                ? const AppLoadingState()
                : _error != null
                    ? AppErrorState(
                        message: _error!,
                        retryLabel: lang.t('retry'),
                        onRetry: _initConversation,
                      )
                    : _messages.isEmpty
                        ? AppEmptyState(
                            icon: Icons.chat_bubble_outline_rounded,
                            title: _peerName,
                            subtitle: lang.t('write_message_hint'),
                          )
                        : ListView.builder(
                            controller: _scrollController,
                            padding: const EdgeInsets.all(AppSpacing.lg),
                            itemCount: _messages.length + (_hasOlder ? 1 : 0),
                            itemBuilder: (context, idx) {
                              if (_hasOlder && idx == 0) {
                                return Padding(
                                  padding: const EdgeInsets.only(
                                    bottom: AppSpacing.md,
                                  ),
                                  child: Center(
                                    child: _isLoadingOlder
                                        ? const SizedBox(
                                            width: 20,
                                            height: 20,
                                            child: CircularProgressIndicator(
                                              strokeWidth: 2,
                                            ),
                                          )
                                        : TextButton.icon(
                                            icon: const Icon(
                                              Icons.history_rounded,
                                              size: 16,
                                            ),
                                            label: Text(
                                              lang.t('load_older_messages'),
                                            ),
                                            onPressed: _loadOlderMessages,
                                          ),
                                  ),
                                );
                              }
                              final msg =
                                  _messages[_hasOlder ? idx - 1 : idx];
                              final isMine = currentUserId != null &&
                                  msg.senderId == currentUserId;
                              return ResponsiveContentFrame(
                                maxWidth: 820,
                                child: _buildBubble(msg, isMine, lang),
                              );
                            },
                          ),
          ),
          SizedBox(
            height: 40,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md + 2),
              itemCount: quickChips.length,
              separatorBuilder: (_, __) => const SizedBox(width: AppSpacing.sm),
              itemBuilder: (context, i) => ActionChip(
                label: Text(quickChips[i]),
                backgroundColor: AppColors.panel,
                side: const BorderSide(color: AppColors.line),
                labelStyle:
                    const TextStyle(color: AppColors.slate, fontSize: 12),
                onPressed: () => _send(quickChips[i]),
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          Container(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.md + 2,
              AppSpacing.sm + 2,
              AppSpacing.md + 2,
              AppSpacing.md + 2,
            ),
            decoration: const BoxDecoration(
              color: AppColors.panel,
              border: Border(top: BorderSide(color: AppColors.line)),
            ),
            child: SafeArea(
              top: false,
              child: ResponsiveContentFrame(
                maxWidth: 820,
                child: Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _textController,
                        textInputAction: TextInputAction.send,
                        decoration: InputDecoration(
                          hintText: lang.t('write_message_hint'),
                          filled: true,
                          fillColor: AppColors.clayBg,
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: AppSpacing.lg,
                            vertical: AppSpacing.md,
                          ),
                          border: OutlineInputBorder(
                            borderRadius:
                                BorderRadius.circular(AppRadius.pill),
                            borderSide: const BorderSide(color: AppColors.line),
                          ),
                        ),
                        onSubmitted: (_) => _send(),
                      ),
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    Material(
                      color: AppColors.terracotta,
                      shape: const CircleBorder(),
                      child: InkWell(
                        onTap: () => _send(),
                        customBorder: const CircleBorder(),
                        child: const SizedBox(
                          width: 44,
                          height: 44,
                          child: Icon(
                            Icons.send_rounded,
                            color: Colors.white,
                            size: 20,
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
    );
  }

  Widget _buildBubble(
    DirectMessageModel msg,
    bool isMine,
    LanguageProvider lang,
  ) {
    final timeStr = _formatTime(msg.createdAt);

    return Container(
      margin: const EdgeInsets.only(bottom: AppSpacing.sm + 2),
      alignment: isMine ? Alignment.centerRight : Alignment.centerLeft,
      child: GestureDetector(
        onTap: msg.isFailed ? () => _retryMessage(msg) : null,
        child: Container(
          constraints: BoxConstraints(
            maxWidth: MediaQuery.of(context).size.width * 0.78,
          ),
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.md + 2,
            vertical: AppSpacing.sm + 2,
          ),
          decoration: BoxDecoration(
            color: msg.isFailed
                ? AppColors.danger
                : (isMine ? AppColors.terracotta : AppColors.panel),
            borderRadius: BorderRadius.only(
              topLeft: const Radius.circular(AppRadius.lg),
              topRight: const Radius.circular(AppRadius.lg),
              bottomLeft: Radius.circular(isMine ? AppRadius.lg : 4),
              bottomRight: Radius.circular(isMine ? 4 : AppRadius.lg),
            ),
            border: isMine ? null : Border.all(color: AppColors.line),
            boxShadow: isMine ? null : AppTheme.subtleShadow,
          ),
          child: Column(
            crossAxisAlignment:
                isMine ? CrossAxisAlignment.end : CrossAxisAlignment.start,
            children: [
              if (!isMine && msg.senderName.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(bottom: 2),
                  child: Text(
                    msg.senderName,
                    style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: AppColors.terracotta,
                    ),
                  ),
                ),
              Text(
                msg.text,
                style: TextStyle(
                  color: isMine ? Colors.white : AppColors.ink,
                  fontSize: 13.5,
                  height: 1.4,
                ),
              ),
              const SizedBox(height: 4),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (msg.isFailed)
                    Text(
                      lang.t('sending_failed_tap_retry'),
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 10.5,
                        fontWeight: FontWeight.bold,
                      ),
                    )
                  else ...[
                    if (timeStr.isNotEmpty)
                      Text(
                        timeStr,
                        style: TextStyle(
                          fontSize: 10,
                          color: isMine ? Colors.white70 : AppColors.inkMuted,
                        ),
                      ),
                    if (isMine) ...[
                      const SizedBox(width: 4),
                      Icon(
                        msg.isSending
                            ? Icons.access_time_rounded
                            : (msg.isRead ? Icons.done_all_rounded : Icons.done_rounded),
                        size: 13,
                        color: msg.isRead
                            ? Colors.lightBlueAccent
                            : Colors.white70,
                      ),
                    ],
                  ],
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

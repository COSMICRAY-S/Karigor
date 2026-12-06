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
  State<KarigorDirectChatScreen> createState() => _KarigorDirectChatScreenState();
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

  String get _peerName => widget.karigor?.name ?? widget.participantName ?? 'User';
  String? get _peerAvatar => widget.karigor?.avatarUrl ?? widget.participantAvatarUrl;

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
        _conversationId = conv['id'] is int ? conv['id'] : int.tryParse('${conv['id']}');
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

    final uri = ApiService.buildWebSocketUri('/ws/conversations/$_conversationId/');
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
            if (type == 'chat_message' && data['message'] is Map<String, dynamic>) {
              final incoming = DirectMessageModel.fromJson(data['message'] as Map<String, dynamic>);
              _mergeIncomingMessage(incoming);
            } else if (type == 'read_receipt') {
              if (!mounted) return;
              final readerId = data['reader_id'];
              final myId = context.read<AuthProvider>().currentUser?.id;
              if (readerId != myId) {
                setState(() {
                  _messages = _messages
                      .map((m) => m.senderId == myId ? m.copyWith(isRead: true) : m)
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
      final fresh = await ApiService.getNewConversationMessages(_conversationId!, afterId);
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
        final idxByClient = next.indexWhere((m) => m.clientMessageId == incoming.clientMessageId);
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
      final existingIds = _messages.where((m) => m.id > 0).map((m) => m.id).toSet();
      final older = res.results.where((m) => !existingIds.contains(m.id)).toList();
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
        _scrollController.animateTo(
          _scrollController.position.maxScrollExtent + 80,
          duration: const Duration(milliseconds: 250),
          curve: Curves.easeOut,
        );
      }
    });
  }

  Future<void> _send([String? preset]) async {
    final text = (preset ?? _textController.text).trim();
    if (text.isEmpty || _conversationId == null) return;
    _textController.clear();

    final myId = context.read<AuthProvider>().currentUser?.id ?? 0;
    final clientId = 'msg_${DateTime.now().microsecondsSinceEpoch}_${_clientSeq++}';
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
            .map((m) => m.clientMessageId == msg.clientMessageId
                ? m.copyWith(isSending: false, isFailed: true)
                : m)
            .toList();
      });
    }
  }

  Future<void> _retryMessage(DirectMessageModel failed) async {
    setState(() {
      _messages = _messages
          .map((m) => m.clientMessageId == failed.clientMessageId
              ? m.copyWith(isSending: true, isFailed: false)
              : m)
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
        ? ['When can you arrive?', 'What is the estimated cost?', 'Sharing my location']
        : ['আপনি কখন আসতে পারবেন?', 'খরচ কেমন হবে?', 'ঠিকানা পাঠাচ্ছি'];

    return Scaffold(
      backgroundColor: AppColors.clayBg,
      appBar: AppBar(
        backgroundColor: const Color(0xFF2A4740),
        foregroundColor: Colors.white,
        elevation: 0,
        titleSpacing: 0,
        title: Row(
          children: [
            ProfileAvatar(
              imageUrl: _peerAvatar,
              name: _peerName,
              size: 36,
              borderRadius: 10,
              fallbackGradient: AppColors.brassGradient,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    _peerName,
                    style: const TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.bold),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  Text(
                    _isWsConnected
                        ? '● Live'
                        : (widget.karigor != null
                            ? (widget.karigor!.isOnline ? lang.t('online') : lang.t('offline'))
                            : '● Sync'),
                    style: TextStyle(color: Colors.white.withValues(alpha: 0.8), fontSize: 11),
                  ),
                ],
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: _initConversation,
          ),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: _isLoading
                ? const Center(child: CircularProgressIndicator(color: AppColors.terracotta))
                : _error != null
                    ? Center(
                        child: Padding(
                          padding: const EdgeInsets.all(24),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(_error!, textAlign: TextAlign.center),
                              const SizedBox(height: 12),
                              ElevatedButton(onPressed: _initConversation, child: Text(lang.t('retry'))),
                            ],
                          ),
                        ),
                      )
                    : _messages.isEmpty
                        ? Center(
                            child: Text(
                              lang.isEnglish
                                  ? 'Start the conversation with $_peerName'
                                  : '$_peerName-এর সাথে কথা শুরু করুন',
                              style: const TextStyle(color: AppColors.inkSoft),
                            ),
                          )
                        : ListView.builder(
                            controller: _scrollController,
                            padding: const EdgeInsets.all(16),
                            itemCount: _messages.length + (_hasOlder ? 1 : 0),
                            itemBuilder: (context, idx) {
                              if (_hasOlder && idx == 0) {
                                return Padding(
                                  padding: const EdgeInsets.only(bottom: 12),
                                  child: Center(
                                    child: _isLoadingOlder
                                        ? const SizedBox(
                                            width: 20,
                                            height: 20,
                                            child: CircularProgressIndicator(strokeWidth: 2),
                                          )
                                        : TextButton.icon(
                                            icon: const Icon(Icons.history, size: 16),
                                            label: Text(lang.t('load_older_messages')),
                                            onPressed: _loadOlderMessages,
                                          ),
                                  ),
                                );
                              }
                              final msg = _messages[_hasOlder ? idx - 1 : idx];
                              final isMine = currentUserId != null && msg.senderId == currentUserId;
                              return _buildBubble(msg, isMine, lang);
                            },
                          ),
          ),
          SizedBox(
            height: 40,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 14),
              itemCount: quickChips.length,
              separatorBuilder: (_, __) => const SizedBox(width: 8),
              itemBuilder: (context, i) => ActionChip(
                label: Text(quickChips[i]),
                backgroundColor: AppColors.panel,
                side: const BorderSide(color: AppColors.line),
                labelStyle: const TextStyle(color: AppColors.slate, fontSize: 12),
                onPressed: () => _send(quickChips[i]),
              ),
            ),
          ),
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.fromLTRB(14, 10, 14, 14),
            decoration: const BoxDecoration(
              color: AppColors.panel,
              border: Border(top: BorderSide(color: AppColors.line)),
            ),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _textController,
                    decoration: InputDecoration(
                      hintText: lang.isEnglish ? 'Write a message...' : 'মেসেজ লিখুন...',
                      filled: true,
                      fillColor: AppColors.clayBg,
                      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(24),
                        borderSide: const BorderSide(color: AppColors.line),
                      ),
                    ),
                    onSubmitted: (_) => _send(),
                  ),
                ),
                const SizedBox(width: 8),
                InkWell(
                  onTap: () => _send(),
                  borderRadius: BorderRadius.circular(24),
                  child: Container(
                    width: 44,
                    height: 44,
                    decoration: const BoxDecoration(color: AppColors.terracotta, shape: BoxShape.circle),
                    alignment: Alignment.center,
                    child: const Icon(Icons.send_rounded, color: Colors.white, size: 20),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBubble(DirectMessageModel msg, bool isMine, LanguageProvider lang) {
    final timeStr = _formatTime(msg.createdAt);

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      alignment: isMine ? Alignment.centerRight : Alignment.centerLeft,
      child: GestureDetector(
        onTap: msg.isFailed ? () => _retryMessage(msg) : null,
        child: Container(
          constraints: BoxConstraints(maxWidth: MediaQuery.of(context).size.width * 0.78),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color: msg.isFailed
                ? AppColors.danger.withValues(alpha: 0.85)
                : (isMine ? AppColors.terracotta : AppColors.panel),
            borderRadius: BorderRadius.only(
              topLeft: const Radius.circular(18),
              topRight: const Radius.circular(18),
              bottomLeft: Radius.circular(isMine ? 18 : 4),
              bottomRight: Radius.circular(isMine ? 4 : 18),
            ),
            border: isMine ? null : Border.all(color: AppColors.line),
            boxShadow: isMine ? null : AppTheme.softShadow,
          ),
          child: Column(
            crossAxisAlignment: isMine ? CrossAxisAlignment.end : CrossAxisAlignment.start,
            children: [
              if (!isMine && msg.senderName.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(bottom: 2),
                  child: Text(
                    msg.senderName,
                    style: const TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.bold,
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
                      style: const TextStyle(color: Colors.white, fontSize: 10.5, fontWeight: FontWeight.bold),
                    )
                  else ...[
                    if (timeStr.isNotEmpty)
                      Text(
                        timeStr,
                        style: TextStyle(
                          fontSize: 10,
                          color: isMine ? Colors.white70 : AppColors.inkSoft,
                        ),
                      ),
                    if (isMine) ...[
                      const SizedBox(width: 4),
                      Icon(
                        msg.isSending
                            ? Icons.access_time
                            : (msg.isRead ? Icons.done_all : Icons.done),
                        size: 13,
                        color: msg.isRead ? Colors.lightBlueAccent : Colors.white70,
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

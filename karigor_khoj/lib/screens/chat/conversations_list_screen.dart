import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:web_socket_channel/web_socket_channel.dart';
import '../../models/chat_model.dart';
import '../../services/api_service.dart';
import '../../services/auth_provider.dart';
import '../../services/language_provider.dart';
import '../../theme/app_theme.dart';
import '../../widgets/profile_avatar.dart';
import '../seeker/karigor_direct_chat_screen.dart';

class ConversationsListScreen extends StatefulWidget {
  const ConversationsListScreen({super.key});

  @override
  State<ConversationsListScreen> createState() => _ConversationsListScreenState();
}

class _ConversationsListScreenState extends State<ConversationsListScreen> {
  List<ConversationModel> _conversations = [];
  bool _isLoading = true;
  String? _error;

  WebSocketChannel? _inboxChannel;
  StreamSubscription? _wsSub;
  Timer? _pollTimer;

  @override
  void initState() {
    super.initState();
    _loadConversations();
    _connectInboxSocket();
    _pollTimer = Timer.periodic(const Duration(seconds: 8), (_) {
      if (mounted) _loadConversations(silent: true);
    });
  }

  @override
  void dispose() {
    _pollTimer?.cancel();
    _wsSub?.cancel();
    _inboxChannel?.sink.close();
    super.dispose();
  }

  void _connectInboxSocket() {
    final uri = ApiService.buildWebSocketUri('/ws/inbox/');
    if (uri == null) return;
    try {
      _inboxChannel = WebSocketChannel.connect(uri);
      _wsSub = _inboxChannel!.stream.listen(
        (event) {
          try {
            final data = jsonDecode(event.toString());
            if (data is Map && data['type'] == 'inbox_update') {
              _loadConversations(silent: true);
            }
          } catch (_) {}
        },
        onError: (_) {},
        onDone: () {},
      );
    } catch (_) {
      // Fallback polling timer remains active
    }
  }

  Future<void> _loadConversations({bool silent = false}) async {
    if (!silent) {
      setState(() {
        _isLoading = true;
        _error = null;
      });
    }
    try {
      final res = await ApiService.getConversations(page: 1, pageSize: 50);
      if (!mounted) return;
      setState(() {
        _conversations = res.results;
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      if (!silent) {
        setState(() {
          _error = e.toString().replaceAll('Exception: ', '');
          _isLoading = false;
        });
      }
    }
  }

  String _formatTime(DateTime? dt) {
    if (dt == null) return '';
    final local = dt.toLocal();
    final now = DateTime.now();
    if (local.year == now.year && local.month == now.month && local.day == now.day) {
      final hh = local.hour.toString().padLeft(2, '0');
      final mm = local.minute.toString().padLeft(2, '0');
      return '$hh:$mm';
    }
    return '${local.day}/${local.month}';
  }

  @override
  Widget build(BuildContext context) {
    final lang = context.watch<LanguageProvider>();
    final myUserId = context.watch<AuthProvider>().currentUser?.id ?? 0;

    return Scaffold(
      backgroundColor: AppColors.clayBg,
      appBar: AppBar(
        backgroundColor: AppColors.panel,
        foregroundColor: AppColors.ink,
        title: Text(
          lang.t('conversations_title'),
          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 17),
        ),
        elevation: 0,
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: () => _loadConversations(),
          ),
        ],
      ),
      body: _isLoading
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
                        ElevatedButton(onPressed: _loadConversations, child: Text(lang.t('retry'))),
                      ],
                    ),
                  ),
                )
              : _conversations.isEmpty
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.all(28),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(Icons.chat_bubble_outline, size: 54, color: AppColors.inkSoft),
                            const SizedBox(height: 12),
                            Text(
                              lang.t('no_conversations'),
                              textAlign: TextAlign.center,
                              style: const TextStyle(color: AppColors.inkSoft, fontSize: 14),
                            ),
                          ],
                        ),
                      ),
                    )
                  : RefreshIndicator(
                      color: AppColors.terracotta,
                      onRefresh: _loadConversations,
                      child: ListView.separated(
                        padding: const EdgeInsets.all(16),
                        itemCount: _conversations.length,
                        separatorBuilder: (_, __) => const SizedBox(height: 10),
                        itemBuilder: (context, i) {
                          final conv = _conversations[i];
                          final peerName = conv.peerName(myUserId);
                          final peerAvatar = conv.peerAvatarUrl(myUserId);
                          final hasUnread = conv.unreadCount > 0;

                          return Card(
                            margin: EdgeInsets.zero,
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                            child: ListTile(
                              contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                              leading: ProfileAvatar(
                                imageUrl: peerAvatar,
                                name: peerName,
                                size: 46,
                                borderRadius: 14,
                              ),
                              title: Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      peerName,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontWeight: hasUnread ? FontWeight.bold : FontWeight.w600,
                                        fontSize: 15,
                                      ),
                                    ),
                                  ),
                                  Text(
                                    _formatTime(conv.lastMessageAt),
                                    style: TextStyle(
                                      fontSize: 11,
                                      color: hasUnread ? AppColors.terracotta : AppColors.inkSoft,
                                      fontWeight: hasUnread ? FontWeight.bold : FontWeight.normal,
                                    ),
                                  ),
                                ],
                              ),
                              subtitle: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  if (conv.serviceRequestTitle.isNotEmpty)
                                    Padding(
                                      padding: const EdgeInsets.only(top: 2),
                                      child: Text(
                                        conv.serviceRequestTitle,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          fontSize: 11,
                                          color: AppColors.terracotta,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                    ),
                                  const SizedBox(height: 3),
                                  Row(
                                    children: [
                                      Expanded(
                                        child: Text(
                                          conv.lastMessageText.isNotEmpty
                                              ? conv.lastMessageText
                                              : '...',
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            fontSize: 12.5,
                                            color: hasUnread ? AppColors.ink : AppColors.inkSoft,
                                            fontWeight: hasUnread ? FontWeight.w600 : FontWeight.normal,
                                          ),
                                        ),
                                      ),
                                      if (hasUnread) ...[
                                        const SizedBox(width: 8),
                                        Container(
                                          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                                          decoration: BoxDecoration(
                                            color: AppColors.terracotta,
                                            borderRadius: BorderRadius.circular(10),
                                          ),
                                          child: Text(
                                            '${conv.unreadCount}',
                                            style: const TextStyle(
                                              color: Colors.white,
                                              fontSize: 11,
                                              fontWeight: FontWeight.bold,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ],
                                  ),
                                ],
                              ),
                              onTap: () async {
                                await Navigator.push(
                                  context,
                                  MaterialPageRoute(
                                    builder: (_) => KarigorDirectChatScreen(
                                      participantId: conv.peerId(myUserId),
                                      participantName: peerName,
                                      participantAvatarUrl: peerAvatar,
                                      initialConversationId: conv.id,
                                      serviceRequestId: conv.serviceRequestId,
                                      bookingId: conv.bookingId,
                                    ),
                                  ),
                                );
                                _loadConversations(silent: true);
                              },
                            ),
                          );
                        },
                      ),
                    ),
    );
  }
}

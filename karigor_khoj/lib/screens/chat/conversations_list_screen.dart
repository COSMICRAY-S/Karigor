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
import '../../widgets/app_components.dart';
import '../../widgets/profile_avatar.dart';
import '../seeker/karigor_direct_chat_screen.dart';

class ConversationsListScreen extends StatefulWidget {
  final bool embedded;

  const ConversationsListScreen({super.key, this.embedded = false});

  @override
  State<ConversationsListScreen> createState() =>
      _ConversationsListScreenState();
}

class _ConversationsListScreenState extends State<ConversationsListScreen> {
  List<ConversationModel> _conversations = [];
  bool _isLoading = true;
  String? _error;
  bool _wsConnected = false;

  WebSocketChannel? _inboxChannel;
  StreamSubscription? _wsSub;
  Timer? _pollTimer;
  Timer? _reconnectTimer;

  @override
  void initState() {
    super.initState();
    _loadConversations();
    _connectInboxSocket();
    _pollTimer = Timer.periodic(const Duration(seconds: 8), (_) {
      if (!mounted) return;
      if (!context.read<AuthProvider>().isLoggedIn) return;
      if (!_wsConnected) {
        _loadConversations(silent: true);
      }
    });
  }

  @override
  void dispose() {
    _pollTimer?.cancel();
    _reconnectTimer?.cancel();
    _wsSub?.cancel();
    _inboxChannel?.sink.close();
    super.dispose();
  }

  void _connectInboxSocket() {
    _wsSub?.cancel();
    _inboxChannel?.sink.close();
    final uri = ApiService.buildWebSocketUri('/ws/inbox/');
    if (uri == null) return;
    try {
      _inboxChannel = WebSocketChannel.connect(uri);
      if (mounted) setState(() => _wsConnected = true);
      _wsSub = _inboxChannel!.stream.listen(
        (event) {
          try {
            final data = jsonDecode(event.toString());
            if (data is Map && data['type'] == 'inbox_update') {
              _loadConversations(silent: true);
            }
          } catch (_) {}
        },
        onError: (_) => _scheduleReconnect(),
        onDone: _scheduleReconnect,
      );
    } catch (_) {
      _scheduleReconnect();
    }
  }

  void _scheduleReconnect() {
    if (!mounted) return;
    if (_wsConnected) setState(() => _wsConnected = false);
    if (!context.read<AuthProvider>().isLoggedIn) return;
    _reconnectTimer?.cancel();
    _reconnectTimer = Timer(const Duration(seconds: 8), () {
      if (mounted && context.read<AuthProvider>().isLoggedIn) {
        _connectInboxSocket();
      }
    });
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
    if (local.year == now.year &&
        local.month == now.month &&
        local.day == now.day) {
      final hh = local.hour.toString().padLeft(2, '0');
      final mm = local.minute.toString().padLeft(2, '0');
      return '$hh:$mm';
    }
    return '${local.day}/${local.month}';
  }

  Widget _buildBody(LanguageProvider lang, int myUserId) {
    if (_isLoading) {
      return const AppLoadingState();
    }
    if (_error != null) {
      return AppErrorState(
        message: _error!,
        retryLabel: lang.t('retry'),
        onRetry: _loadConversations,
      );
    }
    if (_conversations.isEmpty) {
      return AppEmptyState(
        icon: Icons.chat_bubble_outline_rounded,
        title: lang.t('conversations_title'),
        subtitle: lang.t('no_conversations'),
      );
    }

    return RefreshIndicator(
      color: Theme.of(context).colorScheme.primary,
      onRefresh: _loadConversations,
      child: ListView.separated(
        padding: const EdgeInsets.all(AppSpacing.lg),
        itemCount: _conversations.length,
        separatorBuilder: (_, __) => const SizedBox(height: AppSpacing.md),
        itemBuilder: (context, i) {
          final conv = _conversations[i];
          final peerName = conv.peerName(myUserId);
          final peerAvatar = conv.peerAvatarUrl(myUserId);
          final hasUnread = conv.unreadCount > 0;

          return ResponsiveContentFrame(
            maxWidth: 760,
            child: AppSurfaceCard(
              borderColor: hasUnread
                  ? Theme.of(context).colorScheme.primary.withValues(alpha: 0.4)
                  : AppColors.line,
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.md + 2,
                vertical: AppSpacing.md,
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
              child: Row(
                children: [
                  ProfileAvatar(
                    imageUrl: peerAvatar,
                    name: peerName,
                    size: 48,
                    borderRadius: AppRadius.md,
                    fallbackGradient: AppColors.slateGradient,
                  ),
                  const SizedBox(width: AppSpacing.md),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                peerName,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontWeight: hasUnread
                                      ? FontWeight.w700
                                      : FontWeight.w600,
                                  fontSize: 15,
                                  color: AppColors.ink,
                                ),
                              ),
                            ),
                            Text(
                              _formatTime(conv.lastMessageAt),
                              style: TextStyle(
                                fontSize: 11.5,
                                color: hasUnread
                                    ? Theme.of(context).colorScheme.primary
                                    : AppColors.inkMuted,
                                fontWeight: hasUnread
                                    ? FontWeight.w700
                                    : FontWeight.normal,
                              ),
                            ),
                          ],
                        ),
                        if (conv.serviceRequestTitle.isNotEmpty) ...[
                          const SizedBox(height: 2),
                          Text(
                            conv.serviceRequestTitle,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 11.5,
                              color: Theme.of(context).colorScheme.primary,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                        const SizedBox(height: 4),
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
                                  fontSize: 13,
                                  color: hasUnread
                                      ? AppColors.ink
                                      : AppColors.inkSoft,
                                  fontWeight: hasUnread
                                      ? FontWeight.w600
                                      : FontWeight.normal,
                                ),
                              ),
                            ),
                            if (hasUnread) ...[
                              const SizedBox(width: AppSpacing.sm),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: Theme.of(context).colorScheme.primary,
                                  borderRadius:
                                      BorderRadius.circular(AppRadius.pill),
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
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final lang = context.watch<LanguageProvider>();
    final myUserId = context.watch<AuthProvider>().currentUser?.id ?? 0;
    final body = _buildBody(lang, myUserId);

    if (widget.embedded) {
      return ColoredBox(color: AppColors.clayBg, child: body);
    }

    return Scaffold(
      backgroundColor: AppColors.clayBg,
      appBar: AppBar(
        backgroundColor: AppColors.panel,
        foregroundColor: AppColors.ink,
        title: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(lang.t('conversations_title')),
            const SizedBox(width: AppSpacing.sm),
            AppStatusBadge(
              label: _wsConnected
                  ? lang.t('connection_live')
                  : lang.t('connection_syncing'),
              color: _wsConnected ? AppColors.success : AppColors.info,
              backgroundColor:
                  _wsConnected ? AppColors.successSoft : AppColors.infoSoft,
            ),
          ],
        ),
        elevation: 0,
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh_rounded),
            tooltip: lang.t('retry'),
            onPressed: () => _loadConversations(),
          ),
        ],
      ),
      body: body,
    );
  }
}

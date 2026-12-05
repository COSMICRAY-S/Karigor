import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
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

  const KarigorDirectChatScreen({
    super.key,
    this.karigor,
    this.participantId,
    this.participantName,
    this.participantAvatarUrl,
    this.initialConversationId,
  });

  @override
  State<KarigorDirectChatScreen> createState() => _KarigorDirectChatScreenState();
}

class _KarigorDirectChatScreenState extends State<KarigorDirectChatScreen> {
  final _textController = TextEditingController();
  final _scrollController = ScrollController();

  int? _conversationId;
  List<Map<String, dynamic>> _messages = [];
  bool _isLoading = true;
  bool _isSending = false;
  String? _error;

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
        );
        _conversationId = conv['id'] is int ? conv['id'] : int.tryParse('${conv['id']}');
      }
      if (_conversationId != null) {
        final msgs = await ApiService.getConversationMessages(_conversationId!);
        if (!mounted) return;
        setState(() {
          _messages = msgs;
          _isLoading = false;
        });
        _scrollToBottom();
      } else {
        throw Exception('Could not open conversation.');
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString().replaceAll('Exception: ', '');
        _isLoading = false;
      });
    }
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollController.hasClients) {
        _scrollController.animateTo(
          _scrollController.position.maxScrollExtent + 60,
          duration: const Duration(milliseconds: 250),
          curve: Curves.easeOut,
        );
      }
    });
  }

  Future<void> _send([String? preset]) async {
    final text = (preset ?? _textController.text).trim();
    if (text.isEmpty || _conversationId == null || _isSending) return;
    _textController.clear();

    setState(() => _isSending = true);
    try {
      final msg = await ApiService.sendConversationMessage(_conversationId!, text);
      if (!mounted) return;
      setState(() {
        _messages.add(msg);
        _isSending = false;
      });
      _scrollToBottom();
    } catch (e) {
      if (!mounted) return;
      setState(() => _isSending = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(e.toString().replaceAll('Exception: ', '')),
          backgroundColor: AppColors.danger,
        ),
      );
    }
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
                  if (widget.karigor != null)
                    Text(
                      widget.karigor!.isOnline ? lang.t('online') : lang.t('offline'),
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
                            itemCount: _messages.length,
                            itemBuilder: (context, i) {
                              final msg = _messages[i];
                              final senderId = msg['sender'] is int
                                  ? msg['sender'] as int
                                  : int.tryParse('${msg['sender']}');
                              final isMine = currentUserId != null && senderId == currentUserId;
                              return _buildBubble(msg['text']?.toString() ?? '', isMine);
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
                  onTap: _isSending ? null : () => _send(),
                  borderRadius: BorderRadius.circular(24),
                  child: Container(
                    width: 44,
                    height: 44,
                    decoration: const BoxDecoration(color: AppColors.terracotta, shape: BoxShape.circle),
                    alignment: Alignment.center,
                    child: _isSending
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                          )
                        : const Icon(Icons.send_rounded, color: Colors.white, size: 20),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBubble(String text, bool isMine) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      alignment: isMine ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        constraints: BoxConstraints(maxWidth: MediaQuery.of(context).size.width * 0.76),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        decoration: BoxDecoration(
          color: isMine ? AppColors.terracotta : AppColors.panel,
          borderRadius: BorderRadius.only(
            topLeft: const Radius.circular(18),
            topRight: const Radius.circular(18),
            bottomLeft: Radius.circular(isMine ? 18 : 4),
            bottomRight: Radius.circular(isMine ? 4 : 18),
          ),
          border: isMine ? null : Border.all(color: AppColors.line),
          boxShadow: isMine ? null : AppTheme.softShadow,
        ),
        child: Text(
          text,
          style: TextStyle(
            color: isMine ? Colors.white : AppColors.ink,
            fontSize: 13.5,
            height: 1.4,
          ),
        ),
      ),
    );
  }
}

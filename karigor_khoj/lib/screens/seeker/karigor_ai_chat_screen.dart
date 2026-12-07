import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../models/chat_model.dart';
import '../../models/provider_model.dart';
import '../../services/api_service.dart';
import '../../services/language_provider.dart';
import '../../theme/app_theme.dart';
import '../../widgets/app_components.dart';
import '../../widgets/profile_avatar.dart';
import '../../widgets/request_job_modal.dart';
import 'karigor_direct_chat_screen.dart';

class KarigorAiChatScreen extends StatefulWidget {
  final int? initialConversationId;

  const KarigorAiChatScreen({super.key, this.initialConversationId});

  @override
  State<KarigorAiChatScreen> createState() => _KarigorAiChatScreenState();
}

class _KarigorAiChatScreenState extends State<KarigorAiChatScreen> {
  final _textController = TextEditingController();
  final _scrollController = ScrollController();

  List<AIConversationModel> _conversations = [];
  int? _activeConversationId;
  List<AIMessageModel> _messages = [];
  bool _isLoadingHistory = true;
  bool _isSending = false;
  bool _aiConfigured = true;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _activeConversationId = widget.initialConversationId;
    WidgetsBinding.instance.addPostFrameCallback((_) => _initAi());
  }

  @override
  void dispose() {
    _textController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _initAi() async {
    setState(() {
      _isLoadingHistory = true;
      _errorMessage = null;
    });
    try {
      final statusMap = await ApiService.getAiStatus();
      final convPage = await ApiService.getAiConversations(isArchived: false, pageSize: 30);

      if (!mounted) return;
      _aiConfigured = statusMap['configured'] == true;
      _conversations = convPage.results;

      if (_activeConversationId != null) {
        await _loadConversationMessages(_activeConversationId!);
      } else if (_conversations.isNotEmpty) {
        _activeConversationId = _conversations.first.id;
        await _loadConversationMessages(_activeConversationId!);
      } else {
        setState(() {
          _messages = [];
          _isLoadingHistory = false;
        });
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _errorMessage = e.toString().replaceAll('Exception: ', '');
        _isLoadingHistory = false;
      });
    }
  }

  Future<void> _loadConversationMessages(int conversationId) async {
    setState(() {
      _isLoadingHistory = true;
      _errorMessage = null;
      _activeConversationId = conversationId;
    });
    try {
      final page = await ApiService.getAiMessages(conversationId, pageSize: 50);
      if (!mounted) return;
      setState(() {
        _messages = page.results;
        _isLoadingHistory = false;
      });
      _scrollToBottom();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _errorMessage = e.toString().replaceAll('Exception: ', '');
        _isLoadingHistory = false;
      });
    }
  }

  Future<void> _startNewConversation() async {
    setState(() {
      _activeConversationId = null;
      _messages = [];
      _errorMessage = null;
    });
  }

  Future<void> _sendPrompt([String? preset]) async {
    final text = (preset ?? _textController.text).trim();
    if (text.isEmpty || _isSending) return;
    _textController.clear();

    final langCode = context.read<LanguageProvider>().currentLanguage;
    setState(() {
      _isSending = true;
      _errorMessage = null;
    });

    try {
      final res = await ApiService.sendAiPrompt(
        conversationId: _activeConversationId,
        content: text,
        language: langCode,
      );
      if (!mounted) return;

      final convId = res['conversation_id'] is int
          ? res['conversation_id'] as int
          : int.tryParse('${res['conversation_id']}');

      final matched = (res['matched_providers'] is List)
          ? (res['matched_providers'] as List)
              .whereType<Map<String, dynamic>>()
              .map(ProviderModel.fromJson)
              .toList()
          : <ProviderModel>[];

      final userMsg = AIMessageModel.fromJson(res['user_message'] as Map<String, dynamic>);
      final assistantMsg = AIMessageModel.fromJson(
        res['assistant_message'] as Map<String, dynamic>,
        overrideProviders: matched,
      );

      setState(() {
        _activeConversationId = convId;
        _messages.addAll([userMsg, assistantMsg]);
        _isSending = false;
      });
      _scrollToBottom();

      // Refresh history list in background
      ApiService.getAiConversations(isArchived: false, pageSize: 30).then((page) {
        if (mounted) setState(() => _conversations = page.results);
      }).catchError((_) {});
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isSending = false;
        _errorMessage = e.toString().replaceAll('Exception: ', '');
      });
    }
  }

  Future<void> _deleteConversation(AIConversationModel conv) async {
    final lang = context.read<LanguageProvider>();
    final ok = await showAppConfirmDialog(
      context,
      title: lang.t('delete_request_btn'),
      message: lang.t('delete_chat_confirm'),
      cancelLabel: lang.t('cancel'),
      confirmLabel: lang.t('delete_request_btn'),
      isDestructive: true,
    );
    if (!ok) return;

    await ApiService.deleteAiConversation(conv.id);
    if (!mounted) return;
    setState(() {
      _conversations.removeWhere((c) => c.id == conv.id);
      if (_activeConversationId == conv.id) {
        _activeConversationId = _conversations.isNotEmpty ? _conversations.first.id : null;
        _messages = [];
      }
    });
    if (_activeConversationId != null) {
      await _loadConversationMessages(_activeConversationId!);
    }
  }

  Future<void> _openHistorySheet() async {
    final lang = context.read<LanguageProvider>();
    await showModalBottomSheet(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              title: Text(lang.t('ai_history_title'),
                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
              trailing: TextButton.icon(
                icon: const Icon(Icons.add),
                label: Text(lang.t('new_ai_chat')),
                onPressed: () {
                  Navigator.pop(ctx);
                  _startNewConversation();
                },
              ),
            ),
            const Divider(height: 1),
            if (_conversations.isEmpty)
              Padding(
                padding: const EdgeInsets.all(24),
                child: Text(lang.t('no_ai_history'), style: const TextStyle(color: AppColors.inkSoft)),
              )
            else
              Flexible(
                child: ListView.builder(
                  shrinkWrap: true,
                  itemCount: _conversations.length,
                  itemBuilder: (_, i) {
                    final conv = _conversations[i];
                    final selected = conv.id == _activeConversationId;
                    return ListTile(
                      selected: selected,
                      leading: const Icon(Icons.auto_awesome, color: AppColors.slate),
                      title: Text(conv.title, maxLines: 1, overflow: TextOverflow.ellipsis),
                      subtitle: Text(
                        conv.lastMessagePreview.isNotEmpty ? conv.lastMessagePreview : '${conv.messageCount} msgs',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      trailing: IconButton(
                        icon: const Icon(Icons.delete_outline, color: AppColors.danger, size: 20),
                        onPressed: () async {
                          Navigator.pop(ctx);
                          await _deleteConversation(conv);
                        },
                      ),
                      onTap: () {
                        Navigator.pop(ctx);
                        _loadConversationMessages(conv.id);
                      },
                    );
                  },
                ),
              ),
          ],
        ),
      ),
    );
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scrollController.hasClients) return;
      final target = _scrollController.position.maxScrollExtent + 100;
      if (MediaQuery.disableAnimationsOf(context)) {
        _scrollController.jumpTo(target);
      } else {
        _scrollController.animateTo(
          target,
          duration: const Duration(milliseconds: 240),
          curve: Curves.easeOut,
        );
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final lang = context.watch<LanguageProvider>();
    final presetChips = [
      lang.t('ai_preset_1'),
      lang.t('ai_preset_2'),
      lang.t('ai_preset_3'),
    ];

    return Scaffold(
      backgroundColor: AppColors.clayBg,
      appBar: AppBar(
        backgroundColor: AppColors.slateDark,
        foregroundColor: Colors.white,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              lang.t('ai_banner_title'),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w700, color: Colors.white),
            ),
            Text(
              _aiConfigured ? 'Gemini AI' : lang.t('ai_not_configured'),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 11.5, color: Colors.white.withValues(alpha: 0.78)),
            ),
          ],
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.history_rounded),
            tooltip: lang.t('ai_history_title'),
            onPressed: _openHistorySheet,
          ),
          IconButton(
            icon: const Icon(Icons.add_comment_outlined),
            tooltip: lang.t('new_ai_chat'),
            onPressed: _startNewConversation,
          ),
        ],
      ),
      body: ResponsiveContentFrame(
        maxWidth: 820,
        child: Column(
          children: [
            if (!_aiConfigured)
              Container(
                width: double.infinity,
                color: AppColors.warningSoft,
                padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md, vertical: AppSpacing.sm),
                child: Row(
                  children: [
                    const Icon(Icons.info_outline_rounded, size: 16, color: AppColors.warning),
                    const SizedBox(width: AppSpacing.sm),
                    Expanded(
                      child: Text(
                        lang.t('ai_not_configured'),
                        style: const TextStyle(fontSize: 12, color: AppColors.warning, fontWeight: FontWeight.w600),
                      ),
                    ),
                  ],
                ),
              ),
            if (_errorMessage != null)
              Container(
                width: double.infinity,
                color: AppColors.dangerSoft,
                padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md, vertical: AppSpacing.xs),
                child: Row(
                  children: [
                    const Icon(Icons.error_outline_rounded, size: 16, color: AppColors.danger),
                    const SizedBox(width: AppSpacing.sm),
                    Expanded(
                      child: Text(
                        _errorMessage!,
                        style: const TextStyle(color: AppColors.danger, fontSize: 12),
                      ),
                    ),
                    TextButton(
                      onPressed: () => setState(() => _errorMessage = null),
                      child: Text(lang.t('close')),
                    ),
                  ],
                ),
              ),
            Expanded(
              child: _isLoadingHistory
                  ? const AppLoadingState()
                  : _messages.isEmpty
                      ? Center(
                          child: SingleChildScrollView(
                            padding: const EdgeInsets.all(AppSpacing.xl),
                            child: AppSurfaceCard(
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const CircleAvatar(
                                    radius: 28,
                                    backgroundColor: AppColors.slateDark,
                                    child: Icon(Icons.auto_awesome_rounded, color: Colors.white, size: 26),
                                  ),
                                  const SizedBox(height: AppSpacing.md),
                                  Text(
                                    lang.t('ai_welcome_msg'),
                                    textAlign: TextAlign.center,
                                    style: AppTextStyles.bodyMuted.copyWith(height: 1.5),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        )
                      : ListView.builder(
                          controller: _scrollController,
                          padding: const EdgeInsets.all(AppSpacing.lg),
                          itemCount: _messages.length + (_isSending ? 1 : 0),
                          itemBuilder: (context, idx) {
                            if (_isSending && idx == _messages.length) {
                              return Padding(
                                padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
                                child: Row(
                                  children: [
                                    const SizedBox(
                                      width: 18,
                                      height: 18,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                        color: AppColors.slate,
                                      ),
                                    ),
                                    const SizedBox(width: 10),
                                    Text(lang.t('ai_thinking'), style: AppTextStyles.bodyMuted),
                                  ],
                                ),
                              );
                            }
                            final msg = _messages[idx];
                            return _buildMessageBubble(msg, lang);
                          },
                        ),
            ),
            if (_messages.isEmpty)
              SizedBox(
                height: 44,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
                  itemCount: presetChips.length,
                  separatorBuilder: (_, __) => const SizedBox(width: AppSpacing.sm),
                  itemBuilder: (_, i) => ActionChip(
                    label: Text(presetChips[i], style: const TextStyle(fontSize: 12)),
                    onPressed: () => _sendPrompt(presetChips[i]),
                  ),
                ),
              ),
            const SizedBox(height: AppSpacing.xs),
            SafeArea(
              top: false,
              child: Container(
                padding: const EdgeInsets.fromLTRB(AppSpacing.md, AppSpacing.sm, AppSpacing.md, AppSpacing.md),
                decoration: const BoxDecoration(
                  color: AppColors.panel,
                  border: Border(top: BorderSide(color: AppColors.line)),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _textController,
                        maxLines: 3,
                        minLines: 1,
                        decoration: InputDecoration(
                          hintText: lang.t('ai_input_hint'),
                          filled: true,
                          fillColor: AppColors.clayBg,
                          contentPadding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg, vertical: AppSpacing.sm),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(AppRadius.xl),
                            borderSide: const BorderSide(color: AppColors.line),
                          ),
                          enabledBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(AppRadius.xl),
                            borderSide: const BorderSide(color: AppColors.line),
                          ),
                        ),
                        onSubmitted: (_) => _sendPrompt(),
                      ),
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    Material(
                      color: AppColors.slate,
                      shape: const CircleBorder(),
                      child: InkWell(
                        onTap: _isSending ? null : () => _sendPrompt(),
                        customBorder: const CircleBorder(),
                        child: Container(
                          width: 44,
                          height: 44,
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

  Widget _buildMessageBubble(AIMessageModel msg, LanguageProvider lang) {
    if (msg.isUser) {
      return Container(
        margin: const EdgeInsets.only(bottom: 12),
        alignment: Alignment.centerRight,
        child: Container(
          constraints: BoxConstraints(maxWidth: MediaQuery.of(context).size.width * 0.78),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: const BoxDecoration(
            color: AppColors.slate,
            borderRadius: BorderRadius.only(
              topLeft: Radius.circular(18),
              topRight: Radius.circular(18),
              bottomLeft: Radius.circular(18),
              bottomRight: Radius.circular(4),
            ),
          ),
          child: Text(msg.content, style: const TextStyle(color: Colors.white, fontSize: 13.5, height: 1.4)),
        ),
      );
    }

    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      alignment: Alignment.centerLeft,
      child: Container(
        constraints: BoxConstraints(maxWidth: MediaQuery.of(context).size.width * 0.88),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: AppColors.panel,
          borderRadius: const BorderRadius.only(
            topLeft: Radius.circular(18),
            topRight: Radius.circular(18),
            bottomRight: Radius.circular(18),
            bottomLeft: Radius.circular(4),
          ),
          border: Border.all(color: AppColors.line),
          boxShadow: AppTheme.softShadow,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(msg.content, style: const TextStyle(color: AppColors.ink, fontSize: 13.5, height: 1.45)),
            if (msg.safetyTip.isNotEmpty) ...[
              const SizedBox(height: AppSpacing.sm),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(AppSpacing.sm),
                decoration: BoxDecoration(
                  color: AppColors.warningSoft,
                  borderRadius: BorderRadius.circular(AppRadius.sm),
                  border: Border.all(color: AppColors.warning.withValues(alpha: 0.25)),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Icon(Icons.warning_amber_rounded, size: 17, color: AppColors.warning),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        msg.safetyTip,
                        style: AppTextStyles.caption.copyWith(color: AppColors.ink),
                      ),
                    ),
                  ],
                ),
              ),
            ],
            if (msg.recommendedProviders.isNotEmpty) ...[
              const SizedBox(height: 10),
              ...msg.recommendedProviders.map((p) => _buildRecommendedProviderCard(p, lang)),
            ],
            if (msg.suggestedRequestTitle.isNotEmpty) ...[
              const SizedBox(height: 8),
              OutlinedButton.icon(
                icon: const Icon(Icons.post_add, size: 16),
                label: Text(lang.t('draft_request_from_ai'), style: const TextStyle(fontSize: 12)),
                onPressed: () => Navigator.pushNamed(context, '/service-request-create'),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildRecommendedProviderCard(ProviderModel p, LanguageProvider lang) {
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: AppColors.clayBg,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.line),
      ),
      child: Row(
        children: [
          ProfileAvatar(imageUrl: p.avatarUrl, name: p.name, size: 38, borderRadius: 10),
          const SizedBox(width: 10),
          Expanded(
            child: InkWell(
              onTap: () => Navigator.pushNamed(context, '/provider-detail', arguments: p.id),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(p.name, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          lang.trCategory(p.category),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 11.5, color: AppColors.inkSoft),
                        ),
                      ),
                      const SizedBox(width: 6),
                      const Icon(Icons.star_rounded, size: 14, color: AppColors.brassDark),
                      const SizedBox(width: 2),
                      Text(
                        p.rating.toStringAsFixed(1),
                        style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: AppColors.inkSoft),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          IconButton(
            icon: const Icon(Icons.chat_bubble_outline, size: 18, color: AppColors.slate),
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => KarigorDirectChatScreen(karigor: p)),
            ),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.slate,
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              minimumSize: Size.zero,
            ),
            onPressed: () => RequestJobModal.show(context, karigor: p),
            child: Text(lang.t('book_now'), style: const TextStyle(fontSize: 11)),
          ),
        ],
      ),
    );
  }
}

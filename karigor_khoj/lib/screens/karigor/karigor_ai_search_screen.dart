import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../models/chat_model.dart';
import '../../models/service_request_model.dart';
import '../../services/api_service.dart';
import '../../services/language_provider.dart';
import '../../theme/app_theme.dart';
import '../../widgets/app_components.dart';

class KarigorAiSearchScreen extends StatefulWidget {
  const KarigorAiSearchScreen({super.key});

  @override
  State<KarigorAiSearchScreen> createState() => _KarigorAiSearchScreenState();
}

class _KarigorAiSearchScreenState extends State<KarigorAiSearchScreen> {
  final _textController = TextEditingController();
  final _scrollController = ScrollController();
  final List<_KarigorAiTurn> _turns = [];
  List<AIConversationModel> _conversations = [];
  int? _conversationId;
  bool _isSending = false;
  bool _isLoadingHistory = false;
  bool _aiConfigured = true;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _checkAiStatus());
  }

  @override
  void dispose() {
    _textController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _checkAiStatus() async {
    try {
      final status = await ApiService.getAiStatus();
      if (mounted) {
        setState(() => _aiConfigured = status['configured'] == true);
      }
    } catch (e) {
      if (mounted) {
        setState(
            () => _errorMessage = e.toString().replaceAll('Exception: ', ''));
      }
    }
  }

  Future<void> _sendPrompt([String? preset]) async {
    final prompt = (preset ?? _textController.text).trim();
    if (prompt.isEmpty || _isSending) return;
    _textController.clear();

    final language = context.read<LanguageProvider>().currentLanguage;
    setState(() {
      _isSending = true;
      _errorMessage = null;
    });

    try {
      final response = await ApiService.sendKarigorAiPrompt(
        conversationId: _conversationId,
        content: prompt,
        language: language,
      );
      if (!mounted) return;

      final rawRequests = response['matched_service_requests'];
      final requests = rawRequests is List
          ? rawRequests
              .whereType<Map<String, dynamic>>()
              .map(ServiceRequestModel.fromJson)
              .toList()
          : <ServiceRequestModel>[];
      final id = response['conversation_id'];
      final userMessage = AIMessageModel.fromJson(
        response['user_message'] as Map<String, dynamic>,
      );
      final assistantMessage = AIMessageModel.fromJson(
        response['assistant_message'] as Map<String, dynamic>,
      );

      setState(() {
        _conversationId = id is int ? id : int.tryParse('$id');
        _turns.add(
          _KarigorAiTurn(
            prompt: userMessage.content,
            answer: assistantMessage.content,
            requests: requests,
          ),
        );
        _isSending = false;
      });
      _scrollToBottom();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isSending = false;
        _errorMessage = e.toString().replaceAll('Exception: ', '');
      });
    }
  }

  void _startNewSearch() {
    setState(() {
      _conversationId = null;
      _turns.clear();
      _errorMessage = null;
    });
  }

  Future<void> _loadConversationMessages(int conversationId) async {
    setState(() {
      _isLoadingHistory = true;
      _conversationId = conversationId;
      _errorMessage = null;
    });
    try {
      final page = await ApiService.getAiMessages(conversationId, pageSize: 50);
      if (!mounted) return;

      final turns = <_KarigorAiTurn>[];
      String? prompt;
      for (final message in page.results) {
        if (message.isUser) {
          prompt = message.content;
        } else if (prompt != null) {
          turns.add(
            _KarigorAiTurn(
              prompt: prompt,
              answer: message.content,
              requests: message.matchedServiceRequests,
            ),
          );
          prompt = null;
        }
      }

      setState(() {
        _turns
          ..clear()
          ..addAll(turns);
        _isLoadingHistory = false;
      });
      _scrollToBottom();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isLoadingHistory = false;
        _errorMessage = e.toString().replaceAll('Exception: ', '');
      });
    }
  }

  Future<void> _openHistorySheet() async {
    final lang = context.read<LanguageProvider>();
    setState(() => _isLoadingHistory = true);
    try {
      final page = await ApiService.getAiConversations(
        isArchived: false,
        pageSize: 30,
      );
      if (!mounted) return;
      setState(() {
        _conversations = page.results;
        _isLoadingHistory = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isLoadingHistory = false;
        _errorMessage = e.toString().replaceAll('Exception: ', '');
      });
      return;
    }

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (sheetContext) => SafeArea(
        child: SizedBox(
          height: MediaQuery.sizeOf(sheetContext).height * 0.65,
          child: Column(
            children: [
              ListTile(
                title: Text(
                  lang.t('ai_history_title'),
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 16,
                  ),
                ),
                trailing: TextButton.icon(
                  icon: const Icon(Icons.add),
                  label: Text(lang.t('karigor_ai_new_search')),
                  onPressed: () {
                    Navigator.pop(sheetContext);
                    _startNewSearch();
                  },
                ),
              ),
              const Divider(height: 1),
              if (_conversations.isEmpty)
                Expanded(
                  child: Center(
                    child: Text(
                      lang.t('no_ai_history'),
                      style: const TextStyle(color: AppColors.inkSoft),
                    ),
                  ),
                )
              else
                Expanded(
                  child: ListView.builder(
                    itemCount: _conversations.length,
                    itemBuilder: (_, index) {
                      final conversation = _conversations[index];
                      return ListTile(
                        selected: conversation.id == _conversationId,
                        leading: const Icon(
                          Icons.auto_awesome,
                          color: AppColors.terracotta,
                        ),
                        title: Text(
                          conversation.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        subtitle: Text(
                          conversation.lastMessagePreview.isNotEmpty
                              ? conversation.lastMessagePreview
                              : '${conversation.messageCount} msgs',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        trailing: IconButton(
                          icon: const Icon(
                            Icons.delete_outline,
                            color: AppColors.danger,
                            size: 20,
                          ),
                          tooltip: lang.t('delete_request_btn'),
                          onPressed: () async {
                            Navigator.pop(sheetContext);
                            await _deleteConversation(conversation);
                          },
                        ),
                        onTap: () {
                          Navigator.pop(sheetContext);
                          _loadConversationMessages(conversation.id);
                        },
                      );
                    },
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _deleteConversation(AIConversationModel conversation) async {
    final lang = context.read<LanguageProvider>();
    final confirmed = await showAppConfirmDialog(
      context,
      title: lang.t('delete_request_btn'),
      message: lang.t('delete_chat_confirm'),
      cancelLabel: lang.t('cancel'),
      confirmLabel: lang.t('delete_request_btn'),
      isDestructive: true,
    );
    if (!confirmed) return;

    try {
      await ApiService.deleteAiConversation(conversation.id);
      if (!mounted) return;
      setState(() {
        _conversations.removeWhere((item) => item.id == conversation.id);
        if (_conversationId == conversation.id) {
          _conversationId = null;
          _turns.clear();
        }
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _errorMessage = e.toString().replaceAll('Exception: ', '');
      });
    }
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollController.hasClients) {
        _scrollController.animateTo(
          _scrollController.position.maxScrollExtent,
          duration: const Duration(milliseconds: 250),
          curve: Curves.easeOut,
        );
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final lang = context.watch<LanguageProvider>();
    final prompts = [
      lang.t('karigor_ai_example_gas'),
      lang.t('karigor_ai_example_plumbing'),
      lang.t('karigor_ai_example_any'),
    ];

    return Scaffold(
      backgroundColor: AppColors.clayBg,
      appBar: AppBar(
        backgroundColor: AppColors.terracotta,
        foregroundColor: Colors.white,
        title: Text(
          lang.t('karigor_ai_title'),
          style: const TextStyle(
            color: Colors.white,
            fontSize: 16,
            fontWeight: FontWeight.w700,
          ),
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.history_rounded),
            tooltip: lang.t('ai_history_title'),
            onPressed: _openHistorySheet,
          ),
          IconButton(
            icon: const Icon(Icons.add_comment_outlined),
            tooltip: lang.t('karigor_ai_new_search'),
            onPressed: _startNewSearch,
          ),
        ],
      ),
      body: Column(
        children: [
          if (!_aiConfigured) _InfoBanner(message: lang.t('ai_not_configured')),
          if (_errorMessage != null)
            _ErrorBanner(
              message: _errorMessage!,
              onClose: () => setState(() => _errorMessage = null),
              closeLabel: lang.t('close'),
            ),
          Expanded(
            child: _isLoadingHistory
                ? const AppLoadingState()
                : _turns.isEmpty
                    ? Center(
                        child: SingleChildScrollView(
                          padding: const EdgeInsets.all(AppSpacing.xl),
                          child: AppSurfaceCard(
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const CircleAvatar(
                                  radius: 28,
                                  backgroundColor: AppColors.terracottaSoft,
                                  child: Icon(
                                    Icons.manage_search_rounded,
                                    color: AppColors.terracotta,
                                    size: 28,
                                  ),
                                ),
                                const SizedBox(height: AppSpacing.md),
                                Text(
                                  lang.t('karigor_ai_welcome'),
                                  textAlign: TextAlign.center,
                                  style: AppTextStyles.bodyMuted
                                      .copyWith(height: 1.5),
                                ),
                              ],
                            ),
                          ),
                        ),
                      )
                    : ListView.builder(
                        controller: _scrollController,
                        padding: const EdgeInsets.all(AppSpacing.lg),
                        itemCount: _turns.length,
                        itemBuilder: (context, index) =>
                            _buildTurn(_turns[index], lang),
                      ),
          ),
          if (_isSending)
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.lg,
                AppSpacing.xs,
                AppSpacing.lg,
                AppSpacing.sm,
              ),
              child: Row(
                children: [
                  const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: AppColors.terracotta,
                    ),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  Text(lang.t('ai_thinking'), style: AppTextStyles.bodyMuted),
                ],
              ),
            ),
          if (_turns.isEmpty)
            SizedBox(
              height: 44,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
                itemCount: prompts.length,
                separatorBuilder: (_, __) =>
                    const SizedBox(width: AppSpacing.sm),
                itemBuilder: (_, index) => ActionChip(
                  label: Text(
                    prompts[index],
                    style: const TextStyle(fontSize: 12),
                  ),
                  onPressed:
                      _isSending ? null : () => _sendPrompt(prompts[index]),
                ),
              ),
            ),
          SafeArea(
            top: false,
            child: Container(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.md,
                AppSpacing.sm,
                AppSpacing.md,
                AppSpacing.md,
              ),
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
                      textInputAction: TextInputAction.send,
                      decoration: InputDecoration(
                        hintText: lang.t('karigor_ai_input_hint'),
                        filled: true,
                        fillColor: AppColors.clayBg,
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: AppSpacing.lg,
                          vertical: AppSpacing.sm,
                        ),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(AppRadius.xl),
                          borderSide: const BorderSide(color: AppColors.line),
                        ),
                      ),
                      onSubmitted: (_) => _sendPrompt(),
                    ),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  Material(
                    color: AppColors.terracotta,
                    shape: const CircleBorder(),
                    child: InkWell(
                      onTap: _isSending ? null : () => _sendPrompt(),
                      customBorder: const CircleBorder(),
                      child: SizedBox(
                        width: 44,
                        height: 44,
                        child: Center(
                          child: _isSending
                              ? const SizedBox(
                                  width: 18,
                                  height: 18,
                                  child: CircularProgressIndicator(
                                    color: Colors.white,
                                    strokeWidth: 2,
                                  ),
                                )
                              : const Icon(
                                  Icons.send_rounded,
                                  color: Colors.white,
                                  size: 20,
                                ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTurn(_KarigorAiTurn turn, LanguageProvider lang) {
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Align(
            alignment: Alignment.centerRight,
            child: Container(
              constraints: BoxConstraints(
                maxWidth: MediaQuery.sizeOf(context).width * 0.82,
              ),
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.md,
                vertical: AppSpacing.sm,
              ),
              decoration: BoxDecoration(
                color: AppColors.terracotta,
                borderRadius: BorderRadius.circular(AppRadius.lg),
              ),
              child: Text(
                turn.prompt,
                style: const TextStyle(color: Colors.white),
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          AppSurfaceCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(turn.answer, style: AppTextStyles.body),
                if (turn.requests.isNotEmpty) ...[
                  const SizedBox(height: AppSpacing.md),
                  Text(
                    '${lang.t('karigor_ai_matches')} (${turn.requests.length})',
                    style: AppTextStyles.h3.copyWith(
                      color: AppColors.terracottaDark,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  ...turn.requests.map((request) => _buildRequestCard(request)),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildRequestCard(ServiceRequestModel request) {
    final title =
        request.title.isNotEmpty ? request.title : request.description;
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.sm),
      child: AppSurfaceCard(
        onTap: () => Navigator.pushNamed(
          context,
          '/service-request-detail',
          arguments: request.id,
        ),
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: AppTextStyles.h3,
            ),
            if (request.displayLocation.isNotEmpty) ...[
              const SizedBox(height: AppSpacing.xs),
              Row(
                children: [
                  const Icon(
                    Icons.location_on_outlined,
                    size: 16,
                    color: AppColors.terracotta,
                  ),
                  const SizedBox(width: AppSpacing.xxs),
                  Expanded(
                    child: Text(
                      request.displayLocation,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTextStyles.caption,
                    ),
                  ),
                ],
              ),
            ],
            if (request.budgetAmount > 0) ...[
              const SizedBox(height: AppSpacing.xs),
              Text(
                '৳${request.budgetAmount.toStringAsFixed(0)}',
                style: AppTextStyles.label.copyWith(
                  color: AppColors.terracottaDark,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _KarigorAiTurn {
  final String prompt;
  final String answer;
  final List<ServiceRequestModel> requests;

  const _KarigorAiTurn({
    required this.prompt,
    required this.answer,
    required this.requests,
  });
}

class _InfoBanner extends StatelessWidget {
  final String message;

  const _InfoBanner({required this.message});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      color: AppColors.warningSoft,
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Text(
        message,
        style: const TextStyle(
          color: AppColors.warning,
          fontSize: 12,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}

class _ErrorBanner extends StatelessWidget {
  final String message;
  final String closeLabel;
  final VoidCallback onClose;

  const _ErrorBanner({
    required this.message,
    required this.closeLabel,
    required this.onClose,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      color: AppColors.dangerSoft,
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.md,
        vertical: AppSpacing.xs,
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(
              message,
              style: const TextStyle(color: AppColors.danger, fontSize: 12),
            ),
          ),
          TextButton(onPressed: onClose, child: Text(closeLabel)),
        ],
      ),
    );
  }
}

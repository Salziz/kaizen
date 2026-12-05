import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../controllers/chat_controller.dart';
import '../models/chat_message.dart';
import '../models/project_item.dart';
import '../models/project_state.dart';
import '../services/conversation_store.dart';
import '../services/recommendation_gate.dart';
import '../services/shortlist_generator.dart';
import '../services/voice_input.dart';
import '../services/stack_summary.dart' show formatMoneyAmount;
import '../widgets/shortlist_estimate_widget.dart';
import '../widgets/groq_api_key_modal.dart';

const _characterLimit = 2000;
const _warningThreshold = 1800;

class ChatScreen extends StatefulWidget {
  const ChatScreen({
    super.key,
    this.controller,
    this.project,
    this.projectTitle = 'New project',
    this.voiceInput,
    this.shareSummary,
  });

  final ChatController? controller;
  final ProjectItem? project;
  final String projectTitle;

  /// Speech-to-text for the composer. Defaults to the platform recogniser.
  final VoiceInput? voiceInput;

  /// Sends a stack summary to the share sheet. Defaults to share_plus.
  final ShareSummary? shareSummary;

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen>
    with WidgetsBindingObserver, RestorationMixin {
  static const _backgroundedAtKey = 'backgrounded_at';

  late final ConversationStore _store;
  late final ChatController _controller;
  late final bool _ownsController;
  final SharedPreferencesAsync _preferences = SharedPreferencesAsync();
  final TextEditingController _textController = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  final RestorableDateTimeN _backgroundedAt = RestorableDateTimeN(null);
  final RestorableString _lastEvent = RestorableString('App launched');
  bool _resumeHandled = false;
  bool _showNewReplyPill = false;
  int _lastMessageCount = 0;
  bool _initialized = false;
  bool _isSending = false;
  bool _hasGroqKey = false;
  bool _groqKeyChecked = false;
  bool _isListening = false;
  String _textBeforeListening = '';
  late final VoiceInput _voiceInput;
  late ProjectItem? _currentProject;

  @override
  String get restorationId => 'chat_screen';

  @override
  void initState() {
    super.initState();
    _currentProject = widget.project;
    _scrollController.addListener(_hidePillAtBottom);
    _voiceInput = widget.voiceInput ?? SpeechToTextVoiceInput();
    _store = ConversationStore(projectId: widget.project?.id);
    _ownsController = widget.controller == null;
    _controller = widget.controller ?? ChatController(_store);
    _controller.addListener(_onControllerChanged);
    WidgetsBinding.instance.addObserver(this);
    unawaited(_restorePersistedBackgroundTime());
    unawaited(_initialize());
    unawaited(_checkGroqKeyStatus());
  }

  Future<void> _checkGroqKeyStatus() async {
    final key = await _preferences.getString('groq_api_key');
    if (mounted) {
      setState(() {
        const buildKey = String.fromEnvironment('GROQ_API_KEY');
        _hasGroqKey =
            (key != null && key.trim().isNotEmpty) || buildKey.isNotEmpty;
        _groqKeyChecked = true;
      });
    }
  }

  /// Keeps the project card on the home screen in step with the tools
  /// ticked in the estimate and their monthly total.
  void _onEstimateChanged(List<String> tools, double? monthlyTotal) {
    final project = _currentProject;
    if (project == null) return;
    if (tools.isEmpty) {
      unawaited(_persistProjectUpdate(project.copyWith(chosenTools: const [])));
      return;
    }
    unawaited(
      _persistProjectUpdate(
        project.copyWith(
          tools: tools,
          chosenTools: tools,
          estimatedMonthlyCost: monthlyTotal == null
              ? 'Unknown'
              : '\$${formatMoneyAmount(monthlyTotal)}',
          status: 'Architecture Ready',
          updatedAt: DateTime.now(),
        ),
      ),
    );
  }

  Future<void> _persistProjectUpdate(ProjectItem updated) async {
    setState(() {
      _currentProject = updated;
    });
    try {
      final raw = await _preferences.getString('saved_projects');
      if (raw != null) {
        final list = ProjectItem.decodeList(raw);
        final index = list.indexWhere((p) => p.id == updated.id);
        if (index != -1) {
          list[index] = updated;
          await _preferences.setString(
            'saved_projects',
            ProjectItem.encodeList(list),
          );
        }
      }
    } catch (_) {}
  }

  String _deriveShortTitle(String text) {
    final clean = text.replaceAll(RegExp(r'[^a-zA-Z0-9\s]'), ' ').trim();
    final words = clean.split(RegExp(r'\s+')).where((w) {
      final l = w.toLowerCase();
      return l.length > 2 &&
          !const [
            'the',
            'and',
            'for',
            'with',
            'from',
            'this',
            'that',
            'building',
            'create',
            'make',
            'want',
            'need',
            'app',
            'application',
            'project',
            'platform',
            'tool',
            'system',
            'stack',
          ].contains(l);
    }).toList();
    if (words.length >= 2) {
      String cap(String s) => s[0].toUpperCase() + s.substring(1).toLowerCase();
      return '${cap(words[0])} ${cap(words[1])}';
    } else if (words.isNotEmpty) {
      String cap(String s) => s[0].toUpperCase() + s.substring(1).toLowerCase();
      return '${cap(words[0])} Hub';
    }
    return 'App Workspace';
  }

  void _showEditTitleDialog() {
    final controller = TextEditingController(
      text: _currentProject?.title ?? widget.projectTitle,
    );
    showDialog<void>(
      context: context,
      builder: (dialogCtx) {
        return AlertDialog(
          backgroundColor: const Color(0xFF17191F),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
            side: const BorderSide(color: Color(0xFF2A2D35)),
          ),
          title: const Text(
            'Rename Project',
            style: TextStyle(
              color: Colors.white,
              fontSize: 18,
              fontWeight: FontWeight.w700,
            ),
          ),
          content: TextField(
            controller: controller,
            autofocus: true,
            style: const TextStyle(color: Colors.white),
            decoration: InputDecoration(
              hintText: 'Project Name',
              hintStyle: const TextStyle(color: Color(0xFF71717A)),
              filled: true,
              fillColor: const Color(0xFF1E2128),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: const BorderSide(color: Color(0xFF2A2D35)),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: const BorderSide(color: Color(0xFFC6F432)),
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogCtx),
              child: const Text(
                'Cancel',
                style: TextStyle(color: Color(0xFFA1A1AA)),
              ),
            ),
            ElevatedButton(
              onPressed: () {
                final newName = controller.text.trim();
                if (newName.isNotEmpty && _currentProject != null) {
                  unawaited(
                    _persistProjectUpdate(
                      _currentProject!.copyWith(title: newName),
                    ),
                  );
                }
                Navigator.pop(dialogCtx);
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFFC6F432),
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              child: const Text('Save'),
            ),
          ],
        );
      },
    );
  }

  @override
  void restoreState(RestorationBucket? oldBucket, bool initialRestore) {
    registerForRestoration(_backgroundedAt, 'backgrounded_at');
    registerForRestoration(_lastEvent, 'last_event');
    if (initialRestore && _backgroundedAt.value != null) {
      _recordResumeFromBackground();
    }
  }

  Future<void> _initialize() async {
    await _controller.loadInitialState();
    if (_controller.messages.isEmpty && _currentProject != null) {
      if (_currentProject!.title == 'Pulse AI' ||
          _currentProject!.title == 'Kite Mobile' ||
          _currentProject!.title == 'Nova Storefront') {
        _seedProjectConversation(_currentProject!);
        unawaited(_store.saveThread(_controller.messages));
      }
    }
    final draft = await _store.loadDraft();
    if (!mounted) {
      return;
    }
    _textController.value = TextEditingValue(
      text: draft,
      selection: TextSelection.collapsed(offset: draft.length),
    );
    setState(() => _initialized = true);
  }

  void _seedProjectConversation(ProjectItem project) {
    final (
      String userPrompt,
      ShortlistResult shortlist,
    ) = switch (project.title) {
      'Pulse AI' => (
        'Building an autonomous research agent for finance analysts. It needs Python/Dart execution, long-term memory with pgvector, error monitoring, and workflow scheduling. Hard budget of \$100/mo.',
        const ShortlistResult(
          gate: GateResult(verdict: GateVerdict.enough),
          budgetAcknowledgment:
              'Based on your hard budget of USD 100/mo, here is a tailored architecture stack:',
          budget: Budget(
            amount: 100,
            currency: 'USD',
            hard: true,
            period: BudgetPeriod.monthly,
          ),
          recommendations: [
            ToolRecommendation(
              name: 'Supabase',
              category: 'Database & Vector',
              rationale:
                  'Postgres with pgvector extension for long-term agent memory and retrieval.',
              tradeoff: 'Requires SQL knowledge and index tuning.',
              budgetAssessment:
                  'Fits within your hard cap of USD 100 (Starter free, Pro \$25/mo).',
            ),
            ToolRecommendation(
              name: 'Sentry',
              category: 'Monitoring',
              rationale:
                  'Captures runtime exceptions and execution traces in agent jobs.',
              tradeoff: 'Event quota limits on high-frequency loops.',
              budgetAssessment:
                  'Fits within your hard cap (Developer free tier, Team \$29/mo).',
            ),
            ToolRecommendation(
              name: 'Trigger.dev',
              category: 'Background Jobs',
              rationale:
                  'Serverless background jobs with long timeouts for financial report generation.',
              tradeoff: 'Higher rung costs at scale.',
              budgetAssessment:
                  'Fits within your hard cap (Free hobby tier, Pro \$50/mo).',
            ),
          ],
        ),
      ),
      'Kite Mobile' => (
        'Building a cross-platform Flutter app for real-time team messaging on iOS and Android. Hard budget of \$50/month.',
        const ShortlistResult(
          gate: GateResult(verdict: GateVerdict.enough),
          budgetAcknowledgment:
              'Based on your hard budget of USD 50/mo, here is a tailored starter shortlist:',
          budget: Budget(
            amount: 50,
            currency: 'USD',
            hard: true,
            period: BudgetPeriod.monthly,
          ),
          recommendations: [
            ToolRecommendation(
              name: 'Supabase',
              category: 'Backend & Sync',
              rationale:
                  'Managed Postgres, instant real-time websockets, and built-in auth.',
              tradeoff: 'Connection pooling limits on lower tiers.',
              budgetAssessment:
                  'Fits within your hard cap of USD 50 (Pro \$25/mo).',
            ),
            ToolRecommendation(
              name: 'Sentry',
              category: 'Crash Reporting',
              rationale:
                  'Real-time crash reporting and ANR tracking across iOS and Android.',
              tradeoff: 'Sampling configuration needed for high traffic.',
              budgetAssessment:
                  'Fits within your hard cap (Developer free tier, Team \$29/mo).',
            ),
          ],
        ),
      ),
      'Nova Storefront' => (
        'Building a high-conversion mobile storefront with checkout and product catalog. Hard budget of \$150/mo.',
        const ShortlistResult(
          gate: GateResult(verdict: GateVerdict.enough),
          budgetAcknowledgment:
              'Based on your hard budget of USD 150/mo, here is a tailored starter shortlist:',
          budget: Budget(
            amount: 150,
            currency: 'USD',
            hard: true,
            period: BudgetPeriod.monthly,
          ),
          recommendations: [
            ToolRecommendation(
              name: 'Shopify',
              category: 'Ecommerce Platform',
              rationale:
                  'Hosted storefront engine with headless Storefront API for Flutter.',
              tradeoff: 'Monthly platform subscription.',
              budgetAssessment:
                  'Fits within your hard cap (Basic plan \$39/mo).',
            ),
            ToolRecommendation(
              name: 'Stripe',
              category: 'Payments',
              rationale:
                  'Apple Pay, Google Pay, and international card checkout processing.',
              tradeoff: 'Transaction percentage and flat fees.',
              budgetAssessment:
                  'Transaction-based fees. Base fee is \$0.30/txn + 2.9%.',
            ),
            ToolRecommendation(
              name: 'Sentry',
              category: 'Performance',
              rationale:
                  'Monitors checkout latency and mobile cart abandonment errors.',
              tradeoff: 'Transaction tracing quota.',
              budgetAssessment:
                  'Fits within your hard cap (Free tier or Team \$29/mo).',
            ),
          ],
        ),
      ),
      _ => (
        'Evaluating architecture and stack for ${project.title} (${project.domain}).',
        ShortlistResult(
          gate: const GateResult(verdict: GateVerdict.enough),
          budgetAcknowledgment:
              'Starter recommendations based on your selected tools:',
          recommendations: project.tools.map((toolName) {
            return ToolRecommendation(
              name: toolName,
              category: 'Infrastructure',
              rationale: 'Primary component selected for ${project.title}.',
              tradeoff:
                  'Consider operational requirements as user volume grows.',
              budgetAssessment: 'Evaluating pricing against usage rungs.',
            );
          }).toList(),
        ),
      ),
    };

    final userMsg = ChatMessage(
      id: 'seed-user-${project.id}',
      text: userPrompt,
      sender: MessageSender.user,
      timestamp: DateTime.now().subtract(const Duration(minutes: 5)),
      status: MessageStatus.sent,
    );

    final assistantMsg = ChatMessage(
      id: 'seed-assistant-${project.id}',
      text: shortlist.toReplyText(),
      sender: MessageSender.assistant,
      timestamp: DateTime.now().subtract(const Duration(minutes: 4)),
      status: MessageStatus.sent,
      shortlist: shortlist,
    );

    _controller.messages.addAll([userMsg, assistantMsg]);
  }

  void _onControllerChanged() {
    if (!mounted) {
      return;
    }
    final grew = _controller.messages.length > _lastMessageCount;
    _lastMessageCount = _controller.messages.length;
    if (grew) {
      if (_isAtBottom()) {
        _scrollToBottom();
      } else {
        _showNewReplyPill = true;
      }
    }
    setState(() {});
  }

  /// The "new reply" pill goes away once the person reaches the bottom,
  /// however they got there.
  void _hidePillAtBottom() {
    if (_showNewReplyPill && _isAtBottom()) {
      setState(() => _showNewReplyPill = false);
    }
  }

  bool _isAtBottom() {
    if (!_scrollController.hasClients) {
      return true;
    }
    return _scrollController.position.pixels >=
        _scrollController.position.maxScrollExtent - 40;
  }

  void _scrollToBottom() {
    if (_showNewReplyPill && mounted) {
      setState(() => _showNewReplyPill = false);
    }
    if (!_scrollController.hasClients) {
      return;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scrollController.hasClients) {
        return;
      }
      _scrollController.animateTo(
        _scrollController.position.maxScrollExtent,
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeOut,
      );
    });
  }

  Future<void> _send() async {
    if (_isSending) {
      return;
    }
    final text = _textController.text;
    if (text.trim().isEmpty || text.characters.length > _characterLimit) {
      return;
    }

    setState(() => _isSending = true);
    try {
      // Auto-name untitled project on first prompt
      if (_currentProject != null &&
          (_currentProject!.title.startsWith('Untitled') ||
              _currentProject!.title.startsWith('New project'))) {
        final autoTitle = _deriveShortTitle(text);
        unawaited(
          _persistProjectUpdate(_currentProject!.copyWith(title: autoTitle)),
        );
      }

      await _controller.sendMessage(text);
      if (!mounted) {
        return;
      }
      _textController.clear();
      await _store.saveDraft('');

      // If a shortlist was produced, update project metadata (tools, status)
      if (_currentProject != null && _controller.messages.isNotEmpty) {
        final lastMsg = _controller.messages.last;
        if (lastMsg.shortlist != null &&
            lastMsg.shortlist!.recommendations.isNotEmpty) {
          final recommendedTools = lastMsg.shortlist!.recommendations
              .map((r) => r.name)
              .toList();
          unawaited(
            _persistProjectUpdate(
              _currentProject!.copyWith(
                tools: recommendedTools,
                chosenTools: const [],
                status: 'Architecture Ready',
                updatedAt: DateTime.now(),
              ),
            ),
          );
        }
      }
    } finally {
      if (mounted) {
        setState(() => _isSending = false);
      }
    }
  }

  Future<void> _toggleListening() async {
    if (_isListening) {
      await _voiceInput.stop();
      if (mounted) {
        setState(() => _isListening = false);
      }
      return;
    }

    final available = await _voiceInput.initialize();
    if (!mounted) {
      return;
    }
    if (!available) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          key: Key('voice_unavailable_snackbar'),
          content: Text(
            "Voice input isn't available here. Check microphone "
            'permission, or type your description instead.',
          ),
        ),
      );
      return;
    }

    final existing = _textController.text.trimRight();
    _textBeforeListening = existing.isEmpty ? '' : '$existing ';
    setState(() => _isListening = true);
    await _voiceInput.start(
      onWords: (words) {
        if (!mounted) {
          return;
        }
        final text = '$_textBeforeListening$words';
        _textController.value = TextEditingValue(
          text: text,
          selection: TextSelection.collapsed(offset: text.length),
        );
        unawaited(_store.saveDraft(text));
        setState(() {});
      },
      onDone: () {
        if (mounted) {
          setState(() => _isListening = false);
        }
      },
    );
  }

  Future<void> _shareSummary(String summary) async {
    final share = widget.shareSummary;
    if (share != null) {
      await share(summary);
      return;
    }
    await SharePlus.instance.share(
      ShareParams(text: summary, subject: 'My starter stack from Kaizen'),
    );
  }

  void _retryLatest() {
    final userMessages = _controller.messages.where(
      (item) =>
          item.sender == MessageSender.user &&
          (item.status == MessageStatus.pending ||
              item.status == MessageStatus.sent ||
              item.status == MessageStatus.failed),
    );
    if (userMessages.isEmpty) {
      return;
    }
    unawaited(_controller.retry(userMessages.last.id));
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    switch (state) {
      case AppLifecycleState.paused:
      case AppLifecycleState.hidden:
      case AppLifecycleState.inactive:
        _saveBackgroundTime();
        break;
      case AppLifecycleState.resumed:
        if (_backgroundedAt.value != null) {
          setState(_recordResumeFromBackground);
        }
        break;
      case AppLifecycleState.detached:
        break;
    }
  }

  void _saveBackgroundTime() {
    _resumeHandled = false;
    _backgroundedAt.value ??= DateTime.now();
    final backgroundedAt = _backgroundedAt.value;
    unawaited(
      _store.saveDraft(_textController.text).then((_) async {
        if (backgroundedAt != null) {
          await _preferences.setString(
            _backgroundedAtKey,
            backgroundedAt.toIso8601String(),
          );
        }
      }),
    );
  }

  void _recordResumeFromBackground() {
    if (_resumeHandled || _backgroundedAt.value == null) {
      return;
    }
    _resumeHandled = true;
    final elapsed = DateTime.now().difference(_backgroundedAt.value!);
    _lastEvent.value = 'Resumed after ${elapsed.inSeconds}s backgrounded';
    _backgroundedAt.value = null;
    unawaited(_preferences.remove(_backgroundedAtKey));
  }

  Future<void> _restorePersistedBackgroundTime() async {
    final savedValue = await _preferences.getString(_backgroundedAtKey);
    final backgroundedAt = savedValue == null
        ? null
        : DateTime.tryParse(savedValue);
    if (!mounted ||
        _resumeHandled ||
        backgroundedAt == null ||
        _backgroundedAt.value != null) {
      return;
    }
    setState(() {
      _backgroundedAt.value = backgroundedAt;
      _recordResumeFromBackground();
    });
  }

  @override
  void dispose() {
    if (_isListening) {
      unawaited(_voiceInput.stop());
    }
    WidgetsBinding.instance.removeObserver(this);
    _scrollController.removeListener(_hidePillAtBottom);
    _controller.removeListener(_onControllerChanged);
    if (_ownsController) {
      _controller.dispose();
    }
    _backgroundedAt.dispose();
    _lastEvent.dispose();
    _textController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider.value(
      value: _controller,
      child: Scaffold(
        backgroundColor: const Color(0xFF0B0C0F),
        appBar: AppBar(
          backgroundColor: const Color(0xFF0B0C0F),
          elevation: 0,
          iconTheme: const IconThemeData(color: Color(0xFFA1A1AA)),
          bottom: const PreferredSize(
            preferredSize: Size.fromHeight(1),
            child: Divider(height: 1, color: Color(0xFF2A2D35)),
          ),
          title: InkWell(
            key: const Key('chat_title_button'),
            onTap: _showEditTitleDialog,
            borderRadius: BorderRadius.circular(8),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 2),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Flexible(
                        child: Text(
                          _currentProject?.title ?? widget.projectTitle,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      const SizedBox(width: 5),
                      const Icon(
                        Icons.edit_outlined,
                        size: 13,
                        color: Color(0xFF71717A),
                      ),
                    ],
                  ),
                  Text(
                    'Last reply: ${_controller.lastRoundTripMs == null ? '—' : '${(_controller.lastRoundTripMs! / 1000).toStringAsFixed(1)}s'}',
                    style: const TextStyle(
                      fontSize: 11,
                      color: Color(0xFFA1A1AA),
                    ),
                  ),
                ],
              ),
            ),
          ),
          actions: [
            Tooltip(
              message: _hasGroqKey
                  ? 'Groq Live Mode (Active)'
                  : 'Configure Groq API Key',
              child: IconButton(
                key: const Key('chat_api_key_button'),
                icon: Icon(
                  _hasGroqKey ? Icons.bolt_rounded : Icons.key_outlined,
                  color: _hasGroqKey
                      ? const Color(0xFFC6F432)
                      : const Color(0xFFA1A1AA),
                ),
                onPressed: () async {
                  await showGroqApiKeyModal(
                    context,
                    onKeyChanged: _checkGroqKeyStatus,
                  );
                },
              ),
            ),
            const SizedBox(width: 8),
          ],
        ),
        body: SafeArea(
          child: Column(
            children: [
              Expanded(
                child: Stack(
                  children: [
                    _buildThread(),
                    if (_showNewReplyPill)
                      Positioned(
                        bottom: 12,
                        left: 0,
                        right: 0,
                        child: Center(
                          child: _NewReplyPill(onTap: _scrollToBottom),
                        ),
                      ),
                  ],
                ),
              ),
              _buildComposer(),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildThread() {
    final messages = _controller.messages;
    if (!_initialized && messages.isEmpty) {
      return const _EmptyState();
    }
    if (messages.isEmpty) {
      return _EmptyState(lifecycleMessage: _lastEvent.value);
    }
    return ListView.builder(
      controller: _scrollController,
      padding: const EdgeInsets.fromLTRB(16, 18, 16, 10),
      itemCount:
          messages.length +
          (_controller.replyState == ReplyState.waiting ||
                  _controller.replyState == ReplyState.overdue
              ? 1
              : 0),
      itemBuilder: (context, index) {
        if (index == messages.length) {
          return _ReplyDots(
            overdue: _controller.replyState == ReplyState.overdue,
          );
        }
        final message = messages[index];
        if (message.sender == MessageSender.user) {
          return _UserBubble(
            message: message,
            showSending:
                message.status == MessageStatus.pending &&
                _controller.replyState != ReplyState.noAnswer,
            showNoAnswer:
                message.status == MessageStatus.sent &&
                _controller.replyState == ReplyState.noAnswer,
            onRetry: message.status == MessageStatus.failed
                ? () => unawaited(_controller.retry(message.id))
                : null,
          );
        }
        return _AssistantBlock(
          message: message,
          projectTitle: _currentProject?.title ?? widget.projectTitle,
          onShareSummary: _shareSummary,
          onEstimateChanged: _onEstimateChanged,
          chosenTools: _currentProject?.chosenTools ?? const [],
        );
      },
    );
  }

  Widget _buildComposer() {
    final text = _textController.text;
    final characterCount = text.characters.length;
    final over = characterCount > _characterLimit;
    final waiting =
        _controller.replyState == ReplyState.waiting ||
        _controller.replyState == ReplyState.overdue;
    final canSend = text.trim().isNotEmpty && !over && !waiting && !_isSending;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 6, 16, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          if (_groqKeyChecked && !_hasGroqKey)
            _OfflineModeNotice(
              onAddKey: () => showGroqApiKeyModal(
                context,
                onKeyChanged: _checkGroqKeyStatus,
              ),
            ),
          if (_controller.replyState == ReplyState.noAnswer ||
              _controller.errorMessage != null)
            _RetryBanner(
              label:
                  _controller.errorMessage ??
                  "Kaizen didn't answer. Tap to try again.",
              onTap: _retryLatest,
            ),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: Container(
                  constraints: const BoxConstraints(maxHeight: 120),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFF17191F),
                    borderRadius: BorderRadius.circular(24),
                    border: Border.all(
                      color: over ? Colors.red : const Color(0xFF2A2D35),
                    ),
                  ),
                  child: Scrollbar(
                    child: TextField(
                      controller: _textController,
                      minLines: 1,
                      maxLines: 5,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 14.5,
                      ),
                      decoration: InputDecoration(
                        border: InputBorder.none,
                        hintText: _isListening
                            ? 'Listening… describe your app'
                            : 'Describe the app you want to build',
                        hintStyle: const TextStyle(color: Color(0xFF52525B)),
                        isDense: true,
                      ),
                      onChanged: (value) {
                        unawaited(_store.saveDraft(value));
                        setState(() {});
                      },
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              _MicButton(
                listening: _isListening,
                enabled: !waiting && !_isSending,
                onTap: () => unawaited(_toggleListening()),
              ),
              const SizedBox(width: 8),
              _SendButton(enabled: canSend, onTap: () => unawaited(_send())),
            ],
          ),
          if (characterCount >= _warningThreshold)
            Padding(
              padding: const EdgeInsets.only(top: 6, right: 8),
              child: Text(
                over
                    ? '$characterCount / $_characterLimit   ${characterCount - _characterLimit} over'
                    : '$characterCount / $_characterLimit',
                style: TextStyle(
                  fontSize: 11.5,
                  color: over ? Colors.red : const Color(0xFFFBBF24),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState({this.lifecycleMessage});

  final String? lifecycleMessage;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (lifecycleMessage != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text(
                  lifecycleMessage!,
                  style: const TextStyle(
                    color: Color(0xFFA1A1AA),
                    fontSize: 12,
                  ),
                ),
              ),
            const Text(
              'Describe the app you want to build.',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontFamily: 'Georgia',
                fontStyle: FontStyle.italic,
                fontSize: 16,
                color: Color(0xFFE4E4E7),
              ),
            ),
            const SizedBox(height: 8),
            const Text(
              'Three or four sentences is plenty to get started.',
              textAlign: TextAlign.center,
              style: TextStyle(color: Color(0xFF71717A), fontSize: 13.5),
            ),
          ],
        ),
      ),
    );
  }
}

class _UserBubble extends StatelessWidget {
  const _UserBubble({
    required this.message,
    required this.showSending,
    required this.showNoAnswer,
    this.onRetry,
  });

  final ChatMessage message;
  final bool showSending;
  final bool showNoAnswer;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final failed = message.status == MessageStatus.failed;
    return Align(
      alignment: Alignment.centerRight,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: failed ? onRetry : null,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 44),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Container(
                constraints: BoxConstraints(
                  maxWidth: MediaQuery.sizeOf(context).width * .82,
                ),
                margin: const EdgeInsets.symmetric(vertical: 4),
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 11,
                ),
                decoration: BoxDecoration(
                  color: failed
                      ? const Color(0xFF2D1515)
                      : const Color(0xFFC6F432),
                  border: failed
                      ? Border.all(color: Colors.red.shade700)
                      : null,
                  borderRadius: const BorderRadius.only(
                    topLeft: Radius.circular(18),
                    topRight: Radius.circular(18),
                    bottomLeft: Radius.circular(18),
                    bottomRight: Radius.circular(4),
                  ),
                ),
                child: Text(
                  message.text,
                  style: TextStyle(
                    color: failed
                        ? const Color(0xFFFCA5A5)
                        : const Color(0xFF0B0C0F),
                    fontSize: 15,
                    height: 1.35,
                  ),
                ),
              ),
              if (showSending)
                const Text(
                  'Sending',
                  style: TextStyle(fontSize: 11.5, color: Color(0xFFA1A1AA)),
                ),
              if (showNoAnswer)
                const Text(
                  'No response',
                  style: TextStyle(fontSize: 11.5, color: Color(0xFFA1A1AA)),
                ),
              if (failed)
                Text(
                  'Not sent. Tap to send again.',
                  style: TextStyle(
                    fontSize: 11.5,
                    color: Colors.red.shade400,
                    fontWeight: FontWeight.w600,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _AssistantBlock extends StatelessWidget {
  const _AssistantBlock({
    required this.message,
    required this.projectTitle,
    required this.onShareSummary,
    this.onEstimateChanged,
    this.chosenTools = const [],
  });

  final void Function(List<String> tools, double? monthlyTotal)?
  onEstimateChanged;
  final List<String> chosenTools;

  final ChatMessage message;
  final String projectTitle;
  final ShareSummary onShareSummary;

  @override
  Widget build(BuildContext context) {
    if (message.shortlist != null && message.shortlist!.canRecommend) {
      return Container(
        width: double.infinity,
        margin: const EdgeInsets.symmetric(vertical: 6),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color: const Color(0xFF17191F),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: const Color(0xFF2A2D35)),
        ),
        child: ShortlistEstimateWidget(
          shortlist: message.shortlist!,
          projectTitle: projectTitle,
          onShareSummary: onShareSummary,
          onEstimateChanged: onEstimateChanged,
          initiallyChosen: chosenTools,
        ),
      );
    }

    return Container(
      width: double.infinity,
      margin: const EdgeInsets.symmetric(vertical: 6),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: const Color(0xFF17191F),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFF2A2D35)),
      ),
      child: Text(
        message.text,
        style: const TextStyle(fontSize: 14.5, color: Color(0xFFE4E4E7)),
      ),
    );
  }
}

class _ReplyDots extends StatelessWidget {
  const _ReplyDots({required this.overdue});

  final bool overdue;

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.centerLeft,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              '•••',
              style: TextStyle(color: Color(0xFFA1A1AA), fontSize: 16),
            ),
            if (overdue)
              const Text(
                'Still working on it...',
                style: TextStyle(fontSize: 11.5, color: Color(0xFFA1A1AA)),
              ),
          ],
        ),
      ),
    );
  }
}

/// Says plainly that replies come from simple offline rules, so a generic
/// answer isn't mistaken for the AI ignoring the prompt.
class _OfflineModeNotice extends StatelessWidget {
  const _OfflineModeNotice({required this.onAddKey});

  final VoidCallback onAddKey;

  @override
  Widget build(BuildContext context) {
    return Container(
      key: const Key('offline_mode_notice'),
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.fromLTRB(12, 6, 4, 6),
      decoration: BoxDecoration(
        color: const Color(0xFF1F1A0E),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: const Color(0xFF854D0E)),
      ),
      child: Row(
        children: [
          const Icon(
            Icons.wifi_off_rounded,
            size: 16,
            color: Color(0xFFFBBF24),
          ),
          const SizedBox(width: 8),
          const Expanded(
            child: Text(
              'Offline mode: no Groq key, so replies use simple keyword rules.',
              style: TextStyle(fontSize: 12, color: Color(0xFFFDE68A)),
            ),
          ),
          TextButton(onPressed: onAddKey, child: const Text('Add key')),
        ],
      ),
    );
  }
}

class _MicButton extends StatelessWidget {
  const _MicButton({
    required this.listening,
    required this.enabled,
    required this.onTap,
  });

  final bool listening;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: listening ? 'Stop listening' : 'Describe your app by voice',
      child: SizedBox(
        width: 44,
        height: 44,
        // An IconButton rather than an ElevatedButton, so the send button
        // stays the composer's only ElevatedButton.
        child: IconButton(
          key: const Key('mic_button'),
          onPressed: enabled || listening ? onTap : null,
          style: IconButton.styleFrom(
            shape: const CircleBorder(),
            padding: EdgeInsets.zero,
            backgroundColor: listening
                ? const Color(0xFFEF4444)
                : const Color(0xFF1E2128),
            side: BorderSide(
              color: listening
                  ? const Color(0xFFEF4444)
                  : const Color(0xFF2A2D35),
            ),
          ),
          icon: Icon(
            listening ? Icons.stop_rounded : Icons.mic_none_rounded,
            color: listening ? Colors.white : const Color(0xFFA1A1AA),
            size: 20,
          ),
        ),
      ),
    );
  }
}

class _SendButton extends StatelessWidget {
  const _SendButton({required this.enabled, required this.onTap});

  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 44,
      height: 44,
      child: ElevatedButton(
        onPressed: enabled ? onTap : null,
        style: ElevatedButton.styleFrom(
          shape: const CircleBorder(),
          padding: EdgeInsets.zero,
          backgroundColor: enabled
              ? const Color(0xFFC6F432)
              : const Color(0xFF2A2D35),
        ),
        child: Icon(
          Icons.arrow_upward,
          color: enabled ? Colors.black : const Color(0xFF52525B),
          size: 20,
        ),
      ),
    );
  }
}

class _RetryBanner extends StatelessWidget {
  const _RetryBanner({required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: double.infinity,
        margin: const EdgeInsets.only(bottom: 8),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: const Color(0xFF2D1515),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: Colors.red.shade800),
        ),
        child: Text(
          label,
          style: const TextStyle(color: Color(0xFFFCA5A5), fontSize: 12.5),
        ),
      ),
    );
  }
}

class _NewReplyPill extends StatelessWidget {
  const _NewReplyPill({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          color: const Color(0xFFC6F432),
          borderRadius: BorderRadius.circular(20),
        ),
        child: const Text(
          '1 new reply',
          style: TextStyle(
            color: Colors.black,
            fontWeight: FontWeight.bold,
            fontSize: 12.5,
          ),
        ),
      ),
    );
  }
}

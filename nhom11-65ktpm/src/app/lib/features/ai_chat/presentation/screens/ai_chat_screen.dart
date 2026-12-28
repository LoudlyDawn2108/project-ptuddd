import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show ScrollDirection;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/constants/app_constants.dart';
import '../../../../core/contracts/models/lesson.dart';
import '../../../../core/contracts/models/pronunciation.dart';
import '../../../../core/contracts/speech_services.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/glass.dart';
import '../../../lessons/presentation/lesson_providers.dart';
import '../../application/ai_chat_controller.dart';
import '../../application/answer_pronunciation.dart';
import '../../data/chat_voice_services.dart';
import '../../data/models/ai_chat_models.dart';
import '../widgets/chat_bubbles.dart';
import '../widgets/chat_input_bar.dart';
import '../widgets/grammar_analysis_view.dart';
import '../widgets/pronunciation_result_view.dart';
import 'ai_chat_summary_screen.dart';

/// Màn hình trò chuyện ôn bài cùng trợ lý AI sau mỗi bài học.
class AiChatScreen extends ConsumerStatefulWidget {
  final int lessonId;
  final String? lessonTitle;

  /// Có giá trị: mở tiếp phiên đang dở này thay vì tạo phiên mới.
  final String? conversationId;

  /// Id điểm ngữ pháp hay sai: mở phiên chỉ ôn riêng điểm này.
  final String? focusGrammarPoint;

  const AiChatScreen({
    super.key,
    required this.lessonId,
    this.lessonTitle,
    this.conversationId,
    this.focusGrammarPoint,
  });

  @override
  ConsumerState<AiChatScreen> createState() => _AiChatScreenState();
}

class _AiChatScreenState extends ConsumerState<AiChatScreen> {
  final _input = TextEditingController();
  final _scroll = ScrollController();
  bool _listening = false;

  /// Chữ máy nghe được ở câu vừa nói; rỗng nếu câu trong ô nhập là gõ hoặc chọn mẫu.
  String _heard = '';

  /// Chữ app vừa điền vào ô nhập, để biết người học đã sửa hay chưa.
  String _shown = '';

  /// Câu trả lời mẫu người học đã chọn: đọc câu này thì được chấm theo nó.
  SuggestedReply? _sample;
  Recording? _recording;
  DateTime? _startedAt;
  Duration _spokeFor = Duration.zero;

  /// Câu nói kèm lần gửi gần nhất, để khôi phục khi gửi lỗi.
  VoiceAnswer? _sentVoice;

  /// Tăng mỗi lần bắt đầu hoặc bỏ một câu nói: kết quả tới muộn của câu cũ bị bỏ qua.
  int _session = 0;

  /// Việc đang làm nốt sau khi ngừng nghe; phải xong trước khi gửi.
  Future<void>? _settling;
  ChatSpeechInput? _speech;
  VoiceRecorder? _recorder;

  /// Bám theo câu mới nhất khi nội dung cao thêm (pinyin, gợi ý, kết quả ngữ pháp...).
  /// Người học cuộn lên đọc lại thì thôi, gửi câu tiếp theo thì bám lại.
  bool _followLatest = false;

  bool _onScrollNotification(Notification n) {
    if (n is UserScrollNotification && n.direction == ScrollDirection.forward) {
      _followLatest = false;
    } else if (n is ScrollMetricsNotification && _followLatest && n.metrics.extentAfter > 0) {
      _scrollToBottom();
    }
    return false;
  }

  @override
  void initState() {
    super.initState();
    _input.addListener(_onInputChanged);
    Future.microtask(() {
      final conversationId = widget.conversationId;
      return conversationId == null
          ? _startNew()
          : ref.read(aiChatControllerProvider.notifier).resume(conversationId, lessonId: widget.lessonId);
    });
  }

  Future<void> _startNew() => ref
      .read(aiChatControllerProvider.notifier)
      .start(widget.lessonId, focusGrammarPoint: widget.focusGrammarPoint);

  @override
  void dispose() {
    if (_listening) _speech?.stop();
    _recorder?.cancel();
    _dropVoice();
    _input.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scroll.hasClients) {
        _scroll.animateTo(
          _scroll.position.maxScrollExtent,
          duration: const Duration(milliseconds: 250),
          curve: Curves.easeOut,
        );
      }
    });
  }

  void _setInput(String text) {
    _shown = text;
    _input.value = TextEditingValue(text: text, selection: TextSelection.collapsed(offset: text.length));
  }

  /// Người học xoá trắng ô nhập: bỏ luôn câu vừa nói, câu tiếp theo tính là câu mới.
  void _onInputChanged() {
    if (_input.text.isEmpty && !_listening) _dropVoice();
  }

  /// Lấy câu vừa nói ra để gửi; `null` nếu câu trong ô nhập là gõ hoặc chọn mẫu.
  VoiceAnswer? _takeVoice() {
    if (_heard.isEmpty) return null;
    final voice = VoiceAnswer(heard: _heard, sample: _sample, recording: _recording, duration: _spokeFor);
    _heard = '';
    _recording = null;
    return voice;
  }

  void _dropVoice() {
    _session++;
    _takeVoice()?.discard();
  }

  Future<bool> _isReadingOf(SuggestedReply sample, String heard) async {
    try {
      // Nút Gửi chờ bước này nên phải có hạn: quá giờ thì gửi đúng chữ máy nghe được.
      return await ref
          .read(answerPronunciationProvider)
          .isReadingOf(sample, heard)
          .timeout(const Duration(seconds: 2));
    } catch (_) {
      return false;
    }
  }

  void _chooseSample(SuggestedReply sample) {
    // Đang nghe: người học chọn câu để đọc, giữ nguyên chữ đang hiện.
    if (_listening) {
      _sample = sample;
      return;
    }
    final heard = _heard;
    _setInput(sample.hanzi);
    _sample = sample;
    if (heard.isEmpty) return;
    // Vừa nói câu này nhưng máy nghe trệch thì vẫn chấm phát âm; chọn câu khác thì bỏ câu đã nói.
    _settling = _isReadingOf(sample, heard).then((same) {
      if (!same && mounted && _heard == heard) _dropVoice();
    });
  }

  Future<void> _send() async {
    if (_listening) await _stopListening();
    await _settling;
    if (!mounted) return;
    final text = _input.text.trim();
    if (text.isEmpty) return;
    final voice = _sentVoice = _takeVoice();
    _followLatest = true;
    _sample = null;
    _input.clear();
    await ref.read(aiChatControllerProvider.notifier).send(text, voice: voice);
  }

  /// Gửi lỗi: trả lại câu vào ô nhập, kèm phần đã nói để gửi lại vẫn được chấm phát âm.
  void _restoreFailed(String text) {
    final voice = _sentVoice;
    if (_input.text.isNotEmpty) {
      voice?.discard();
      return;
    }
    _setInput(text);
    if (voice == null) return;
    _heard = voice.heard;
    _sample = voice.sample;
    _recording = voice.recording;
    _spokeFor = voice.duration;
  }

  Future<void> _toggleMic() async {
    if (_listening) return _stopListening();
    final speech = ref.read(chatSpeechInputProvider);
    _speech = speech;
    if (!await speech.initialize()) {
      if (!mounted) return;
      _showNotice('Không dùng được micro. Hãy cấp quyền ghi âm cho ứng dụng.');
      return;
    }
    if (!mounted || _listening) return;
    // Câu mẫu còn nguyên trong ô nhập nghĩa là người học sắp đọc câu đó.
    if (_input.text.trim() != _sample?.hanzi) _sample = null;
    _dropVoice();
    final session = _session;
    _startedAt = DateTime.now();
    setState(() => _listening = true);
    if (ref.read(chatRecordsVoiceProvider)) {
      final recorder = ref.read(voiceRecorderProvider);
      try {
        if (await recorder.start()) _recorder = recorder;
      } catch (_) {
        // Không ghi âm được thì vẫn trả lời bằng giọng nói, chỉ chấm trên máy.
      }
      // Người học đã bấm dừng hoặc rời màn trong lúc chờ mở bộ ghi âm.
      if (!mounted || session != _session || !_listening) {
        _recorder = null;
        await recorder.cancel();
        return;
      }
    }
    await speech.listen(onResult: (text, isFinal) {
      if (!mounted || session != _session) return;
      // Chữ cuối có thể tới sau khi đã dừng: đừng đè lên phần người học vừa sửa.
      if (!_listening && _input.text != _shown) return;
      _heard = text;
      _setInput(text);
      if (isFinal) _finishListening();
    }, onError: _onSpeechError);
  }

  Future<void> _stopListening() async {
    final session = _session;
    await _speech?.stop();
    // Bộ nhận dạng thường trả nốt chữ cuối ngay sau khi dừng.
    await Future<void>.delayed(const Duration(milliseconds: 350));
    if (mounted && _listening && session == _session) _finishListening();
    await _settling;
  }

  void _finishListening() {
    if (_startedAt != null) _spokeFor = DateTime.now().difference(_startedAt!);
    if (_listening) setState(() => _listening = false);
    _settling = _settleVoice(_session);
  }

  Future<void> _settleVoice(int session) async {
    final recorder = _recorder;
    _recorder = null;
    if (recorder != null) {
      Recording? recording;
      try {
        recording = await recorder.stop();
      } catch (_) {}
      if (!mounted || session != _session || _heard.isEmpty) {
        await VoiceAnswer(heard: '', recording: recording).discard();
        return;
      }
      _recording = recording;
    }
    final sample = _sample, heard = _heard;
    if (sample == null || heard.isEmpty) return;
    // Đọc câu mẫu mà máy nghe trệch vài âm: gửi đúng câu mẫu, chỗ trệch để phần phát âm chỉ ra
    // thay vì thành lỗi ngữ pháp.
    if (await _isReadingOf(sample, heard) &&
        mounted &&
        session == _session &&
        _heard == heard &&
        _input.text == _shown) {
      _setInput(sample.hanzi);
    }
  }

  void _onSpeechError(String error) {
    if (!mounted || !_listening) return;
    _finishListening();
    // Đã nghe được chữ thì giữ nguyên câu trong ô nhập, không cần báo lỗi.
    if (_heard.trim().isNotEmpty) return;
    final message = switch (error) {
      kMissingChineseSpeechPack => error,
      'error_no_match' || 'error_speech_timeout' => 'Chưa nghe rõ. Bạn bấm micro và nói lại nhé.',
      'error_network' || 'error_network_timeout' || 'error_server' =>
        'Nhận dạng giọng nói cần Internet. Bạn kiểm tra mạng hoặc gõ câu trả lời nhé.',
      _ => 'Không nghe được giọng nói. Bạn thử lại hoặc gõ câu trả lời nhé.',
    };
    _showNotice(message);
  }

  /// Đặt phía trên ô nhập để không che nút micro và nút Gửi: người học thử lại được ngay.
  void _showNotice(String message) => ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(message),
          behavior: SnackBarBehavior.floating,
          margin: const EdgeInsets.fromLTRB(16, 0, 16, 96),
        ),
      );

  Future<void> _login() async {
    await context.push(AppConstants.loginRoute);
    if (mounted) await ref.read(aiChatControllerProvider.notifier).retryStart();
  }

  Future<void> _openSummary() async {
    final conversationId = ref.read(aiChatControllerProvider).conversationId;
    if (conversationId == null) return;
    final controller = ref.read(aiChatControllerProvider.notifier);
    controller.markFinished();
    final done = await Navigator.of(context).push(
      CupertinoPageRoute<bool>(
        builder: (context) => AiChatSummaryScreen(
          conversationId: conversationId,
          pendingAnalysis: controller.pendingAnalysis,
          onPracticeAgain: () {
            Navigator.of(context).pop();
            _startNew();
          },
        ),
      ),
    );
    // Bấm "Hoàn thành": rời luôn cuộc trò chuyện. Bấm Back thì ở lại xem hội thoại.
    if (done == true && mounted) await Navigator.of(context).maybePop();
  }

  Future<void> _confirmFinishEarly() async {
    HapticFeedback.selectionClick();
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Kết thúc phiên?'),
        content: const Text('Bạn muốn dừng trò chuyện và xem tổng kết ngay bây giờ?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Tiếp tục')),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Kết thúc')),
        ],
      ),
    );
    if (ok == true) await _openSummary();
  }

  /// Bong bóng có chỉ số < [_revealed] đã xuất hiện rồi → không chạy lại hiệu ứng khi cuộn.
  int _revealed = 0;

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(aiChatControllerProvider);
    final controller = ref.read(aiChatControllerProvider.notifier);
    final tts = ref.read(chatTtsProvider);
    final theme = Theme.of(context);
    final scenario = ref.watch(lessonDetailProvider(widget.lessonId)).value?.aiScenario;
    // Hỏi trước xem server có chấm được từ âm thanh không, để lúc bấm micro khỏi chờ.
    ref.watch(chatRecordsVoiceProvider);

    ref.listen(aiChatControllerProvider, (prev, next) {
      if (prev?.bubbles.length != next.bubbles.length ||
          (next.bubbles.isNotEmpty && prev?.bubbles.last.text != next.bubbles.last.text)) {
        _scrollToBottom();
      }
      final error = next.errorMessage;
      if (error != null && error != prev?.errorMessage && next.phase != ChatPhase.startFailed) {
        if (next.failedInput != null) _restoreFailed(next.failedInput!);
        HapticFeedback.heavyImpact();
        _showNotice(error);
        controller.clearError();
      }
    });

    return GlassScaffold(
      appBar: GlassAppBar(
        title: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('Ôn bài cùng AI'),
            if (widget.lessonTitle != null)
              Text(
                widget.lessonTitle!,
                style: theme.textTheme.labelMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant),
              ),
          ],
        ),
        actions: [
          AnimatedSwitcher(
            duration: AppMotion.medium,
            switchInCurve: AppMotion.springBouncy,
            transitionBuilder: (child, a) => ScaleTransition(scale: a, child: child),
            child: state.phase == ChatPhase.ready && state.turnCount > 0
                ? GlassIconButton(
                    key: const Key('finish-early'),
                    tooltip: 'Kết thúc & tổng kết',
                    icon: CupertinoIcons.flag,
                    onPressed: _confirmFinishEarly,
                  )
                : const SizedBox.shrink(),
          ),
          if (!state.needsLogin)
            GlassIconButton(
              key: const Key('chat-history'),
              tooltip: 'Lịch sử trò chuyện',
              icon: CupertinoIcons.clock,
              onPressed: () => context.push(AppConstants.aiChatHistoryRoute),
            ),
        ],
        bottom: state.conversationId == null
            ? null
            : PreferredSize(
                preferredSize: const Size.fromHeight(30),
                child: _TurnProgress(turnCount: state.turnCount, maxTurns: state.maxTurns),
              ),
      ),
      body: AnimatedSwitcher(
        duration: AppMotion.medium,
        switchInCurve: AppMotion.emphasized,
        child: switch (state.phase) {
          ChatPhase.starting => const _CenteredStatus(
              key: Key('chat-starting'),
              icon: Icons.smart_toy_outlined,
              message: 'Trợ lý AI đang chuẩn bị cuộc trò chuyện theo bài học...',
              loading: true,
            ),
          ChatPhase.startFailed => _CenteredStatus(
              key: const Key('chat-start-failed'),
              icon: state.needsLogin ? Icons.lock_outline_rounded : Icons.cloud_off_outlined,
              message: state.errorMessage ?? 'Không bắt đầu được phiên trò chuyện.',
              actionLabel: state.needsLogin ? 'Đăng nhập' : 'Thử lại',
              actionIcon: state.needsLogin ? Icons.login_rounded : Icons.refresh,
              onAction: state.needsLogin ? _login : controller.retryStart,
            ),
          _ => Builder(
              key: const Key('chat-body'),
              builder: (context) {
                final top = MediaQuery.paddingOf(context).top;
                final header = <Widget>[
                  if (state.focus != null) _FocusCard(focus: state.focus!),
                  if (scenario != null && scenario.situation.isNotEmpty) _ScenarioCard(scenario: scenario),
                  if (state.disclaimer.isNotEmpty) _Disclaimer(text: state.disclaimer),
                ];
                final offset = header.length;
                WidgetsBinding.instance.addPostFrameCallback((_) {
                  if (state.bubbles.length > _revealed) _revealed = state.bubbles.length;
                });
                return Column(
                  children: [
                    Expanded(
                      child: NotificationListener<Notification>(
                        onNotification: _onScrollNotification,
                        child: ListView.separated(
                        key: const Key('chat-list'),
                        controller: _scroll,
                        physics: const BouncingScrollPhysics(parent: AlwaysScrollableScrollPhysics()),
                        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
                        padding: EdgeInsets.fromLTRB(12, top + 10, 12, 12),
                        itemCount: state.bubbles.length + offset,
                        separatorBuilder: (_, _) => const SizedBox(height: 14),
                        itemBuilder: (context, i) {
                          if (i < offset) return header[i];
                          final index = i - offset;
                          final bubble = state.bubbles[index];
                          final child = bubble.isAssistant
                              ? AssistantBubble(
                                  bubble: bubble,
                                  showTranslation: state.revealedTranslations.contains(bubble.id),
                                  onToggleTranslation: () => controller.toggleTranslation(bubble.id),
                                  onSpeak: () => tts.speak(bubble.text),
                                  onSpeakSlow: () => tts.speak(bubble.text, slow: true),
                                )
                              : UserBubble(
                                  bubble: bubble,
                                  onOpenGrammar: bubble.grammar == null
                                      ? null
                                      : () => showGrammarAnalysisSheet(context, bubble.grammar!),
                                  onOpenPronunciation: () => showPronunciationSheet(
                                    context,
                                    sentence: bubble.text,
                                    result: bubble.pronunciation,
                                    onListen: () => tts.speak(bubble.text, slow: true),
                                  ),
                                );
                          return EntranceAnimation(
                            enabled: index >= _revealed,
                            offset: const Offset(0, 24),
                            fromScale: 0.85,
                            scaleAlignment: bubble.isAssistant ? Alignment.bottomLeft : Alignment.bottomRight,
                            child: child,
                          );
                        },
                        ),
                      ),
                    ),
                    AnimatedSize(
                      duration: AppMotion.medium,
                      curve: AppMotion.springSmooth,
                      alignment: Alignment.bottomCenter,
                      child: state.phase == ChatPhase.finished
                          ? _FinishedBanner(onViewSummary: _openSummary)
                          : Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                SuggestedRepliesBar(
                                  suggestions: state.suggestions,
                                  onSelected: _chooseSample,
                                ),
                                if (!_listening && state.canSend)
                                  ValueListenableBuilder(
                                    valueListenable: _input,
                                    builder: (context, value, _) =>
                                        _heard.isEmpty && _sample != null && value.text == _sample!.hanzi
                                            ? const _ReadSampleHint()
                                            : const SizedBox.shrink(),
                                  ),
                                ChatInputBar(
                                  controller: _input,
                                  enabled: state.canSend,
                                  isListening: _listening,
                                  onSend: _send,
                                  onMicPressed: _toggleMic,
                                ),
                              ],
                            ),
                    ),
                  ],
                );
              },
            ),
        },
      ),
    );
  }
}

class _TurnProgress extends StatelessWidget {
  final int turnCount;
  final int maxTurns;

  const _TurnProgress({required this.turnCount, required this.maxTurns});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 10),
      child: Row(
        children: [
          AnimatedSwitcher(
            duration: AppMotion.short,
            transitionBuilder: (child, a) => FadeTransition(
              opacity: a,
              child: SlideTransition(
                position: a.drive(Tween(begin: const Offset(0, 0.6), end: Offset.zero)),
                child: child,
              ),
            ),
            child: Text(
              'Lượt $turnCount/$maxTurns',
              key: ValueKey(turnCount),
              style: theme.textTheme.labelMedium?.copyWith(fontWeight: FontWeight.w700),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: TweenAnimationBuilder<double>(
              tween: Tween(end: maxTurns == 0 ? 0 : turnCount / maxTurns),
              duration: AppMotion.long,
              curve: AppMotion.springSmooth,
              builder: (context, v, _) => LinearProgressIndicator(
                value: v.clamp(0.0, 1.0),
                minHeight: 6,
                borderRadius: BorderRadius.circular(6),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Tình huống đóng vai của bài: người học cần biết mình là ai, đang nói chuyện với ai.
class _ScenarioCard extends StatelessWidget {
  final AiScenario scenario;

  const _ScenarioCard({required this.scenario});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    Widget role(String label, String value) => Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Text.rich(
            TextSpan(
              children: [
                TextSpan(text: '$label: ', style: const TextStyle(fontWeight: FontWeight.w700)),
                TextSpan(text: value, style: const TextStyle(fontFamilyFallback: hanziFontFallback)),
              ],
            ),
            style: theme.textTheme.bodySmall,
          ),
        );
    return GlassCard(
      key: const Key('chat-scenario'),
      padding: const EdgeInsets.all(14),
      borderRadius: BorderRadius.circular(22),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.theater_comedy_outlined, size: 18, color: theme.colorScheme.primary),
              const SizedBox(width: 6),
              Text('Tình huống', style: theme.textTheme.labelLarge),
            ],
          ),
          const SizedBox(height: 4),
          Text(scenario.situation, style: theme.textTheme.bodyMedium),
          if (scenario.learnerRole.isNotEmpty) role('Bạn đóng vai', scenario.learnerRole),
          if (scenario.aiRole.isNotEmpty) role('AI đóng vai', scenario.aiRole),
        ],
      ),
    );
  }
}

/// Phiên ôn riêng: nhắc người học đang luyện điểm ngữ pháp nào.
class _FocusCard extends StatelessWidget {
  final GrammarFocus focus;

  const _FocusCard({required this.focus});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return GlassCard(
      key: const Key('chat-focus'),
      padding: const EdgeInsets.all(14),
      borderRadius: BorderRadius.circular(22),
      child: Row(
        children: [
          Icon(CupertinoIcons.scope, size: 20, color: theme.colorScheme.primary),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Đang ôn điểm hay sai', style: theme.textTheme.labelLarge),
                const SizedBox(height: 2),
                Text(
                  focus.pattern,
                  style: const TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                    fontFamilyFallback: hanziFontFallback,
                  ),
                ),
                Text('Cố gắng dùng mẫu câu này khi trả lời.', style: theme.textTheme.bodySmall),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Đã chọn câu mẫu: cho biết có thể đọc câu đó để được chấm phát âm.
class _ReadSampleHint extends StatelessWidget {
  const _ReadSampleHint();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 6),
      child: Row(
        key: const Key('read-sample-hint'),
        children: [
          Icon(CupertinoIcons.mic, size: 14, color: theme.colorScheme.primary),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              'Bấm micro và đọc câu này để được chấm phát âm',
              style: theme.textTheme.labelMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant),
            ),
          ),
        ],
      ),
    );
  }
}

class _Disclaimer extends StatelessWidget {
  final String text;

  const _Disclaimer({required this.text});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: GlassSurface(
        borderRadius: BorderRadius.circular(100),
        shadow: false,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(CupertinoIcons.info_circle, size: 15, color: theme.colorScheme.onSurfaceVariant),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                text,
                textAlign: TextAlign.center,
                style: theme.textTheme.labelSmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _FinishedBanner extends StatelessWidget {
  final VoidCallback onViewSummary;

  const _FinishedBanner({required this.onViewSummary});

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 4, 12, 12),
        child: EntranceAnimation(
          key: const Key('chat-finished'),
          offset: const Offset(0, 40),
          child: GlassCard(
            thick: true,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text(
                  'Bạn đã hoàn thành phiên trò chuyện! 🎉',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16, color: AppColors.jadeGreen),
                ),
                const SizedBox(height: 12),
                GlassButton(
                  key: const Key('view-summary'),
                  label: 'Xem tổng kết',
                  icon: Icons.insights_outlined,
                  prominent: true,
                  expand: true,
                  onPressed: onViewSummary,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _CenteredStatus extends StatelessWidget {
  final IconData icon;
  final String message;
  final bool loading;
  final String? actionLabel;
  final IconData actionIcon;
  final VoidCallback? onAction;

  const _CenteredStatus({
    super.key,
    required this.icon,
    required this.message,
    this.loading = false,
    this.actionLabel,
    this.actionIcon = Icons.refresh,
    this.onAction,
  });

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: EntranceAnimation(
          child: GlassCard(
            padding: const EdgeInsets.fromLTRB(24, 28, 24, 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                CookieIcon(icon: icon, color: AppColors.primary, size: 80, lobes: 10),
                const SizedBox(height: 18),
                Text(message, textAlign: TextAlign.center, style: Theme.of(context).textTheme.bodyLarge),
                if (loading) ...[
                  const SizedBox(height: 18),
                  const CupertinoActivityIndicator(radius: 12),
                ],
                if (actionLabel != null) ...[
                  const SizedBox(height: 18),
                  GlassButton(label: actionLabel!, icon: actionIcon, prominent: true, onPressed: onAction),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

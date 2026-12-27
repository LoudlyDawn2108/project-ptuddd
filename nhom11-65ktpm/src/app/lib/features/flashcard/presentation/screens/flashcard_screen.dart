import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/constants/app_constants.dart';
import '../../../../core/contracts/models/lesson.dart';
import '../../../../core/contracts/models/srs_card.dart';
import '../../../../core/contracts/speech_services.dart';
import '../../../../core/contracts/srs_service.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/glass.dart';
import '../flashcard_providers.dart';

class FlashcardScreen extends ConsumerStatefulWidget {
  const FlashcardScreen({super.key});

  @override
  ConsumerState<FlashcardScreen> createState() => _FlashcardScreenState();
}

class _FlashcardScreenState extends ConsumerState<FlashcardScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _flipController = AnimationController(
    duration: const Duration(milliseconds: 420),
    vsync: this,
  );
  final _answerController = TextEditingController();
  String? _selectedWordKey;
  bool? _answerCorrect;
  bool _isReviewing = false;

  @override
  void initState() {
    super.initState();
    _flipController.addStatusListener((status) {
      if ((status == AnimationStatus.completed ||
              status == AnimationStatus.dismissed) &&
          mounted) {
        setState(() {});
      }
    });
  }

  @override
  void dispose() {
    _flipController.dispose();
    _answerController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final cards = ref.watch(flashcardDueCardsProvider);
    return GlassScaffold(
      appBar: const GlassAppBar(title: Text('Flashcard Ôn Tập')),
      body: cards.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) => _Message(
          title: 'Không tải được thẻ ôn tập',
          message: '$error',
          action: GlassButton(
            label: 'Thử lại',
            icon: Icons.refresh_rounded,
            prominent: true,
            onPressed: () => ref.invalidate(flashcardDueCardsProvider),
          ),
        ),
        // Builder: lấy lề đã gồm thanh tiêu đề để nội dung không bị che.
        data: (items) => items.isEmpty
            ? _emptyState(context)
            : Builder(
                builder: (context) =>
                    _reviewView(items, MediaQuery.paddingOf(context)),
              ),
      ),
    );
  }

  Widget _emptyState(BuildContext context) => _Message(
    icon: Icons.check_circle_outline_rounded,
    title: 'Bạn đã ôn xong hôm nay!',
    message: 'Học từ mới trong bài học để tự động thêm thẻ vào lịch ôn tập.',
    action: GlassButton(
      label: 'Đến danh sách bài học',
      icon: Icons.menu_book_outlined,
      prominent: true,
      onPressed: () => context.push(AppConstants.lessonsRoute),
    ),
  );

  Widget _reviewView(List<SrsCard> cards, EdgeInsets pad) {
    final card = cards.first;
    // Danh sách chỉ nạp 100 thẻ đầu; số hiện ra phải khớp với Trang chủ.
    final dueCount = math.max(
      cards.length,
      ref.watch(srsDueCountProvider).value ?? 0,
    );
    final theme = Theme.of(context);
    final wordChoices = card.cardType == SrsCardType.audioHanzi
        ? ref.watch(flashcardWordChoicesProvider)
        : null;
    final canRate = switch (card.cardType) {
      SrsCardType.hanziMeaning => _flipController.value >= 0.5,
      SrsCardType.audioHanzi ||
      SrsCardType.pinyinWrite => _answerCorrect != null,
    };

    return ListView(
      padding: EdgeInsets.fromLTRB(16, pad.top + 12, 16, pad.bottom + 28),
      children: [
        Text(
          'Còn $dueCount thẻ đến hạn',
          textAlign: TextAlign.center,
          style: theme.textTheme.titleMedium,
        ),
        const SizedBox(height: 12),
        _ModeLabel(type: card.cardType),
        const SizedBox(height: 12),
        if (card.cardType == SrsCardType.hanziMeaning)
          _flipCard(card)
        else if (wordChoices?.hasError ?? false)
          _Message(
            title: 'Không tải được từ để tạo lựa chọn',
            message: '${wordChoices!.error}',
            action: GlassButton(
              label: 'Thử lại',
              icon: Icons.refresh_rounded,
              prominent: true,
              onPressed: () => ref.invalidate(flashcardWordChoicesProvider),
            ),
          )
        else if (wordChoices?.isLoading ?? false)
          const Padding(
            padding: EdgeInsets.all(32),
            child: Center(child: CircularProgressIndicator()),
          )
        else
          _practiceCard(card, cards, wordChoices?.value ?? const []),
        if (canRate) ...[
          const SizedBox(height: 20),
          Text(
            'Bạn nhớ từ này ở mức nào?',
            textAlign: TextAlign.center,
            style: theme.textTheme.titleSmall,
          ),
          const SizedBox(height: 10),
          _ratingButtons(card),
        ],
      ],
    );
  }

  Widget _flipCard(SrsCard card) => GestureDetector(
    key: ValueKey('flashcard-flip-${card.id}'),
    onTap: _isReviewing ? null : _toggleFlip,
    child: AnimatedBuilder(
      animation: _flipController,
      builder: (context, _) {
        final angle = _flipController.value * math.pi;
        final showBack = angle >= math.pi / 2;
        return Transform(
          alignment: Alignment.center,
          transform: Matrix4.identity()
            ..setEntry(3, 2, 0.001)
            ..rotateY(angle),
          child: showBack
              ? Transform(
                  alignment: Alignment.center,
                  transform: Matrix4.rotationY(math.pi),
                  child: _cardFace(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(
                          card.word.meaningVi,
                          style: Theme.of(context).textTheme.headlineSmall,
                        ),
                        const SizedBox(height: 10),
                        Text(
                          card.word.pinyin,
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                        if (card.word.hanViet?.isNotEmpty ?? false) ...[
                          const SizedBox(height: 4),
                          Text(
                            card.word.hanViet!,
                            style: Theme.of(context).textTheme.bodyMedium
                                ?.copyWith(
                                  color: Theme.of(context)
                                      .colorScheme
                                      .onSurfaceVariant,
                                ),
                          ),
                        ],
                      ],
                    ),
                  ),
                )
              : _cardFace(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        card.word.hanzi,
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.displaySmall
                            ?.copyWith(fontSize: 64),
                      ),
                      const SizedBox(height: 16),
                      Text(
                        'Chạm để lật thẻ',
                        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
        );
      },
    ),
  );

  Widget _cardFace({required Widget child}) => GlassCard(
    thick: true,
    child: SizedBox(
      height: 250,
      width: double.infinity,
      child: Center(child: child),
    ),
  );

  Widget _practiceCard(
    SrsCard card,
    List<SrsCard> cards,
    List<Word> wordChoices,
  ) {
    if (card.cardType == SrsCardType.audioHanzi) {
      final options = _audioChoices(card, cards, wordChoices);
      return Column(
        children: [
          const SizedBox(height: 12),
          GlassButton(
            label: 'Nghe phát âm',
            icon: Icons.volume_up_rounded,
            prominent: true,
            onPressed: _isReviewing ? null : () => _playAudio(card),
          ),
          const SizedBox(height: 16),
          Text(
            'Nghe rồi chọn chữ Hán đúng',
            style: Theme.of(context).textTheme.bodyLarge,
          ),
          const SizedBox(height: 12),
          for (final word in options)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: _answerOption(
                wordKey: word.key,
                label: word.hanzi,
                selected: _selectedWordKey == word.key,
                correct: word.key == card.wordKey,
              ),
            ),
          if (options.length < 2)
            Text(
              'Cần thêm từ đã học để tạo lựa chọn.',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
        ],
      );
    }

    return Column(
      children: [
        const SizedBox(height: 16),
        _cardFace(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                card.word.pinyin,
                style: Theme.of(context).textTheme.headlineSmall,
              ),
              const SizedBox(height: 12),
              Text(
                'Viết chữ Hán tương ứng',
                style: Theme.of(context).textTheme.bodyMedium,
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        TextField(
          key: ValueKey('flashcard-answer-${card.id}'),
          controller: _answerController,
          textAlign: TextAlign.center,
          enabled: !_isReviewing && _answerCorrect == null,
          decoration: const InputDecoration(
            labelText: 'Nhập chữ Hán',
            border: OutlineInputBorder(),
          ),
          onSubmitted: (_) => _checkTypedAnswer(card),
        ),
        const SizedBox(height: 12),
        GlassButton(
          label: 'Kiểm tra',
          icon: Icons.check_rounded,
          onPressed: _answerCorrect == null && !_isReviewing
              ? () => _checkTypedAnswer(card)
              : null,
        ),
        if (_answerCorrect != null) ...[
          const SizedBox(height: 10),
          Text(
            _answerCorrect!
                ? 'Chính xác · ${card.word.hanzi}'
                : 'Đáp án: ${card.word.hanzi}',
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
              color: _answerCorrect!
                  ? Theme.of(context).colorScheme.primary
                  : Theme.of(context).colorScheme.error,
            ),
          ),
        ],
      ],
    );
  }

  Widget _answerOption({
    required String wordKey,
    required String label,
    required bool selected,
    required bool correct,
  }) {
    final theme = Theme.of(context);
    final answerShown = _selectedWordKey != null;
    final color = !answerShown
        ? theme.colorScheme.surface
        : correct
        ? theme.colorScheme.primaryContainer
        : selected
        ? theme.colorScheme.errorContainer
        : theme.colorScheme.surface;

    return GlassCard(
      key: ValueKey('flashcard-option-$wordKey'),
      tint: color.withValues(alpha: 0.55),
      onTap: answerShown || _isReviewing
          ? null
          : () => setState(() {
              _selectedWordKey = wordKey;
              _answerCorrect = correct;
            }),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          if (answerShown && correct) ...[
            const Icon(Icons.check_circle_outline_rounded, size: 20),
            const SizedBox(width: 8),
          ],
          Text(label, style: theme.textTheme.titleLarge),
        ],
      ),
    );
  }

  List<Word> _audioChoices(
    SrsCard current,
    List<SrsCard> cards,
    List<Word> wordChoices,
  ) {
    final distractorsByKey = <String, Word>{};
    for (final word in wordChoices) {
      if (word.key != current.wordKey) {
        distractorsByKey.putIfAbsent(word.key, () => word);
      }
    }
    for (final candidate in cards) {
      if (candidate.cardType == SrsCardType.audioHanzi &&
          candidate.wordKey != current.wordKey) {
        distractorsByKey.putIfAbsent(candidate.wordKey, () => candidate.word);
      }
    }
    final random = math.Random(current.id.hashCode);
    final distractors = distractorsByKey.values.toList()..shuffle(random);
    final choices = <Word>[current.word, ...distractors.take(3)]
      ..shuffle(random);
    return choices;
  }

  Widget _ratingButtons(SrsCard card) {
    final choices = const [
      (label: 'Lại · 0–1', quality: 1, icon: Icons.replay_rounded),
      (
        label: 'Khó · 2–3',
        quality: 3,
        icon: Icons.sentiment_dissatisfied_outlined,
      ),
      (
        label: 'Tốt · 4',
        quality: 4,
        icon: Icons.sentiment_satisfied_alt_outlined,
      ),
      (
        label: 'Dễ · 5',
        quality: 5,
        icon: Icons.sentiment_very_satisfied_outlined,
      ),
    ];
    return Wrap(
      alignment: WrapAlignment.center,
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final choice in choices)
          GlassButton(
            label: choice.label,
            icon: choice.icon,
            onPressed:
                _isReviewing || (_answerCorrect == false && choice.quality > 3)
                ? null
                : () => _rate(
                    card,
                    _answerCorrect == false && choice.quality == 3
                        ? 2
                        : choice.quality,
                  ),
          ),
      ],
    );
  }

  Future<void> _playAudio(SrsCard card) async {
    try {
      await ref.read(ttsServiceProvider).speak(card.word.hanzi);
    } catch (error) {
      _showMessage('Không phát được âm thanh: $error');
    }
  }

  void _toggleFlip() {
    setState(() {});
    if (_flipController.isCompleted) {
      _flipController.reverse();
    } else {
      _flipController.forward();
    }
  }

  void _checkTypedAnswer(SrsCard card) {
    final typed = _answerController.text.trim();
    if (typed.isEmpty) {
      _showMessage('Nhập chữ Hán trước khi kiểm tra.');
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() => _answerCorrect = typed == card.word.hanzi);
  }

  Future<void> _rate(SrsCard card, int quality) async {
    setState(() => _isReviewing = true);
    try {
      final updated = await ref
          .read(srsServiceProvider)
          .reviewCard(cardId: card.id, quality: quality);
      if (!mounted) return;
      setState(() {
        _isReviewing = false;
        _selectedWordKey = null;
        _answerCorrect = null;
        _answerController.clear();
      });
      _flipController.reset();
      ref.invalidate(flashcardDueCardsProvider);
      final interval = updated.intervalDays == 1
          ? '1 ngày'
          : '${updated.intervalDays} ngày';
      _showMessage('Đã lưu · ôn lại sau $interval');
    } catch (error) {
      if (!mounted) return;
      setState(() => _isReviewing = false);
      _showMessage('Không lưu được lượt ôn: $error');
    }
  }

  void _showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }
}

class _ModeLabel extends StatelessWidget {
  final SrsCardType type;

  const _ModeLabel({required this.type});

  @override
  Widget build(BuildContext context) {
    final label = switch (type) {
      SrsCardType.hanziMeaning => 'Nhìn chữ Hán · Đoán nghĩa',
      SrsCardType.audioHanzi => 'Nghe âm · Chọn chữ Hán',
      SrsCardType.pinyinWrite => 'Nhìn Pinyin · Viết chữ',
    };
    return Center(
      child: Chip(
        avatar: const Icon(
          Icons.style_outlined,
          color: AppColors.secondaryDark,
        ),
        label: Text(label),
      ),
    );
  }
}

class _Message extends StatelessWidget {
  final IconData? icon;
  final String title;
  final String message;
  final Widget? action;

  const _Message({
    this.icon,
    required this.title,
    required this.message,
    this.action,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: GlassCard(
          thick: true,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon != null) ...[
                Icon(icon, size: 56, color: AppColors.secondaryDark),
                const SizedBox(height: 16),
              ],
              Text(
                title,
                textAlign: TextAlign.center,
                style: theme.textTheme.headlineSmall,
              ),
              const SizedBox(height: 8),
              Text(
                message,
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              if (action != null) ...[const SizedBox(height: 20), action!],
            ],
          ),
        ),
      ),
    );
  }
}

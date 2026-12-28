import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/contracts/models/pronunciation.dart';
import '../../../../core/contracts/pronunciation_scorer.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/glass.dart';
import 'chat_bubbles.dart' show hanziFontFallback, scoreColor;
import 'grammar_analysis_view.dart' show ScoreRing, showResultSheet;

/// Mở bảng chi tiết phát âm của một câu đã nói. [result] là `null` khi máy nghe rõ trọn câu
/// nhưng không có câu mẫu để cho điểm.
Future<void> showPronunciationSheet(
  BuildContext context, {
  required String sentence,
  required PronunciationResult? result,
  required VoidCallback onListen,
}) =>
    showResultSheet(
      context,
      (scrollController) => PronunciationResultView(
        sentence: sentence,
        result: result,
        onListen: onListen,
        scrollController: scrollController,
      ),
    );

const _statusColors = {
  SyllableStatus.ok: AppColors.jadeGreen,
  SyllableStatus.warn: AppColors.warningOrange,
  SyllableStatus.error: AppColors.errorRed,
};

/// Viết một âm tiết kèm số thanh cho dễ so sánh, vd. "sheng (thanh nhẹ)", "wo (thanh 3)".
String _describe(SyllableParts p) {
  final tone = p.tone >= 1 && p.tone <= 4 ? 'thanh ${p.tone}' : 'thanh nhẹ';
  return '${p.initial}${p.finalPart} ($tone)';
}

class PronunciationResultView extends ConsumerWidget {
  final String sentence;
  final PronunciationResult? result;
  final VoidCallback onListen;
  final ScrollController? scrollController;

  const PronunciationResultView({
    super.key,
    required this.sentence,
    required this.result,
    required this.onListen,
    this.scrollController,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    final result = this.result;
    final tips = ref.watch(pronunciationTipsProvider).value ?? const <String, PronunciationTip>{};
    final weak = result?.syllables.where((s) => s.status != SyllableStatus.ok).toList() ?? const [];

    return ListView(
      controller: scrollController,
      physics: const BouncingScrollPhysics(parent: AlwaysScrollableScrollPhysics()),
      padding: const EdgeInsets.fromLTRB(18, 0, 18, 24),
      children: [
        Text('Phát âm', style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.bold)),
        const SizedBox(height: 12),
        if (result == null) ...[
          Text(sentence, style: const TextStyle(fontSize: 24, fontFamilyFallback: hanziFontFallback)),
          const SizedBox(height: 10),
          const Text(
            'Máy nghe ra đúng trọn câu bạn vừa nói. Đây là câu bạn tự nghĩ, chưa có câu mẫu để so '
            'nên không chấm điểm.',
            key: Key('pronunciation-heard-note'),
          ),
          const SizedBox(height: 8),
          Text(
            'Muốn được chấm từng âm: chọn một câu trả lời mẫu, bấm micro rồi đọc câu đó.',
            style: TextStyle(color: muted),
          ),
        ] else ...[
          Row(
            children: [
              ScoreRing(score: result.overall.roundToDouble()),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _Metric(label: 'Âm', value: result.accuracy),
                    _Metric(label: 'Thanh điệu', value: result.tone),
                    _Metric(label: 'Đủ câu', value: result.completeness),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final (i, s) in result.syllables.indexed) _SyllableTile(key: Key('syllable-$i'), syllable: s),
            ],
          ),
          if (result.recognizedText.isNotEmpty) ...[
            const SizedBox(height: 12),
            Text.rich(
              TextSpan(
                text: 'Máy nghe được: ',
                style: TextStyle(color: muted),
                children: [
                  TextSpan(
                    text: result.recognizedText,
                    style: TextStyle(color: theme.colorScheme.onSurface, fontFamilyFallback: hanziFontFallback),
                  ),
                ],
              ),
              key: const Key('pronunciation-heard-text'),
            ),
          ],
          const SizedBox(height: 18),
          Text(
            weak.isEmpty ? 'Bạn đọc rõ mọi âm trong câu. Tuyệt vời! 🎉' : 'Âm cần luyện (${weak.length})',
            style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 8),
          for (final s in weak) _WeakSyllableCard(syllable: s, tips: tips),
          const SizedBox(height: 4),
          Text(
            result.source == ScoringSource.online
                ? 'Chấm trực tiếp từ giọng nói của bạn.'
                : 'Chấm trên máy: so chữ máy nghe được với câu bạn gửi.',
            style: theme.textTheme.labelSmall?.copyWith(color: muted),
          ),
        ],
        const SizedBox(height: 16),
        GlassButton(label: 'Nghe câu mẫu', icon: Icons.volume_up_outlined, expand: true, onPressed: onListen),
      ],
    );
  }
}

class _Metric extends StatelessWidget {
  final String label;
  final double value;

  const _Metric({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    final color = scoreColor(value.round());
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        children: [
          SizedBox(width: 84, child: Text(label, style: Theme.of(context).textTheme.bodySmall)),
          Expanded(
            child: LinearProgressIndicator(
              value: (value / 100).clamp(0.0, 1.0),
              minHeight: 6,
              borderRadius: BorderRadius.circular(6),
              color: color,
              backgroundColor: color.withValues(alpha: 0.15),
            ),
          ),
          SizedBox(
            width: 36,
            child: Text(
              '${value.round()}',
              textAlign: TextAlign.end,
              style: TextStyle(color: color, fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
    );
  }
}

class _SyllableTile extends StatelessWidget {
  final SyllableScore syllable;

  const _SyllableTile({super.key, required this.syllable});

  @override
  Widget build(BuildContext context) {
    final color = _statusColors[syllable.status]!;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: ShapeDecoration(
        color: color.withValues(alpha: 0.12),
        shape: RoundedSuperellipseBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(color: color.withValues(alpha: 0.45), width: 1.5),
        ),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(syllable.hanzi, style: const TextStyle(fontSize: 22, fontFamilyFallback: hanziFontFallback)),
          Text(
            '${syllable.score.round()}',
            style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: color),
          ),
        ],
      ),
    );
  }
}

class _WeakSyllableCard extends StatelessWidget {
  final SyllableScore syllable;
  final Map<String, PronunciationTip> tips;

  const _WeakSyllableCard({required this.syllable, required this.tips});

  static const _errorLabels = {
    PronunciationError.initial: 'Sai phụ âm đầu',
    PronunciationError.finalPart: 'Sai vần',
    PronunciationError.tone: 'Sai thanh điệu',
    PronunciationError.missing: 'Bỏ sót',
    PronunciationError.extra: 'Thừa âm',
  };

  PronunciationTip? get _tip {
    final e = syllable.expected;
    for (final error in syllable.errors) {
      final tip = switch (error) {
        PronunciationError.initial => tips[e.initial],
        PronunciationError.finalPart => tips[e.finalPart],
        PronunciationError.tone => tips['tone${e.tone}'],
        _ => null,
      };
      if (tip != null) return tip;
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = _statusColors[syllable.status]!;
    final actual = syllable.actual;
    final tip = _tip;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: GlassSurface(
        shadow: false,
        padding: const EdgeInsets.all(14),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              syllable.hanzi,
              style: TextStyle(fontSize: 28, color: color, fontFamilyFallback: hanziFontFallback),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    [for (final e in syllable.errors) _errorLabels[e]!].join(' · '),
                    style: TextStyle(color: color, fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    actual == null
                        ? 'Cần đọc ${_describe(syllable.expected)}, máy không nghe thấy âm này.'
                        : 'Cần đọc ${_describe(syllable.expected)}, máy nghe thành ${_describe(actual)}.',
                  ),
                  if (tip != null) ...[
                    const SizedBox(height: 6),
                    Text(
                      [tip.mouthVi, tip.tongueVi, tip.compareVi].where((t) => t.isNotEmpty).join(' '),
                      style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

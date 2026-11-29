import 'package:flutter_test/flutter_test.dart';
import 'package:chailish/features/flashcard/domain/sm2.dart';

void main() {
  group('reviewSm2', () {
    final reviewedAt = DateTime(2026, 11, 29, 15, 30);

    test('schedules first and second successful reviews at 1 and 6 days', () {
      final first = reviewSm2(const Sm2State(), 4, reviewedAt);
      expect(first.state.repetitions, 1);
      expect(first.state.intervalDays, 1);
      expect(first.nextReviewAt, DateTime(2026, 11, 30));

      final second = reviewSm2(first.state, 4, first.nextReviewAt);
      expect(second.state.repetitions, 2);
      expect(second.state.intervalDays, 6);
      expect(second.nextReviewAt, DateTime(2026, 12, 6));
    });

    test('failed review resets repetitions and schedules one day later', () {
      final review = reviewSm2(
        const Sm2State(repetitions: 4, easeFactor: 1.35, intervalDays: 12),
        2,
        reviewedAt,
      );
      expect(review.state.repetitions, 0);
      expect(review.state.intervalDays, 1);
      expect(review.state.easeFactor, 1.3);
      expect(review.nextReviewAt, DateTime(2026, 11, 30));
    });

    test('uses previous interval and updated ease factor after two passes', () {
      final previous = Sm2State(repetitions: 2, easeFactor: 2.5, intervalDays: 6);
      final review = reviewSm2(previous, 5, reviewedAt);
      expect(review.state.repetitions, 3);
      expect(review.state.easeFactor, 2.6);
      expect(review.state.intervalDays, 16);
    });

    test('rejects quality outside SM-2 range', () {
      expect(() => reviewSm2(const Sm2State(), 6, reviewedAt), throwsRangeError);
    });
  });
}

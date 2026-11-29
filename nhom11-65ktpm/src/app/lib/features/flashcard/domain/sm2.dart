class Sm2State {
  final int repetitions;
  final double easeFactor;
  final int intervalDays;

  const Sm2State({
    this.repetitions = 0,
    this.easeFactor = 2.5,
    this.intervalDays = 0,
  });
}

class Sm2Review {
  final Sm2State state;
  final DateTime nextReviewAt;

  const Sm2Review({required this.state, required this.nextReviewAt});
}

Sm2Review reviewSm2(Sm2State previous, int quality, DateTime reviewedAt) {
  if (quality < 0 || quality > 5) {
    throw RangeError.range(quality, 0, 5, 'quality');
  }

  final difficulty = 5 - quality;
  final easeFactor = (previous.easeFactor +
          0.1 -
          difficulty * (0.08 + difficulty * 0.02))
      .clamp(1.3, double.infinity)
      .toDouble();
  final passed = quality >= 3;
  final repetitions = passed ? previous.repetitions + 1 : 0;
  final intervalDays = !passed
      ? 1
      : switch (repetitions) {
          1 => 1,
          2 => 6,
          _ => (previous.intervalDays * easeFactor)
              .round()
              .clamp(1, 1 << 31)
              .toInt(),
        };
  final date = DateTime(
    reviewedAt.year,
    reviewedAt.month,
    reviewedAt.day + intervalDays,
  );

  return Sm2Review(
    state: Sm2State(
      repetitions: repetitions,
      easeFactor: easeFactor,
      intervalDays: intervalDays,
    ),
    nextReviewAt: date,
  );
}

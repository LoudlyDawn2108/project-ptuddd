import 'dart:async';
import 'dart:convert';

import 'package:chailish/core/constants/app_constants.dart';
import 'package:chailish/core/contracts/fakes/demo_events.dart';
import 'package:chailish/core/contracts/lesson_repository.dart';
import 'package:chailish/core/contracts/models/learning_event.dart';
import 'package:chailish/core/contracts/models/lesson.dart';
import 'package:chailish/core/contracts/progress_service.dart';
import 'package:chailish/core/routing/app_router.dart';
import 'package:chailish/core/storage/secure_storage_service.dart';
import 'package:chailish/core/theme/app_theme.dart';
import 'package:chailish/core/widgets/glass.dart';
import 'package:chailish/features/badges/domain/badges.dart';
import 'package:chailish/features/badges/presentation/badges_providers.dart';
import 'package:chailish/features/badges/presentation/screens/badges_screen.dart';
import 'package:chailish/features/badges/presentation/widgets/badge_unlock_dialog.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final sampleLessons = <Lesson>[
    const Lesson(
      id: 1,
      code: 'hsk1-greetings-01',
      level: 'HSK1',
      order: 1,
      title: 'Chào hỏi cơ bản',
      words: [
        Word(
          code: 'ni-hao',
          hanzi: '你好',
          pinyin: 'nǐ hǎo',
          meaningVi: 'xin chào',
          lessonCode: 'hsk1-greetings-01',
        ),
        Word(
          code: 'xie-xie',
          hanzi: '谢谢',
          pinyin: 'xièxie',
          meaningVi: 'cảm ơn',
          lessonCode: 'hsk1-greetings-01',
        ),
      ],
    ),
    const Lesson(
      id: 2,
      code: 'hsk1-numbers-02',
      level: 'HSK1',
      order: 2,
      title: 'Số đếm',
      words: [
        Word(
          code: 'yi',
          hanzi: '一',
          pinyin: 'yī',
          meaningVi: 'một',
          lessonCode: 'hsk1-numbers-02',
        ),
        Word(
          code: 'er',
          hanzi: '二',
          pinyin: 'èr',
          meaningVi: 'hai',
          lessonCode: 'hsk1-numbers-02',
        ),
      ],
    ),
    const Lesson(
      id: 3,
      code: 'hsk2-travel-01',
      level: 'HSK2',
      order: 1,
      title: 'Du lịch',
      words: [
        Word(
          code: 'lu-xing',
          hanzi: '旅行',
          pinyin: 'lǚxíng',
          meaningVi: 'du lịch',
          lessonCode: 'hsk2-travel-01',
        ),
      ],
    ),
  ];

  BadgeStatus statusFor(
    String id,
    List<LearningEvent> events, [
    List<Lesson>? lessons,
  ]) {
    final badge = badgeCatalog.firstWhere((b) => b.id == id);
    return BadgeStatus(
      badge: badge,
      progress: badge.progress(events, lessons ?? sampleLessons),
    );
  }

  group('badgeCatalog & domain calculators', () {
    test('defines at least 16 unique badges covering all categories', () {
      expect(badgeCatalog.length, greaterThanOrEqualTo(16));
      final ids = badgeCatalog.map((b) => b.id).toSet();
      expect(ids.length, badgeCatalog.length);
      expect(
        badgeCatalog.map((b) => b.category).toSet(),
        BadgeCategory.values.toSet(),
      );
    });

    test('returns 0.0 for all badges when events are empty', () {
      final statuses = evaluateBadges(
        catalog: badgeCatalog,
        events: const [],
        lessons: sampleLessons,
      );
      for (final status in statuses) {
        expect(status.progress, 0.0, reason: status.badge.id);
        expect(status.isUnlocked, isFalse, reason: status.badge.id);
      }
      // Empty lesson list also does not falsely unlock HSK1 completion.
      expect(statusFor('hsk1_complete', const [], const []).progress, 0.0);
    });

    test('computes realistic progress from generateDemoEvents()', () async {
      final realLessons = await AssetLessonRepository().lessons();
      final demoEvents = generateDemoEvents(
        realLessons,
        days: 30,
        now: DateTime(2026, 11, 30, 12),
      );
      final statuses = evaluateBadges(
        catalog: badgeCatalog,
        events: demoEvents,
        lessons: realLessons,
      );

      for (final status in statuses) {
        expect(status.progress, inInclusiveRange(0.0, 1.0));
      }
      final byId = {for (final s in statuses) s.badge.id: s};
      expect(byId['streak_3']!.isUnlocked, isTrue);
      expect(byId['first_lesson']!.isUnlocked, isTrue);
      expect(byId['writing_1']!.isUnlocked, isTrue);
      expect(byId['vocab_10']!.isUnlocked, isTrue);
      expect(byId['pronunciation_1']!.isUnlocked, isTrue);
      expect(byId['hsk1_complete']!.isUnlocked, isFalse);
      expect(byId['hsk1_complete']!.progress, greaterThan(0.0));
    });

    test('calculates streak badges from longestStreak', () {
      List<LearningEvent> streakEvents(int days) => [
        for (var i = 0; i < days; i++)
          LearningEvent(
            type: LearningEventType.studySession,
            occurredAt: DateTime(2026, 11, 1 + i, 10),
            durationSec: 60,
          ),
      ];

      expect(statusFor('streak_3', streakEvents(2)).progress, closeTo(2 / 3, 1e-6));
      expect(statusFor('streak_3', streakEvents(3)).isUnlocked, isTrue);
      expect(statusFor('streak_7', streakEvents(3)).progress, closeTo(3 / 7, 1e-6));
      expect(statusFor('streak_7', streakEvents(7)).isUnlocked, isTrue);
      expect(statusFor('streak_30', streakEvents(30)).isUnlocked, isTrue);
    });

    test('calculates writing badges by distinct Hanzi with score >= 80', () {
      final events = <LearningEvent>[
        // Below threshold -> ignored.
        LearningEvent(
          type: LearningEventType.characterWritten,
          score: 79,
          refId: '一',
        ),
        // Duplicate Hanzi >= 80 -> counts once.
        for (var i = 0; i < 4; i++)
          LearningEvent(
            type: LearningEventType.characterWritten,
            score: 85,
            refId: '好',
          ),
        // Additional distinct Hanzi to reach 10 total.
        for (var i = 0; i < 9; i++)
          LearningEvent(
            type: LearningEventType.characterWritten,
            score: 80,
            refId: String.fromCharCode(0x4E00 + i),
          ),
      ];

      expect(statusFor('writing_1', events).isUnlocked, isTrue);
      expect(statusFor('writing_10', events).isUnlocked, isTrue);
      expect(statusFor('writing_50', events).progress, closeTo(10 / 50, 1e-6));
      expect(statusFor('writing_100', events).progress, closeTo(10 / 100, 1e-6));
    });

    test('calculates vocabulary badges by distinct refId with quality >= 4', () {
      final events = <LearningEvent>[
        // Quality 3 does not count.
        LearningEvent(
          type: LearningEventType.srsReview,
          refId: 'hsk1-greetings-01/low',
          data: const {'quality': 3},
        ),
        // Duplicate word key with quality >= 4 counts once.
        LearningEvent(
          type: LearningEventType.srsReview,
          refId: 'hsk1-greetings-01/ni-hao',
          data: const {'quality': 4},
        ),
        LearningEvent(
          type: LearningEventType.srsReview,
          refId: 'hsk1-greetings-01/ni-hao',
          data: const {'quality': 5},
        ),
        for (var i = 0; i < 9; i++)
          LearningEvent(
            type: LearningEventType.srsReview,
            refId: 'hsk1-greetings-01/word-$i',
            data: const {'quality': 4},
          ),
      ];

      expect(statusFor('vocab_10', events).isUnlocked, isTrue);
      expect(statusFor('vocab_50', events).progress, closeTo(10 / 50, 1e-6));
      expect(statusFor('vocab_100', events).progress, closeTo(10 / 100, 1e-6));
    });

    test('calculates HSK1 completion from lesson_completed score >= 70', () {
      final partialEvents = <LearningEvent>[
        // Failed HSK1 lesson does not count.
        LearningEvent(
          type: LearningEventType.lessonCompleted,
          refId: 'hsk1-numbers-02',
          score: 69,
        ),
        // HSK2 lesson does not count toward HSK1.
        LearningEvent(
          type: LearningEventType.lessonCompleted,
          refId: 'hsk2-travel-01',
          score: 95,
        ),
        LearningEvent(
          type: LearningEventType.lessonCompleted,
          refId: 'hsk1-greetings-01',
          score: 70,
        ),
      ];
      expect(statusFor('hsk1_complete', partialEvents).progress, closeTo(0.5, 1e-6));

      final fullEvents = <LearningEvent>[
        ...partialEvents,
        LearningEvent(
          type: LearningEventType.lessonCompleted,
          refId: 'hsk1-numbers-02',
          score: 88,
        ),
      ];
      expect(statusFor('hsk1_complete', fullEvents).isUnlocked, isTrue);
    });

    test('calculates pronunciation and milestone badges accurately', () {
      final events = <LearningEvent>[
        LearningEvent(
          type: LearningEventType.pronunciationScored,
          score: 89,
          refId: '你好',
        ),
        for (var i = 0; i < 10; i++)
          LearningEvent(
            type: LearningEventType.pronunciationScored,
            score: 90,
            refId: '你好',
          ),
        LearningEvent(
          type: LearningEventType.lessonCompleted,
          score: 65,
          refId: 'hsk1-greetings-01',
        ),
        for (var i = 0; i < 3; i++)
          LearningEvent(
            type: LearningEventType.aiSessionFinished,
            refId: 'session-$i',
          ),
      ];

      expect(statusFor('pronunciation_1', events).isUnlocked, isTrue);
      expect(statusFor('pronunciation_10', events).isUnlocked, isTrue);
      expect(
        statusFor('pronunciation_30', events).progress,
        closeTo(10 / 30, 1e-6),
      );
      expect(statusFor('first_lesson', events).isUnlocked, isFalse);
      expect(statusFor('ai_chat_5', events).progress, closeTo(3 / 5, 1e-6));

      final completedEvents = [
        ...events,
        LearningEvent(
          type: LearningEventType.lessonCompleted,
          score: 75,
          refId: 'hsk1-greetings-01',
        ),
        LearningEvent(type: LearningEventType.aiSessionFinished, refId: 's-4'),
        LearningEvent(type: LearningEventType.aiSessionFinished, refId: 's-5'),
      ];
      expect(statusFor('first_lesson', completedEvents).isUnlocked, isTrue);
      expect(statusFor('ai_chat_5', completedEvents).isUnlocked, isTrue);
    });
  });

  group('badgesProvider & seenBadgeIdsProvider', () {
    test('computes badges and persists seen IDs in SecureStorageService', () async {
      FlutterSecureStorage.setMockInitialValues({});
      final storage = SecureStorageService(const FlutterSecureStorage());
      final progress = _FakeProgressService([
        LearningEvent(
          type: LearningEventType.lessonCompleted,
          score: 85,
          refId: 'hsk1-greetings-01',
        ),
      ]);

      final container = ProviderContainer(
        overrides: [
          lessonRepositoryProvider.overrideWithValue(
            _FakeLessonRepository(sampleLessons),
          ),
          progressServiceProvider.overrideWithValue(progress),
          secureStorageProvider.overrideWithValue(storage),
        ],
      );
      final sub1 = container.listen(badgesProvider, (_, _) {});
      final sub2 = container.listen(seenBadgeIdsProvider, (_, _) {});
      addTearDown(sub1.close);
      addTearDown(sub2.close);
      addTearDown(container.dispose);

      await container.read(badgeLessonsProvider.future);
      await container.read(learningEventsProvider.future);
      await container.read(seenBadgeIdsProvider.future);

      final badges = container.read(badgesProvider).requireValue;
      expect(
        badges.firstWhere((b) => b.badge.id == 'first_lesson').isUnlocked,
        isTrue,
      );

      final unseen = container.read(unseenUnlockedBadgesProvider);
      expect(unseen.map((b) => b.badge.id), contains('first_lesson'));

      await container.read(seenBadgeIdsProvider.notifier).markSeen([
        'first_lesson',
      ]);
      expect(container.read(unseenUnlockedBadgesProvider), isEmpty);

      final storedRaw = await storage.readString(AppConstants.seenBadgesKey);
      expect(jsonDecode(storedRaw!), ['first_lesson']);

      // Re-create container using same mocked FlutterSecureStorage: stays seen.
      final nextContainer = ProviderContainer(
        overrides: [
          lessonRepositoryProvider.overrideWithValue(
            _FakeLessonRepository(sampleLessons),
          ),
          progressServiceProvider.overrideWithValue(progress),
          secureStorageProvider.overrideWithValue(storage),
        ],
      );
      final nextSub1 = nextContainer.listen(badgesProvider, (_, _) {});
      final nextSub2 = nextContainer.listen(seenBadgeIdsProvider, (_, _) {});
      addTearDown(nextSub1.close);
      addTearDown(nextSub2.close);
      addTearDown(nextContainer.dispose);

      await nextContainer.read(badgeLessonsProvider.future);
      await nextContainer.read(learningEventsProvider.future);
      await nextContainer.read(seenBadgeIdsProvider.future);

      expect(nextContainer.read(unseenUnlockedBadgesProvider), isEmpty);
    });
  });

  group('BadgeUnlockDialog & BadgesScreen widgets', () {
    testWidgets('BadgeUnlockDialog uses EntranceAnimation and Pressable button', (
      tester,
    ) async {
      var closed = false;
      final unlocked = statusFor('first_lesson', [
        LearningEvent(
          type: LearningEventType.lessonCompleted,
          score: 90,
          refId: 'hsk1-greetings-01',
        ),
      ]);
      final extra = statusFor('writing_1', [
        LearningEvent(
          type: LearningEventType.characterWritten,
          score: 95,
          refId: '好',
        ),
      ]);

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.lightTheme,
          home: Scaffold(
            body: BadgeUnlockDialog(
              badge: unlocked,
              additionalBadges: [extra],
              onClose: () => closed = true,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(EntranceAnimation), findsOneWidget);
      expect(find.byType(Pressable), findsAtLeastNWidgets(1));
      expect(find.text('MỞ KHOÁ HUY HIỆU MỚI'), findsOneWidget);
      expect(find.text(unlocked.badge.title), findsOneWidget);
      expect(find.textContaining('+1 huy hiệu mới khác'), findsOneWidget);

      await tester.tap(find.byKey(const Key('badge-unlock-confirm')));
      await tester.pumpAndSettle();
      expect(closed, isTrue);
    });

    testWidgets(
      'BadgesScreen triggers unlock popup only once per newly unlocked badge',
      (tester) async {
        FlutterSecureStorage.setMockInitialValues({});
        final storage = SecureStorageService(const FlutterSecureStorage());
        final progress = _FakeProgressService([
          LearningEvent(
            type: LearningEventType.lessonCompleted,
            score: 88,
            refId: 'hsk1-greetings-01',
          ),
        ]);

        Widget buildApp() => ProviderScope(
          overrides: [
            lessonRepositoryProvider.overrideWithValue(
              _FakeLessonRepository(sampleLessons),
            ),
            progressServiceProvider.overrideWithValue(progress),
            secureStorageProvider.overrideWithValue(storage),
          ],
          child: MaterialApp(
            theme: AppTheme.lightTheme,
            home: const BadgesScreen(),
          ),
        );

        await tester.pumpWidget(buildApp());
        await tester.pumpAndSettle();

        expect(find.byType(BadgeUnlockDialog), findsOneWidget);
        await tester.tap(find.byKey(const Key('badge-unlock-confirm')));
        await tester.pumpAndSettle();
        expect(find.byType(BadgeUnlockDialog), findsNothing);

        // Re-mounting the screen should NOT show the popup again.
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pumpAndSettle();
        await tester.pumpWidget(buildApp());
        await tester.pumpAndSettle();
        expect(find.byType(BadgeUnlockDialog), findsNothing);
      },
    );

    testWidgets(
      'BadgesScreen renders unlocked & locked badges with progress and filters',
      (tester) async {
        final events = [
          LearningEvent(
            type: LearningEventType.lessonCompleted,
            score: 85,
            refId: 'hsk1-greetings-01',
          ),
          LearningEvent(
            type: LearningEventType.aiSessionFinished,
            refId: 'ai-1',
          ),
          LearningEvent(
            type: LearningEventType.aiSessionFinished,
            refId: 'ai-2',
          ),
        ];
        final preSeen = ['first_lesson'];
        FlutterSecureStorage.setMockInitialValues({
          AppConstants.seenBadgesKey: jsonEncode(preSeen),
        });
        final storage = SecureStorageService(const FlutterSecureStorage());
        final progress = _FakeProgressService(events);

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              lessonRepositoryProvider.overrideWithValue(
                _FakeLessonRepository(sampleLessons),
              ),
              progressServiceProvider.overrideWithValue(progress),
              secureStorageProvider.overrideWithValue(storage),
            ],
            child: MaterialApp(
              theme: AppTheme.darkTheme,
              home: const BadgesScreen(),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.byType(BadgeUnlockDialog), findsNothing);
        expect(find.text('1 / 16 huy hiệu đã mở khoá'), findsOneWidget);
        expect(find.text('Đã Mở Khoá (1)'), findsOneWidget);
        expect(find.text('Đang Thực Hiện (15)'), findsOneWidget);
        expect(find.byType(LinearProgressIndicator), findsAtLeastNWidgets(2));
        expect(find.text('Bước Chân Đầu Tiên'), findsOneWidget);

        // Filter to 'Cột mốc' category.
        await tester.drag(
          find.byType(SingleChildScrollView),
          const Offset(-250, 0),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('Cột mốc'));
        await tester.pumpAndSettle();
        expect(find.text('Đã Mở Khoá (1)'), findsOneWidget);
        expect(find.text('Đang Thực Hiện (1)'), findsOneWidget);
        expect(find.text('Bạn Đồng Hành AI'), findsOneWidget);
        expect(find.text('Tiến độ 40%'), findsOneWidget);
        expect(find.text('Khởi Đầu Bền Bỉ'), findsNothing);

        // Tap locked badge to inspect unlock condition detail.
        await tester.drag(
          find.byType(CustomScrollView),
          const Offset(0, -250),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('badge-card-ai_chat_5')));
        await tester.pumpAndSettle();
        expect(find.text('Đã hoàn thành 40%'), findsOneWidget);
        await tester.tap(find.text('Đóng'));
        await tester.pumpAndSettle();
      },
    );

    test('registers /badges route in appConstants & appRouter', () {
      expect(AppConstants.badgesRoute, '/badges');
      final hasBadgesRoute = appRouter.configuration.routes.any(
        (route) => route is GoRoute && route.path == AppConstants.badgesRoute,
      );
      expect(hasBadgesRoute, isTrue);
    });
  });
}

class _FakeLessonRepository extends LessonRepository {
  final List<Lesson> _lessons;
  _FakeLessonRepository(this._lessons);

  @override
  Future<List<Lesson>> lessons() async => _lessons;

  @override
  Future<Lesson?> lessonById(int id) async {
    for (final l in _lessons) {
      if (l.id == id) return l;
    }
    return null;
  }
}

class _FakeProgressService implements ProgressService {
  final List<LearningEvent> _events;
  final _changes = StreamController<List<LearningEvent>>.broadcast();

  _FakeProgressService(this._events);

  @override
  bool get hasCompleteServerHistory => false;

  @override
  void resetServerHistory() {}

  @override
  List<LearningEvent> get events => List.unmodifiable(_events);

  @override
  Stream<List<LearningEvent>> get changes => _changes.stream;

  @override
  Future<void> record(LearningEvent event) async {
    _events.add(event);
    _changes.add(events);
  }

  @override
  Future<int> pullFromServer({int? days, String? accountId}) async => 0;

  @override
  Future<void> addAll(
    Iterable<LearningEvent> events, {
    bool sync = false,
  }) async {
    _events.addAll(events);
    _changes.add(this.events);
  }

  @override
  void clearLocal() {
    _events.clear();
    _changes.add(events);
  }
}

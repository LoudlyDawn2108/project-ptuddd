import 'package:chailish/core/constants/app_constants.dart';
import 'package:chailish/core/contracts/models/learning_event.dart';
import 'package:chailish/core/contracts/progress_service.dart';
import 'package:chailish/core/storage/secure_storage_service.dart';
import 'package:chailish/core/theme/app_theme.dart';
import 'package:chailish/features/auth/presentation/screens/settings_screen.dart';
import 'package:chailish/features/notifications/notification_scheduler_logic.dart';
import 'package:chailish/features/notifications/notification_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timezone/timezone.dart' as tz;

class _FakeNotificationClient implements NotificationClient {
  bool initialized = false;
  bool permissionGranted = true;
  final List<({int id, String title, String body, tz.TZDateTime scheduledDate, DateTimeComponents? match})>
      scheduled = [];
  final List<int> cancelled = [];

  @override
  Future<bool?> initialize(InitializationSettings settings) async {
    initialized = true;
    return true;
  }

  @override
  Future<bool> requestPermissions() async => permissionGranted;

  @override
  Future<void> zonedSchedule({
    required int id,
    required String title,
    required String body,
    required tz.TZDateTime scheduledDate,
    required NotificationDetails notificationDetails,
    required AndroidScheduleMode androidScheduleMode,
    DateTimeComponents? matchDateTimeComponents,
  }) async {
    scheduled.add((
      id: id,
      title: title,
      body: body,
      scheduledDate: scheduledDate,
      match: matchDateTimeComponents,
    ));
  }

  @override
  Future<void> cancel({required int id}) async {
    cancelled.add(id);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    FlutterSecureStorage.setMockInitialValues({});
  });

  group('Notification scheduler logic', () {
    test('shouldScheduleStreakWarning returns true when there are no events today', () {
      final now = DateTime(2026, 11, 30, 15, 0);
      expect(shouldScheduleStreakWarning(const [], now), isTrue);

      final yesterdayEvents = [
        LearningEvent(
          type: LearningEventType.srsReview,
          occurredAt: DateTime(2026, 11, 29, 21, 30),
          xp: 1,
        ),
      ];
      expect(shouldScheduleStreakWarning(yesterdayEvents, now), isTrue);

      final yesterdaySummary = ProgressSummary.from(yesterdayEvents, now: now);
      expect(shouldScheduleStreakWarningFromSummary(yesterdaySummary, now), isTrue);
    });

    test('shouldScheduleStreakWarning returns false when an event occurred today', () {
      final now = DateTime(2026, 11, 30, 19, 30);
      final todayEvents = [
        LearningEvent(
          type: LearningEventType.srsReview,
          occurredAt: DateTime(2026, 11, 30, 8, 15),
          xp: 1,
        ),
      ];
      expect(shouldScheduleStreakWarning(todayEvents, now), isFalse);

      final todaySummary = ProgressSummary.from(todayEvents, now: now);
      expect(shouldScheduleStreakWarningFromSummary(todaySummary, now), isFalse);
    });

    test('parseReminderTime parses HH:mm and falls back to 19:00 on invalid values', () {
      expect(parseReminderTime('07:45'), (hour: 7, minute: 45));
      expect(parseReminderTime('20:05'), (hour: 20, minute: 5));
      expect(parseReminderTime(null), (hour: 19, minute: 0));
      expect(parseReminderTime('25:99'), (hour: 19, minute: 0));
      expect(parseReminderTime('invalid'), (hour: 19, minute: 0));
    });

    test('nextDailyReminderTime returns today if upcoming, otherwise tomorrow', () {
      final morning = DateTime(2026, 11, 30, 8, 0);
      expect(
        nextDailyReminderTime(morning),
        DateTime(2026, 11, 30, 19, 0),
      );
      expect(
        nextDailyReminderTime(morning, reminderTime: '07:30'),
        DateTime(2026, 12, 1, 7, 30),
      );
      expect(
        nextDailyReminderTime(morning, reminderTime: '21:15'),
        DateTime(2026, 11, 30, 21, 15),
      );

      final exactMinute = DateTime(2026, 11, 30, 19, 0);
      expect(
        nextDailyReminderTime(exactMinute, reminderTime: '19:00'),
        DateTime(2026, 12, 1, 19, 0),
      );
    });

    test('nextStreakWarningTime schedules 20:00 today or tomorrow', () {
      expect(
        nextStreakWarningTime(DateTime(2026, 11, 30, 18, 0)),
        DateTime(2026, 11, 30, 20, 0),
      );
      expect(
        nextStreakWarningTime(DateTime(2026, 11, 30, 20, 1)),
        DateTime(2026, 12, 1, 20, 0),
      );
    });
  });

  group('NotificationService', () {
    test('schedules daily reminder and cancels streak warning when already studied today', () async {
      final client = _FakeNotificationClient();
      final service = NotificationService(
        client: client,
        now: () => DateTime(2026, 11, 30, 14, 0),
      );

      await service.scheduleDailyReminder(reminderTime: '19:30');
      expect(client.initialized, isTrue);
      expect(client.scheduled, hasLength(1));
      expect(client.scheduled.first.id, kDailyReminderNotificationId);
      expect(client.scheduled.first.match, DateTimeComponents.time);
      expect(client.scheduled.first.scheduledDate.hour, 19);
      expect(client.scheduled.first.scheduledDate.minute, 30);

      // Chưa học hôm nay -> lên lịch cảnh báo Streak lúc 20:00.
      await service.syncStreakWarning(const [], enabled: true);
      expect(client.scheduled, hasLength(2));
      expect(client.scheduled.last.id, kStreakWarningNotificationId);
      expect(client.scheduled.last.scheduledDate.hour, 20);
      expect(client.scheduled.last.scheduledDate.minute, 0);

      // Đã học hôm nay -> hủy cảnh báo Streak.
      await service.syncStreakWarning([
        LearningEvent(
          type: LearningEventType.lessonCompleted,
          occurredAt: DateTime(2026, 11, 30, 10, 0),
          xp: 20,
        ),
      ], enabled: true);
      expect(client.cancelled, contains(kStreakWarningNotificationId));
    });

    testWidgets('SettingsScreen toggles daily reminder and streak warning switches', (tester) async {
      final client = _FakeNotificationClient();
      final storage = SecureStorageService(const FlutterSecureStorage());
      final service = NotificationService(
        client: client,
        now: () => DateTime(2026, 11, 30, 14, 0),
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            secureStorageProvider.overrideWithValue(storage),
            notificationServiceProvider.overrideWithValue(service),
          ],
          child: MaterialApp(
            theme: AppTheme.lightTheme,
            home: const SettingsScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.byKey(const Key('settings-daily-reminder-switch')));
      await tester.ensureVisible(find.byKey(const Key('settings-daily-reminder-switch')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('settings-daily-reminder-switch')));
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.byKey(const Key('settings-streak-warning-switch')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('settings-streak-warning-switch')));
      await tester.pumpAndSettle();

      expect(await storage.readString(AppConstants.dailyReminderEnabledKey), 'true');
      expect(await storage.readString(AppConstants.streakWarningEnabledKey), 'true');
      expect(client.scheduled.map((e) => e.id), containsAll([kDailyReminderNotificationId, kStreakWarningNotificationId]));
    });
  });
}

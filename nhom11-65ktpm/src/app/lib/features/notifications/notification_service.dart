import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:timezone/data/latest_all.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;

import '../../core/constants/app_constants.dart';
import '../../core/contracts/auth_repository.dart';
import '../../core/contracts/models/learning_event.dart';
import '../../core/contracts/models/user_profile.dart';
import '../../core/contracts/progress_service.dart';
import '../../core/storage/secure_storage_service.dart';
import 'notification_scheduler_logic.dart';

const int kDailyReminderNotificationId = 1001;
const int kStreakWarningNotificationId = 1002;

/// Lớp trừu tượng bọc `FlutterLocalNotificationsPlugin` để dễ test và kiểm soát lỗi platform.
abstract class NotificationClient {
  Future<bool?> initialize(InitializationSettings settings);
  Future<bool> requestPermissions();
  Future<void> zonedSchedule({
    required int id,
    required String title,
    required String body,
    required tz.TZDateTime scheduledDate,
    required NotificationDetails notificationDetails,
    required AndroidScheduleMode androidScheduleMode,
    DateTimeComponents? matchDateTimeComponents,
  });
  Future<void> cancel({required int id});
}

class FlutterLocalNotificationsClient implements NotificationClient {
  final FlutterLocalNotificationsPlugin _plugin;

  FlutterLocalNotificationsClient([FlutterLocalNotificationsPlugin? plugin])
      : _plugin = plugin ?? FlutterLocalNotificationsPlugin();

  @override
  Future<bool?> initialize(InitializationSettings settings) {
    return _plugin.initialize(settings: settings);
  }

  @override
  Future<bool> requestPermissions() async {
    if (kIsWeb) return true;
    if (defaultTargetPlatform == TargetPlatform.android) {
      final androidImpl = _plugin
          .resolvePlatformSpecificImplementation<
              AndroidFlutterLocalNotificationsPlugin>();
      return await androidImpl?.requestNotificationsPermission() ?? true;
    }
    if (defaultTargetPlatform == TargetPlatform.iOS) {
      final iosImpl = _plugin
          .resolvePlatformSpecificImplementation<
              IOSFlutterLocalNotificationsPlugin>();
      return await iosImpl?.requestPermissions(
            alert: true,
            badge: true,
            sound: true,
          ) ??
          true;
    }
    if (defaultTargetPlatform == TargetPlatform.macOS) {
      final macImpl = _plugin
          .resolvePlatformSpecificImplementation<
              MacOSFlutterLocalNotificationsPlugin>();
      return await macImpl?.requestPermissions(
            alert: true,
            badge: true,
            sound: true,
          ) ??
          true;
    }
    return true;
  }

  @override
  Future<void> zonedSchedule({
    required int id,
    required String title,
    required String body,
    required tz.TZDateTime scheduledDate,
    required NotificationDetails notificationDetails,
    required AndroidScheduleMode androidScheduleMode,
    DateTimeComponents? matchDateTimeComponents,
  }) {
    return _plugin.zonedSchedule(
      id: id,
      title: title,
      body: body,
      scheduledDate: scheduledDate,
      notificationDetails: notificationDetails,
      androidScheduleMode: androidScheduleMode,
      matchDateTimeComponents: matchDateTimeComponents,
    );
  }

  @override
  Future<void> cancel({required int id}) => _plugin.cancel(id: id);
}

class NotificationService {
  final NotificationClient _client;
  final DateTime Function() _now;
  bool _initialized = false;
  bool _timeZonesReady = false;

  NotificationService({
    NotificationClient? client,
    DateTime Function()? now,
  })  : _client = client ?? FlutterLocalNotificationsClient(),
        _now = now ?? DateTime.now;

  static const NotificationDetails _dailyReminderDetails = NotificationDetails(
    android: AndroidNotificationDetails(
      'chailish_daily_reminder',
      'Nhắc học hằng ngày',
      channelDescription: 'Thông báo nhắc giờ học tiếng Trung mỗi ngày',
      importance: Importance.high,
      priority: Priority.high,
    ),
    iOS: DarwinNotificationDetails(
      presentAlert: true,
      presentBadge: true,
      presentSound: true,
    ),
    macOS: DarwinNotificationDetails(
      presentAlert: true,
      presentBadge: true,
      presentSound: true,
    ),
  );

  static const NotificationDetails _streakWarningDetails = NotificationDetails(
    android: AndroidNotificationDetails(
      'chailish_streak_warning',
      'Cảnh báo giữ Streak',
      channelDescription: 'Nhắc nhở vào 20:00 nếu hôm nay bạn chưa học bài nào',
      importance: Importance.high,
      priority: Priority.high,
    ),
    iOS: DarwinNotificationDetails(
      presentAlert: true,
      presentBadge: true,
      presentSound: true,
    ),
    macOS: DarwinNotificationDetails(
      presentAlert: true,
      presentBadge: true,
      presentSound: true,
    ),
  );

  void _ensureTimeZones() {
    if (_timeZonesReady) return;
    tz_data.initializeTimeZones();
    final location = _resolveLocalLocation();
    tz.setLocalLocation(location);
    _timeZonesReady = true;
  }

  tz.Location _resolveLocalLocation() {
    final targetOffset = _now().timeZoneOffset;
    if (targetOffset == const Duration(hours: 7)) {
      try {
        return tz.getLocation('Asia/Ho_Chi_Minh');
      } catch (_) {}
    }
    for (final loc in tz.timeZoneDatabase.locations.values) {
      if (loc.currentTimeZone.offset == targetOffset) {
        return loc;
      }
    }
    return tz.UTC;
  }

  Future<T?> _guard<T>(Future<T> Function() action) async {
    try {
      return await action();
    } on MissingPluginException {
      return null;
    } on UnimplementedError {
      return null;
    } on PlatformException {
      return null;
    }
  }

  Future<void> ensureInitialized() async {
    _ensureTimeZones();
    if (_initialized) return;
    const settings = InitializationSettings(
      android: AndroidInitializationSettings('@mipmap/ic_launcher'),
      iOS: DarwinInitializationSettings(
        requestAlertPermission: false,
        requestBadgePermission: false,
        requestSoundPermission: false,
      ),
      macOS: DarwinInitializationSettings(
        requestAlertPermission: false,
        requestBadgePermission: false,
        requestSoundPermission: false,
      ),
      linux: LinuxInitializationSettings(defaultActionName: 'Mở ChaiLish'),
    );
    await _guard(() => _client.initialize(settings));
    _initialized = true;
  }

  Future<bool> requestPermissions() async {
    await ensureInitialized();
    final granted = await _guard(_client.requestPermissions);
    return granted ?? true;
  }

  Future<void> scheduleDailyReminder({String? reminderTime}) async {
    await ensureInitialized();
    final nextTime = nextDailyReminderTime(_now(), reminderTime: reminderTime);
    final scheduledDate = tz.TZDateTime.from(nextTime, tz.local);
    await _guard(
      () => _client.zonedSchedule(
        id: kDailyReminderNotificationId,
        title: 'Đến giờ học tiếng Trung rồi!',
        body: 'Dành vài phút ôn từ vựng và luyện phát âm cùng ChaiLish nhé.',
        scheduledDate: scheduledDate,
        notificationDetails: _dailyReminderDetails,
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        matchDateTimeComponents: DateTimeComponents.time,
      ),
    );
  }

  Future<void> cancelDailyReminder() async {
    await ensureInitialized();
    await _guard(() => _client.cancel(id: kDailyReminderNotificationId));
  }

  Future<void> syncStreakWarning(
    List<LearningEvent> events, {
    required bool enabled,
  }) async {
    await ensureInitialized();
    final now = _now();
    if (!enabled || !shouldScheduleStreakWarning(events, now)) {
      await _guard(() => _client.cancel(id: kStreakWarningNotificationId));
      return;
    }

    final nextTime = nextStreakWarningTime(now);
    final scheduledDate = tz.TZDateTime.from(nextTime, tz.local);
    await _guard(
      () => _client.zonedSchedule(
        id: kStreakWarningNotificationId,
        title: 'Đừng để mất chuỗi ngày học!',
        body: 'Hôm nay bạn chưa học bài nào. Hoàn thành 1 bài ngắn để giữ Streak lúc 20:00 nhé!',
        scheduledDate: scheduledDate,
        notificationDetails: _streakWarningDetails,
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
      ),
    );
  }

  Future<void> cancelStreakWarning() async {
    await ensureInitialized();
    await _guard(() => _client.cancel(id: kStreakWarningNotificationId));
  }

  Future<void> syncAll({
    required bool dailyReminderEnabled,
    required bool streakWarningEnabled,
    String? reminderTime,
    required List<LearningEvent> events,
  }) async {
    if (dailyReminderEnabled) {
      await scheduleDailyReminder(reminderTime: reminderTime);
    } else {
      await cancelDailyReminder();
    }
    await syncStreakWarning(events, enabled: streakWarningEnabled);
  }
}

final notificationServiceProvider = Provider<NotificationService>(
  (ref) => NotificationService(),
);

class NotificationSettings {
  final bool dailyReminderEnabled;
  final bool streakWarningEnabled;
  final String reminderTime;

  const NotificationSettings({
    this.dailyReminderEnabled = false,
    this.streakWarningEnabled = false,
    this.reminderTime = kDefaultReminderTime,
  });

  NotificationSettings copyWith({
    bool? dailyReminderEnabled,
    bool? streakWarningEnabled,
    String? reminderTime,
  }) {
    return NotificationSettings(
      dailyReminderEnabled: dailyReminderEnabled ?? this.dailyReminderEnabled,
      streakWarningEnabled: streakWarningEnabled ?? this.streakWarningEnabled,
      reminderTime: reminderTime ?? this.reminderTime,
    );
  }
}

final notificationSettingsProvider =
    NotifierProvider<NotificationSettingsNotifier, NotificationSettings>(
  NotificationSettingsNotifier.new,
);

class NotificationSettingsNotifier extends Notifier<NotificationSettings> {
  int _generation = 0;

  @override
  NotificationSettings build() {
    final gen = ++_generation;
    unawaited(_load(gen));

    // Tự đồng bộ giờ nhắc từ hồ sơ tài khoản nếu có.
    ref.listen<AsyncValue<UserProfile?>>(currentUserProvider, (_, next) {
      final userReminder = next.asData?.value?.reminderTime;
      if (userReminder != null && userReminder != state.reminderTime) {
        state = state.copyWith(reminderTime: userReminder);
        if (state.dailyReminderEnabled) {
          unawaited(_syncService());
        }
      }
    });

    // Tự hủy/cập nhật cảnh báo Streak khi có sự kiện học mới trong ngày.
    ref.listen<AsyncValue<List<LearningEvent>>>(learningEventsProvider, (_, next) {
      if (!state.streakWarningEnabled) return;
      final events = next.asData?.value;
      if (events == null) return;
      unawaited(
        ref.read(notificationServiceProvider).syncStreakWarning(
              events,
              enabled: true,
            ),
      );
    });

    return const NotificationSettings();
  }

  Future<void> _load(int gen) async {
    try {
      final storage = ref.read(secureStorageProvider);
      final dailyRaw = await storage.readString(AppConstants.dailyReminderEnabledKey);
      final streakRaw = await storage.readString(AppConstants.streakWarningEnabledKey);
      final timeRaw = await storage.readString(AppConstants.reminderTimeKey);
      if (!ref.mounted || gen != _generation) return;

      final userReminder = ref.read(currentUserProvider).asData?.value?.reminderTime;
      final next = NotificationSettings(
        dailyReminderEnabled: dailyRaw == 'true',
        streakWarningEnabled: streakRaw == 'true',
        reminderTime: userReminder ?? timeRaw ?? kDefaultReminderTime,
      );
      state = next;
      if (next.dailyReminderEnabled || next.streakWarningEnabled) {
        await _syncService();
      }
    } catch (_) {
      // Bỏ qua khi chạy test không có plugin storage.
    }
  }

  Future<bool> setDailyReminderEnabled(bool enabled) async {
    _generation++;
    if (enabled) {
      final granted = await ref.read(notificationServiceProvider).requestPermissions();
      if (!granted) return false;
    }
    state = state.copyWith(dailyReminderEnabled: enabled);
    await _persist();
    await _syncService();
    return true;
  }

  Future<bool> setStreakWarningEnabled(bool enabled) async {
    _generation++;
    if (enabled) {
      final granted = await ref.read(notificationServiceProvider).requestPermissions();
      if (!granted) return false;
    }
    state = state.copyWith(streakWarningEnabled: enabled);
    await _persist();
    await _syncService();
    return true;
  }

  Future<void> setReminderTime(String hhmm) async {
    _generation++;
    state = state.copyWith(reminderTime: hhmm);
    await _persist();
    if (state.dailyReminderEnabled) {
      await _syncService();
    }
  }

  Future<void> _persist() async {
    try {
      final storage = ref.read(secureStorageProvider);
      await storage.writeString(
        AppConstants.dailyReminderEnabledKey,
        state.dailyReminderEnabled.toString(),
      );
      await storage.writeString(
        AppConstants.streakWarningEnabledKey,
        state.streakWarningEnabled.toString(),
      );
      await storage.writeString(
        AppConstants.reminderTimeKey,
        state.reminderTime,
      );
    } catch (_) {}
  }

  Future<void> _syncService() async {
    final events = ref.read(learningEventsProvider).asData?.value ?? const <LearningEvent>[];
    await ref.read(notificationServiceProvider).syncAll(
          dailyReminderEnabled: state.dailyReminderEnabled,
          streakWarningEnabled: state.streakWarningEnabled,
          reminderTime: state.reminderTime,
          events: events,
        );
  }
}

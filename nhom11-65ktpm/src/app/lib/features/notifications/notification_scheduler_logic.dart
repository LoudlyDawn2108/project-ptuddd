import '../../core/contracts/models/learning_event.dart';
import '../../core/contracts/progress_service.dart';

const String kDefaultReminderTime = '19:00';
const int kDefaultReminderHour = 19;
const int kDefaultReminderMinute = 0;
const int kStreakWarningHour = 20;
const int kStreakWarningMinute = 0;

/// Tách chuỗi `"HH:mm"` thành giờ và phút hợp lệ; trả về mặc định `19:00` nếu không hợp lệ.
({int hour, int minute}) parseReminderTime(
  String? reminderTime, {
  int defaultHour = kDefaultReminderHour,
  int defaultMinute = kDefaultReminderMinute,
}) {
  if (reminderTime == null) {
    return (hour: defaultHour, minute: defaultMinute);
  }
  final parts = reminderTime.trim().split(':');
  if (parts.length == 2) {
    final hour = int.tryParse(parts[0]);
    final minute = int.tryParse(parts[1]);
    if (hour != null &&
        minute != null &&
        hour >= 0 &&
        hour < 24 &&
        minute >= 0 &&
        minute < 60) {
      return (hour: hour, minute: minute);
    }
  }
  return (hour: defaultHour, minute: defaultMinute);
}

/// Kiểm tra trong ngày local của [date] đã có sự kiện học tập nào chưa.
bool hasLearningEventOnDate(Iterable<LearningEvent> events, DateTime date) {
  final target = ProgressSummary.dateOnly(date);
  for (final event in events) {
    if (ProgressSummary.dateOnly(event.occurredAt) == target) {
      return true;
    }
  }
  return false;
}

/// Trả về `true` nếu hôm nay (theo ngày local của [now]) người dùng chưa có sự kiện
/// học tập nào — tức cần bật/giữ cảnh báo sắp mất Streak lúc 20:00.
bool shouldScheduleStreakWarning(List<LearningEvent> events, DateTime now) {
  return !hasLearningEventOnDate(events, now);
}

/// Phiên bản kiểm tra dựa trên [ProgressSummary] đã tổng hợp sẵn.
bool shouldScheduleStreakWarningFromSummary(
  ProgressSummary summary,
  DateTime now,
) {
  final today = ProgressSummary.dateOnly(now);
  return !summary.minutesByDay.containsKey(today) &&
      !summary.xpByDay.containsKey(today);
}

/// Tính thời điểm kích hoạt tiếp theo cho thông báo nhắc học hằng ngày
/// theo [reminderTime] (định dạng `"HH:mm"`, mặc định `"19:00"`).
DateTime nextDailyReminderTime(DateTime now, {String? reminderTime}) {
  final localNow = now.toLocal();
  final parsed = parseReminderTime(reminderTime);
  final todayTarget = DateTime(
    localNow.year,
    localNow.month,
    localNow.day,
    parsed.hour,
    parsed.minute,
  );
  if (todayTarget.isAfter(localNow)) {
    return todayTarget;
  }
  return DateTime(
    localNow.year,
    localNow.month,
    localNow.day + 1,
    parsed.hour,
    parsed.minute,
  );
}

/// Tính thời điểm kích hoạt tiếp theo cho cảnh báo giữ Streak (mặc định `20:00`).
DateTime nextStreakWarningTime(
  DateTime now, {
  int hour = kStreakWarningHour,
  int minute = kStreakWarningMinute,
}) {
  final localNow = now.toLocal();
  final todayTarget = DateTime(
    localNow.year,
    localNow.month,
    localNow.day,
    hour,
    minute,
  );
  if (todayTarget.isAfter(localNow)) {
    return todayTarget;
  }
  return DateTime(
    localNow.year,
    localNow.month,
    localNow.day + 1,
    hour,
    minute,
  );
}

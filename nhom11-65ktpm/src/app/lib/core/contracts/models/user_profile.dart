/// Người dùng hiện tại, khớp `UserOut` của server (`GET /api/me`).
class UserProfile {
  final String id;
  final String email;
  final String fullName;
  final String? displayName;
  final String? avatarUrl;
  final String level;
  final int dailyGoalMinutes;
  final String? reminderTime;
  final int xpTotal;
  final bool placementDone;

  const UserProfile({
    required this.id,
    required this.email,
    required this.fullName,
    this.displayName,
    this.avatarUrl,
    this.level = 'beginner',
    this.dailyGoalMinutes = 15,
    this.reminderTime,
    this.xpTotal = 0,
    this.placementDone = false,
  });

  String get shownName => displayName?.isNotEmpty == true ? displayName! : fullName;

  Map<String, dynamic> toJson() => {
    'id': id,
    'email': email,
    'full_name': fullName,
    'display_name': displayName,
    'avatar_url': avatarUrl,
    'level': level,
    'daily_goal_minutes': dailyGoalMinutes,
    'reminder_time': reminderTime,
    'xp_total': xpTotal,
    'placement_done': placementDone,
  };

  factory UserProfile.fromJson(Map<String, dynamic> j) => UserProfile(
    id: j['id'] as String,
    email: j['email'] as String,
    fullName: j['full_name'] as String? ?? '',
    displayName: j['display_name'] as String?,
    avatarUrl: j['avatar_url'] as String?,
    level: j['level'] as String? ?? 'beginner',
    dailyGoalMinutes: j['daily_goal_minutes'] as int? ?? 15,
    reminderTime: j['reminder_time'] as String?,
    xpTotal: j['xp_total'] as int? ?? 0,
    placementDone: j['placement_done'] as bool? ?? false,
  );
}

/// Tên trình độ hiển thị cho người dùng (`beginner` → "Mới bắt đầu", `HSK1` → "HSK 1").
String levelLabel(String level) => switch (level) {
  'beginner' => 'Mới bắt đầu',
  'HSK1' => 'HSK 1',
  'HSK2' => 'HSK 2',
  _ => level,
};

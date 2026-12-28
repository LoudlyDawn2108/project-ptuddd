class AppConstants {
  static const String appName = 'ChaiLish';
  static const String appVersion = '1.0.0';

  // Base API configuration
  // Ghi đè khi chạy máy thật: flutter run --dart-define=API_BASE_URL=http://localhost:8000/api (kèm adb reverse tcp:8000 tcp:8000)
  static const String defaultBaseUrl =
      String.fromEnvironment('API_BASE_URL', defaultValue: 'http://10.0.2.2:8000/api'); // Android Emulator default
  static const String webBaseUrl = 'http://localhost:8000/api';

  // Storage keys
  static const String tokenKey = 'chailish_access_token';
  static const String refreshTokenKey = 'chailish_refresh_token';
  static const String userIdKey = 'chailish_user_id';
  static const String userEmailKey = 'chailish_user_email';
  static const String cachedProfileKey = 'cached_profile';
  static const String localDataOwnerKey = 'local_data_owner';
  static const String scoringModeKey = 'chailish_scoring_mode';
  static const String seenBadgesKey = 'chailish_seen_badges';
  static const String dailyReminderEnabledKey = 'chailish_daily_reminder_enabled';
  static const String streakWarningEnabledKey = 'chailish_streak_warning_enabled';
  static const String reminderTimeKey = 'chailish_reminder_time';

  // Route names
  static const String homeRoute = '/';
  static const String loginRoute = '/auth/login';
  static const String registerRoute = '/auth/register';
  static const String forgotPasswordRoute = '/auth/forgot-password';
  static const String profileRoute = '/profile';
  static const String settingsRoute = '/settings';
  static const String roadmapRoute = '/roadmap';
  static const String stageQuizRoute = '/stage-quiz/:nodeId';
  static const String placementTestRoute = '/placement-test';
  static const String lessonsRoute = '/lessons';
  static const String lessonDetailRoute = '/lessons/:id';
  static const String lessonWordRoute = '/lessons/:id/words/:code';
  static const String lessonPracticeRoute = '/lessons/:id/practice';
  static const String pronunciationRoute = '/pronunciation';
  static const String writingRoute = '/writing';
  static const String flashcardRoute = '/flashcard';
  static const String aiChatRoute = '/ai-chat';
  static const String aiChatHistoryRoute = '/ai-chat/history';
  static const String grammarReviewRoute = '/ai-chat/grammar-review';
  static const String statisticsRoute = '/statistics';
  static const String leaderboardRoute = '/leaderboard';
  static const String badgesRoute = '/badges';
  static const String devMenuRoute = '/dev';
}

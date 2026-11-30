import 'package:go_router/go_router.dart';
import '../constants/app_constants.dart';
import '../../features/home/presentation/home_screen.dart';
import '../../features/auth/presentation/screens/login_screen.dart';
import '../../features/roadmap/presentation/screens/roadmap_screen.dart';
import '../../features/placement/presentation/screens/placement_screen.dart';
import '../../features/lessons/presentation/screens/lesson_list_screen.dart';
import '../../features/lessons/presentation/screens/lesson_detail_screen.dart';
import '../../features/lessons/presentation/screens/lesson_practice_screen.dart';
import '../../features/lessons/presentation/screens/word_detail_screen.dart';
import '../../features/pronunciation/presentation/screens/pronunciation_screen.dart';
import '../../features/writing/presentation/screens/writing_screen.dart';
import '../../features/flashcard/presentation/screens/flashcard_screen.dart';
import '../../features/ai_chat/presentation/screens/ai_chat_screen.dart';
import '../../features/ai_chat/presentation/screens/ai_chat_summary_screen.dart';
import '../../features/statistics/presentation/screens/statistics_screen.dart';
import '../../features/badges/presentation/screens/badges_screen.dart';
import '../../features/dev/dev_menu_screen.dart';

final appRouter = GoRouter(
  initialLocation: AppConstants.homeRoute,
  routes: [
    GoRoute(
      path: AppConstants.homeRoute,
      builder: (context, state) => const HomeScreen(),
    ),
    GoRoute(
      path: AppConstants.loginRoute,
      builder: (context, state) => const LoginScreen(),
    ),
    GoRoute(
      path: AppConstants.roadmapRoute,
      builder: (context, state) => const RoadmapScreen(),
    ),
    GoRoute(
      path: AppConstants.placementTestRoute,
      builder: (context, state) => const PlacementTestScreen(),
    ),
    GoRoute(
      path: AppConstants.lessonsRoute,
      builder: (context, state) => const LessonListScreen(),
    ),
    GoRoute(
      path: AppConstants.lessonDetailRoute,
      builder: (context, state) => LessonDetailScreen(
        lessonId: int.tryParse(state.pathParameters['id'] ?? '') ?? -1,
      ),
    ),
    GoRoute(
      path: AppConstants.lessonWordRoute,
      builder: (context, state) => WordDetailScreen(
        lessonId: int.tryParse(state.pathParameters['id'] ?? '') ?? -1,
        wordCode: state.pathParameters['code'] ?? '',
      ),
    ),
    GoRoute(
      path: AppConstants.lessonPracticeRoute,
      builder: (context, state) => LessonPracticeScreen(
        lessonId: int.tryParse(state.pathParameters['id'] ?? '') ?? -1,
      ),
    ),
    GoRoute(
      path: AppConstants.pronunciationRoute,
      builder: (context, state) => PronunciationScreen(
        lessonId: state.uri.queryParameters['lessonId'],
        word: state.uri.queryParameters['word'],
      ),
    ),
    GoRoute(
      path: AppConstants.writingRoute,
      builder: (context, state) => WritingScreen(
        initialHanzi: state.uri.queryParameters['hanzi'],
      ),
    ),
    GoRoute(
      path: AppConstants.flashcardRoute,
      builder: (context, state) => const FlashcardScreen(),
    ),
    GoRoute(
      path: AppConstants.aiChatRoute,
      // /ai-chat?lessonId=1&title=Chào hỏi
      builder: (context, state) => AiChatScreen(
        lessonId: int.tryParse(state.uri.queryParameters['lessonId'] ?? '') ?? 1,
        lessonTitle: state.uri.queryParameters['title'],
      ),
    ),
    GoRoute(
      path: '${AppConstants.aiChatRoute}/summary/:id',
      builder: (context, state) => AiChatSummaryScreen(conversationId: state.pathParameters['id']!),
    ),
    GoRoute(
      path: AppConstants.statisticsRoute,
      builder: (context, state) => const StatisticsScreen(),
    ),
    GoRoute(
      path: AppConstants.badgesRoute,
      builder: (context, state) => const BadgesScreen(),
    ),
    GoRoute(
      path: AppConstants.devMenuRoute,
      builder: (context, state) => const DevMenuScreen(),
    ),
  ],
);

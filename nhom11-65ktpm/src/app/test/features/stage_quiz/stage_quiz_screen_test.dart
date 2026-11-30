import 'dart:convert';

import 'package:chailish/core/constants/app_constants.dart';
import 'package:chailish/core/contracts/contracts.dart';
import 'package:chailish/core/network/api_client.dart';
import 'package:chailish/core/storage/secure_storage_service.dart';
import 'package:chailish/core/theme/app_theme.dart';
import 'package:chailish/features/roadmap/presentation/roadmap_providers.dart';
import 'package:chailish/features/roadmap/presentation/screens/roadmap_screen.dart';
import 'package:chailish/features/stage_quiz/data/stage_quiz_repository.dart';
import 'package:chailish/features/stage_quiz/presentation/screens/stage_quiz_screen.dart';
import 'package:chailish/features/stage_quiz/presentation/stage_quiz_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

class _FakeTtsService implements TtsService {
  final List<({String text, bool slow})> calls = [];
  int stopCount = 0;

  @override
  Future<void> initialize() async {}

  @override
  Future<void> speak(String text, {bool slow = false}) async {
    calls.add((text: text, slow: slow));
  }

  @override
  Future<void> stop() async {
    stopCount++;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const sampleQuestions = [
    QuizQuestion(
      id: 'sq-1',
      type: QuizQuestionType.listenChoice,
      level: QuizLevel.hsk1,
      promptVi: 'Nghe câu sau và chọn nghĩa đúng:',
      ttsText: '你好',
      options: ['Xin chào', 'Tạm biệt', 'Cảm ơn', 'Xin lỗi'],
      correctIndex: 0,
      explanationVi: '你好 (nǐ hǎo) nghĩa là Xin chào.',
    ),
    QuizQuestion(
      id: 'sq-2',
      type: QuizQuestionType.hanziPinyin,
      level: QuizLevel.hsk1,
      promptVi: 'Chọn Pinyin đúng:',
      hanzi: '医院',
      options: ['yīyuàn', 'yīshēng', 'xuéxiào', 'shāngdiàn'],
      correctIndex: 0,
      explanationVi: '医院 đọc là yīyuàn.',
    ),
    QuizQuestion(
      id: 'sq-3',
      type: QuizQuestionType.readTf,
      level: QuizLevel.hsk1,
      promptVi: 'Câu sau nghĩa là "Tôi biết nói tiếng Trung" — Đúng hay Sai?',
      hanzi: '我会说汉语。',
      pinyin: 'Wǒ huì shuō Hànyǔ.',
      options: ['Đúng', 'Sai'],
      correctIndex: 0,
      explanationVi: 'Đúng. 会说汉语 nghĩa là biết nói tiếng Trung.',
    ),
    QuizQuestion(
      id: 'sq-4',
      type: QuizQuestionType.fillBlank,
      level: QuizLevel.hsk1,
      promptVi: 'Chọn từ thích hợp điền vào chỗ trống:',
      hanzi: '我在学校____汉语。',
      pinyin: 'Wǒ zài xuéxiào ____ Hànyǔ.',
      options: ['学习', '下雨', '便宜', '水果'],
      correctIndex: 0,
      explanationVi: '在学校学习汉语 là học tiếng Trung ở trường.',
    ),
  ];

  late _FakeTtsService fakeTts;
  late SecureStorageService storage;
  late LocalProgressService progressService;
  late AssetLessonRepository assetLessons;

  setUp(() {
    FlutterSecureStorage.setMockInitialValues({});
    fakeTts = _FakeTtsService();
    storage = SecureStorageService(const FlutterSecureStorage());
    assetLessons = AssetLessonRepository();
    final api = ApiClient(
      baseUrl: 'http://x/api',
      storage: storage,
      client: MockClient((_) async => throw StateError('offline')),
    );
    progressService = LocalProgressService(MemoryOutbox(api), api);
  });

  Widget buildTestApp({
    ThemeData? theme,
    List<QuizQuestion> questions = sampleQuestions,
    Duration duration = const Duration(minutes: 8),
    StageQuizRepository? repository,
    int nodeId = 42,
    String stageLevel = 'HSK1',
    String stageTitle = 'Kiểm tra cuối chặng HSK 1',
  }) {
    final router = GoRouter(
      initialLocation: '/stage-quiz/$nodeId?level=$stageLevel',
      routes: [
        GoRoute(
          path: AppConstants.stageQuizRoute,
          builder: (_, state) => StageQuizScreen(
            nodeId: int.tryParse(state.pathParameters['nodeId'] ?? '') ?? nodeId,
            stageLevel: state.uri.queryParameters['level'] ?? stageLevel,
            stageTitle: state.uri.queryParameters['title'] ?? stageTitle,
            duration: duration,
          ),
        ),
        GoRoute(
          path: AppConstants.roadmapRoute,
          builder: (_, _) => const Scaffold(
            body: Center(child: Text('ROADMAP_DESTINATION')),
          ),
        ),
      ],
    );

    return ProviderScope(
      overrides: [
        stageQuizQuestionsProvider.overrideWith((ref, level) async => questions),
        if (repository != null)
          stageQuizRepositoryProvider.overrideWithValue(repository),
        lessonRepositoryProvider.overrideWithValue(assetLessons),
        ttsServiceProvider.overrideWithValue(fakeTts),
        progressServiceProvider.overrideWithValue(progressService),
        secureStorageProvider.overrideWithValue(storage),
      ],
      child: MaterialApp.router(
        theme: theme ?? AppTheme.lightTheme,
        routerConfig: router,
      ),
    );
  }

  testWidgets(
    'làm đủ 4 dạng câu, đếm ngược, chấm điểm đạt 100%, hiện giải thích và ghi quiz_completed',
    (tester) async {
      await storage.saveToken('jwt-token');
      final capturedRequests = <http.Request>[];
      final api = ApiClient(
        baseUrl: 'http://x/api',
        storage: storage,
        client: MockClient((req) async {
          capturedRequests.add(req);
          return http.Response(
            jsonEncode({'status': 'ok', 'node_id': 42, 'score': 100.0}),
            200,
          );
        }),
      );
      final repo = StageQuizRepository(api, storage, assetLessons);

      await tester.pumpWidget(buildTestApp(repository: repo));
      await tester.pumpAndSettle();

      // Đồng hồ đếm ngược 08:00 -> 07:59
      expect(find.text('08:00'), findsOneWidget);
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('07:59'), findsOneWidget);

      // Câu 1: listen_choice + TTS
      expect(find.text('Câu 1 / 4'), findsOneWidget);
      await tester.tap(find.text('Nghe mẫu'));
      await tester.pump();
      expect(fakeTts.calls, [(text: '你好', slow: false)]);
      await tester.tap(find.text('Chậm'));
      await tester.pump();
      expect(fakeTts.calls.last, (text: '你好', slow: true));

      await tester.ensureVisible(find.text('A. Xin chào'));
      await tester.tap(find.text('A. Xin chào'));
      await tester.pump();
      await tester.ensureVisible(find.text('Câu tiếp theo'));
      await tester.tap(find.text('Câu tiếp theo'));
      await tester.pumpAndSettle();

      // Câu 2: hanzi_pinyin
      expect(find.text('Câu 2 / 4'), findsOneWidget);
      expect(find.text('医院'), findsOneWidget);
      await tester.ensureVisible(find.text('A. yīyuàn'));
      await tester.tap(find.text('A. yīyuàn'));
      await tester.pump();
      await tester.ensureVisible(find.text('Câu tiếp theo'));
      await tester.tap(find.text('Câu tiếp theo'));
      await tester.pumpAndSettle();

      // Câu 3: read_tf (thẻ Đúng / Sai)
      expect(find.text('Câu 3 / 4'), findsOneWidget);
      expect(find.text('我会说汉语。'), findsOneWidget);
      await tester.ensureVisible(find.text('Đúng'));
      await tester.tap(find.text('Đúng'));
      await tester.pump();
      await tester.ensureVisible(find.text('Câu tiếp theo'));
      await tester.tap(find.text('Câu tiếp theo'));
      await tester.pumpAndSettle();

      // Câu 4: fill_blank
      expect(find.text('Câu 4 / 4'), findsOneWidget);
      expect(find.text('我在学校____汉语。'), findsOneWidget);
      await tester.ensureVisible(find.text('A. 学习'));
      await tester.tap(find.text('A. 学习'));
      await tester.pump();
      await tester.ensureVisible(find.text('Nộp bài'));
      await tester.tap(find.text('Nộp bài'));
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
      await tester.pumpAndSettle();

      // Màn kết quả: Đạt >= 70%, điểm %, breakdown 4 dạng, giải thích đáp án
      expect(find.text('Đạt Bài Kiểm Tra Chặng!'), findsOneWidget);
      expect(find.text('100%'), findsOneWidget);
      expect(find.textContaining('+50 XP'), findsOneWidget);
      expect(find.text('Chi Tiết Theo Dạng Câu Hỏi'), findsOneWidget);
      expect(find.text('Bảng Chi Tiết Đáp Án & Giải Thích'), findsOneWidget);
      expect(find.text('你好 (nǐ hǎo) nghĩa là Xin chào.'), findsOneWidget);
      expect(find.text('在学校学习汉语 là học tiếng Trung ở trường.'), findsOneWidget);

      // Ghi sự kiện quiz_completed
      final recorded = progressService.events
          .where((e) => e.type == LearningEventType.quizCompleted)
          .toList();
      expect(recorded, hasLength(1));
      expect(recorded.single.refId, '42');
      expect(recorded.single.score, 100.0);
      expect(recorded.single.xp, 50);
      expect(recorded.single.data?['passed'], isTrue);

      // Gọi POST /api/path/nodes/42/complete khi đã đăng nhập
      expect(
        capturedRequests.any(
          (r) =>
              r.method == 'POST' &&
              r.url.path == '/api/path/nodes/42/complete' &&
              jsonDecode(r.body)['score'] == 100.0,
        ),
        isTrue,
      );

      // Điều hướng về lộ trình
      await tester.ensureVisible(find.text('Quay lại lộ trình'));
      await tester.tap(find.text('Quay lại lộ trình'));
      await tester.pumpAndSettle();
      expect(find.text('ROADMAP_DESTINATION'), findsOneWidget);
    },
  );

  testWidgets(
    'cảnh báo sắp hết giờ và tự động nộp bài khi đồng hồ về 00:00',
    (tester) async {
      await tester.pumpWidget(
        buildTestApp(duration: const Duration(seconds: 3)),
      );
      await tester.pumpAndSettle();

      expect(find.text('00:03'), findsOneWidget);

      // Sau 1 giây còn 2 giây -> hiện cảnh báo sắp hết giờ
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('00:02'), findsOneWidget);
      expect(find.byKey(const Key('stage-quiz-low-time-warning')), findsOneWidget);

      // Hết giờ -> tự nộp bài (0/4 -> Chưa đạt, 10 XP)
      await tester.pump(const Duration(seconds: 2));
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
      await tester.pumpAndSettle();

      expect(find.text('Chưa Đạt Bài Kiểm Tra'), findsOneWidget);
      expect(
        find.textContaining('Hết thời gian làm bài'),
        findsOneWidget,
      );
      expect(find.textContaining('+10 XP'), findsOneWidget);

      final recorded = progressService.events
          .where((e) => e.type == LearningEventType.quizCompleted)
          .toList();
      expect(recorded, hasLength(1));
      expect(recorded.single.score, 0.0);
      expect(recorded.single.xp, 10);
      expect(recorded.single.data?['passed'], isFalse);
      expect(recorded.single.data?['timed_out'], isTrue);
    },
  );

  testWidgets(
    'StageQuizRepository sinh đề fallback từ AssetLessonRepository khi thiếu file chặng',
    (tester) async {
      final api = ApiClient(
        baseUrl: 'http://x/api',
        storage: storage,
        client: MockClient((_) async => throw StateError('offline')),
      );
      final repo = StageQuizRepository(api, storage, assetLessons);

      // PINYIN không có file stage-pinyin.json -> sinh fallback từ LessonRepository
      final fallback = await repo.loadQuestions('PINYIN');
      expect(fallback.length, greaterThanOrEqualTo(4));
      expect(fallback.every((q) => q.options.length >= 2), isTrue);

      // Chưa đăng nhập -> submitStageCompletion trả false mà không ném lỗi
      final synced = await repo.submitStageCompletion(nodeId: 42, score: 85.0);
      expect(synced, isFalse);

      // HSK1 đọc được đúng file JSON 12 câu
      final hsk1 = await repo.loadQuestions('HSK1');
      expect(hsk1, hasLength(12));
    },
  );

  testWidgets('hiển thị bình thường ở chế độ tối (dark mode)', (tester) async {
    await tester.pumpWidget(buildTestApp(theme: AppTheme.darkTheme));
    await tester.pumpAndSettle();

    expect(find.text('Kiểm tra cuối chặng HSK 1'), findsOneWidget);
    expect(find.text('Câu 1 / 4'), findsOneWidget);
  });

  testWidgets(
    'RoadmapScreen điều hướng sang /stage-quiz/:nodeId khi bấm node Kiểm tra cuối chặng',
    (tester) async {
      const pathMap = PathMap(
        stages: [
          PathStage(
            id: 1,
            title: 'Chặng 1 · HSK 1',
            order: 1,
            level: 'HSK1',
            nodes: [
              PathNode(
                id: 99,
                title: 'Kiểm tra cuối chặng HSK 1',
                order: 16,
                lessonId: null,
                status: NodeStatus.available,
              ),
            ],
          ),
        ],
        nextNodeId: 99,
        totalNodes: 1,
        completedNodes: 0,
      );

      String? navigatedUri;
      final router = GoRouter(
        initialLocation: AppConstants.roadmapRoute,
        routes: [
          GoRoute(
            path: AppConstants.roadmapRoute,
            builder: (_, _) => const RoadmapScreen(),
          ),
          GoRoute(
            path: AppConstants.stageQuizRoute,
            builder: (_, state) {
              navigatedUri = state.uri.toString();
              return const Scaffold(
                body: Center(child: Text('STAGE_QUIZ_DESTINATION')),
              );
            },
          ),
        ],
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            roadmapProvider.overrideWith((_) async => pathMap),
          ],
          child: MaterialApp.router(
            theme: AppTheme.lightTheme,
            routerConfig: router,
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      await tester.tap(find.byIcon(Icons.play_arrow_rounded));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.text('STAGE_QUIZ_DESTINATION'), findsOneWidget);
      expect(
        navigatedUri,
        '/stage-quiz/99?level=HSK1&title=Ki%E1%BB%83m%20tra%20cu%E1%BB%91i%20ch%E1%BA%B7ng%20HSK%201',
      );
    },
  );
}

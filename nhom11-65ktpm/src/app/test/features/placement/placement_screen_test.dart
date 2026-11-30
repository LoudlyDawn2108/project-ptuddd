import 'package:chailish/core/constants/app_constants.dart';
import 'package:chailish/core/contracts/contracts.dart';
import 'package:chailish/core/network/api_client.dart';
import 'package:chailish/core/storage/secure_storage_service.dart';
import 'package:chailish/core/theme/app_theme.dart';
import 'package:chailish/features/placement/presentation/placement_providers.dart';
import 'package:chailish/features/placement/presentation/screens/placement_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:http/testing.dart';
import 'package:chailish/features/placement/data/placement_repository.dart';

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

class _FakePlacementRepository extends PlacementRepository {
  _FakePlacementRepository(super.api, super.storage);

  @override
  Future<PlacementSubmitResponse?> submitResult({
    required Map<String, int> answers,
    required int durationSec,
    required String eventId,
  }) async {
    return const PlacementSubmitResponse(
      assignedLevel: 'HSK2',
      score: 100,
      unlockedCount: 1,
      placementDone: true,
    );
  }

  @override
  Future<List<QuizQuestion>> loadQuestions() async {
    return [];
  }
}
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const sampleQuestions = [
    QuizQuestion(
      id: 'q1',
      type: QuizQuestionType.listenChoice,
      level: QuizLevel.pinyin,
      promptVi: 'Nghe và chọn phiên âm đúng:',
      ttsText: '妈',
      options: ['mā', 'má', 'mǎ', 'mà'],
      correctIndex: 0,
      explanationVi: 'mā là thanh 1.',
    ),
    QuizQuestion(
      id: 'q2',
      type: QuizQuestionType.hanziPinyin,
      level: QuizLevel.hsk1,
      promptVi: 'Chọn Pinyin của từ sau:',
      hanzi: '谢谢',
      options: ['xièxie', 'zàijiàn', 'nǐ hǎo', 'lǎoshī'],
      correctIndex: 0,
      explanationVi: '谢谢 đọc là xièxie.',
    ),
    QuizQuestion(
      id: 'q3',
      type: QuizQuestionType.readTf,
      level: QuizLevel.hsk2,
      promptVi: 'Câu sau có nghĩa là Đúng hay Sai?',
      hanzi: '因为明天考试，所以我今晚要复习。',
      pinyin: 'Yīnwèi míngtiān kǎoshì, suǒyǐ wǒ jīnwǎn yào fùxí.',
      options: ['Đúng', 'Sai'],
      correctIndex: 0,
      explanationVi: 'Đúng, nghĩa là vì mai thi nên tối nay phải ôn tập.',
    ),
  ];

  late _FakeTtsService fakeTts;
  late LocalProgressService progressService;

  setUp(() {
    FlutterSecureStorage.setMockInitialValues({});
    fakeTts = _FakeTtsService();
    final storage = SecureStorageService(const FlutterSecureStorage());
    final api = ApiClient(
      baseUrl: 'http://x/api',
      storage: storage,
      client: MockClient((_) async => throw StateError('offline')),
    );
    progressService = LocalProgressService(MemoryOutbox(api), api);
  });

  Widget buildTestApp({ThemeData? theme}) {
    final router = GoRouter(
      initialLocation: AppConstants.placementTestRoute,
      routes: [
        GoRoute(
          path: AppConstants.placementTestRoute,
          builder: (_, _) => const PlacementTestScreen(),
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
        placementQuestionsProvider.overrideWith((_) async => sampleQuestions),
        placementRepositoryProvider.overrideWithValue(
  _FakePlacementRepository(
    ApiClient(
      baseUrl: 'http://x/api',
      storage: SecureStorageService(const FlutterSecureStorage()),
    ),
    SecureStorageService(const FlutterSecureStorage()),
  ),
),
        ttsServiceProvider.overrideWithValue(fakeTts),
        progressServiceProvider.overrideWithValue(progressService),
        secureStorageProvider.overrideWithValue(
          SecureStorageService(const FlutterSecureStorage()),
        ),
      ],
      child: MaterialApp.router(
        theme: theme ?? AppTheme.lightTheme,
        routerConfig: router,
      ),
    );
  }

  testWidgets(
    'hiển thị câu hỏi nghe với TTS, chấm đáp án, ghi sự kiện và điều hướng /roadmap',
    (tester) async {
      await tester.pumpWidget(buildTestApp());
      await tester.pumpAndSettle();

      expect(find.text('Kiểm Tra Đầu Vào'), findsOneWidget);
      expect(find.text('Câu 1 / 3'), findsOneWidget);
      expect(find.text('Nghe mẫu'), findsOneWidget);

      await tester.tap(find.text('Nghe mẫu'));
      await tester.pump();
      expect(fakeTts.calls, [(text: '妈', slow: false)]);

      await tester.tap(find.text('Chậm'));
      await tester.pump();
      expect(fakeTts.calls.last, (text: '妈', slow: true));

      // Chọn đáp án đúng cho câu 1
      await tester.ensureVisible(find.text('mā'));
      await tester.tap(find.text('mā'));
      await tester.pumpAndSettle();
      expect(find.text('Chính xác!'), findsOneWidget);
      expect(find.text('mā là thanh 1.'), findsOneWidget);

      await tester.ensureVisible(find.text('Câu tiếp theo'));
      await tester.tap(find.text('Câu tiếp theo'));
      await tester.pumpAndSettle();

      // Câu 2
      expect(find.text('Câu 2 / 3'), findsOneWidget);
      expect(find.text('谢谢'), findsOneWidget);
      await tester.ensureVisible(find.text('xièxie'));
      await tester.tap(find.text('xièxie'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Câu tiếp theo'));
      await tester.tap(find.text('Câu tiếp theo'));
      await tester.pumpAndSettle();

      // Câu 3
      expect(find.text('Câu 3 / 3'), findsOneWidget);
      await tester.ensureVisible(find.text('Đúng'));
      await tester.tap(find.text('Đúng'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Xem kết quả'));
      await tester.tap(find.text('Xem kết quả'));
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
      await tester.pumpAndSettle();

      // Màn kết quả tổng kết
      expect(find.text('Kết Quả Kiểm Tra Đầu Vào'), findsOneWidget);
      expect(find.textContaining('Trình độ: HSK2'), findsOneWidget);
      expect(find.textContaining('3/3 câu đúng'), findsOneWidget);

      final recorded = progressService.events
          .where((e) => e.type == LearningEventType.placementCompleted)
          .toList();
      expect(recorded, hasLength(1));
      expect(recorded.single.score, 100.0);
      expect(recorded.single.data?['level'], 'HSK2');

      // Bấm "Bắt đầu học ngay" -> điều hướng tới /roadmap
      await tester.ensureVisible(find.text('Bắt đầu học ngay'));
      await tester.tap(find.text('Bắt đầu học ngay'));
      await tester.pumpAndSettle();
      expect(find.text('ROADMAP_DESTINATION'), findsOneWidget);
    },
  );

  testWidgets('hiển thị bình thường ở chế độ tối (dark mode)', (tester) async {
    await tester.pumpWidget(buildTestApp(theme: AppTheme.darkTheme));
    await tester.pumpAndSettle();

    expect(find.text('Kiểm Tra Đầu Vào'), findsOneWidget);
    expect(find.text('Câu 1 / 3'), findsOneWidget);
  });
}

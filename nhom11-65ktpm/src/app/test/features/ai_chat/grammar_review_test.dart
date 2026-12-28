import 'package:chailish/core/contracts/contracts.dart';
import 'package:chailish/features/ai_chat/data/ai_chat_repository.dart';
import 'package:chailish/features/ai_chat/data/models/ai_chat_models.dart';
import 'package:chailish/features/ai_chat/presentation/screens/ai_chat_summary_screen.dart';
import 'package:chailish/features/ai_chat/presentation/screens/grammar_review_screen.dart';
import 'package:chailish/features/ai_chat/presentation/widgets/grammar_review_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import 'fakes.dart';

const _user = UserProfile(id: 'u', email: 'a@x.vn', fullName: 'An');

void main() {
  late FakeAiChatRepository repo;
  late List<String> opened;

  setUp(() {
    repo = FakeAiChatRepository();
    opened = [];
  });

  Future<void> pump(WidgetTester tester, Widget home, {UserProfile? user = _user}) async {
    GoRoute stub(String path) => GoRoute(
          path: path,
          builder: (_, state) {
            opened.add(state.uri.toString());
            return const Scaffold(body: Text('ĐÃ MỞ'));
          },
        );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          aiChatRepositoryProvider.overrideWithValue(repo),
          currentUserProvider.overrideWith((ref) async => user),
        ],
        child: MaterialApp.router(
          routerConfig: GoRouter(
            routes: [
              GoRoute(path: '/', builder: (_, _) => home),
              stub('/ai-chat'),
              stub('/ai-chat/grammar-review'),
              stub('/lessons/:id'),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('thẻ gợi ý ẩn khi không có gì để ôn hoặc chưa đăng nhập', (tester) async {
    await pump(tester, const Scaffold(body: GrammarReviewCard()));
    expect(find.byKey(const Key('grammar-review-card')), findsNothing);

    repo.reviewItems = [reviewItem()];
    await tester.pumpWidget(const SizedBox());
    await pump(tester, const Scaffold(body: GrammarReviewCard()), user: null);
    expect(find.byKey(const Key('grammar-review-card')), findsNothing);
  });

  testWidgets('thẻ gợi ý nêu điểm hay sai và mở màn ôn', (tester) async {
    repo.reviewItems = [
      reviewItem(),
      reviewItem(key: 'type:measure_word', kind: 'error_type', title: 'Sai / thiếu lượng từ'),
      reviewItem(key: 'gp-x', title: 'X'),
    ];
    await pump(tester, const Scaffold(body: GrammarReviewCard()));
    expect(find.text('A 是 B · Sai / thiếu lượng từ và 1 điểm khác'), findsOneWidget);
    await tester.tap(find.byKey(const Key('grammar-review-card')));
    await tester.pumpAndSettle();
    expect(opened.single, '/ai-chat/grammar-review');
  });

  testWidgets('màn ôn nhắc lại câu sai và mở phiên AI ôn riêng điểm đó', (tester) async {
    repo.reviewItems = [reviewItem()];
    await pump(tester, const GrammarReviewScreen());
    expect(find.text('Sai 3 lần'), findsOneWidget);
    expect(find.text('我学生。'), findsOneWidget);
    expect(find.text('我是学生。'), findsOneWidget);

    await tester.tap(find.byKey(const Key('practice-gp-shi')));
    await tester.pumpAndSettle();
    final uri = Uri.parse(opened.single);
    expect(uri.path, '/ai-chat');
    expect(uri.queryParameters, {'lessonId': '1', 'title': 'Chào hỏi', 'focus': 'gp-shi'});
  });

  testWidgets('lỗi không gắn điểm ngữ pháp thì ôn cả bài', (tester) async {
    repo.reviewItems = [reviewItem(key: 'type:word_order', kind: 'error_type', title: 'Sai trật tự từ')];
    await pump(tester, const GrammarReviewScreen());
    await tester.tap(find.text('Ôn bài này cùng AI'));
    await tester.pumpAndSettle();
    expect(Uri.parse(opened.single).queryParameters.containsKey('focus'), isFalse);
  });

  testWidgets('chưa sai điểm nào thì có lời giải thích', (tester) async {
    await pump(tester, const GrammarReviewScreen());
    expect(find.textContaining('Chưa có điểm ngữ pháp nào cần ôn'), findsOneWidget);
  });

  testWidgets('tổng kết hiện điểm phát âm, âm cần luyện và lối sang màn ôn', (tester) async {
    repo.reviewItems = [reviewItem()];
    final json = {
      'id': 'c1',
      'lesson_id': 1,
      'status': 'completed',
      'turn_count': 1,
      'summary': {
        'overall_score': 70.0,
        'turns': 1,
        'correct_sentences': 0,
        'error_counts': {'Dùng sai động từ': 1},
        'top_errors': <Map<String, dynamic>>[],
        'grammar_points_to_review': ['A 是 B'],
        'comment_vi': 'Tốt.',
        'pronunciation_score': 82.0,
        'spoken_turns': 1,
        'weak_syllables': ['生'],
      },
      'messages': <Map<String, dynamic>>[],
    };
    repo.finishResult = AiConversation.fromJson(json);
    await pump(tester, const AiChatSummaryScreen(conversationId: 'c1'));
    expect(find.byKey(const Key('summary-pronunciation')), findsOneWidget);
    expect(find.text('Trung bình 1 câu nói được chấm'), findsOneWidget);
    expect(find.textContaining('生', findRichText: true), findsOneWidget);
    await tester.scrollUntilVisible(
      find.byKey(const Key('grammar-review-card')),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Ngữ pháp hay sai cần ôn'), findsOneWidget);
  });
}

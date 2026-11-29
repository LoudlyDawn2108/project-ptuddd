import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:chailish/core/contracts/srs_service.dart';
import 'package:chailish/main.dart';

void main() {
  testWidgets('ChaiLishApp renders HomeScreen with title', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(const ProviderScope(child: ChaiLishApp()));
    await tester.pumpAndSettle();
    expect(find.text('学中文 · Học tiếng Trung mỗi ngày'), findsOneWidget);
    expect(find.text('Tính Năng Cốt Lõi'), findsOneWidget);
    expect(find.text('Trợ Lý AI Ôn Bài'), findsOneWidget);
    expect(find.text('Danh Sách Bài Học'), findsOneWidget);
  });

  testWidgets('Home shows a fixed SRS error message', (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          srsDueCountProvider.overrideWith(
            (ref) => Stream<int>.error(StateError('internal diagnostic')),
          ),
        ],
        child: const ChaiLishApp(),
      ),
    );
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Flashcard SM-2'));
    await tester.pumpAndSettle();

    expect(find.text('Không tải được số thẻ ôn tập'), findsOneWidget);
    expect(find.textContaining('internal diagnostic'), findsNothing);
  });
}

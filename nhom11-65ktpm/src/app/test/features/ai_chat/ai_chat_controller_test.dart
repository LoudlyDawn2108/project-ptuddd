import 'package:chailish/core/network/api_client.dart';
import 'package:chailish/features/ai_chat/application/ai_chat_controller.dart';
import 'package:chailish/features/ai_chat/data/ai_chat_repository.dart';
import 'package:chailish/features/ai_chat/data/models/ai_chat_models.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fakes.dart';

void main() {
  late FakeAiChatRepository repo;
  late ProviderContainer container;

  setUp(() {
    repo = FakeAiChatRepository();
    container = ProviderContainer(overrides: [aiChatRepositoryProvider.overrideWithValue(repo)]);
    // Giữ provider autoDispose sống trong suốt test.
    container.listen(aiChatControllerProvider, (_, _) {});
  });

  tearDown(() => container.dispose());

  AiChatController controller() => container.read(aiChatControllerProvider.notifier);
  AiChatState state() => container.read(aiChatControllerProvider);

  test('start loads the AI opening message', () async {
    await controller().start(1);
    expect(state().phase, ChatPhase.ready);
    expect(state().conversationId, 'c1');
    expect(state().bubbles.single.text, '你好！你是学生吗？');
    expect(state().suggestions.single.hanzi, '我是学生。');
  });

  test('start failure exposes server message', () async {
    repo.startError = ApiException(429, 'Bạn đã dùng hết lượt hôm nay');
    await controller().start(1);
    expect(state().phase, ChatPhase.startFailed);
    expect(state().errorMessage, 'Bạn đã dùng hết lượt hôm nay');
  });

  test('send streams reply, attaches grammar and updates turn count', () async {
    await controller().start(1);
    final sending = controller().send(' 我学生。 ', inputMethod: 'voice');

    expect(state().phase, ChatPhase.thinking);
    expect(state().bubbles.length, 3);
    expect(state().bubbles[1].text, '我学生。');
    expect(state().suggestions, isEmpty); // ẩn gợi ý khi AI đang trả lời
    expect(repo.sent.single, (content: '我学生。', inputMethod: 'voice'));

    repo.current!.add(const UserMessageSaved('u1'));
    repo.current!.add(const ReplyDelta('你叫'));
    await Future<void>.delayed(Duration.zero);
    expect(state().phase, ChatPhase.streaming);
    expect(state().bubbles.last.text, '你叫');
    expect(state().bubbles.last.isStreaming, isTrue);

    await repo.completeTurn(correct: false);
    await sending;

    final s = state();
    expect(s.phase, ChatPhase.ready);
    expect(s.turnCount, 1);
    expect(s.bubbles[1].id, 'u1');
    expect(s.bubbles[1].grammarStatus, GrammarStatus.done);
    expect(s.bubbles[1].grammar!.score, 70);
    expect(s.bubbles.last.id, 'a2');
    expect(s.bubbles.last.isStreaming, isFalse);
    expect(s.bubbles.last.pinyin, isNotEmpty);
  });

  test('stream error removes pending bubbles and returns the input', () async {
    await controller().start(1);
    final sending = controller().send('我是学生。');
    repo.current!.add(const UserMessageSaved('u1'));
    repo.current!.add(const StreamFailed('AI đang quá tải'));
    await repo.current!.close();
    await sending;

    expect(state().phase, ChatPhase.ready);
    expect(state().bubbles.length, 1);
    expect(state().errorMessage, 'AI đang quá tải');
    expect(state().failedInput, '我是学生。');
  });

  test('connection closed before done is treated as failure', () async {
    await controller().start(1);
    final sending = controller().send('我是学生。');
    repo.current!.add(const ReplyDelta('你'));
    await repo.current!.close();
    await sending;
    expect(state().bubbles.length, 1);
    expect(state().errorMessage, contains('Mất kết nối'));
  });

  test('should_finish moves to finished phase and blocks sending', () async {
    await controller().start(1);
    final sending = controller().send('我是学生。');
    await repo.completeTurn(turnCount: 8, shouldFinish: true);
    await sending;
    expect(state().phase, ChatPhase.finished);
    expect(state().canSend, isFalse);

    await controller().send('再见');
    expect(repo.sent.length, 1);
  });

  test('toggleTranslation flips per bubble', () async {
    await controller().start(1);
    controller().toggleTranslation('a1');
    expect(state().revealedTranslations, {'a1'});
    controller().toggleTranslation('a1');
    expect(state().revealedTranslations, isEmpty);
  });

  group('phân tích ngữ pháp tới sau câu trả lời của AI', () {
    test('trả lời tiếp được ngay, kết quả tới sau vẫn gắn đúng câu', () async {
      await controller().start(1);
      final first = controller().send('我学生。');
      final firstStream = await repo.replyWithoutGrammar();

      expect(state().canSend, isTrue);
      expect(state().bubbles[1].grammarStatus, GrammarStatus.pending);
      expect(controller().pendingAnalysis, isNotNull);

      final second = controller().send('我叫小明。');
      expect(repo.sent, hasLength(2));
      final secondStream = await repo.replyWithoutGrammar(userId: 'u2', replyId: 'a3');

      firstStream.add(GrammarReceived(GrammarFeedback.fromJson(grammarJson(correct: false))));
      await firstStream.close();
      await first;
      final byId = {for (final b in state().bubbles) b.id: b};
      expect(byId['u1']!.grammar!.score, 70);
      expect(byId['u2']!.grammarStatus, GrammarStatus.pending);

      await secondStream.close();
      await second;
      expect(state().bubbles.firstWhere((b) => b.id == 'u2').grammarStatus, GrammarStatus.failed);
      expect(controller().pendingAnalysis, isNull);
    });

    test('mất mạng khi chờ phân tích không xoá lượt đã xong', () async {
      await controller().start(1);
      final sending = controller().send('我是学生。');
      final stream = await repo.replyWithoutGrammar();
      stream.addError(NetworkException('mất mạng'));
      await sending;

      expect(state().phase, ChatPhase.ready);
      expect(state().errorMessage, isNull);
      expect(state().bubbles, hasLength(3));
      expect(state().bubbles[1].grammarStatus, GrammarStatus.failed);
    });
  });

  test('chưa đăng nhập thì báo cần đăng nhập, không phải lỗi chung', () async {
    repo.startError = UnauthorizedException('Phiên đăng nhập đã hết hạn.');
    await controller().start(1);
    expect(state().phase, ChatPhase.startFailed);
    expect(state().needsLogin, isTrue);

    repo.startError = null;
    await controller().retryStart();
    expect(state().phase, ChatPhase.ready);
    expect(state().needsLogin, isFalse);
  });

  test('mở tiếp phiên đang dở mà không tạo phiên mới', () async {
    repo.startError = StateError('không được tạo phiên mới');
    await controller().resume('c1', lessonId: 1);
    expect(repo.resumed, ['c1']);
    expect(state().phase, ChatPhase.ready);
    expect(state().bubbles, isNotEmpty);
  });
}

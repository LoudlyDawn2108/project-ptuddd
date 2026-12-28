import 'package:chailish/core/contracts/contracts.dart';
import 'package:chailish/core/network/api_client.dart';
import 'package:chailish/features/ai_chat/data/ai_chat_repository.dart';
import 'package:chailish/features/ai_chat/data/chat_voice_services.dart';
import 'package:chailish/features/ai_chat/data/models/ai_chat_models.dart';
import 'package:chailish/features/ai_chat/presentation/screens/ai_chat_history_screen.dart';
import 'package:chailish/features/ai_chat/presentation/screens/ai_chat_screen.dart';
import 'package:chailish/features/pronunciation/engine/cedict_pinyin_service.dart';
import 'package:chailish/features/pronunciation/engine/offline_pronunciation_engine.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fakes.dart';

class _FakeLessons extends LessonRepository {
  @override
  Future<List<Lesson>> lessons() async => const [
    Lesson(
      id: 1,
      code: 'hsk1-greetings-01',
      level: 'HSK1',
      order: 1,
      title: 'Chào hỏi cơ bản',
      words: [],
      aiScenario: AiScenario(
        aiRole: 'bạn cùng lớp',
        learnerRole: 'sinh viên mới',
        situation: 'Hai người gặp nhau ở cổng trường.',
      ),
    ),
  ];

  @override
  Future<Lesson?> lessonById(int id) async => (await lessons()).where((l) => l.id == id).firstOrNull;
}

void main() {
  late FakeAiChatRepository repo;
  late FakeTts tts;
  late FakeSpeechInput speech;
  late CountingRecorder recorder;
  final pinyin = CedictPinyinService(_FakeLessons());
  var recordsVoice = false;

  // Nạp từ điển trước: đọc asset cần thời gian thật, không chạy trong đồng hồ giả của testWidgets.
  setUpAll(() => pinyin.toPinyin('我'));

  setUp(() {
    repo = FakeAiChatRepository();
    tts = FakeTts();
    speech = FakeSpeechInput();
    recorder = CountingRecorder();
    recordsVoice = false;
  });

  Future<void> pumpScreen(WidgetTester tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          aiChatRepositoryProvider.overrideWithValue(repo),
          chatTtsProvider.overrideWithValue(tts),
          chatSpeechInputProvider.overrideWithValue(speech),
          chatRecordsVoiceProvider.overrideWithValue(recordsVoice),
          voiceRecorderProvider.overrideWithValue(recorder),
          progressServiceProvider.overrideWithValue(FakeProgressService()),
          pinyinServiceProvider.overrideWithValue(pinyin),
          pronunciationScorerProvider.overrideWithValue(OfflinePronunciationEngine()),
          lessonRepositoryProvider.overrideWithValue(_FakeLessons()),
        ],
        child: const MaterialApp(home: AiChatScreen(lessonId: 1, lessonTitle: 'Chào hỏi')),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('shows AI opening with pinyin, toggles translation and plays TTS', (tester) async {
    await pumpScreen(tester);

    expect(find.text('你好！你是学生吗？'), findsOneWidget);
    expect(find.text('nǐ hǎo! nǐ shì xuésheng ma?'), findsOneWidget);
    expect(find.text('Lượt 0/8'), findsOneWidget);
    expect(find.textContaining('chưa hoàn toàn chính xác'), findsOneWidget);

    // Nghĩa tiếng Việt ẩn mặc định, bấm nút để hiện.
    expect(find.byKey(const Key('ai-translation-a1')), findsNothing);
    await tester.tap(find.byKey(const Key('translate-a1')));
    await tester.pump();
    expect(find.text('Xin chào! Bạn là học sinh à?'), findsOneWidget);

    await tester.tap(find.byKey(const Key('speak-a1')));
    expect(tts.spoken.single, ('你好！你是学生吗？', false));
  });

  testWidgets('suggested reply fills input and sending shows thinking then reply', (tester) async {
    await pumpScreen(tester);

    await tester.tap(find.byKey(const Key('suggestion-0')));
    await tester.pump();
    expect(find.widgetWithText(TextField, '我是学生。'), findsOneWidget);

    await tester.tap(find.byKey(const Key('send-button')));
    await tester.pump();
    expect(repo.sent.single.content, '我是学生。');
    // Danh sách tự cuộn xuống câu mới nhất.
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byKey(const Key('ai-typing')), findsOneWidget);
    expect(find.text('Đang phân tích ngữ pháp...'), findsOneWidget);

    await repo.completeTurn(correct: false);
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('ai-typing')), findsNothing);
    expect(find.text('你叫什么名字？'), findsOneWidget);
    expect(find.text('1 lỗi · 70 điểm'), findsOneWidget);
    expect(find.text('Lượt 1/8'), findsOneWidget);
  });

  testWidgets('voice input fills the box and is sent as voice', (tester) async {
    await pumpScreen(tester);

    await tester.tap(find.byKey(const Key('mic-button')));
    await tester.pump();
    speech.say('我叫小明');
    await tester.pump();
    expect(find.widgetWithText(TextField, '我叫小明'), findsOneWidget);

    await tester.tap(find.byKey(const Key('send-button')));
    await tester.pump();
    expect(repo.sent.single.inputMethod, 'voice');
    await repo.completeTurn();
    await tester.pumpAndSettle();
  });

  testWidgets('error restores input and shows snackbar', (tester) async {
    await pumpScreen(tester);
    await tester.enterText(find.byKey(const Key('chat-input')), '我是学生。');
    await tester.pump();
    await tester.tap(find.byKey(const Key('send-button')));
    await tester.pump();

    repo.current!.add(const StreamFailed('AI đang quá tải'));
    await repo.current!.close();
    await tester.pumpAndSettle();

    expect(find.text('AI đang quá tải'), findsOneWidget);
    expect(find.widgetWithText(TextField, '我是学生。'), findsOneWidget);
  });

  testWidgets('finished conversation hides input', (tester) async {
    await pumpScreen(tester);
    await tester.enterText(find.byKey(const Key('chat-input')), '再见');
    await tester.pump();
    await tester.tap(find.byKey(const Key('send-button')));
    await tester.pump();
    await repo.completeTurn(turnCount: 8, shouldFinish: true);
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('chat-finished')), findsOneWidget);
    expect(find.byKey(const Key('chat-input')), findsNothing);
  });

  testWidgets('start failure shows retry', (tester) async {
    repo.startError = Exception('offline');
    await pumpScreen(tester);
    expect(find.byKey(const Key('chat-start-failed')), findsOneWidget);

    repo.startError = null;
    await tester.tap(find.text('Thử lại'));
    await tester.pumpAndSettle();
    expect(find.text('你好！你是学生吗？'), findsOneWidget);
  });

  testWidgets('hiện tình huống và vai của người học', (tester) async {
    await pumpScreen(tester);
    expect(find.byKey(const Key('chat-scenario')), findsOneWidget);
    expect(find.text('Hai người gặp nhau ở cổng trường.'), findsOneWidget);
    expect(find.textContaining('sinh viên mới', findRichText: true), findsOneWidget);
  });

  testWidgets('micro lỗi thì thoát trạng thái đang nghe và báo cho người học', (tester) async {
    await pumpScreen(tester);
    await tester.tap(find.byKey(const Key('mic-button')));
    await tester.pump();
    expect(find.text('Đang nghe... hãy nói tiếng Trung'), findsOneWidget);

    speech.failWith(kMissingChineseSpeechPack);
    await tester.pump();
    expect(find.text('Đang nghe... hãy nói tiếng Trung'), findsNothing);
    expect(find.text(kMissingChineseSpeechPack), findsOneWidget);
  });

  testWidgets('khách chưa đăng nhập thấy nút Đăng nhập', (tester) async {
    repo.startError = UnauthorizedException('Phiên đăng nhập đã hết hạn.');
    await pumpScreen(tester);
    expect(find.text('Đăng nhập'), findsOneWidget);
    expect(find.text('Thử lại'), findsNothing);
  });

  testWidgets('kết thúc sớm chờ phân tích câu cuối rồi mới tổng kết', (tester) async {
    await pumpScreen(tester);
    await tester.enterText(find.byKey(const Key('chat-input')), '我学生。');
    await tester.pump();
    await tester.tap(find.byKey(const Key('send-button')));
    await tester.pump();
    final stream = (await tester.runAsync(() => repo.replyWithoutGrammar()))!;
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));

    await tester.tap(find.byKey(const Key('finish-early')));
    await tester.pump(const Duration(seconds: 1));
    await tester.tap(find.text('Kết thúc'));
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 1));
    expect(find.byKey(const Key('summary-waiting')), findsOneWidget);
    expect(repo.finishCalls, 0);

    stream.add(GrammarReceived(GrammarFeedback.fromJson(grammarJson(correct: false))));
    await tester.runAsync(stream.close);
    await tester.pumpAndSettle();
    expect(repo.finishCalls, 1);
    expect(find.byKey(const Key('summary-body')), findsOneWidget);
  });

  testWidgets('bấm Hoàn thành ở tổng kết thì rời luôn cuộc trò chuyện', (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          aiChatRepositoryProvider.overrideWithValue(repo),
          chatTtsProvider.overrideWithValue(tts),
          chatSpeechInputProvider.overrideWithValue(speech),
          chatRecordsVoiceProvider.overrideWithValue(recordsVoice),
          voiceRecorderProvider.overrideWithValue(recorder),
          progressServiceProvider.overrideWithValue(FakeProgressService()),
          pinyinServiceProvider.overrideWithValue(pinyin),
          pronunciationScorerProvider.overrideWithValue(OfflinePronunciationEngine()),
          lessonRepositoryProvider.overrideWithValue(_FakeLessons()),
        ],
        child: MaterialApp(
          home: Builder(
            builder: (context) => TextButton(
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(builder: (_) => const AiChatScreen(lessonId: 1, lessonTitle: 'Chào hỏi')),
              ),
              child: const Text('BÀI HỌC'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('BÀI HỌC'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('chat-input')), '我是学生。');
    await tester.pump();
    await tester.tap(find.byKey(const Key('send-button')));
    await tester.pump();
    final stream = (await tester.runAsync(() => repo.replyWithoutGrammar()))!;
    stream.add(GrammarReceived(GrammarFeedback.fromJson(grammarJson(correct: false))));
    await tester.runAsync(stream.close);
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('finish-early')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Kết thúc'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('summary-body')), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Hoàn thành'),
      200,
      scrollable: find.descendant(of: find.byKey(const Key('summary-body')), matching: find.byType(Scrollable)).first,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Hoàn thành'));
    await tester.pumpAndSettle();
    expect(find.byType(AiChatScreen), findsNothing);
    expect(find.text('BÀI HỌC'), findsOneWidget);
  });

  testWidgets('lịch sử hiện tên bài, điểm phiên đã xong và phiên đang dở', (tester) async {
    // Phiên 0 lượt (mở rồi thoát) không hiện.
    repo.conversations = [conversation(turnCount: 0), conversation(turnCount: 3), completedConversation()];
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          aiChatRepositoryProvider.overrideWithValue(repo),
          lessonRepositoryProvider.overrideWithValue(_FakeLessons()),
        ],
        child: const MaterialApp(home: AiChatHistoryScreen()),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Chào hỏi cơ bản'), findsNWidgets(2));
    expect(find.textContaining('Đang dở, chạm để học tiếp'), findsOneWidget);
    expect(find.text('85'), findsOneWidget);
  });

  group('trả lời bằng giọng nói', () {
    Future<void> tapMic(WidgetTester tester) async {
      await tester.tap(find.byKey(const Key('mic-button')));
      await tester.pump();
    }

    Future<void> sendAndReply(WidgetTester tester) async {
      await tester.tap(find.byKey(const Key('send-button')));
      await tester.pump();
      await repo.completeTurn();
      await tester.pumpAndSettle();
    }

    testWidgets('đọc câu mẫu bị nghe trệch: giữ câu mẫu, chấm điểm và xem được âm sai', (tester) async {
      await pumpScreen(tester);
      await tester.tap(find.byKey(const Key('suggestion-0')));
      await tester.pump();
      expect(find.byKey(const Key('read-sample-hint')), findsOneWidget);

      await tapMic(tester);
      expect(find.byKey(const Key('read-sample-hint')), findsNothing);
      speech.say('我是学上');
      await tester.pumpAndSettle();
      expect(find.widgetWithText(TextField, '我是学生。'), findsOneWidget);

      await sendAndReply(tester);
      expect(repo.sent.single, (content: '我是学生。', inputMethod: 'voice'));
      final chip = find.byKey(const Key('pronunciation-chip-u1'));
      expect(chip, findsOneWidget);
      expect(find.textContaining('Phát âm · '), findsOneWidget);

      await tester.tap(chip);
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('syllable-3')), findsOneWidget);
      expect(find.text('Âm cần luyện (1)'), findsOneWidget);
      expect(find.textContaining('我是学上', findRichText: true), findsOneWidget);
    });

    testWidgets('chọn câu mẫu nhưng nói câu khác thì gửi đúng câu đã nói, không chấm theo mẫu', (tester) async {
      await pumpScreen(tester);
      await tester.tap(find.byKey(const Key('suggestion-0')));
      await tester.pump();
      await tapMic(tester);
      speech.say('我是老师');
      await tester.pumpAndSettle();
      await sendAndReply(tester);
      expect(repo.sent.single.content, '我是老师');
      expect(find.text('Máy nghe rõ cả câu'), findsOneWidget);

      await tester.tap(find.byKey(const Key('pronunciation-chip-u1')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('pronunciation-heard-note')), findsOneWidget);
    });

    testWidgets('gõ hoặc chọn mẫu mà không nói thì không có phần phát âm', (tester) async {
      await pumpScreen(tester);
      await tester.tap(find.byKey(const Key('suggestion-0')));
      await tester.pump();
      await sendAndReply(tester);
      expect(repo.sent.single.inputMethod, 'text');
      expect(find.byKey(const Key('pronunciation-chip-u1')), findsNothing);
    });

    testWidgets('gửi lỗi rồi gửi lại vẫn được chấm phát âm', (tester) async {
      await pumpScreen(tester);
      await tester.tap(find.byKey(const Key('suggestion-0')));
      await tester.pump();
      await tapMic(tester);
      speech.say('我是学上');
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('send-button')));
      await tester.pump();
      repo.current!.add(const StreamFailed('AI đang quá tải'));
      await repo.current!.close();
      await tester.pumpAndSettle();
      expect(find.widgetWithText(TextField, '我是学生。'), findsOneWidget);

      await sendAndReply(tester);
      expect(repo.sent.last.inputMethod, 'voice');
      expect(find.textContaining('Phát âm · '), findsOneWidget);
    });

    testWidgets('tự bấm dừng vẫn giữ câu đã nghe; xoá trắng thì bỏ câu đã nói', (tester) async {
      await pumpScreen(tester);
      await tapMic(tester);
      speech.say('我叫小明', isFinal: false);
      await tester.pump();
      await tapMic(tester);
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pumpAndSettle();
      expect(find.widgetWithText(TextField, '我叫小明'), findsOneWidget);

      await tester.enterText(find.byKey(const Key('chat-input')), '');
      await tester.enterText(find.byKey(const Key('chat-input')), '我是学生');
      await tester.pump();
      await sendAndReply(tester);
      expect(repo.sent.single.inputMethod, 'text');
    });

    testWidgets('chỉ ghi âm khi server chấm được từ âm thanh', (tester) async {
      await pumpScreen(tester);
      await tapMic(tester);
      speech.say('你好');
      await tester.pumpAndSettle();
      expect(recorder.started, 0);

      await tester.pumpWidget(const SizedBox());
      recordsVoice = true;
      await pumpScreen(tester);
      await tapMic(tester);
      speech.say('你好');
      await tester.pumpAndSettle();
      expect(recorder.started, 1);
      expect(recorder.stopped, 1);
    });
  });

  testWidgets('phiên ôn riêng hiện điểm ngữ pháp đang luyện', (tester) async {
    repo.startResult = conversation(focus: {'id': 'gp-shi', 'pattern': 'A 是 B'});
    await pumpScreen(tester);
    expect(find.byKey(const Key('chat-focus')), findsOneWidget);
    expect(find.text('A 是 B'), findsOneWidget);
  });
}

import 'dart:async';

import 'package:chailish/core/contracts/contracts.dart';
import 'package:chailish/features/ai_chat/data/ai_chat_repository.dart';
import 'package:chailish/features/ai_chat/data/chat_voice_services.dart';
import 'package:chailish/features/ai_chat/data/models/ai_chat_models.dart';

Map<String, dynamic> assistantJson(String id, String hanzi) => {
      'id': id,
      'role': 'assistant',
      'content': hanzi,
      'pinyin': 'nǐ hǎo! nǐ shì xuésheng ma?',
      'translation_vi': 'Xin chào! Bạn là học sinh à?',
      'suggested_replies': [
        {'hanzi': '我是学生。', 'pinyin': 'wǒ shì xuésheng.', 'translation_vi': 'Tôi là học sinh.'},
      ],
      'input_method': null,
      'created_at': '2026-11-21T08:00:00Z',
    };

Map<String, dynamic> grammarJson({required bool correct}) => {
      'id': 'g1',
      'original_sentence': correct ? '我是学生。' : '我学生。',
      'corrected_sentence': '我是学生。',
      'corrected_pinyin': 'wǒ shì xuésheng.',
      'components': [
        {'text': '我', 'pinyin': 'wǒ', 'role': 'subject', 'label_vi': 'Chủ ngữ'},
        {'text': '是', 'pinyin': 'shì', 'role': 'predicate', 'label_vi': 'Vị ngữ'},
        {'text': '学生', 'pinyin': 'xuésheng', 'role': 'object', 'label_vi': 'Tân ngữ'},
      ],
      'errors': correct
          ? []
          : [
              {
                'span': '我学生',
                'correction': '我是学生',
                'error_type': 'verb_usage',
                'explanation_vi': 'Thiếu động từ 是.',
                'grammar_point_id': 'gp-shi',
                'grammar_point_label': 'A 是 B',
              }
            ],
      'error_types': correct ? [] : ['verb_usage'],
      'grammar_point_ids': ['gp-shi'],
      'score': correct ? 100 : 70,
      'overall_comment_vi': 'Tốt lắm!',
    };

AiConversation conversation({
  int turnCount = 0,
  int maxTurns = 8,
  List<Map<String, dynamic>>? messages,
  Map<String, dynamic>? focus,
}) =>
    AiConversation.fromJson({
      'id': 'c1',
      'lesson_id': 1,
      'status': 'active',
      'turn_count': turnCount,
      'max_turns': maxTurns,
      'overall_score': null,
      'focus': focus,
      'summary': null,
      'messages': messages ?? [assistantJson('a1', '你好！你是学生吗？')],
      'disclaimer_vi': 'Phân tích do AI tạo ra và có thể chưa hoàn toàn chính xác.',
    });

/// Repository giả: mỗi lần gửi trả về một StreamController để test điều khiển từng sự kiện.
class FakeAiChatRepository implements AiChatRepository {
  Object? startError;
  AiConversation startResult = conversation();
  final sent = <({String content, String inputMethod})>[];
  StreamController<AiChatStreamEvent>? current;

  final startedFocus = <String?>[];

  @override
  Future<AiConversation> startConversation(int lessonId, {String? focusGrammarPoint}) async {
    if (startError != null) throw startError!;
    startedFocus.add(focusGrammarPoint);
    return startResult;
  }

  final savedPronunciation = <({String messageId, PronunciationResult result})>[];

  @override
  Future<void> savePronunciation(String conversationId, String messageId, PronunciationResult result) async =>
      savedPronunciation.add((messageId: messageId, result: result));

  List<GrammarReviewItem> reviewItems = const [];

  int reviewCalls = 0;

  @override
  Future<List<GrammarReviewItem>> getGrammarReview() async {
    reviewCalls++;
    return reviewItems;
  }

  @override
  Stream<AiChatStreamEvent> sendMessage(String conversationId, String content, {String inputMethod = 'text'}) {
    sent.add((content: content, inputMethod: inputMethod));
    current = StreamController<AiChatStreamEvent>();
    return current!.stream;
  }

  final resumed = <String>[];

  @override
  Future<AiConversation> getConversation(String id) async {
    resumed.add(id);
    return startResult;
  }

  List<AiConversation> conversations = const [];

  @override
  Future<List<AiConversation>> listConversations() async => conversations;

  int finishCalls = 0;
  AiConversation? finishResult;

  @override
  Future<AiConversation> finishConversation(String id) async {
    finishCalls++;
    return finishResult ?? completedConversation();
  }

  /// Phát một lượt trả lời hoàn chỉnh.
  Future<void> completeTurn({bool correct = true, int turnCount = 1, bool shouldFinish = false}) async {
    final c = current!;
    c.add(const UserMessageSaved('u1'));
    c.add(const ReplyDelta('你叫'));
    c.add(const ReplyDelta('什么名字？'));
    c.add(GrammarReceived(GrammarFeedback.fromJson(grammarJson(correct: correct))));
    c.add(AssistantMessageReceived(AiChatMessage.fromJson(assistantJson('a2', '你叫什么名字？'))));
    c.add(TurnDone(turnCount: turnCount, maxTurns: 8, shouldFinish: shouldFinish));
    await c.close();
  }

  /// AI đã trả lời xong nhưng phân tích ngữ pháp chưa có: luồng vẫn mở.
  Future<StreamController<AiChatStreamEvent>> replyWithoutGrammar({String userId = 'u1', String replyId = 'a2'}) async {
    final c = current!;
    c.add(UserMessageSaved(userId));
    c.add(AssistantMessageReceived(AiChatMessage.fromJson(assistantJson(replyId, '你叫什么名字？'))));
    c.add(const TurnDone(turnCount: 1, maxTurns: 8, shouldFinish: false));
    await Future<void>.delayed(Duration.zero);
    return c;
  }
}

class FakeTts implements ChatTts {
  final spoken = <(String, bool)>[];

  @override
  Future<void> initialize() async {}

  @override
  Future<void> speak(String text, {bool slow = false}) async => spoken.add((text, slow));

  @override
  Future<void> stop() async {}
}

class FakeSpeechInput implements ChatSpeechInput {
  void Function(String text, bool isFinal)? _onResult;
  void Function(String error)? _onError;

  @override
  Future<bool> initialize() async => true;

  @override
  Future<void> listen({
    required void Function(String text, bool isFinal) onResult,
    void Function(double level)? onSoundLevel,
    void Function(String error)? onError,
  }) async {
    _onResult = onResult;
    _onError = onError;
  }

  void failWith(String error) => _onError?.call(error);

  void say(String text, {bool isFinal = true}) => _onResult?.call(text, isFinal);

  @override
  Future<void> stop() async {}
}

AiConversation completedConversation() => AiConversation.fromJson({
      'id': 'c1',
      'lesson_id': 1,
      'status': 'completed',
      'turn_count': 2,
      'max_turns': 8,
      'overall_score': 85.0,
      'summary': {
        'overall_score': 85.0,
        'turns': 2,
        'correct_sentences': 1,
        'error_counts': {'Dùng sai động từ': 1},
        'top_errors': [
          {
            'sentence': '我学生。',
            'span': '我学生',
            'correction': '我是学生',
            'error_type': 'verb_usage',
            'label_vi': 'Dùng sai động từ',
            'explanation_vi': 'Thiếu động từ 是.',
          }
        ],
        'grammar_points_to_review': ['gp-shi'],
        'comment_vi': 'Làm tốt lắm! Xem lại vài lỗi bên dưới.',
      },
      'messages': [
        assistantJson('a1', '你好！你是学生吗？'),
        {
          'id': 'u1',
          'role': 'user',
          'content': '我学生。',
          'input_method': 'text',
          'grammar_feedback': grammarJson(correct: false),
        },
        assistantJson('a2', '你叫什么名字？'),
        {
          'id': 'u2',
          'role': 'user',
          'content': '我是学生。',
          'input_method': 'voice',
          'grammar_feedback': {...grammarJson(correct: true), 'id': 'g2'},
        },
      ],
      'disclaimer_vi': 'Phân tích do AI tạo ra và có thể chưa hoàn toàn chính xác.',
    });

/// Chỉ ghi lại sự kiện, không chạm CSDL trên máy.
class FakeProgressService implements ProgressService {
  final recorded = <LearningEvent>[];

  @override
  Future<void> record(LearningEvent event) async => recorded.add(event);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// Bộ ghi âm giả: đếm số lần mở, trả về bản ghi không có file.
class CountingRecorder extends FakeVoiceRecorder {
  int started = 0;
  int stopped = 0;

  @override
  Future<bool> start() async {
    started++;
    return true;
  }

  @override
  Future<Recording?> stop() async {
    stopped++;
    return const Recording(path: null, duration: Duration(seconds: 2));
  }
}

GrammarReviewItem reviewItem({String key = 'gp-shi', String kind = 'grammar_point', String title = 'A 是 B'}) =>
    GrammarReviewItem.fromJson({
      'key': key,
      'kind': kind,
      'title': title,
      'explanation_vi': kind == 'grammar_point' ? 'Dùng 是 nối hai danh từ.' : null,
      'examples': kind == 'grammar_point' ? ['我是学生。'] : <String>[],
      'error_count': 3,
      'lesson_id': 1,
      'lesson_title': 'Chào hỏi',
      'mistakes': [
        {
          'sentence': '我学生。',
          'corrected_sentence': '我是学生。',
          'span': '我学生',
          'correction': '我是学生',
          'explanation_vi': 'Thiếu động từ 是.',
        },
      ],
    });

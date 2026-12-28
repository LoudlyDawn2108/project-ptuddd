import 'package:chailish/core/contracts/contracts.dart';
import 'package:chailish/features/ai_chat/application/answer_pronunciation.dart';
import 'package:chailish/features/ai_chat/data/models/ai_chat_models.dart';
import 'package:chailish/features/pronunciation/engine/cedict_pinyin_service.dart';
import 'package:chailish/features/pronunciation/engine/offline_pronunciation_engine.dart';
import 'package:flutter_test/flutter_test.dart';

class _NoLessons extends LessonRepository {
  @override
  Future<List<Lesson>> lessons() async => const [];

  @override
  Future<Lesson?> lessonById(int id) async => null;
}

/// Server chấm từ âm thanh: trả kết quả online bất kể chữ nghe được.
class _OnlineScorer extends OfflinePronunciationEngine {
  @override
  Future<PronunciationResult> assess({
    required String referenceHanzi,
    required String referencePinyin,
    Recording? recording,
    String? recognizedPinyin,
    String? recognizedText,
  }) async {
    final r = await super.assess(
      referenceHanzi: referenceHanzi,
      referencePinyin: referencePinyin,
      recognizedPinyin: referencePinyin,
    );
    return PronunciationResult.fromJson(r.toJson()..addAll({'source': 'online', 'overall': 77}));
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final pinyin = CedictPinyinService(_NoLessons());
  final offline = AnswerPronunciation(pinyin, OfflinePronunciationEngine());
  const sample = SuggestedReply(hanzi: '我是学生。', pinyin: 'wǒ shì xuésheng.', translationVi: '');

  test('nhận ra đọc trệch câu mẫu, phân biệt với nói câu khác', () async {
    expect(await offline.isReadingOf(sample, '我是学生'), isTrue);
    expect(await offline.isReadingOf(sample, '我是学上'), isTrue);
    expect(await offline.isReadingOf(sample, '我是老师'), isFalse);
    expect(await offline.isReadingOf(sample, '我学生'), isFalse); // thiếu 是 là lỗi ngữ pháp
    expect(await offline.isReadingOf(sample, ''), isFalse);
  });

  test('đọc đúng câu mẫu được 100, đọc trệch thì trừ đúng chữ sai', () async {
    final perfect = await offline.score('我是学生。', const VoiceAnswer(heard: '我是学生', sample: sample));
    expect((perfect as AnswerScored).result.overall, 100);

    final wrong = await offline.score('我是学生。', const VoiceAnswer(heard: '我是学上', sample: sample));
    final result = (wrong as AnswerScored).result;
    expect(result.overall, lessThan(100));
    expect([for (final s in result.syllables) s.status == SyllableStatus.ok], [true, true, true, false]);
  });

  test('sửa chữ máy nghe nhầm rồi gửi: chấm theo câu đã sửa', () async {
    final score = await offline.score('我是学生', const VoiceAnswer(heard: '我是学上'));
    expect((score as AnswerScored).result.syllables.last.hanzi, '生');
  });

  test('nói tự do: trên máy chỉ báo nghe rõ, chấm từ âm thanh thì có điểm', () async {
    expect(await offline.score('我是老师。', const VoiceAnswer(heard: '我是老师')), isA<AnswerHeardClearly>());

    final online = AnswerPronunciation(pinyin, _OnlineScorer());
    const voice = VoiceAnswer(heard: '我是老师', recording: Recording(path: 'x.wav', duration: Duration(seconds: 2)));
    expect((await online.score('我是老师。', voice) as AnswerScored).result.overall, 77);
    // Có file ghi âm nhưng server không chấm được, rơi về chấm trên máy.
    expect(await offline.score('我是老师。', voice), isA<AnswerHeardClearly>());
  });

  test('gửi câu khác hẳn câu vừa nói thì không chấm', () async {
    expect(await offline.score('今天天气很好', const VoiceAnswer(heard: '我是老师')), isA<AnswerNotScored>());
    expect(await offline.score('OK', const VoiceAnswer(heard: 'OK')), isA<AnswerNotScored>());
  });

  test('chữ ngoài từ điển không làm người học bị trừ điểm', () async {
    const rare = SuggestedReply(hanzi: '我叫龘。', pinyin: 'wǒ jiào dá.', translationVi: '');
    final withReading = await offline.score('我叫龘。', const VoiceAnswer(heard: '我叫龘', sample: rare));
    expect((withReading as AnswerScored).result.overall, 100);
    final edited = await offline.score('我是龘学生', const VoiceAnswer(heard: '我是学生'));
    final result = (edited as AnswerScored).result;
    expect([for (final s in result.syllables) s.hanzi], ['我', '是', '学', '生']);
    expect(result.overall, 100);
  });
}

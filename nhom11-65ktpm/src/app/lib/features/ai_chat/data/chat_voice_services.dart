import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/contracts/pronunciation_scorer.dart';
import '../../../core/contracts/speech_services.dart';
import '../../pronunciation/presentation/controllers/pronunciation_controller.dart'
    show onlineScoringConfiguredProvider;

/// Đọc mẫu câu tiếng Trung cho màn hình trò chuyện AI: dùng dịch vụ TTS chung
/// (`core/contracts/speech_services.dart`, chủ sở hữu Khanh #12).
typedef ChatTts = TtsService;

/// Nhận dạng giọng nói zh-CN để người học trả lời bằng cách nói (dịch vụ chung #11).
typedef ChatSpeechInput = SpeechRecognizer;

/// Giữ tên cũ để test có thể override riêng cho màn chat.
final chatTtsProvider = Provider<ChatTts>((ref) => ref.watch(ttsServiceProvider));

final chatSpeechInputProvider = Provider<ChatSpeechInput>((ref) => ref.watch(speechRecognizerProvider));

/// Có cần ghi âm câu nói không: chỉ khi server chấm được từ âm thanh và người học bật chấm online.
/// Chấm trên máy chỉ cần chữ nghe được, nên không mở thêm bộ ghi âm chạy song song với nhận dạng.
final chatRecordsVoiceProvider = Provider<bool>(
  (ref) =>
      ref.watch(scoringModeProvider) == ScoringMode.preferOnline &&
      ref.watch(onlineScoringConfiguredProvider).value == true,
);

import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:speech_to_text/speech_recognition_result.dart';
import 'package:speech_to_text/speech_to_text.dart';

import 'fake_implementation.dart';
import 'lesson_repository.dart';
import 'models/pronunciation.dart';

// ─────────────────────────────────────────────── TTS · Chủ sở hữu: Khanh (#12)

/// Đọc mẫu tiếng Trung. Dùng ở: Phát âm (#15), Từ vựng (#19), Flashcard (#20),
/// Kiểm tra nghe (#32), Trợ lý AI (#9).
abstract class TtsService {
  /// Khởi động ngầm dịch vụ TTS (warm-up) để khi người dùng bấm là phát âm tức thì
  Future<void> initialize() async {}

  /// [slow] = tốc độ chậm (0.7x) để người học nghe rõ thanh điệu.
  Future<void> speak(String text, {bool slow = false});
  Future<void> stop();
}

final ttsServiceProvider = Provider<TtsService>((ref) {
  final tts = FlutterTtsService();
  ref.onDispose(tts.stop);
  return tts;
});

/// Tìm engine đọc được tiếng Trung khi engine mặc định của máy không đọc được (vd. Samsung TTS
/// không có zh-CN): thử lần lượt, ưu tiên Google. Trả `false` nếu không engine nào có.
@visibleForTesting
Future<bool> useChineseTtsEngine({
  required Future<bool> Function() supportsChinese,
  required Future<List<String>> Function() engines,
  required Future<void> Function(String engine) setEngine,
}) async {
  if (await supportsChinese()) return true;
  final all = await engines();
  final ordered = [
    ...all.where((e) => e.contains('google')),
    ...all.where((e) => !e.contains('google')),
  ];
  for (final engine in ordered) {
    try {
      await setEngine(engine).timeout(const Duration(seconds: 4));
      if (await supportsChinese()) return true;
    } catch (_) {
      // engine hỏng hoặc không khởi động được: thử engine kế tiếp
    }
  }
  return false;
}

/// Bản thật tối thiểu (flutter_tts, zh-CN). Khanh hoàn thiện ở #12: chọn giọng,
/// chuẩn hoá văn bản, đúng tốc độ 1.0x / 0.7x trên cả Android và iOS.
class FlutterTtsService implements TtsService {
  final FlutterTts _tts = FlutterTts();
  bool _configured = false;
  bool _isPlaying = false;

  /// Máy không có bộ đọc nào thì plugin giữ lệnh đọc chờ mãi, không trả kết quả: hết giờ thì bỏ qua
  /// để màn hình không treo. Bình thường lệnh trả về ngay khi bắt đầu đọc.
  static const _speakTimeout = Duration(seconds: 3);

  @override
  Future<void> initialize() async {
    await _ensureConfigured();
    await _performSilentWarmup();
  }

  Future<void> _ensureConfigured() async {
    if (_configured) return;
    try {
      _tts.setStartHandler(() {
        _isPlaying = true;
      });
      _tts.setCompletionHandler(() {
        _isPlaying = false;
      });
      _tts.setCancelHandler(() {
        _isPlaying = false;
      });
      _tts.setErrorHandler((_) {
        _isPlaying = false;
      });

      if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
        final found = await useChineseTtsEngine(
          supportsChinese: () async => await _tts.isLanguageAvailable('zh-CN') == true,
          engines: () async => List<String>.from(await _tts.getEngines as List),
          setEngine: (engine) async => _tts.setEngine(engine),
        );
        if (!found) debugPrint('TTS: máy không có engine nào đọc được tiếng Trung');
      }
      await _tts.setLanguage('zh-CN');
      await _tts.setVolume(1.0);
      await _tts.setPitch(1.0);
      await _tts.setSpeechRate(0.5);
      _configured = true;
    } catch (_) {}
  }

  Future<void> _performSilentWarmup() async {
    try {
      // ── Silent warm-up: ép cold-start AudioTrack DAC ở volume 0 ──
      // Chỉ chạy khi màn hình gọi initialize() chủ động, không chạy trong speak()
      // để máy thật hoặc các màn khác không bị trễ.
      await _tts.setVolume(0.0);
      await _tts.speak(' ').timeout(_speakTimeout);
      await Future<void>.delayed(const Duration(milliseconds: 800));
      await _tts.setVolume(1.0);
      await Future<void>.delayed(const Duration(milliseconds: 100));
      _isPlaying = false;
    } catch (_) {}
  }

  @override
  Future<void> speak(String text, {bool slow = false}) async {
    await _ensureConfigured();
    try {
      if (_isPlaying) {
        await _tts.stop();
        // Nghỉ 60ms để giải phóng AudioTrack cũ, triệt tiêu tiếng bụp/rè khi đổi từ
        await Future<void>.delayed(const Duration(milliseconds: 60));
      }
      await _tts.setVolume(1.0);
      await _tts.setPitch(1.0);
      await _tts.setSpeechRate(slow ? 0.35 : 0.5);

      final clean = text.replaceAll('……', '').trim();
      if (clean.isNotEmpty) {
        _isPlaying = true;
        await _tts.speak(clean).timeout(_speakTimeout);
      }
    } catch (e) {
      debugPrint('TTS speak error: $e');
      _isPlaying = false;
    }
  }

  @override
  Future<void> stop() async {
    try {
      if (_isPlaying) {
        await _tts.stop();
        _isPlaying = false;
      }
    } catch (_) {}
  }
}

// ─────────────────────────────── Nhận dạng giọng nói · Chủ sở hữu: Khanh (#11)

/// Nhận dạng giọng nói zh-CN thành chữ (Trợ lý AI #9, Phát âm #15).
abstract class SpeechRecognizer {
  Future<bool> initialize();

  Future<void> listen({
    required void Function(String text, bool isFinal) onResult,
    void Function(double level)? onSoundLevel,
    void Function(String error)? onError,
  });

  Future<void> stop();
}

final speechRecognizerProvider = Provider<SpeechRecognizer>((ref) {
  final speech = SpeechToTextRecognizer();
  ref.onDispose(speech.stop);
  return speech;
});

/// Lỗi `SpeechRecognizer.listen` báo qua `onError` khi máy không có gói nhận dạng tiếng Trung (#11).
/// Màn luyện so sánh đúng chuỗi này để hiện hướng dẫn cài gói.
const String kMissingChineseSpeechPack =
    'Máy chưa cài gói nhận dạng giọng nói tiếng Trung (中文 普通话). '
    'Vào Cài đặt → Ngôn ngữ → Nhận dạng giọng nói (Google) để tải gói tiếng Trung, rồi thử lại.';

/// Mã lỗi Android SpeechRecognizer khi máy không có / chưa tải ngôn ngữ đang yêu cầu.
@visibleForTesting
const Set<String> kSpeechLanguageUnavailableErrors = {
  'error_language_unavailable',
  'error_language_not_supported',
};

/// Chọn locale tiếng Trung trong danh sách máy hỗ trợ (#11).
/// Trả `null` khi danh sách có dữ liệu nhưng không có `zh`/`cmn`: máy thiếu gói tiếng Trung.
/// Máy không liệt kê được thì vẫn thử `zh-CN`: danh sách rỗng, hoặc trên Android chỉ có đúng một
/// mục là ngôn ngữ của máy (plugin luôn tự thêm mục này). Nếu thiếu gói thật thì bộ nhận dạng sẽ
/// báo lỗi ngôn ngữ và app hiện hướng dẫn cài gói.
@visibleForTesting
String? pickChineseLocale(List<String> localeIds) {
  if (localeIds.isEmpty) return 'zh-CN';
  String? firstZh;
  for (final id in localeIds) {
    final l = id.toLowerCase().replaceAll('_', '-');
    if (l == 'zh-cn' || l.startsWith('cmn-hans')) return id;
    if (firstZh == null && (l.startsWith('zh') || l.startsWith('cmn'))) firstZh = id;
  }
  if (firstZh == null && localeIds.length == 1) return 'zh-CN';
  return firstZh;
}

/// Kiểm tra máy có gói nhận dạng tiếng Trung không (#11), tách riêng để test được.
/// - Lần kiểm tra đầu chạy nền từ [start]; lần `listen` đầu tiên chờ nó tối đa [timeout],
///   sau đó bỏ đi để các lần bấm mic sau không phải chờ lại.
/// - Khi đang báo thiếu gói, mỗi lần [isMissing] được gọi sẽ kiểm tra lại: người dùng cài gói
///   xong quay lại app bấm mic là dùng được ngay, không phải tắt hẳn app.
@visibleForTesting
class ChineseLocaleGate {
  ChineseLocaleGate(this._fetchLocaleIds, {this.timeout = const Duration(milliseconds: 1500)});

  final Future<List<String>> Function() _fetchLocaleIds;
  final Duration timeout;
  String locale = 'zh-CN';
  bool _missing = false;
  Future<void>? _firstCheck;
  // Tăng mỗi lần bắt đầu kiểm tra hoặc markMissing(): kết quả của lượt kiểm tra cũ (còn đang
  // chạy) không được ghi đè trạng thái mới hơn.
  int _generation = 0;

  void start() => _firstCheck = _check();

  /// Recognizer báo thiếu ngôn ngữ khi đang nghe (lần kiểm tra đầu chưa kịp xong, hoặc máy
  /// liệt kê zh nhưng chưa tải gói): đánh dấu thiếu để lần bấm mic sau kiểm tra lại.
  void markMissing() {
    _generation++;
    _firstCheck = null;
    _missing = true;
  }

  Future<void> _check() async {
    final gen = ++_generation;
    try {
      final ids = await _fetchLocaleIds();
      if (gen != _generation) return; // đã có markMissing() hoặc lượt kiểm tra mới hơn
      final zh = pickChineseLocale(ids);
      _missing = zh == null;
      if (zh != null) locale = zh;
      if (_missing) debugPrint('STT: không có locale zh/cmn trong $ids');
    } catch (_) {}
  }

  Future<bool> isMissing() async {
    final first = _firstCheck;
    if (first != null) {
      _firstCheck = null;
      await first.timeout(timeout, onTimeout: () {});
    } else if (_missing) {
      await _check().timeout(timeout, onTimeout: () {});
    }
    return _missing;
  }
}

class SpeechToTextRecognizer implements SpeechRecognizer {
  final SpeechToText _speech = SpeechToText();
  bool _ready = false;
  late final ChineseLocaleGate _localeGate = ChineseLocaleGate(
    () async => (await _speech.locales()).map((l) => l.localeId).toList(),
  );
  void Function(String error)? _currentOnError;
  bool _gotFinalResult = false;

  @override
  Future<bool> initialize() async {
    if (_ready) return true;
    try {
      _ready = await _speech.initialize(
        onError: (e) {
          debugPrint('STT error: ${e.errorMsg} permanent: ${e.permanent}');
          if (kSpeechLanguageUnavailableErrors.contains(e.errorMsg)) {
            // Lần bấm mic đầu: locales() trả về chậm hơn 1,5 s nên đã nghe bằng zh-CN dù máy
            // thiếu gói. Hiện hướng dẫn cài gói ngay thay vì đợi lần bấm thứ hai.
            _localeGate.markMissing();
            _currentOnError?.call(kMissingChineseSpeechPack);
            return;
          }
          _currentOnError?.call(e.errorMsg);
        },
        onStatus: (s) {
          debugPrint('STT status: $s');
          // Im lặng quá lâu thì plugin tự tắt micro mà không báo lỗi: báo để màn hình thôi "đang nghe".
          if (s == SpeechToText.doneStatus && !_gotFinalResult) {
            _currentOnError?.call('error_speech_timeout');
          }
        },
      );
      if (_ready) {
        // Truy vấn danh sách locale bất đồng bộ ở background, không chờ chặn main thread
        // giúp triệt tiêu độ trễ 2-3s và buffer underrun gây nổ rè trên máy ảo
        // Không có locale zh/cmn thì đánh dấu thiếu gói, KHÔNG lặng lẽ dùng locale khác (#11).
        _localeGate.start();
      }
    } catch (e) {
      debugPrint('STT initialize exception: $e');
      _ready = false;
    }
    return _ready;
  }

  @override
  Future<void> listen({
    required void Function(String text, bool isFinal) onResult,
    void Function(double level)? onSoundLevel,
    void Function(String error)? onError,
  }) async {
    _currentOnError = onError;
    _gotFinalResult = false;
    if (!await initialize()) {
      onError?.call('Không thể khởi tạo bộ nhận dạng giọng nói');
      return;
    }

    // Lần đầu chờ kết quả kiểm tra locale tối đa 1.5s; đang thiếu gói thì kiểm tra lại.
    if (await _localeGate.isMissing()) {
      onError?.call(kMissingChineseSpeechPack);
      return;
    }

    try {
      await _speech.listen(
        onResult: (SpeechRecognitionResult result) {
          if (result.finalResult) _gotFinalResult = true;
          onResult(result.recognizedWords, result.finalResult);
        },
        onSoundLevelChange: onSoundLevel != null
            ? (level) {
                final normalized = level <= 0 ? 0.08 : (level / 10.0).clamp(0.08, 1.0);
                onSoundLevel(normalized);
              }
            : null,
        listenOptions: SpeechListenOptions(
          localeId: _localeGate.locale,
          partialResults: true,
          cancelOnError: false,
          listenMode: ListenMode.dictation,
          pauseFor: const Duration(seconds: 4),
          listenFor: const Duration(seconds: 30),
        ),
      );
    } catch (e) {
      debugPrint('STT listen error: $e');
      onError?.call(e.toString());
    }
  }

  @override
  Future<void> stop() async {
    _currentOnError = null;
    try {
      await _speech.stop();
    } catch (_) {}
  }
}

// ─────────────────────────────────────────── Ghi âm · Chủ sở hữu: Khanh (#11)

enum RecorderState { idle, recording, processing, done }

/// Ghi âm WAV 16 kHz mono để chấm phát âm.
abstract class VoiceRecorder {
  /// Âm lượng 0..1, phát liên tục khi đang ghi (vẽ sóng âm).
  Stream<double> get amplitude;

  /// Xin quyền micro rồi bắt đầu ghi. Trả false nếu người dùng từ chối quyền.
  Future<bool> start();

  /// Dừng ghi, trả về file ghi âm (null nếu chưa ghi gì).
  Future<Recording?> stop();

  Future<void> cancel();
}

final voiceRecorderProvider = Provider<VoiceRecorder>((ref) {
  final r = FakeVoiceRecorder();
  ref.onDispose(r.cancel);
  return r;
});

/// Bản giả: không chạm micro, phát sóng âm hình sin, trả bản ghi không có file.
class FakeVoiceRecorder with FakeImplementation implements VoiceRecorder {
  final _amp = StreamController<double>.broadcast();
  Timer? _timer;
  DateTime? _startedAt;

  @override
  Stream<double> get amplitude => _amp.stream;

  @override
  Future<bool> start() async {
    _startedAt = DateTime.now();
    var t = 0.0;
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(milliseconds: 60), (_) {
      t += 0.35;
      _amp.add((0.5 + 0.4 * sin(t) * sin(t * 0.37)).clamp(0.05, 1.0));
    });
    return true;
  }

  @override
  Future<Recording?> stop() async {
    _timer?.cancel();
    final started = _startedAt;
    _startedAt = null;
    if (started == null) return null;
    return Recording(path: null, duration: DateTime.now().difference(started));
  }

  @override
  Future<void> cancel() async {
    _timer?.cancel();
    _startedAt = null;
  }
}

// ──────────────────────────────────────────────── Pinyin · Chủ sở hữu: Khanh (#12)

/// Đổi chữ Hán sang Pinyin có dấu.
abstract class PinyinService {
  /// "你好" → "nǐ hǎo". Mỗi âm tiết cách nhau một dấu cách.
  ///
  /// Mặc định giữ thanh điệu gốc theo từ điển (để hiển thị). [applySandhi] = true
  /// trả cách đọc thực tế sau biến điệu 3-3, 一, 不 ("ní hǎo"), dùng khi chấm phát âm.
  Future<String> toPinyin(String hanzi, {bool applySandhi = false});
}

final pinyinServiceProvider = Provider<PinyinService>((ref) {
  return FakePinyinService(ref.watch(lessonRepositoryProvider));
});

/// Bản giả: tra trong từ vựng của các bài mẫu (không có trong bài thì trả "?").
/// Chưa xử lý biến điệu: [applySandhi] bị bỏ qua.
class FakePinyinService with FakeImplementation implements PinyinService {
  final LessonRepository _lessons;
  Map<String, String>? _dict;

  FakePinyinService(this._lessons);

  @override
  Future<String> toPinyin(String hanzi, {bool applySandhi = false}) async {
    _dict ??= {
      for (final l in await _lessons.lessons())
        for (final w in l.words) w.hanzi: w.pinyin.toLowerCase(),
    };
    final dict = _dict!;
    final out = <String>[];
    var i = 0;
    while (i < hanzi.length) {
      // Khớp từ dài nhất trước (你好 trước 你).
      var matched = false;
      for (var len = min(4, hanzi.length - i); len > 0; len--) {
        final p = dict[hanzi.substring(i, i + len)];
        if (p != null) {
          out.add(p);
          i += len;
          matched = true;
          break;
        }
      }
      if (!matched) {
        final ch = hanzi[i];
        if (RegExp(r'[一-鿿]').hasMatch(ch)) out.add('?');
        i++;
      }
    }
    return out.join(' ');
  }
}

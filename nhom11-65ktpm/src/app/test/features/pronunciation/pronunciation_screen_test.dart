import 'dart:convert';
import 'dart:async';
import 'package:chailish/core/contracts/lesson_repository.dart';
import 'package:chailish/core/contracts/models/learning_event.dart';
import 'package:chailish/core/contracts/models/pronunciation.dart';
import 'package:chailish/core/contracts/progress_service.dart';
import 'package:chailish/core/contracts/pronunciation_scorer.dart';
import 'package:chailish/core/contracts/speech_services.dart';
import 'package:chailish/core/theme/app_theme.dart';
import 'package:chailish/features/pronunciation/presentation/controllers/pronunciation_controller.dart';
import 'package:chailish/features/pronunciation/presentation/screens/pronunciation_practice_screen.dart';
import 'package:chailish/features/pronunciation/presentation/screens/pronunciation_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeVoiceRecorder implements VoiceRecorder {
  bool startReturns = true;
  final _ampController = StreamController<double>.broadcast();
  final _stateController = StreamController<RecorderState>.broadcast();
  RecorderState _state = RecorderState.idle;

  @override
  Stream<double> get amplitude => _ampController.stream;

  Stream<RecorderState> get stateChanges => _stateController.stream;

  RecorderState get state => _state;

  @override
  Future<bool> start() async {
    if (!startReturns) {
      _state = RecorderState.idle;
      _stateController.add(_state);
      return false;
    }
    _state = RecorderState.recording;
    _stateController.add(_state);
    return true;
  }

  @override
  Future<Recording> stop() async {
    _state = RecorderState.done;
    _stateController.add(_state);
    return const Recording(path: null, duration: Duration(milliseconds: 1500));
  }

  @override
  Future<void> cancel() async {
    _state = RecorderState.idle;
    _stateController.add(_state);
  }

  void dispose() {
    _ampController.close();
    _stateController.close();
  }
}

class _FakeSpeechRecognizer implements SpeechRecognizer {
  bool initialized = false;
  int stopCalls = 0;
  String? resultToEmit;
  String? errorToEmit;

  @override
  Future<bool> initialize() async {
    initialized = true;
    return true;
  }

  @override
  Future<void> listen({
    required void Function(String text, bool isFinal) onResult,
    void Function(double soundLevel)? onSoundLevel,
    void Function(String error)? onError,
  }) async {
    if (errorToEmit != null) {
      onError?.call(errorToEmit!);
      return;
    }
    if (resultToEmit != null) {
      onResult(resultToEmit!, true);
    }
  }

  @override
  Future<void> stop() async {
    stopCalls++;
  }

  Future<void> cancel() async {}
}

class _FakeTtsService implements TtsService {
  final List<(String, bool)> spoken = [];

  @override
  Future<void> initialize() async {}

  @override
  Future<void> speak(String text, {bool slow = false}) async {
    spoken.add((text, slow));
  }

  @override
  Future<void> stop() async {}
}

class _FakePronunciationScorer implements PronunciationScorer {
  PronunciationResult presetResult = const PronunciationResult(
    overall: 95,
    accuracy: 96,
    fluency: 92,
    completeness: 100,
    tone: 95,
    source: ScoringSource.offline,
    recognizedText: '你好',
    syllables: [
      SyllableScore(
        hanzi: '你',
        expected: SyllableParts(initial: 'n', finalPart: 'i', tone: 3),
        actual: SyllableParts(initial: 'n', finalPart: 'i', tone: 3),
        score: 95,
        status: SyllableStatus.ok,
      ),
      SyllableScore(
        hanzi: '好',
        expected: SyllableParts(initial: 'h', finalPart: 'ao', tone: 3),
        actual: SyllableParts(initial: 'h', finalPart: 'ao', tone: 3),
        score: 85,
        status: SyllableStatus.ok,
      ),
    ],
  );

  @override
  Future<PronunciationResult> assess({
    required String referenceHanzi,
    required String referencePinyin,
    Recording? recording,
    String? recognizedPinyin,
    String? recognizedText,
  }) async {
    return presetResult;
  }
}

class _FakePinyinService implements PinyinService {
  @override
  Future<String> toPinyin(String hanzi, {bool applySandhi = false}) async {
    if (hanzi == '你好') return applySandhi ? 'ní hǎo' : 'nǐ hǎo';
    return 'nǐ hǎo';
  }
}

class _FakeProgressService implements ProgressService {
  final List<LearningEvent> recorded = [];

  @override
  bool get hasCompleteServerHistory => false;

  @override
  void resetServerHistory() {}

  @override
  Future<void> record(LearningEvent event) async {
    recorded.add(event);
  }

  @override
  List<LearningEvent> get events => recorded;

  @override
  Stream<List<LearningEvent>> get changes => const Stream.empty();

  @override
  Future<int> pullFromServer({int? days, String? accountId}) async => 0;

  @override
  Future<void> addAll(Iterable<LearningEvent> events, {bool sync = false}) async {
    recorded.addAll(events);
  }

  @override
  void clearLocal() {
    recorded.clear();
  }
}

void main() {
  late _FakeVoiceRecorder recorder;
  late _FakeSpeechRecognizer speech;
  late _FakeTtsService tts;
  late _FakePronunciationScorer scorer;
  late _FakePinyinService pinyin;
  late _FakeProgressService progress;

  setUp(() {
    recorder = _FakeVoiceRecorder();
    speech = _FakeSpeechRecognizer();
    tts = _FakeTtsService();
    scorer = _FakePronunciationScorer();
    pinyin = _FakePinyinService();
    progress = _FakeProgressService();
  });

  Widget buildTestApp({Widget? child, ThemeData? theme}) {
    return ProviderScope(
      overrides: [
        lessonRepositoryProvider.overrideWithValue(AssetLessonRepository()),
        voiceRecorderProvider.overrideWithValue(recorder),
        speechRecognizerProvider.overrideWithValue(speech),
        ttsServiceProvider.overrideWithValue(tts),
        pronunciationScorerProvider.overrideWithValue(scorer),
        pinyinServiceProvider.overrideWithValue(pinyin),
        progressServiceProvider.overrideWithValue(progress),
      ],
      child: MaterialApp(
        theme: theme ?? AppTheme.lightTheme,
        home: child ?? const PronunciationPracticeScreen(
          targetHanzi: '你好',
          targetPinyin: 'nǐ hǎo',
          meaning: 'Xin chào',
        ),
      ),
    );
  }

  testWidgets('renders pronunciation practice screen with Hanzi, Pinyin and TTS buttons', (tester) async {
    await tester.pumpWidget(buildTestApp());
    await tester.pumpAndSettle();

    expect(find.text('你好'), findsOneWidget);
    expect(find.text('nǐ hǎo'), findsOneWidget);
    expect(find.text('Xin chào'), findsOneWidget);
    expect(find.text('Nghe mẫu'), findsOneWidget);
    expect(find.text('Chậm 0.7x'), findsOneWidget);
    expect(find.byIcon(Icons.mic), findsOneWidget);

    // Bấm nghe mẫu
    await tester.tap(find.text('Nghe mẫu'));
    await tester.pump();
    expect(tts.spoken.isNotEmpty, isTrue);
    expect(tts.spoken.first, ('你好', false));
  });

  testWidgets('shows SnackBar when microphone permission is denied (#11)', (tester) async {
    recorder.startReturns = false; // Giả lập từ chối cấp quyền

    await tester.pumpWidget(buildTestApp());
    await tester.pumpAndSettle();

    // Bấm nút micro để thu âm
    await tester.tap(find.byIcon(Icons.mic));
    await tester.pumpAndSettle();

    // Kiểm tra hiển thị SnackBar thông báo từ chối quyền micro
    expect(find.byType(SnackBar), findsOneWidget);
    expect(find.textContaining('từ chối quyền truy cập Micro'), findsOneWidget);
  });

  testWidgets('shows install hint and does not score when Chinese speech pack is missing (#11)', (tester) async {
    speech.errorToEmit = kMissingChineseSpeechPack;

    await tester.pumpWidget(buildTestApp());
    await tester.pumpAndSettle();

    await tester.tap(find.byIcon(Icons.mic));
    await tester.pumpAndSettle();

    expect(find.byType(SnackBar), findsOneWidget);
    expect(find.textContaining('gói nhận dạng giọng nói tiếng Trung'), findsOneWidget);
    // Đã dừng ghi (nút micro hiện lại), không chấm, không ghi sự kiện
    expect(find.byIcon(Icons.stop), findsNothing);
    expect(recorder.state, RecorderState.idle);
    expect(progress.recorded, isEmpty);
  });

  testWidgets('missing Chinese pack hint shows again on every mic tap, even after auto-dismiss (#11)', (tester) async {
    speech.errorToEmit = kMissingChineseSpeechPack;

    await tester.pumpWidget(buildTestApp());
    await tester.pumpAndSettle();

    await tester.tap(find.byIcon(Icons.mic));
    await tester.pumpAndSettle();
    expect(find.byType(SnackBar), findsOneWidget);

    // Không bấm "Đã hiểu": để snackbar tự tắt sau 8 giây
    await tester.pump(const Duration(seconds: 9));
    await tester.pumpAndSettle();
    expect(find.byType(SnackBar), findsNothing);

    // Bấm micro lần nữa: vẫn phải báo lại, không im lặng dừng ghi
    await tester.tap(find.byIcon(Icons.mic));
    await tester.pumpAndSettle();
    expect(find.byType(SnackBar), findsOneWidget);
    expect(find.textContaining('gói nhận dạng giọng nói tiếng Trung'), findsOneWidget);
    expect(recorder.state, RecorderState.idle);
  });

  testWidgets('tapping mic again while the hint is showing keeps the error in state (re-review #73)', (tester) async {
    speech.errorToEmit = kMissingChineseSpeechPack;
    // Màn hình cao như điện thoại thật để snackbar nổi không che nút micro
    await tester.binding.setSurfaceSize(const Size(800, 1600));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(buildTestApp());
    await tester.pumpAndSettle();

    await tester.tap(find.byIcon(Icons.mic));
    await tester.pumpAndSettle();
    expect(find.byType(SnackBar), findsOneWidget);

    // Bấm micro lần nữa khi snackbar cũ còn hiện: snackbar cũ bị hide để nhường snackbar mới,
    // callback closed của nó không được xoá lỗi mà snackbar mới đang hiện.
    final hitWasFatal = WidgetController.hitTestWarningShouldBeFatal;
    WidgetController.hitTestWarningShouldBeFatal = true;
    addTearDown(() => WidgetController.hitTestWarningShouldBeFatal = hitWasFatal);
    await tester.tap(find.byIcon(Icons.mic));
    await tester.pumpAndSettle();
    expect(find.byType(SnackBar), findsOneWidget);
    final container = ProviderScope.containerOf(tester.element(find.byType(Scaffold).first));
    expect(container.read(pronunciationControllerProvider).errorMessage, kMissingChineseSpeechPack);
  });

  testWidgets('missing Chinese pack stops the speech recognizer too (re-review 3 #73)', (tester) async {
    speech.errorToEmit = kMissingChineseSpeechPack;
    await tester.pumpWidget(buildTestApp());
    await tester.pumpAndSettle();

    await tester.tap(find.byIcon(Icons.mic));
    await tester.pumpAndSettle();
    expect(recorder.state, RecorderState.idle);
    expect(speech.stopCalls, greaterThan(0));
  });

  testWidgets('another snackbar covering the hint still clears the error (re-review 3 #73)', (tester) async {
    speech.errorToEmit = kMissingChineseSpeechPack;
    await tester.pumpWidget(buildTestApp());
    await tester.pumpAndSettle();

    await tester.tap(find.byIcon(Icons.mic));
    await tester.pumpAndSettle();
    final container = ProviderScope.containerOf(tester.element(find.byType(Scaffold).first));
    expect(container.read(pronunciationControllerProvider).errorMessage, kMissingChineseSpeechPack);

    // Snackbar khác (không phải snackbar lỗi của màn này) đè lên bằng hideCurrentSnackBar()
    final messenger = ScaffoldMessenger.of(tester.element(find.byType(Scaffold).first));
    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(const SnackBar(content: Text('Thông báo khác')));
    await tester.pumpAndSettle();
    expect(container.read(pronunciationControllerProvider).errorMessage, isNull);
  });

  testWidgets('assesses pronunciation and records pronunciation_scored learning event (#15)', (tester) async {
    await tester.pumpWidget(buildTestApp());
    await tester.pumpAndSettle();

    // 1. Kiểm tra bấm chip debug test pinyin trực tiếp: không ghi nhận sự kiện học tập
    final chip = find.text('nǐ hǎo (Chuẩn 100đ)');
    if (chip.evaluate().isNotEmpty) {
      await tester.ensureVisible(chip);
      await tester.tap(chip);
      await tester.pumpAndSettle();

      // Hiển thị Card kết quả chi tiết
      expect(find.text('Kết Quả Đánh Giá Chi Tiết'), findsOneWidget);
      expect(find.text('95 đ'), findsOneWidget);
      expect(find.text('Bài tập bổ trợ'), findsOneWidget);

      // Nút debug không được ghi sự kiện học tập (tránh làm sai lệch thống kê)
      expect(progress.recorded.isEmpty, isTrue);
    }

    // 2. Thu âm và chấm thật: ghi sự kiện và tính trung bình điểm thanh điệu (你好 3-3)
    speech.resultToEmit = '你好';
    // Màn tự cuộn xuống thẻ kết quả: kéo về đầu để bấm micro.
    await tester.drag(find.byType(Scrollable).first, const Offset(0, 1500));
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.mic));
    await tester.pump();

    await tester.tap(find.byIcon(Icons.stop));
    await tester.pumpAndSettle();

    expect(progress.recorded.isNotEmpty, isTrue);
    final ev = progress.recorded.first;
    expect(ev.type, LearningEventType.pronunciationScored);
    expect(ev.score, 95.0);
    expect(ev.refId, '你好');
    expect(ev.xp, 5); // >= 90 điểm nhận 5 XP
    // Lưu xuống CSDL dạng JSON: mọi giá trị trong data phải chuyển được thành JSON.
    expect(ev.data?['source'], 'offline');
    expect(() => jsonEncode(ev.toJson()), returnsNormally);
    // Thanh 3 của '你' (95đ) và '好' (85đ) được tính trung bình = 90đ, không bị ghi đè
    expect(ev.data?['tones'], {'3': 90});
  });

  testWidgets('không nghe được gì thì báo nói lại, không trả điểm và không ghi tiến độ', (tester) async {
    await tester.pumpWidget(buildTestApp());
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.mic));
    await tester.pump();
    await tester.tap(find.byIcon(Icons.stop));
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 1));

    expect(find.text(kNothingHeard), findsOneWidget);
    expect(find.text('Kết Quả Đánh Giá Chi Tiết'), findsNothing);
    expect(progress.recorded, isEmpty);
    await tester.pumpAndSettle(const Duration(seconds: 9));
  });

  testWidgets('opens support exercise bottom sheet on tapping Bài tập bổ trợ (#15)', (tester) async {
    scorer.presetResult = const PronunciationResult(
      overall: 65,
      accuracy: 60,
      fluency: 70,
      completeness: 100,
      tone: 60,
      source: ScoringSource.offline,
      recognizedText: 'ni hao',
      syllables: [
        SyllableScore(
          hanzi: '你',
          expected: SyllableParts(initial: 'n', finalPart: 'i', tone: 3),
          actual: SyllableParts(initial: 'n', finalPart: 'i', tone: 3),
          score: 60,
          status: SyllableStatus.warn,
          errors: [PronunciationError.tone],
        ),
      ],
    );

    await tester.pumpWidget(buildTestApp());
    await tester.pumpAndSettle();

    final chip = find.text('nǐ hǎo (Chuẩn 100đ)');
    if (chip.evaluate().isNotEmpty) {
      await tester.ensureVisible(chip);
      await tester.tap(chip);
      await tester.pumpAndSettle();

      // Bấm nút Bài tập bổ trợ
      final supportBtn = find.text('Bài tập bổ trợ');
      expect(supportBtn, findsOneWidget);
      await tester.ensureVisible(supportBtn);
      await tester.tap(supportBtn);
      await tester.pumpAndSettle();

      // Kiểm tra hiển thị Modal bài tập bổ trợ
      expect(find.text('Bài Tập Bổ Trợ Phát Âm'), findsOneWidget);
      expect(find.textContaining('Đã hiểu, quay lại luyện tập'), findsOneWidget);
    }
  });

  testWidgets('PronunciationScreen accepts lessonId and word via route params (#15)', (tester) async {
    await tester.pumpWidget(
      buildTestApp(
        child: const PronunciationScreen(
          lessonId: 'hsk1-greetings-01',
          word: '再见',
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('再见'), findsOneWidget);
  });

  testWidgets('giao diện tối: chữ kết quả sáng màu, thẻ điểm hiện ngay dưới thanh tiêu đề', (tester) async {
    await tester.binding.setSurfaceSize(const Size(360, 640));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    scorer.presetResult = const PronunciationResult(
      overall: 65,
      accuracy: 60,
      fluency: 70,
      completeness: 100,
      tone: 60,
      source: ScoringSource.offline,
      recognizedText: 'ni hao',
      syllables: [
        SyllableScore(
          hanzi: '你',
          expected: SyllableParts(initial: 'n', finalPart: 'i', tone: 3),
          actual: SyllableParts(initial: 'n', finalPart: 'i', tone: 2),
          score: 60,
          status: SyllableStatus.warn,
          errors: [PronunciationError.tone],
        ),
      ],
    );
    await tester.pumpWidget(buildTestApp(theme: AppTheme.darkTheme));
    await tester.pumpAndSettle();
    final chip = find.text('nǐ hǎo (Chuẩn 100đ)');
    await tester.ensureVisible(chip);
    await tester.tap(chip);
    await tester.pumpAndSettle();

    for (final label in ['1. Độ chính xác âm tiết (Accuracy)', '4. Độ trọn vẹn từ (Completeness)']) {
      final color = tester.widget<Text>(find.text(label)).style!.color!;
      expect(color.computeLuminance(), greaterThan(0.5), reason: label);
    }
    // Thẻ cao hơn màn hình: tiêu đề và điểm tổng không được trôi lên dưới thanh tiêu đề.
    expect(tester.getTopLeft(find.text('Kết Quả Đánh Giá Chi Tiết')).dy, inInclusiveRange(kToolbarHeight, 160));
  });
}

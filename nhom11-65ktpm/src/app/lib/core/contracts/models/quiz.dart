import 'dart:convert';

/// Loại câu hỏi dùng chung cho Kiểm tra đầu vào (#30) và Kiểm tra cuối chặng (#32).
enum QuizQuestionType {
  listenChoice('listen_choice', 'Nghe & chọn'),
  readTf('read_tf', 'Đọc Đúng / Sai'),
  hanziPinyin('hanzi_pinyin', 'Chữ Hán – Pinyin'),
  fillBlank('fill_blank', 'Điền vào chỗ trống');

  final String wire;
  final String labelVi;
  const QuizQuestionType(this.wire, this.labelVi);

  static QuizQuestionType fromWire(String value) => values.firstWhere(
    (type) => type.wire == value,
    orElse: () => throw FormatException('Loại câu hỏi không hợp lệ: $value'),
  );
}

/// Cấp độ câu hỏi trong ngân hàng đề kiểm tra.
enum QuizLevel {
  pinyin('PINYIN', 'Pinyin'),
  hsk1('HSK1', 'HSK 1'),
  hsk2('HSK2', 'HSK 2');

  final String wire;
  final String labelVi;
  const QuizLevel(this.wire, this.labelVi);

  static QuizLevel fromWire(String value) => values.firstWhere(
    (level) => level.wire == value,
    orElse: () => throw FormatException('Cấp độ câu hỏi không hợp lệ: $value'),
  );
}

/// Một câu hỏi trắc nghiệm theo hợp đồng mục 9 (`docs/hop-dong-du-lieu.md`).
class QuizQuestion {
  final String id;
  final QuizQuestionType type;
  final QuizLevel level;
  final String promptVi;
  final String? hanzi;
  final String? pinyin;
  final String? ttsText;
  final List<String> options;
  final int correctIndex;
  final String explanationVi;

  const QuizQuestion({
    required this.id,
    required this.type,
    required this.level,
    required this.promptVi,
    this.hanzi,
    this.pinyin,
    this.ttsText,
    required this.options,
    required this.correctIndex,
    required this.explanationVi,
  });

  bool get hasAudio => ttsText != null && ttsText!.trim().isNotEmpty;

  factory QuizQuestion.fromJson(Map<String, dynamic> json) {
    final options = (json['options'] as List<dynamic>)
        .map((e) => e.toString())
        .toList(growable: false);
    final correctIndex = json['correctIndex'] as int;
    if (options.length < 2) {
      throw FormatException(
        'Câu hỏi ${json['id']} phải có ít nhất 2 phương án trả lời.',
      );
    }
    if (correctIndex < 0 || correctIndex >= options.length) {
      throw FormatException(
        'Câu hỏi ${json['id']} có correctIndex=$correctIndex nằm ngoài phạm vi.',
      );
    }
    final type = QuizQuestionType.fromWire(json['type'] as String);
    final ttsText = json['ttsText'] as String?;
    if (type == QuizQuestionType.listenChoice &&
        (ttsText == null || ttsText.trim().isEmpty)) {
      throw FormatException(
        'Câu hỏi nghe ${json['id']} bắt buộc phải có ttsText.',
      );
    }
    return QuizQuestion(
      id: json['id'] as String,
      type: type,
      level: QuizLevel.fromWire(json['level'] as String),
      promptVi: json['promptVi'] as String,
      hanzi: json['hanzi'] as String?,
      pinyin: json['pinyin'] as String?,
      ttsText: ttsText,
      options: options,
      correctIndex: correctIndex,
      explanationVi: json['explanationVi'] as String? ?? '',
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'type': type.wire,
    'level': level.wire,
    'promptVi': promptVi,
    'hanzi': hanzi,
    'pinyin': pinyin,
    'ttsText': ttsText,
    'options': options,
    'correctIndex': correctIndex,
    'explanationVi': explanationVi,
  };

  static List<QuizQuestion> listFromJsonString(String raw) {
    final decoded = jsonDecode(raw) as Map<String, dynamic>;
    final list = decoded['questions'] as List<dynamic>;
    return [
      for (final item in list)
        QuizQuestion.fromJson(item as Map<String, dynamic>),
    ];
  }
}

import 'dart:convert';
import 'package:flutter/services.dart';

import '../../../../core/contracts/lesson_repository.dart';
import '../../../../core/contracts/speech_services.dart';
import 'pinyin_syllables.dart';

/// Bộ chuyển đổi Hán tự sang Pinyin và xử lý biến điệu theo CC-CEDICT.
/// Chủ sở hữu: Khanh (#12)
class CedictPinyinService implements PinyinService {
  final LessonRepository _lessons;
  Map<String, String>? _dict;

  CedictPinyinService(this._lessons);

  static const List<String> _digits = ['零', '一', '二', '三', '四', '五', '六', '七', '八', '九'];

  /// Đọc từng chữ số (dùng cho số điện thoại, số có 0 ở đầu, phần thập phân).
  static String _readDigits(String digits) => digits.split('').map((d) => _digits[int.parse(d)]).join();

  /// Đọc số 0..9999 theo giá trị: 23 → 二十三, 105 → 一百零五, 1010 → 一千零一十.
  /// [omitLeadingOneTen]: 10..19 đứng đầu đọc 十… thay vì 一十… (sau 万 thì giữ 一十).
  static String _readUnder10000(int n, {bool omitLeadingOneTen = true}) {
    if (n == 0) return _digits[0];
    const units = ['千', '百', '十', ''];
    final parts = [n ~/ 1000, n ~/ 100 % 10, n ~/ 10 % 10, n % 10];
    final out = StringBuffer();
    var started = false;
    var zeroPending = false;
    for (var k = 0; k < 4; k++) {
      final d = parts[k];
      if (d == 0) {
        if (started) zeroPending = true;
        continue;
      }
      if (zeroPending) {
        out.write(_digits[0]);
        zeroPending = false;
      }
      if (units[k] == '十' && d == 1 && !started && omitLeadingOneTen) {
        out.write('十');
      } else if (units[k] == '千' && d == 2) {
        out.write('两千'); // 2000 → 两千, không nói 二千
      } else {
        out.write('${_digits[d]}${units[k]}');
      }
      started = true;
    }
    return out.toString();
  }

  /// Đọc số nguyên theo cách nói tiếng Trung (#12).
  /// Số có 0 ở đầu (mã, số điện thoại) hoặc dài hơn 8 chữ số thì đọc từng chữ số.
  static String readNumber(String digits) {
    if ((digits.length > 1 && digits.startsWith('0')) || digits.length > 8) {
      return _readDigits(digits);
    }
    final n = int.parse(digits);
    if (n < 10000) return _readUnder10000(n);
    final high = n ~/ 10000;
    final low = n % 10000;
    final out = StringBuffer('${high == 2 ? '两' : _readUnder10000(high)}万');
    if (low > 0) {
      if (low < 1000) out.write(_digits[0]);
      out.write(_readUnder10000(low, omitLeadingOneTen: false));
    }
    return out.toString();
  }

  /// Giờ đọc theo giá trị, riêng 2 giờ là 两点.
  static String _readHour(String h) => int.parse(h) == 2 ? '两' : readNumber(int.parse(h).toString());

  /// Phút/giây: 05 → 零五, 30 → 三十, 00 → 零 (8:00:20 → 八点零分二十秒).
  static String _readMinute(String m) {
    final n = int.parse(m);
    if (n == 0) return _digits[0];
    return n < 10 ? '${_digits[0]}${_digits[n]}' : readNumber(n.toString());
  }

  /// Chuẩn hoá câu mẫu trước khi tra pinyin: chuyển chữ số sang Hán tự theo ngữ cảnh (#12)
  /// rồi bỏ dấu câu. Thứ tự các bước quan trọng: dạng đặc biệt (ngày, giờ, số điện thoại,
  /// năm, số mục) phải xử lý trước khi đọc số đếm.
  static String normalize(String input) {
    var text = input.trim();

    // Lookahead dùng (?!\d|\.\d) thay vì (?![\d.]): dấu chấm cuối câu không chặn việc nhận dạng
    // (我有3.5. vẫn là 三点五), chỉ dấu chấm có chữ số theo sau mới coi là cùng một số.

    // 0. Dấu phẩy phân cách hàng nghìn: 1,000 → 1000, 12,500 → 12500 (mỗi nhóm đúng 3 chữ số).
    //    Danh sách kiểu 1,2,3 không bị gộp. Hạn chế đã biết: danh sách số 3 chữ số viết liền bằng
    //    dấu phẩy ASCII (100,200,300) sẽ bị gộp thành một số; câu mẫu tiếng Trung thường dùng 、/，
    //    nên ít gặp, muốn đọc từng số thì viết 100、200、300.
    text = text.replaceAllMapped(
      RegExp(r'(?<![\d,.])\d{1,3}(?:,\d{3})+(?!\d|,\d)'),
      (m) => m[0]!.replaceAll(',', ''),
    );

    // 1. Ngày: 2026-11-28 / 2026/11/28 / 2026.11.28 → 二零二六年十一月二十八日
    text = text.replaceAllMapped(
      RegExp(r'(?<![\d.\-/])(\d{4})[-/.](\d{1,2})[-/.](\d{1,2})(?!\d|[.\-/]\d)'),
      (m) {
        final month = int.parse(m[2]!), day = int.parse(m[3]!);
        if (month < 1 || month > 12 || day < 1 || day > 31) return m[0]!;
        return '${_readDigits(m[1]!)}年${readNumber('$month')}月${readNumber('$day')}日';
      },
    );

    // 2. Giờ: 10:30 → 十点三十分, 10:05 → 十点零五分, 2:00 → 两点, 8:15:20 → 八点十五分二十秒.
    //    Không khớp một phần của dãy dài hơn (10:30:456). Tỉ số (比分 3:10) đọc là 三比十.
    text = text.replaceAllMapped(
      RegExp(r'(?<![\d:：])(\d{1,2})[:：](\d{2})(?:[:：](\d{2}))?(?![:：]?\d)'),
      (m) {
        if (RegExp(r'比分?\s*$').hasMatch(m.input.substring(0, m.start))) {
          if (m[3] != null) return m[0]!.replaceAll(RegExp(r'[:：]'), ' ');
          return '${readNumber(int.parse(m[1]!).toString())}比${readNumber(int.parse(m[2]!).toString())}';
        }
        final h = int.parse(m[1]!), min = int.parse(m[2]!), sec = m[3] == null ? 0 : int.parse(m[3]!);
        // 24:00 hợp lệ, 24:30 / 25:00 / phút hoặc giây > 59 thì không phải giờ
        // Không phải giờ hợp lệ: giữ các số tách rời bằng khoảng trắng (24:30 → 二十四 三十),
        // không để bước 7 đọc dính liền thành một cụm.
        if (h > 24 || min > 59 || sec > 59 || (h == 24 && (min > 0 || sec > 0))) {
          return m[0]!.replaceAll(RegExp(r'[:：]'), ' ');
        }
        final out = StringBuffer('${_readHour(m[1]!)}点');
        // Giây bằng 00 thì bỏ: 10:30:00 → 十点三十分, 10:00:00 → 十点
        if (min > 0 || sec > 0) out.write('${_readMinute(m[2]!)}分');
        if (sec > 0) out.write('${_readMinute(m[3]!)}秒');
        return out.toString();
      },
    );

    // 3. Số điện thoại: nhóm đầu là "0" + ít nhất 1 chữ số hoặc "+" + ít nhất 2 chữ số, các nhóm
    //    sau tách bằng "-", "." hoặc MỘT dấu cách: 091-234-5678 / 091.234.5678 / +84912345678
    //    → đọc từng chữ số (bỏ dấu +). Tổng số chữ số phải giống số điện thoại thật: bắt đầu bằng 0
    //    thì 9–11 chữ số, bắt đầu bằng + thì 9–15 (E.164). Dãy số đếm (1000 2000 3000,
    //    0 1000 2000 3000, 05 1000 2000 3000) hoặc xuống dòng không bị coi là số điện thoại.
    //    "+" ngay sau chữ số (3+84912345) là phép cộng, không phải đầu số điện thoại.
    text = text.replaceAllMapped(
      RegExp(r'(?<![\d.+])(?:\+\d{2,}|0\d+)(?:[-. ]\d+)*(?!\d|\.\d)'),
      (m) {
        final digits = m[0]!.replaceAll(RegExp(r'[-. +]'), '');
        final maxLen = m[0]!.startsWith('+') ? 15 : 11;
        return digits.length >= 9 && digits.length <= maxLen ? _readDigits(digits) : m[0]!;
      },
    );

    // 4. Năm: 2026年 → 二零二六年 (đọc từng chữ số)
    text = text.replaceAllMapped(RegExp(r'(?<!\d)(\d{4})(?=年)'), (m) => _readDigits(m[1]!));

    // 5. Số mục / phiên bản có từ 2 dấu chấm: 1.2.3 → 一点二点三
    text = text.replaceAllMapped(
      RegExp(r'(?<![\d.])\d+(?:\.\d+){2,}(?!\d|\.\d)'),
      (m) => m[0]!.split('.').map(readNumber).join('点'),
    );

    // 6. Số thập phân: 3.5 → 三点五 (phần sau dấu chấm đọc từng chữ số)
    text = text.replaceAllMapped(
      RegExp(r'(?<![\d.])(\d+)\.(\d+)(?!\d|\.\d)'),
      (m) => '${readNumber(m[1]!)}点${_readDigits(m[2]!)}',
    );

    // 6b. Phép cộng giữa hai số: 3+5 → 3加5. Dấu + còn sót lại (không có số hai bên) bị bỏ
    //     cùng dấu câu, không gửi đi tra pinyin.
    text = text.replaceAll(RegExp(r'(?<=\d)\s*[+＋]\s*(?=\d)'), '加');
    // Dấu bằng giữa hai số: 3+5=8 → 3加5等于8. Dấu = còn sót bị bỏ cùng dấu câu.
    text = text.replaceAll(RegExp(r'(?<=\d)\s*[=＝]\s*(?=\d)'), '等于');

    // 7. Còn lại: số đếm theo giá trị
    text = text.replaceAllMapped(RegExp(r'\d+'), (m) => readNumber(m[0]!));
    final punctRegex = RegExp(r"""[，。！？、；：“”‘’（）《》〈〉【】…—.,!?;:()\[\]"'\-+＋=＝]""");
    return text.replaceAll(punctRegex, '').replaceAll(RegExp(r'\s+'), ' ').trim();
  }

  Future<void> _ensureLoaded() async {
    if (_dict != null) return;
    final dict = <String, String>{};

    // 1. Nạp từ điển CC-CEDICT Compact từ asset
    try {
      final jsonStr = await rootBundle.loadString('assets/data/cc_cedict_compact.json');
      final data = jsonDecode(jsonStr) as Map<String, dynamic>;
      final rawDict = data['dictionary'] as Map<String, dynamic>?;
      if (rawDict != null) {
        rawDict.forEach((k, v) {
          dict[k] = (v as String).toLowerCase().trim();
        });
      }
    } catch (_) {
      // Fallback khi chạy unit test thuần túy không có asset bundle
    }

    // 2. Bổ sung từ vựng từ các bài học
    try {
      final allLessons = await _lessons.lessons();
      for (final l in allLessons) {
        for (final w in l.words) {
          dict[w.hanzi] = splitPinyinByHanzi(w.hanzi, w.pinyin);
        }
      }
      _addSingleCharacters(dict, {for (final l in allLessons) for (final w in l.words) w.hanzi});
    } catch (_) {}

    // 3. Fallback tích hợp sẵn đảm bảo luôn có đủ từ vựng cơ bản và từng chữ đơn
    final fallbackDict = {
      '你好': 'nǐ hǎo', '您好': 'nín hǎo', '谢谢': 'xiè xie', '不客气': 'bú kè qi',
      '再见': 'zài jiàn', '对不起': 'duì bu qǐ', '没关系': 'méi guān xi', '请问': 'qǐng wèn',
      '中国': 'zhōng guó', '北京': 'běi jīng', '汉语': 'hàn yǔ', '老师': 'lǎo shī',
      '学生': 'xué sheng', '朋友': 'péng you', '爸爸': 'bà ba', '妈妈': 'mā ma',
      '今天': 'jīn tiān', '明天': 'míng tiān', '昨天': 'zuó tiān', '现在': 'xiàn zài',
      '喜欢': 'xǐ huan', '认识': 'rèn shi', '高兴': 'gāo xìng', '喝水': 'hē shuǐ',
      '吃米饭': 'chī mǐ fàn', '看书': 'kàn shū', '去学校': 'qù xué xiào',
      '买东西': 'mǎi dōng xi', '打电话': 'dǎ diàn huà', '听音乐': 'tīng yīn yuè',
      '一共': 'yī gòng', '一天': 'yī tiān', '不是': 'bù shì', '不用': 'bù yòng',
      '猫': 'māo', '狗': 'gǒu', '茶': 'chá', '喝茶': 'hē chá', '苹果': 'píng guǒ',
      '火车': 'huǒ chē', '水饺': 'shuǐ jiǎo', '饺子': 'jiǎo zi', '便宜': 'pián yi',
      '几': 'jǐ', '什么': 'shén me', '多少': 'duō shao', '怎么': 'zěn me',
      '一': 'yī', '二': 'èr', '三': 'sān', '四': 'sì', '五': 'wǔ',
      '六': 'liù', '七': 'qī', '八': 'bā', '九': 'jiǔ', '十': 'shí',
      '好': 'hǎo', '大': 'dà', '小': 'xiǎo', '多': 'duō', '少': 'shǎo',
      '冷': 'lěng', '热': 'rè', '快': 'kuài', '慢': 'màn',
      '我': 'wǒ', '你': 'nǐ', '他': 'tā', '她': 'tā', '我们': 'wǒmen',
      '是': 'shì', '有': 'yǒu', '在': 'zài', '不': 'bù', '没': 'méi',
      '想': 'xiǎng', '能': 'néng', '会': 'huì', '可以': 'kěyǐ', '做': 'zuò',
      '天': 'tiān', '年': 'nián', '起': 'qǐ', '看': 'kàn', '个': 'gè', '岁': 'suì',
      '零': 'líng', '两': 'liǎng', '百': 'bǎi', '千': 'qiān', '万': 'wàn',
      '点': 'diǎn', '分': 'fēn', '秒': 'miǎo', '月': 'yuè', '日': 'rì',
      // Chữ có trong màn luyện viết nhưng chỉ gặp ở câu ví dụ, không nằm trong từ vựng nào.
      '王': 'wáng', '东': 'dōng', '思': 'sī', '已': 'yǐ', '经': 'jīng', '兴': 'xìng',
      '顶': 'dǐng', '双': 'shuāng', '蓝': 'lán', '黑': 'hēi', '园': 'yuán', '外': 'wài',
      '正': 'zhèng', '戴': 'dài', '把': 'bǎ', '主': 'zhǔ', '放': 'fàng', '博': 'bó',
      '物': 'wù', '活': 'huó', '赛': 'sài', '祝': 'zhù', '健': 'jiàn', '康': 'kāng',
      '按': 'àn', '码': 'mǎ',
      '加': 'jiā', '比': 'bǐ', '等于': 'děng yú', '等': 'děng', '于': 'yú',
    };
    fallbackDict.forEach((k, v) {
      dict.putIfAbsent(k, () => v);
    });

    _dict = dict;
  }

  /// Cách đọc từng chữ suy ra từ các từ đã học (爷爷 yé ye → 爷 yé), để màn luyện viết hiện được
  /// pinyin của mọi chữ trong bài. Ưu tiên âm có thanh điệu hơn thanh nhẹ, không ghi đè từ điển.
  static void _addSingleCharacters(Map<String, String> dict, Set<String> words) {
    final toned = RegExp('[āáǎàēéěèīíǐìōóǒòūúǔùǖǘǚǜ]');
    final found = <String, String>{};
    for (final word in words) {
      final syllables = dict[word]!.split(' ');
      if (word.length < 2 || syllables.length != word.length) continue;
      for (var i = 0; i < word.length; i++) {
        final known = found[word[i]];
        if (known == null || (!toned.hasMatch(known) && toned.hasMatch(syllables[i]))) {
          found[word[i]] = syllables[i];
        }
      }
    }
    found.forEach((char, syllable) => dict.putIfAbsent(char, () => syllable));
  }

  @override
  Future<String> toPinyin(String hanzi, {bool applySandhi = false}) async {
    await _ensureLoaded();
    final clean = normalize(hanzi);
    final dict = _dict!;
    final hanziList = <String>[];
    final pinyinList = <String>[];

    var i = 0;
    while (i < clean.length) {
      if (clean[i] == ' ') {
        i++;
        continue;
      }

      var matched = false;
      // Khớp từ dài nhất trước (từ 4 chữ xuống 1 chữ)
      for (var len = 4; len >= 1; len--) {
        if (i + len <= clean.length) {
          final sub = clean.substring(i, i + len);
          final p = dict[sub];
          if (p != null) {
            final syls = p.split(RegExp(r'\s+'));
            if (syls.length == sub.length) {
              for (var k = 0; k < sub.length; k++) {
                hanziList.add(sub[k]);
                pinyinList.add(syls[k]);
              }
            } else {
              for (var k = 0; k < sub.length; k++) {
                final ch = sub[k];
                hanziList.add(ch);
                pinyinList.add(dict[ch] ?? (k < syls.length ? syls[k] : '?'));
              }
            }
            i += len;
            matched = true;
            break;
          }
        }
      }

      // Nếu không khớp cụm từ, tra theo từng chữ đơn
      if (!matched) {
        final ch = clean[i];
        final p = dict[ch];
        hanziList.add(ch);
        pinyinList.add(p ?? (RegExp(r'[\u4e00-\u9fff]').hasMatch(ch) ? '?' : ch));
        i++;
      }
    }

    if (applySandhi) {
      _applySandhiRules(hanziList, pinyinList);
    }

    return pinyinList.join(' ');
  }

  void _applySandhiRules(List<String> hanziList, List<String> pinyinList) {
    if (hanziList.length != pinyinList.length) return;
    final n = hanziList.length;

    // 1. Biến điệu hai thanh 3 liền nhau: thanh 3 trước chuyển sang thanh 2
    for (var i = 0; i < n - 1; i++) {
      final p1 = pinyinList[i];
      final p2 = pinyinList[i + 1];
      if (_hasTone3(p1) && _hasTone3(p2)) {
        pinyinList[i] = _changeToTone2(p1);
      }
    }

    // 2. Biến điệu chữ 不:
    // - Đứng trước thanh 4: đọc thành bú (thanh 2)
    // - Ở giữa cấu trúc lặp lại động từ (A 不 A): đọc thanh nhẹ bu
    for (var i = 0; i < n; i++) {
      if (hanziList[i] == '不') {
        if (i > 0 && i < n - 1 && hanziList[i - 1] == hanziList[i + 1]) {
          pinyinList[i] = 'bu';
        } else if (i < n - 1 && _hasTone4(pinyinList[i + 1])) {
          pinyinList[i] = 'bú';
        }
      }
    }

    // 3. Biến điệu chữ 一:
    // - Ở giữa cấu trúc lặp lại động từ (A 一 A): đọc thanh nhẹ yi
    // - Đứng trước thanh 4: đọc thành yí (thanh 2)
    // - Đứng trước thanh 1, 2, 3: đọc thành yì (thanh 4)
    for (var i = 0; i < n; i++) {
      if (hanziList[i] == '一') {
        if (i > 0 && i < n - 1 && hanziList[i - 1] == hanziList[i + 1]) {
          pinyinList[i] = 'yi';
        } else if (i < n - 1) {
          final next = pinyinList[i + 1];
          if (_hasTone4(next)) {
            pinyinList[i] = 'yí';
          } else if (_hasTone1(next) || _hasTone2(next) || _hasTone3(next)) {
            pinyinList[i] = 'yì';
          }
        }
      }
    }
  }

  bool _hasTone1(String p) => RegExp(r'[āēīōūǖ]').hasMatch(p);
  bool _hasTone2(String p) => RegExp(r'[áéíóúǘ]').hasMatch(p);
  bool _hasTone3(String p) => RegExp(r'[ǎěǐǒǔǚ]').hasMatch(p);
  bool _hasTone4(String p) => RegExp(r'[àèìòùǜ]').hasMatch(p);

  int getToneNumber(String p) {
    if (_hasTone1(p)) return 1;
    if (_hasTone2(p)) return 2;
    if (_hasTone3(p)) return 3;
    if (_hasTone4(p)) return 4;
    return 5;
  }

  String _changeToTone2(String p) {
    return p
        .replaceAll('ǎ', 'á')
        .replaceAll('ě', 'é')
        .replaceAll('ǐ', 'í')
        .replaceAll('ǒ', 'ó')
        .replaceAll('ǔ', 'ú')
        .replaceAll('ǚ', 'ǘ');
  }

  String removeToneMarks(String p) {
    return p
        .replaceAll(RegExp(r'[āáǎà]'), 'a')
        .replaceAll(RegExp(r'[ēéěè]'), 'e')
        .replaceAll(RegExp(r'[īíǐì]'), 'i')
        .replaceAll(RegExp(r'[ōóǒò]'), 'o')
        .replaceAll(RegExp(r'[ūúǔù]'), 'u')
        .replaceAll(RegExp(r'[ǖǘǚǜ]'), 'ü');
  }
}

import 'package:chailish/core/contracts/lesson_repository.dart';
import 'package:chailish/features/pronunciation/engine/pinyin_syllables.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('tách pinyin viết liền thành từng âm tiết', () {
    const cases = {
      ('学生', 'xuésheng'): 'xué sheng',
      ('你好', 'nǐ hǎo'): 'nǐ hǎo',
      ('中国', 'Zhōngguó'): 'zhōng guó',
      ('女儿', "nǚ'ér"): 'nǚ ér',
      ('可爱', "kě'ài"): 'kě ài',
      ('儿子', 'érzi'): 'ér zi',
      ('蛋糕', 'dàngāo'): 'dàn gāo',
      ('便宜', 'piányi'): 'pián yi',
      ('出租车', 'chūzūchē'): 'chū zū chē',
      ('公共汽车', 'gōnggòng qìchē'): 'gōng gòng qì chē',
      ('这儿', 'zhèr'): 'zhè r',
    };
    cases.forEach((input, expected) => expect(splitPinyinByHanzi(input.$1, input.$2), expected));
  });

  test('không tách được thì giữ nguyên', () {
    expect(splitPinyinByHanzi('学生', 'abcxyz'), 'abcxyz');
    expect(splitPinyinByHanzi('你好', ''), '');
  });

  test('mọi từ trong bài học đều tách đúng một âm tiết cho mỗi chữ', () async {
    final hanzi = RegExp(r'[\u4e00-\u9fff]');
    final wrong = [
      for (final lesson in await AssetLessonRepository().lessons())
        for (final word in lesson.words)
          if (splitPinyinByHanzi(word.hanzi, word.pinyin).split(' ').length != hanzi.allMatches(word.hanzi).length)
            '${word.hanzi} ${word.pinyin}',
    ];
    expect(wrong, isEmpty);
  });
}

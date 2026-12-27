/// Mọi âm tiết Pinyin không dấu thanh (gồm cả `r` của vần 儿 hoá).
final Set<String> _syllables =
    '''
a ai an ang ao ba bai ban bang bao bei ben beng bi bian biao bie bin bing bo bu ca cai can cang cao ce cen ceng
cha chai chan chang chao che chen cheng chi chong chou chu chua chuai chuan chuang chui chun chuo ci cong cou cu
cuan cui cun cuo da dai dan dang dao de dei den deng di dian diao die ding diu dong dou du duan dui dun duo e ei en
eng er fa fan fang fei fen feng fo fou fu ga gai gan gang gao ge gei gen geng gong gou gu gua guai guan guang gui
gun guo ha hai han hang hao he hei hen heng hong hou hu hua huai huan huang hui hun huo ji jia jian jiang jiao jie
jin jing jiong jiu ju juan jue jun ka kai kan kang kao ke kei ken keng kong kou ku kua kuai kuan kuang kui kun kuo
la lai lan lang lao le lei leng li lia lian liang liao lie lin ling liu long lou lu luan lun luo lü lüe ma mai man
mang mao me mei men meng mi mian miao mie min ming miu mo mou mu na nai nan nang nao ne nei nen neng ni nian niang
niao nie nin ning niu nong nou nu nuan nuo nü nüe o ou pa pai pan pang pao pei pen peng pi pian piao pie pin ping po
pou pu qi qia qian qiang qiao qie qin qing qiong qiu qu quan que qun r ran rang rao re ren reng ri rong rou ru rua
ruan rui run ruo sa sai san sang sao se sen seng sha shai shan shang shao she shei shen sheng shi shou shu shua
shuai shuan shuang shui shun shuo si song sou su suan sui sun suo ta tai tan tang tao te teng ti tian tiao tie ting
tong tou tu tuan tui tun tuo wa wai wan wang wei wen weng wo wu xi xia xian xiang xiao xie xin xing xiong xiu xu
xuan xue xun ya yan yang yao ye yi yin ying yo yong you yu yuan yue yun za zai zan zang zao ze zei zen zeng zha zhai
zhan zhang zhao zhe zhei zhen zheng zhi zhong zhou zhu zhua zhuai zhuan zhuang zhui zhun zhuo zi zong zou zu zuan
zui zun zuo
'''
        .split(RegExp(r'\s+'))
        .where((s) => s.isNotEmpty)
        .toSet();

const _toneless = {
  'ā': 'a', 'á': 'a', 'ǎ': 'a', 'à': 'a', 'ē': 'e', 'é': 'e', 'ě': 'e', 'è': 'e', //
  'ī': 'i', 'í': 'i', 'ǐ': 'i', 'ì': 'i', 'ō': 'o', 'ó': 'o', 'ǒ': 'o', 'ò': 'o',
  'ū': 'u', 'ú': 'u', 'ǔ': 'u', 'ù': 'u', 'ǖ': 'ü', 'ǘ': 'ü', 'ǚ': 'ü', 'ǜ': 'ü',
};

final _hanzi = RegExp(r'[\u3400-\u4dbf\u4e00-\u9fff]');

/// Tách pinyin viết liền trong bài học (`xuésheng`) thành từng âm tiết (`xué sheng`),
/// mỗi chữ Hán một âm tiết, để chấm phát âm so khớp được theo từng chữ.
///
/// Không tách được đúng số chữ thì trả lại chuỗi gốc (viết thường).
String splitPinyinByHanzi(String hanzi, String pinyin) {
  final source = pinyin.trim().toLowerCase();
  final count = _hanzi.allMatches(hanzi).length;
  final chunks = source.split(RegExp(r"[\s'’]+")).where((c) => c.isNotEmpty).toList();
  if (count == 0 || chunks.isEmpty || chunks.length == count) return chunks.join(' ');

  List<String>? split(int chunk, int start, int left) {
    if (chunk == chunks.length) return left == 0 ? const [] : null;
    final text = chunks[chunk];
    if (start == text.length) return split(chunk + 1, 0, left);
    if (left == 0) return null;
    for (var end = (start + 6).clamp(0, text.length); end > start; end--) {
      final part = text.substring(start, end);
      final plain = part.split('').map((c) => _toneless[c] ?? c).join();
      if (!_syllables.contains(plain)) continue;
      // Chính tả Pinyin: âm tiết bắt đầu bằng a/o/e ở giữa từ phải có dấu cách âm (kě'ài).
      if (start > 0 && 'aoe'.contains(plain[0])) continue;
      final rest = split(chunk, end, left - 1);
      if (rest != null) return [part, ...rest];
    }
    return null;
  }

  return (split(0, 0, count) ?? chunks).join(' ');
}

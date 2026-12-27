import 'dart:async';

import 'package:chailish/core/contracts/speech_services.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('pickChineseLocale (#11)', () {
    test('ưu tiên zh-CN / cmn-Hans', () {
      expect(pickChineseLocale(['en_US', 'zh_TW', 'zh_CN']), 'zh_CN');
      expect(pickChineseLocale(['vi-VN', 'cmn-Hans-CN']), 'cmn-Hans-CN');
    });

    test('không có zh-CN thì dùng locale tiếng Trung khác', () {
      expect(pickChineseLocale(['en-US', 'zh-TW']), 'zh-TW');
    });

    test('máy không có gói tiếng Trung trả null, không lấy locale đầu tiên', () {
      expect(pickChineseLocale(['en-US', 'vi-VN']), isNull);
    });

    test('máy không liệt kê locale thì vẫn thử zh-CN', () {
      expect(pickChineseLocale([]), 'zh-CN');
    });

    test('Android chỉ trả đúng ngôn ngữ của máy nghĩa là không liệt kê được, vẫn thử zh-CN', () {
      expect(pickChineseLocale(['en_US']), 'zh-CN');
    });
  });
  group('ChineseLocaleGate (re-review PR #73)', () {
    test('cài gói tiếng Trung xong, lần bấm mic sau dùng được ngay (không phải tắt app)', () async {
      var ids = ['en-US', 'vi-VN'];
      var calls = 0;
      final gate = ChineseLocaleGate(() async {
        calls++;
        return ids;
      })
        ..start();

      expect(await gate.isMissing(), isTrue);
      expect(await gate.isMissing(), isTrue, reason: 'chưa cài thì vẫn báo thiếu');

      ids = ['en-US', 'zh-CN']; // người dùng vào Cài đặt tải gói tiếng Trung
      expect(await gate.isMissing(), isFalse);
      expect(gate.locale, 'zh-CN');
      expect(calls, 3);

      // Đã có gói thì không truy vấn lại ở các lần bấm mic sau
      expect(await gate.isMissing(), isFalse);
      expect(calls, 3);
    });

    test('recognizer báo error_language_unavailable thì lần bấm mic sau kiểm tra lại', () async {
      var calls = 0;
      final gate = ChineseLocaleGate(() async {
        calls++;
        return calls == 1 ? ['en-US', 'zh-CN'] : ['en-US', 'vi-VN'];
      })
        ..start();
      expect(await gate.isMissing(), isFalse);

      gate.markMissing(); // lỗi từ recognizer khi đang nghe
      expect(await gate.isMissing(), isTrue);
      expect(calls, 2);
      expect(kSpeechLanguageUnavailableErrors, contains('error_language_unavailable'));
    });

    test('markMissing() không bị lượt kiểm tra đầu (đang chạy) ghi đè', () async {
      final slow = Completer<List<String>>();
      var calls = 0;
      final gate = ChineseLocaleGate(() {
        calls++;
        return calls == 1 ? slow.future : Future.value(['en-US', 'vi-VN']);
      })
        ..start();

      // Recognizer báo error_language_unavailable trước khi locales() lần đầu trả về
      gate.markMissing();
      slow.complete(['en-US', 'zh-CN']); // kết quả cũ, không được đặt lại _missing = false
      await Future<void>.delayed(Duration.zero);

      expect(await gate.isMissing(), isTrue);
      expect(calls, 2, reason: 'lần bấm sau kiểm tra lại locales() hiện tại');
    });

    test('locales() treo thì chỉ lần bấm mic đầu chờ timeout, các lần sau không chờ lại', () async {
      final never = Completer<List<String>>();
      final gate = ChineseLocaleGate(() => never.future, timeout: const Duration(milliseconds: 200))
        ..start();

      final sw = Stopwatch()..start();
      expect(await gate.isMissing(), isFalse);
      expect(sw.elapsedMilliseconds, greaterThanOrEqualTo(150));

      sw.reset();
      expect(await gate.isMissing(), isFalse);
      expect(sw.elapsedMilliseconds, lessThan(100));
    });
  });

  group('chọn engine đọc tiếng Trung', () {
    Future<(bool, List<String>)> run(String current, List<String> engines, Set<String> chinese) async {
      var active = current;
      final tried = <String>[];
      final found = await useChineseTtsEngine(
        supportsChinese: () async => chinese.contains(active),
        engines: () async => engines,
        setEngine: (e) async {
          tried.add(e);
          if (e == 'broken.google') throw StateError('engine hỏng');
          active = e;
        },
      );
      return (found, tried);
    }

    test('engine mặc định đọc được thì không đổi', () async {
      final (found, tried) = await run('google', ['samsung', 'google'], {'google'});
      expect(found, isTrue);
      expect(tried, isEmpty);
    });

    test('engine mặc định không có tiếng Trung thì chuyển sang Google', () async {
      final (found, tried) = await run('samsung', ['samsung', 'com.google.tts'], {'com.google.tts'});
      expect(found, isTrue);
      expect(tried, ['com.google.tts']);
    });

    test('engine hỏng thì thử engine khác, không có engine nào thì báo false', () async {
      final (found, tried) = await run('samsung', ['samsung', 'broken.google'], {});
      expect(found, isFalse);
      expect(tried, ['broken.google', 'samsung']);
    });
  });

  testWidgets('máy không có bộ đọc nào: chuẩn bị và đọc mẫu vẫn xong, không treo màn hình', (tester) async {
    const channel = MethodChannel('flutter_tts');
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (call) {
      return switch (call.method) {
        'speak' => Completer<Object?>().future, // plugin giữ lệnh chờ engine, không bao giờ trả lời
        'isLanguageAvailable' => Future.value(false),
        'getEngines' => Future.value(<Object?>[]),
        _ => Future.value(1),
      };
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));

    final tts = FlutterTtsService();
    var ready = false;
    var spoken = false;
    unawaited(tts.initialize().then((_) => ready = true));
    await tester.pump(const Duration(seconds: 4));
    await tester.pump(const Duration(seconds: 1));
    expect(ready, isTrue);

    unawaited(tts.speak('你好').then((_) => spoken = true));
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 4));
    expect(spoken, isTrue);
  });
}

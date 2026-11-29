import 'dart:convert';
import 'dart:io';

import 'package:chailish/core/contracts/lesson_repository.dart';
import 'package:chailish/core/network/api_client.dart';
import 'package:chailish/core/storage/secure_storage_service.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

Map<String, dynamic> _lesson({
  int serverId = 7,
  int contentVersion = 1,
  String id = 'hsk1-greetings-01',
  String level = 'HSK1',
  int order = 1,
  String title = 'Chào hỏi cơ bản',
}) => {
  'serverId': serverId,
  'schemaVersion': 1,
  'contentVersion': contentVersion,
  'id': id,
  'level': level,
  'order': order,
  'title': title,
  'topic': 'chào hỏi',
  'description': 'Làm quen với lời chào.',
  'vocabulary': [
    {
      'id': 'ni-hao',
      'hanzi': '你好',
      'pinyin': 'nǐ hǎo',
      'hanViet': 'nhĩ hảo',
      'meaningVi': 'xin chào',
      'example': {
        'hanzi': '你好！',
        'pinyin': 'Nǐ hǎo!',
        'meaningVi': 'Xin chào!',
      },
    },
  ],
  'grammarPoints': [],
  'aiScenario': {
    'aiRole': 'Bạn mới',
    'learnerRole': 'Người học',
    'situation': 'Gặp nhau lần đầu.',
    'openingLine': '你好！',
  },
};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  FlutterSecureStorage.setMockInitialValues({});

  test(
    'loads a full catalog snapshot and replaces removed or updated lessons',
    () async {
      final requests = <http.Request>[];
      var requestCount = 0;
      final api = ApiClient(
        baseUrl: 'http://example.test/api',
        storage: SecureStorageService(const FlutterSecureStorage()),
        client: MockClient((request) async {
          requests.add(request);
          requestCount++;
          if (requestCount == 1) {
            return http.Response(
              jsonEncode([
                _lesson(
                  serverId: 20,
                  contentVersion: 3,
                  id: 'hsk2-family-01',
                  level: 'HSK2',
                  order: 1,
                  title: 'HSK2',
                ),
                _lesson(
                  serverId: 7,
                  id: 'hsk1-greetings-01',
                  level: 'HSK1',
                  order: 1,
                ),
                _lesson(
                  serverId: 1,
                  id: 'pinyin-tones-01',
                  level: 'PINYIN',
                  order: 1,
                  title: 'Pinyin',
                ),
              ]),
              200,
              headers: {'content-type': 'application/json'},
            );
          }
          return http.Response(
            jsonEncode([
              _lesson(serverId: 7, title: 'Chào hỏi cơ bản mới'),
              _lesson(
                serverId: 30,
                id: 'hsk1-new-01',
                order: 3,
                title: 'Bài mới',
              ),
            ]),
            200,
            headers: {'content-type': 'application/json'},
          );
        }),
      );
      final repository = ApiLessonRepository(api);

      final initial = await repository.lessons();
      expect(initial.map((l) => l.level).toList(), ['PINYIN', 'HSK1', 'HSK2']);
      expect(initial[1].id, 7);
      expect(initial[1].code, 'hsk1-greetings-01');
      expect(initial[1].words.single.key, 'hsk1-greetings-01/ni-hao');
      expect(requests[0].url.queryParameters, isEmpty);

      expect(await repository.lessons(), initial);
      expect(requests, hasLength(1));
      repository.invalidateCache();
      final updated = await repository.lessons();
      expect(updated.map((lesson) => lesson.id), [7, 30]);
      expect(updated.first.title, 'Chào hỏi cơ bản mới');
      expect(requests[1].url.queryParameters, isEmpty);
      expect((await repository.lessonById(7))?.title, 'Chào hỏi cơ bản mới');
      expect(requests.length, 2);
    },
  );

  test(
    'lessonById caches hit without preventing later full catalog load',
    () async {
      final requests = <http.Request>[];
      final api = ApiClient(
        baseUrl: 'http://example.test/api',
        storage: SecureStorageService(const FlutterSecureStorage()),
        client: MockClient((request) async {
          requests.add(request);
          if (request.url.path.endsWith('/404')) {
            return http.Response(jsonEncode({'detail': 'not found'}), 404);
          }
          if (request.url.path.endsWith('/7')) {
            return http.Response(
              jsonEncode(_lesson(serverId: 7, contentVersion: 2)),
              200,
              headers: {'content-type': 'application/json'},
            );
          }
          return http.Response(
            jsonEncode([
              _lesson(serverId: 7, contentVersion: 3),
              _lesson(
                serverId: 8,
                id: 'hsk1-family-02',
                order: 2,
                contentVersion: 1,
              ),
            ]),
            200,
            headers: {'content-type': 'application/json'},
          );
        }),
      );
      final repository = ApiLessonRepository(api);

      expect((await repository.lessonById(7))?.id, 7);
      expect(await repository.lessonById(404), isNull);

      final all = await repository.lessons();
      expect(all.map((l) => l.id).toList(), [7, 8]);
      expect(requests.last.url.queryParameters, isEmpty);
    },
  );

  test(
    'falls back to AssetLessonRepository when offline and cache is empty',
    () async {
      final api = ApiClient(
        baseUrl: 'http://example.test/api',
        storage: SecureStorageService(const FlutterSecureStorage()),
        client: MockClient((_) async => throw const SocketException('offline')),
      );
      final repository = ApiLessonRepository(
        api,
        fallback: AssetLessonRepository(),
      );

      final lessons = await repository.lessons();
      expect(lessons, isNotEmpty);
      expect(lessons.first.code, 'hsk1-greetings-01');
    },
  );

  test(
    'uses the complete local fallback when API fails after caching one lesson',
    () async {
      var online = true;
      final api = ApiClient(
        baseUrl: 'http://example.test/api',
        storage: SecureStorageService(const FlutterSecureStorage()),
        client: MockClient((request) async {
          if (!online) throw const SocketException('offline');
          if (request.url.path.endsWith('/7')) {
            return http.Response(
              jsonEncode(_lesson(serverId: 7)),
              200,
              headers: {'content-type': 'application/json'},
            );
          }
          return http.Response(
            '[]',
            200,
            headers: {'content-type': 'application/json'},
          );
        }),
      );
      final repository = ApiLessonRepository(
        api,
        fallback: AssetLessonRepository(),
      );

      expect((await repository.lessonById(7))?.id, 7);
      online = false;
      final offline = await repository.lessons();
      expect(offline.length, greaterThan(1));
      expect(offline.first.code, 'hsk1-greetings-01');
    },
  );

  test('uses local fallback for malformed API payload', () async {
    final api = ApiClient(
      baseUrl: 'http://example.test/api',
      storage: SecureStorageService(const FlutterSecureStorage()),
      client: MockClient(
        (_) async => http.Response('<html>proxy error</html>', 200),
      ),
    );
    final repository = ApiLessonRepository(
      api,
      fallback: AssetLessonRepository(),
    );

    final lessons = await repository.lessons();
    expect(lessons, isNotEmpty);
    expect(lessons.first.code, 'hsk1-greetings-01');
  });

  test(
    'uses local fallback when API lesson fields have invalid types',
    () async {
      final malformed = _lesson()..['title'] = null;
      final api = ApiClient(
        baseUrl: 'http://example.test/api',
        storage: SecureStorageService(const FlutterSecureStorage()),
        client: MockClient(
          (_) async => http.Response.bytes(
            utf8.encode(jsonEncode([malformed])),
            200,
            headers: {'content-type': 'application/json'},
          ),
        ),
      );
      final repository = ApiLessonRepository(
        api,
        fallback: AssetLessonRepository(),
      );

      final lessons = await repository.lessons();

      expect(lessons, isNotEmpty);
      expect(lessons.first.code, 'hsk1-greetings-01');
    },
  );

  test('uses local fallback when the server has not been seeded', () async {
    final api = ApiClient(
      baseUrl: 'http://example.test/api',
      storage: SecureStorageService(const FlutterSecureStorage()),
      client: MockClient((_) async => http.Response('[]', 200)),
    );
    final repository = ApiLessonRepository(
      api,
      fallback: AssetLessonRepository(),
    );

    final lessons = await repository.lessons();
    expect(lessons, isNotEmpty);
    expect(lessons.first.code, 'hsk1-greetings-01');
  });

  test(
    'keeps a non-empty snapshot when the API later returns an empty list',
    () async {
      var requestCount = 0;
      final api = ApiClient(
        baseUrl: 'http://example.test/api',
        storage: SecureStorageService(const FlutterSecureStorage()),
        client: MockClient((_) async {
          requestCount++;
          return http.Response(
            requestCount == 1 ? jsonEncode([_lesson(serverId: 7)]) : '[]',
            200,
            headers: {'content-type': 'application/json'},
          );
        }),
      );
      final repository = ApiLessonRepository(api);

      final initial = await repository.lessons();
      repository.invalidateCache();
      final afterEmptyResponse = await repository.lessons();

      expect(initial, hasLength(1));
      expect(afterEmptyResponse.single.code, 'hsk1-greetings-01');
      expect(requestCount, 2);
    },
  );

  test('retries API after a short fallback snapshot TTL expires', () async {
    var now = DateTime(2026, 1, 1);
    var online = false;
    var requestCount = 0;
    final api = ApiClient(
      baseUrl: 'http://example.test/api',
      storage: SecureStorageService(const FlutterSecureStorage()),
      client: MockClient((_) async {
        requestCount++;
        if (!online) throw const SocketException('offline');
        return http.Response(
          jsonEncode([_lesson(serverId: 99, title: 'API đã hoạt động')]),
          200,
          headers: {'content-type': 'application/json'},
        );
      }),
    );
    final repository = ApiLessonRepository(
      api,
      fallback: AssetLessonRepository(),
      clock: () => now,
    );

    expect((await repository.lessons()).first.title, isNot('API đã hoạt động'));
    online = true;
    now = now.add(const Duration(seconds: 31));

    final refreshed = await repository.lessons();

    expect(requestCount, 2);
    expect(refreshed.single.title, 'API đã hoạt động');
  });

  test(
    'resolves fallback lesson ids against the fallback after an empty snapshot',
    () async {
      final requests = <http.Request>[];
      final api = ApiClient(
        baseUrl: 'http://example.test/api',
        storage: SecureStorageService(const FlutterSecureStorage()),
        client: MockClient((request) async {
          requests.add(request);
          return http.Response('[]', 200);
        }),
      );
      final repository = ApiLessonRepository(
        api,
        fallback: AssetLessonRepository(),
      );

      final fallbackLessons = await repository.lessons();
      final result = await repository.lessonById(fallbackLessons.first.id);

      expect(result?.code, fallbackLessons.first.code);
      expect(requests, hasLength(1));
      expect(requests.single.url.path, '/api/lessons');
    },
  );

  test(
    'does not resolve a fallback id to a different seeded server lesson',
    () async {
      final api = ApiClient(
        baseUrl: 'http://example.test/api',
        storage: SecureStorageService(const FlutterSecureStorage()),
        client: MockClient(
          (_) async => http.Response(
            jsonEncode([_lesson(serverId: 99)]),
            200,
            headers: {'content-type': 'application/json'},
          ),
        ),
      );
      final repository = ApiLessonRepository(
        api,
        fallback: AssetLessonRepository(),
      );

      expect(await repository.lessons(), hasLength(1));
      expect(await repository.lessonById(1), isNull);
    },
  );
}

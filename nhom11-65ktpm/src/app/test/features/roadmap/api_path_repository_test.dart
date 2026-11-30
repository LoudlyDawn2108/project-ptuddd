import 'dart:convert';
import 'dart:io';

import 'package:chailish/core/contracts/contracts.dart';
import 'package:chailish/core/contracts/fakes/fake_path_repository.dart';
import 'package:chailish/core/network/api_client.dart';
import 'package:chailish/core/storage/secure_storage_service.dart';
import 'package:chailish/features/roadmap/data/api_path_repository.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

Map<String, dynamic> _samplePathPayload({
  bool stageTestCompleted = false,
  double? stageTestScore,
}) {
  return {
    'stages': [
      {
        'id': 2,
        'code': 'hsk2-stage-2',
        'title': 'HSK 2 - Nâng cao',
        'description': 'Các bài học HSK2.',
        'level': 'HSK2',
        'order_index': 2,
        'nodes': [
          {
            'id': 201,
            'title': 'Gia đình HSK2',
            'order_index': 1,
            'node_type': 'lesson',
            'lesson_id': 16,
            'status': stageTestCompleted ? 'available' : 'locked',
            'best_score': null,
            'stars': 0,
            'xp_reward': 20,
            'attempts_count': 0,
          },
          {
            'id': 202,
            'title': 'Kiểm tra cuối chặng',
            'order_index': 2,
            'node_type': 'stage_test',
            'lesson_id': null,
            'status': 'locked',
            'best_score': null,
            'stars': 0,
            'xp_reward': 50,
            'attempts_count': 0,
          },
        ],
      },
      {
        'id': 1,
        'code': 'hsk1-stage-1',
        'title': 'HSK 1 - Khởi động',
        'description': 'Các bài học HSK1.',
        'level': 'HSK1',
        'order_index': 1,
        'nodes': [
          {
            'id': 101,
            'title': 'Chào hỏi cơ bản',
            'order_index': 1,
            'node_type': 'lesson',
            'lesson_id': 1,
            'status': 'completed',
            'best_score': 95.0,
            'stars': 3,
            'xp_reward': 20,
            'attempts_count': 1,
          },
          {
            'id': 102,
            'title': 'Kiểm tra cuối chặng',
            'order_index': 2,
            'node_type': 'stage_test',
            'lesson_id': null,
            'status': stageTestCompleted ? 'completed' : 'available',
            'best_score': stageTestScore,
            'stars': stageTestCompleted ? 2 : 0,
            'xp_reward': 50,
            'attempts_count': stageTestCompleted ? 1 : 0,
          },
        ],
      },
    ],
    'next_node_id': stageTestCompleted ? 201 : 102,
    'total_nodes': 4,
    'completed_nodes': stageTestCompleted ? 2 : 1,
  };
}

class _FakeLessons implements LessonRepository {
  @override
  Future<List<Lesson>> lessons() async => const [
        Lesson(
          id: 1,
          code: 'hsk1-greetings-01',
          level: 'HSK1',
          order: 1,
          title: 'Chào hỏi cục bộ',
          words: [
            Word(
              code: 'ni-hao',
              hanzi: '你好',
              pinyin: 'nǐ hǎo',
              meaningVi: 'xin chào',
              lessonCode: 'hsk1-greetings-01',
            ),
          ],
        ),
        Lesson(
          id: 2,
          code: 'hsk2-family-01',
          level: 'HSK2',
          order: 1,
          title: 'Gia đình cục bộ',
          words: [
            Word(
              code: 'jia',
              hanzi: '家',
              pinyin: 'jiā',
              meaningVi: 'nhà',
              lessonCode: 'hsk2-family-01',
            ),
          ],
        ),
      ];

  @override
  Future<Lesson?> lessonById(int id) async => null;

  @override
  Future<Lesson?> lessonByCode(String code) async => null;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late SecureStorageService storage;

  setUp(() {
    FlutterSecureStorage.setMockInitialValues({});
    storage = SecureStorageService(const FlutterSecureStorage());
  });

  test('parses GET /path PathOut JSON into PathMap, PathStage, and PathNode', () async {
    await storage.saveToken('access-token-123');
    final requests = <http.Request>[];
    final api = ApiClient(
      baseUrl: 'http://example.test/api',
      storage: storage,
      client: MockClient((request) async {
        requests.add(request);
        return http.Response.bytes(
          utf8.encode(jsonEncode(_samplePathPayload())),
          200,
          headers: {'content-type': 'application/json'},
        );
      }),
    );

    final repo = ApiPathRepository(
      api,
      FakePathRepository(_FakeLessons(), const []),
    );
    final map = await repo.loadPath();

    expect(requests, hasLength(1));
    expect(requests.single.method, 'GET');
    expect(requests.single.url.path, '/api/path');
    expect(requests.single.headers['Authorization'], 'Bearer access-token-123');

    expect(map.totalNodes, 4);
    expect(map.completedNodes, 1);
    expect(map.nextNodeId, 102);
    expect(map.nextNode()?.id, 102);
    expect(map.stages.map((s) => s.level), ['HSK1', 'HSK2']);
    expect(map.stages.map((s) => s.order), [1, 2]);

    final hsk1 = map.stages[0];
    expect(hsk1.id, 1);
    expect(hsk1.title, 'HSK 1 - Khởi động');
    expect(hsk1.nodes, hasLength(2));
    expect(hsk1.nodes[0].status, NodeStatus.completed);
    expect(hsk1.nodes[0].bestScore, 95.0);
    expect(hsk1.nodes[0].stars, 3);
    expect(hsk1.nodes[0].lessonId, 1);
    expect(hsk1.nodes[0].xpReward, 20);

    expect(hsk1.nodes[1].status, NodeStatus.available);
    expect(hsk1.nodes[1].lessonId, isNull);
    expect(hsk1.nodes[1].xpReward, 50);

    expect(map.stages[1].nodes.first.status, NodeStatus.locked);
  });

  test('completeNode sends POST /path/nodes/{id}/complete and parses updated PathOut', () async {
    await storage.saveToken('access-token-123');
    final requests = <http.Request>[];
    final api = ApiClient(
      baseUrl: 'http://example.test/api',
      storage: storage,
      client: MockClient((request) async {
        requests.add(request);
        return http.Response.bytes(
          utf8.encode(
            jsonEncode(
              _samplePathPayload(stageTestCompleted: true, stageTestScore: 88),
            ),
          ),
          200,
          headers: {'content-type': 'application/json'},
        );
      }),
    );

    final repo = ApiPathRepository(
      api,
      FakePathRepository(_FakeLessons(), const []),
    );
    final updated = await repo.completeNode(102, score: 88);

    expect(requests, hasLength(1));
    expect(requests.single.method, 'POST');
    expect(requests.single.url.path, '/api/path/nodes/102/complete');
    expect(jsonDecode(requests.single.body), {'score': 88.0});

    expect(updated.completedNodes, 2);
    expect(updated.nextNodeId, 201);
    expect(updated.stages[0].nodes[1].status, NodeStatus.completed);
    expect(updated.stages[0].nodes[1].bestScore, 88.0);
    expect(updated.stages[0].nodes[1].stars, 2);
    expect(updated.stages[1].nodes[0].status, NodeStatus.available);
  });

  test('falls back to FakePathRepository without HTTP call when unauthenticated', () async {
    final requests = <http.Request>[];
    final api = ApiClient(
      baseUrl: 'http://example.test/api',
      storage: storage,
      client: MockClient((request) async {
        requests.add(request);
        return http.Response('{}', 200);
      }),
    );

    final repo = ApiPathRepository(
      api,
      FakePathRepository(_FakeLessons(), [
        LearningEvent(
          type: LearningEventType.lessonCompleted,
          refId: 'hsk1-greetings-01',
          score: 90,
        ),
      ]),
    );

    final map = await repo.loadPath();
    final afterComplete = await repo.completeNode(999, score: 100);

    expect(requests, isEmpty);
    expect(map.stages.map((s) => s.level), ['HSK1', 'HSK2']);
    expect(map.stages[0].nodes.first.title, 'Chào hỏi cục bộ');
    expect(map.stages[0].nodes.first.status, NodeStatus.completed);
    expect(map.stages[0].nodes.last.title, 'Kiểm tra cuối chặng');
    expect(afterComplete.stages[0].nodes.last.status, NodeStatus.available);
  });

  test('falls back to FakePathRepository when offline on loadPath and completeNode', () async {
    await storage.saveToken('access-token-123');
    final api = ApiClient(
      baseUrl: 'http://example.test/api',
      storage: storage,
      client: MockClient((_) async => throw const SocketException('offline')),
    );

    final repo = ApiPathRepository(
      api,
      FakePathRepository(_FakeLessons(), const []),
    );

    final map = await repo.loadPath();
    final afterComplete = await repo.completeNode(102);

    expect(map.stages, hasLength(2));
    expect(map.stages.first.nodes.first.title, 'Chào hỏi cục bộ');
    expect(map.stages.first.nodes.first.status, NodeStatus.available);
    expect(afterComplete.stages.first.nodes.first.title, 'Chào hỏi cục bộ');
  });

  test('falls back to FakePathRepository on API error or malformed payload', () async {
    await storage.saveToken('access-token-123');
    var returnMalformed = false;
    final api = ApiClient(
      baseUrl: 'http://example.test/api',
      storage: storage,
      client: MockClient((_) async {
        if (returnMalformed) {
          return http.Response('{"stages": "invalid"}', 200);
        }
        return http.Response(jsonEncode({'detail': 'server error'}), 500);
      }),
    );

    final repo = ApiPathRepository(
      api,
      FakePathRepository(_FakeLessons(), const []),
    );

    final fromError = await repo.loadPath();
    expect(fromError.stages.first.nodes.first.title, 'Chào hỏi cục bộ');

    returnMalformed = true;
    final fromMalformed = await repo.loadPath();
    expect(fromMalformed.stages.first.nodes.first.title, 'Chào hỏi cục bộ');
  });

  test('throws when no fallback is provided and unauthenticated or offline', () async {
    final api = ApiClient(
      baseUrl: 'http://example.test/api',
      storage: storage,
      client: MockClient((_) async => throw const SocketException('offline')),
    );
    final repo = ApiPathRepository(api);

    await expectLater(repo.loadPath(), throwsA(isA<UnauthorizedException>()));

    await storage.saveToken('access-token-123');
    await expectLater(repo.loadPath(), throwsA(isA<NetworkException>()));
  });

  test('pathRepositoryProvider selects ApiPathRepository when FAKE_DATA is false', () {
    final container = ProviderContainer();
    addTearDown(container.dispose);

    final repo = container.read(pathRepositoryProvider);
    if (AppConfig.fakeData) {
      expect(repo, isA<FakePathRepository>());
      expect(repo, isA<FakeImplementation>());
    } else {
      expect(repo, isA<ApiPathRepository>());
      expect(repo, isNot(isA<FakeImplementation>()));
    }
  });
}

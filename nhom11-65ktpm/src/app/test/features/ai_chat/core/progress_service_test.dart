import 'dart:async';
import 'dart:convert';

import 'package:chailish/core/constants/app_constants.dart';
import 'package:chailish/core/contracts/auth_repository.dart';
import 'package:chailish/core/contracts/models/learning_event.dart';
import 'package:chailish/core/contracts/models/user_profile.dart';
import 'package:chailish/core/contracts/outbox.dart';
import 'package:chailish/core/contracts/progress_service.dart';
import 'package:chailish/core/network/api_client.dart';
import 'package:chailish/core/storage/secure_storage_service.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('pulls all event history in pages without a 90-day cutoff', () async {
    FlutterSecureStorage.setMockInitialValues({
      AppConstants.tokenKey: 'access-token',
    });
    final requests = <http.Request>[];
    final api = ApiClient(
      baseUrl: 'http://example.test/api',
      storage: SecureStorageService(const FlutterSecureStorage()),
      client: MockClient((request) async {
        requests.add(request);
        final beforeId = request.url.queryParameters['before_id'];
        final events = beforeId == null
            ? List.generate(1000, (index) => _eventJson('event-$index'))
            : [_eventJson('event-1000')];
        return http.Response(
          jsonEncode(events),
          200,
          headers: {'content-type': 'application/json'},
        );
      }),
    );
    final outbox = MemoryOutbox(api);
    final service = LocalProgressService(outbox, api);

    final added = await service.pullFromServer();

    expect(added, 1001);
    expect(service.events, hasLength(1001));
    expect(requests, hasLength(2));
    expect(
      requests.first.url.queryParameters.containsKey('before_id'),
      isFalse,
    );
    expect(requests.last.url.queryParameters['before_id'], 'event-999');
    expect(
      DateTime.parse(requests.last.url.queryParameters['before_occurred_at']!)
          .toUtc(),
      DateTime.utc(2026, 1, 1),
    );
    expect(
      requests.every(
        (request) =>
            !request.url.queryParameters.containsKey('since') &&
            !request.url.queryParameters.containsKey('since_synced_at'),
      ),
      isTrue,
    );
    expect(service.hasCompleteServerHistory, isTrue);

    service.dispose();
    outbox.dispose();
  });

  test('retries a failed history page once with the same cursor', () async {
    FlutterSecureStorage.setMockInitialValues({
      AppConstants.tokenKey: 'access-token',
    });
    final requests = <http.Request>[];
    var attempt = 0;
    final api = ApiClient(
      baseUrl: 'http://example.test/api',
      storage: SecureStorageService(const FlutterSecureStorage()),
      client: MockClient((request) async {
        requests.add(request);
        attempt++;
        if (attempt == 1) return http.Response('temporarily unavailable', 503);
        return http.Response(
          jsonEncode([_eventJson('event-1')]),
          200,
          headers: {'content-type': 'application/json'},
        );
      }),
    );
    final outbox = MemoryOutbox(api);
    final service = LocalProgressService(outbox, api);

    final stopwatch = Stopwatch()..start();
    expect(await service.pullFromServer(), 1);
    stopwatch.stop();
    expect(requests, hasLength(2));
    expect(requests[0].url.query, requests[1].url.query);
    expect(
      stopwatch.elapsed,
      greaterThanOrEqualTo(const Duration(milliseconds: 450)),
    );
    expect(service.hasCompleteServerHistory, isTrue);

    service.dispose();
    outbox.dispose();
  });

  test('uses a per-account server watermark for later history pulls', () async {
    FlutterSecureStorage.setMockInitialValues({
      AppConstants.tokenKey: 'access-token',
    });
    final requests = <http.Request>[];
    final firstEvent = _eventJson('first-event');
    final secondEvent = {
      ..._eventJson('second-event'),
      'occurred_at': DateTime.utc(2026, 1, 2).toIso8601String(),
      'synced_at': DateTime.utc(2026, 1, 2).toIso8601String(),
    };
    final otherAccountEvent = _eventJson('other-account-event');
    final api = ApiClient(
      baseUrl: 'http://example.test/api',
      storage: SecureStorageService(const FlutterSecureStorage()),
      client: MockClient((request) async {
        requests.add(request);
        final List<Map<String, dynamic>> responseEvents;
        if (request.url.queryParameters.containsKey('since_synced_at')) {
          responseEvents = [firstEvent, secondEvent];
        } else if (requests.length == 1) {
          responseEvents = [firstEvent];
        } else {
          responseEvents = [otherAccountEvent];
        }
        return http.Response(
          jsonEncode(responseEvents),
          200,
          headers: {'content-type': 'application/json'},
        );
      }),
    );
    final outbox = MemoryOutbox(api);
    final service = LocalProgressService(outbox, api);

    expect(await service.pullFromServer(accountId: 'user-a'), 1);
    service.resetServerHistory();
    expect(await service.pullFromServer(accountId: 'user-a'), 1);

    expect(requests.first.url.queryParameters.containsKey('since'), isFalse);
    expect(
      requests.first.url.queryParameters.containsKey('since_synced_at'),
      isFalse,
    );
    expect(
      requests.last.url.queryParameters['since_synced_at'],
      DateTime.utc(2026, 1, 1).toIso8601String(),
    );

    expect(await service.pullFromServer(accountId: 'user-a'), 0);
    expect(
      requests.last.url.queryParameters['since_synced_at'],
      DateTime.utc(2026, 1, 2).toIso8601String(),
    );

    expect(await service.pullFromServer(accountId: 'user-b'), 1);
    expect(requests.last.url.queryParameters.containsKey('since'), isFalse);
    expect(
      requests.last.url.queryParameters.containsKey('since_synced_at'),
      isFalse,
    );
    expect(service.events, hasLength(3));

    service.dispose();
    outbox.dispose();
  });

  test('server history replaces a matching local event', () async {
    FlutterSecureStorage.setMockInitialValues({
      AppConstants.tokenKey: 'access-token',
    });
    const eventId = 'same-event';
    final serverEvent = {
      ..._eventJson(eventId),
      'xp': 0,
      'synced_at': DateTime.utc(2026, 2, 1).toIso8601String(),
    };
    final api = ApiClient(
      baseUrl: 'http://example.test/api',
      storage: SecureStorageService(const FlutterSecureStorage()),
      client: MockClient(
        (_) async => http.Response(
          jsonEncode([serverEvent]),
          200,
          headers: {'content-type': 'application/json'},
        ),
      ),
    );
    final outbox = MemoryOutbox(api);
    final service = LocalProgressService(outbox, api);
    await service.addAll([
      LearningEvent(
        id: eventId,
        type: LearningEventType.lessonCompleted,
        xp: 20,
        score: 85,
        refId: 'hsk1-greetings-01',
      ),
    ]);

    expect(await service.pullFromServer(accountId: 'user-a'), 0);
    expect(service.events.single.xp, 0);
    expect(service.events.single.syncedAt, DateTime.utc(2026, 2, 1).toLocal());

    service.dispose();
    outbox.dispose();
  });

  test('a day-limited pull does not count as complete history', () async {
    FlutterSecureStorage.setMockInitialValues({
      AppConstants.tokenKey: 'access-token',
    });
    final api = ApiClient(
      baseUrl: 'http://example.test/api',
      storage: SecureStorageService(const FlutterSecureStorage()),
      client: MockClient(
        (_) async => http.Response(
          jsonEncode([_eventJson('recent-event')]),
          200,
          headers: {'content-type': 'application/json'},
        ),
      ),
    );
    final outbox = MemoryOutbox(api);
    final service = LocalProgressService(outbox, api);

    await service.pullFromServer(days: 30);

    expect(service.hasCompleteServerHistory, isFalse);

    service.dispose();
    outbox.dispose();
  });

  test(
    'does not mark a partial history pull complete after retry fails',
    () async {
      FlutterSecureStorage.setMockInitialValues({
        AppConstants.tokenKey: 'access-token',
      });
      final requests = <http.Request>[];
      final api = ApiClient(
        baseUrl: 'http://example.test/api',
        storage: SecureStorageService(const FlutterSecureStorage()),
        client: MockClient((request) async {
          requests.add(request);
          if (request.url.queryParameters.containsKey('before_id')) {
            return http.Response('temporarily unavailable', 503);
          }
          return http.Response(
            jsonEncode(
              List.generate(1000, (index) => _eventJson('event-$index')),
            ),
            200,
            headers: {'content-type': 'application/json'},
          );
        }),
      );
      final outbox = MemoryOutbox(api);
      final service = LocalProgressService(outbox, api);

      expect(await service.pullFromServer(), 1000);
      expect(service.events, hasLength(1000));
      expect(requests, hasLength(3));
      expect(requests[1].url.query, requests[2].url.query);
      expect(service.hasCompleteServerHistory, isFalse);

      service.dispose();
      outbox.dispose();
    },
  );

  test(
    'emits local history immediately and pulls after a later login',
    () async {
      final event = LearningEvent(
        type: LearningEventType.lessonCompleted,
        refId: 'hsk1-greetings-01',
        score: 85,
      );
      final service = _TrackingProgressService([event]);
      final container = ProviderContainer(
        overrides: [
          progressServiceProvider.overrideWithValue(service),
          currentUserProvider.overrideWith(
            (ref) async => ref.watch(_testAuthUserProvider),
          ),
        ],
      );
      final subscription = container.listen(learningEventsProvider, (_, _) {});
      addTearDown(subscription.close);
      addTearDown(container.dispose);

      expect(await container.read(learningEventsProvider.future), [event]);
      expect(service.pullCount, 0);

      container
          .read(_testAuthUserProvider.notifier)
          .setUser(
            const UserProfile(
              id: 'user-id',
              email: 'learner@example.test',
              fullName: 'Learner',
            ),
          );
      await container.read(currentUserProvider.future);
      await Future<void>.delayed(Duration.zero);

      expect(service.pullCount, 1);
      expect(service.accountIds, ['user-id']);
    },
  );
}

Map<String, dynamic> _eventJson(String id) => {
  'id': id,
  'type': 'lesson_completed',
  'occurred_at': DateTime.utc(2026, 1, 1).toIso8601String(),
  'synced_at': DateTime.utc(2026, 1, 1).toIso8601String(),
  'xp': 20,
  'duration_sec': 60,
  'score': 85,
  'ref_id': 'hsk1-greetings-01',
  'data': null,
};

final _testAuthUserProvider =
    NotifierProvider<_TestAuthUserNotifier, UserProfile?>(
      _TestAuthUserNotifier.new,
    );

class _TestAuthUserNotifier extends Notifier<UserProfile?> {
  @override
  UserProfile? build() => null;

  void setUser(UserProfile? user) => state = user;
}

class _TrackingProgressService implements ProgressService {
  final List<LearningEvent> _events;
  final _changes = StreamController<List<LearningEvent>>.broadcast();
  int pullCount = 0;
  final accountIds = <String?>[];

  _TrackingProgressService(this._events);

  @override
  bool get hasCompleteServerHistory => false;

  @override
  void resetServerHistory() {}

  @override
  List<LearningEvent> get events => List.unmodifiable(_events);

  @override
  Stream<List<LearningEvent>> get changes => _changes.stream;

  @override
  Future<void> record(LearningEvent event) async {
    _events.add(event);
    _changes.add(events);
  }

  @override
  Future<int> pullFromServer({int? days, String? accountId}) async {
    pullCount++;
    accountIds.add(accountId);
    return 0;
  }

  @override
  Future<void> addAll(
    Iterable<LearningEvent> events, {
    bool sync = false,
  }) async {
    _events.addAll(events);
    _changes.add(this.events);
  }

  @override
  void clearLocal() {
    _events.clear();
    _changes.add(events);
  }
}

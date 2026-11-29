import 'dart:convert';

import 'package:chailish/core/constants/app_constants.dart';
import 'package:chailish/core/contracts/outbox.dart';
import 'package:chailish/core/contracts/progress_service.dart';
import 'package:chailish/core/network/api_client.dart';
import 'package:chailish/core/storage/secure_storage_service.dart';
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
        final offset = int.parse(request.url.queryParameters['offset']!);
        final events = offset == 0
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
    expect(requests.first.url.queryParameters['offset'], '0');
    expect(requests.last.url.queryParameters['offset'], '1000');
    expect(requests.every((request) => !request.url.queryParameters.containsKey('since')), isTrue);

    service.dispose();
    outbox.dispose();
  });
}

Map<String, dynamic> _eventJson(String id) => {
  'id': id,
  'type': 'lesson_completed',
  'occurred_at': DateTime.utc(2026, 1, 1).toIso8601String(),
  'xp': 20,
  'duration_sec': 60,
  'score': 85,
  'ref_id': 'hsk1-greetings-01',
  'data': null,
};

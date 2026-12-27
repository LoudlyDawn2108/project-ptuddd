import 'dart:convert';
import 'dart:io';

import 'package:chailish/core/contracts/auth_repository.dart';
import 'package:chailish/core/network/api_client.dart';
import 'package:chailish/core/storage/secure_storage_service.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late SecureStorageService storage;
  late Future<http.Response> Function() respond;
  late AuthRepository auth;

  setUp(() async {
    FlutterSecureStorage.setMockInitialValues({});
    storage = SecureStorageService(const FlutterSecureStorage());
    await storage.saveToken('t');
    auth = AuthRepository(
      ApiClient(baseUrl: 'http://localhost/api', storage: storage, client: MockClient((_) => respond())),
      storage,
    );
  });

  Future<http.Response> profile() async => http.Response.bytes(
    utf8.encode(jsonEncode({'id': 'u1', 'email': 'a@b.c', 'full_name': 'Lan', 'daily_goal_minutes': 20, 'placement_done': true})),
    200,
  );

  test('mất mạng thì dùng hồ sơ lưu lần gần nhất', () async {
    respond = profile;
    await auth.currentUser();

    respond = () => throw const SocketException('mất mạng');
    final offline = await auth.currentUser();
    expect(offline?.id, 'u1');
    expect(offline?.shownName, 'Lan');
    expect(offline?.dailyGoalMinutes, 20);
    expect(offline?.placementDone, isTrue);
  });

  test('chưa từng tải hồ sơ thì vẫn báo lỗi mạng', () async {
    respond = () => throw const SocketException('mất mạng');
    await expectLater(auth.currentUser(), throwsA(isA<NetworkException>()));
  });

  test('phiên hết hạn thì không dùng hồ sơ cũ và xoá khỏi máy', () async {
    respond = profile;
    await auth.currentUser();

    respond = () async => http.Response('{"detail": "expired"}', 401);
    expect(await auth.currentUser(), isNull);

    await storage.saveToken('t2');
    respond = () => throw const SocketException('mất mạng');
    await expectLater(auth.currentUser(), throwsA(isA<NetworkException>()));
  });
}

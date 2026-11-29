import 'dart:io';

import 'package:chailish/core/contracts/models/user_profile.dart';
import 'package:chailish/core/storage/database_helper.dart';
import 'package:chailish/core/storage/local_user_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  const sampleUser = UserProfile(
    id: 'user-1',
    email: 'demo@chailish.dev',
    fullName: 'Nguyen Van A',
    displayName: 'TieuLong',
    avatarUrl: 'https://example.com/a.png',
    level: 'HSK1',
    dailyGoalMinutes: 20,
    xpTotal: 350,
    placementDone: true,
  );

  group('LocalUserRepository', () {
    late DatabaseHelper databaseHelper;
    late LocalUserRepository repository;

    setUp(() {
      databaseHelper = DatabaseHelper(
        databaseOpener: () => databaseFactory.openDatabase(inMemoryDatabasePath),
      );
      repository = LocalUserRepository(databaseHelper);
    });

    tearDown(() async {
      await databaseHelper.close();
    });

    test('saveProfile và getRecord lưu đầy đủ UserProfile + cài đặt', () async {
      await repository.saveProfile(
        sampleUser,
        reminderTime: '20:30',
        scoringMode: 'preferOnline',
      );

      final record = await repository.getRecord('user-1');
      expect(record, isNotNull);
      expect(record!.profile.id, 'user-1');
      expect(record.profile.email, 'demo@chailish.dev');
      expect(record.profile.fullName, 'Nguyen Van A');
      expect(record.profile.displayName, 'TieuLong');
      expect(record.profile.avatarUrl, 'https://example.com/a.png');
      expect(record.profile.level, 'HSK1');
      expect(record.profile.dailyGoalMinutes, 20);
      expect(record.profile.xpTotal, 350);
      expect(record.profile.placementDone, isTrue);
      expect(record.reminderTime, '20:30');
      expect(record.scoringMode, 'preferOnline');
    });

    test('saveProfile giữ nguyên reminder_time và scoring_mode khi cập nhật hồ sơ', () async {
      await repository.saveProfile(
        sampleUser,
        reminderTime: '07:15',
        scoringMode: 'offlineOnly',
      );

      await repository.saveProfile(
        const UserProfile(
          id: 'user-1',
          email: 'demo@chailish.dev',
          fullName: 'Nguyen Van A Updated',
          xpTotal: 400,
        ),
      );

      final record = await repository.getRecord();
      expect(record?.profile.fullName, 'Nguyen Van A Updated');
      expect(record?.profile.xpTotal, 400);
      expect(record?.reminderTime, '07:15');
      expect(record?.scoringMode, 'offlineOnly');
    });

    test('updateSettings cập nhật và xoá riêng reminder_time / scoring_mode', () async {
      await repository.saveProfile(sampleUser, reminderTime: '21:00');
      await repository.updateSettings(
        userId: 'user-1',
        scoringMode: 'offlineOnly',
        clearReminderTime: true,
      );

      final record = await repository.getRecord('user-1');
      expect(record?.reminderTime, isNull);
      expect(record?.scoringMode, 'offlineOnly');
    });

    test('deleteProfile và clear xoá cache khỏi local_user', () async {
      await repository.saveProfile(sampleUser);
      await repository.saveProfile(
        const UserProfile(
          id: 'user-2',
          email: 'other@chailish.dev',
          fullName: 'Other User',
        ),
      );

      await repository.deleteProfile('user-1');
      expect(await repository.getProfile('user-1'), isNull);
      expect(await repository.getProfile('user-2'), isNotNull);

      await repository.clear();
      expect(await repository.getRecord(), isNull);
    });

    test('cache local_user tồn tại sau khi đóng và mở lại database', () async {
      final tempDir = await Directory.systemTemp.createTemp('chailish_user_');
      final dbPath = p.join(tempDir.path, 'user.db');

      final firstHelper = DatabaseHelper(
        databaseOpener: () => databaseFactory.openDatabase(dbPath),
      );
      final firstRepo = LocalUserRepository(firstHelper);
      await firstRepo.saveProfile(
        sampleUser,
        reminderTime: '19:45',
        scoringMode: 'preferOnline',
      );
      await firstHelper.close();

      final secondHelper = DatabaseHelper(
        databaseOpener: () => databaseFactory.openDatabase(dbPath),
      );
      final secondRepo = LocalUserRepository(secondHelper);

      try {
        final restored = await secondRepo.getRecord();
        expect(restored, isNotNull);
        expect(restored!.profile.email, 'demo@chailish.dev');
        expect(restored.reminderTime, '19:45');
        expect(restored.scoringMode, 'preferOnline');
      } finally {
        await secondHelper.close();
        if (await tempDir.exists()) {
          await tempDir.delete(recursive: true);
        }
      }
    });
  });
}

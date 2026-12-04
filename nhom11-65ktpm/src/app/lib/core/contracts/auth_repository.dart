import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../network/api_client.dart';
import '../storage/local_user_repository.dart';
import '../storage/secure_storage_service.dart';
import 'models/user_profile.dart';

/// Repository xử lý đăng nhập, đăng xuất và thông tin người dùng.
class AuthRepository {
  final ApiClient _api;
  final SecureStorageService _storage;
  final LocalUserRepository _localUsers;

  AuthRepository(this._api, this._storage, this._localUsers);

  Future<UserProfile> login(String email, String password) async {
    final json = await _api.post(
      '/auth/login',
      body: {
        'email': email,
        'password': password,
        'device_name': 'ChaiLish app',
      },
      requireAuth: false,
    );

    return _saveSession(json as Map<String, dynamic>);
  }

  Future<UserProfile> register({
    required String email,
    required String password,
    required String fullName,
  }) async {
    final json = await _api.post(
      '/auth/register',
      body: {
        'email': email,
        'password': password,
        'full_name': fullName,
        'device_name': 'ChaiLish app',
      },
      requireAuth: false,
    );

    return _saveSession(json as Map<String, dynamic>);
  }

  Future<void> logout() async {
    final refresh = await _storage.getRefreshToken();

    if (refresh != null) {
      try {
        await _api.post('/auth/logout', body: {'refresh_token': refresh});
      } catch (_) {
        // Dù không kết nối được server vẫn xóa phiên đăng nhập trên máy.
      }
    }

    await _storage.clearAuth();
  }

  Future<String> forgotPassword(String email) async {
    final json = await _api.post(
      '/auth/forgot-password',
      body: {'email': email.trim()},
      requireAuth: false,
    );

    return (json as Map<String, dynamic>?)?['message'] as String? ??
        'Nếu email tồn tại trong hệ thống, mã OTP đã được gửi tới hộp thư của bạn.';
  }

  Future<String> resetPassword({
    required String email,
    required String otp,
    required String newPassword,
  }) async {
    final json = await _api.post(
      '/auth/reset-password',
      body: {
        'email': email.trim(),
        'otp': otp.trim(),
        'new_password': newPassword,
      },
      requireAuth: false,
    );

    return (json as Map<String, dynamic>?)?['message'] as String? ??
        'Đặt lại mật khẩu thành công. Vui lòng đăng nhập lại.';
  }

  Future<UserProfile> updateProfile({
    String? fullName,
    String? displayName,
    bool clearDisplayName = false,
    String? avatarUrl,
    bool clearAvatarUrl = false,
    int? dailyGoalMinutes,
    String? reminderTime,
    bool clearReminderTime = false,
  }) async {
    final body = <String, dynamic>{};

    if (fullName != null) {
      body['full_name'] = fullName.trim();
    }

    if (clearDisplayName) {
      body['display_name'] = null;
    } else if (displayName != null) {
      final trimmed = displayName.trim();
      body['display_name'] = trimmed.isEmpty ? null : trimmed;
    }

    if (clearAvatarUrl) {
      body['avatar_url'] = null;
    } else if (avatarUrl != null) {
      final trimmed = avatarUrl.trim();
      body['avatar_url'] = trimmed.isEmpty ? null : trimmed;
    }

    if (dailyGoalMinutes != null) {
      body['daily_goal_minutes'] = dailyGoalMinutes;
    }

    if (clearReminderTime) {
      body['reminder_time'] = null;
    } else if (reminderTime != null) {
      body['reminder_time'] = reminderTime;
    }

    final json = await _api.patch('/me', body: body);
    final profile = UserProfile.fromJson(json as Map<String, dynamic>);

    // Chỉ cập nhật cache sau khi API cập nhật thành công.
    await _localUsers.saveProfile(
      profile,
      clearReminderTime: clearReminderTime,
    );

    return profile;
  }

  /// Lấy thông tin người dùng hiện tại.
  ///
  /// Ưu tiên lấy dữ liệu mới nhất từ API.
  /// Nếu mất kết nối mạng thì sử dụng hồ sơ đã lưu trong SQLite.
  /// Không sử dụng cache khi token hết hạn hoặc không hợp lệ.
  Future<UserProfile?> currentUser() async {
    final token = await _storage.getToken();

    if (token == null || token.isEmpty) {
      return null;
    }

    try {
      final json = await _api.get('/me') as Map<String, dynamic>;
      final profile = UserProfile.fromJson(json);

      // API thành công: cập nhật hồ sơ mới nhất vào SQLite.
      await _localUsers.saveProfile(profile);
      await _storage.saveUserId(profile.id);

      return profile;
    } on UnauthorizedException {
      // HTTP 401: phiên đăng nhập không còn hợp lệ.
      // Không dùng hồ sơ cũ để giả lập trạng thái đã đăng nhập.
      await _storage.clearAuth();
      return null;
    } on NetworkException {
      // Mất mạng: thử lấy hồ sơ đã lưu trên thiết bị.
      final userId = await _storage.getUserId();

      if (userId == null || userId.isEmpty) {
        return null;
      }

      return _localUsers.getProfile(userId);
    }
  }

  /// Lưu phiên đăng nhập và hồ sơ người dùng.
  Future<UserProfile> _saveSession(Map<String, dynamic> json) async {
    await _storage.saveToken(json['access_token'] as String);
    await _storage.saveRefreshToken(json['refresh_token'] as String);

    final user = UserProfile.fromJson(json['user'] as Map<String, dynamic>);

    await _storage.saveUserId(user.id);

    // Lưu hồ sơ ngay sau khi đăng nhập hoặc đăng ký thành công.
    await _localUsers.saveProfile(user);

    return user;
  }
}

final authRepositoryProvider = Provider<AuthRepository>(
  (ref) => AuthRepository(
    ref.watch(apiClientProvider),
    ref.watch(secureStorageProvider),
    ref.watch(localUserRepositoryProvider),
  ),
);

/// Người dùng hiện tại.
final currentUserProvider = FutureProvider<UserProfile?>(
  (ref) => ref.watch(authRepositoryProvider).currentUser(),
);

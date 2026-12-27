import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../constants/app_constants.dart';
import '../network/api_client.dart';
import '../storage/secure_storage_service.dart';
import 'models/user_profile.dart';

/// Đăng nhập / đăng xuất / người dùng hiện tại. API thật đã có (#6).
/// Chủ sở hữu màn hình: **Đệ** (#24): chỉ cần dựng UI và gọi các hàm ở đây.
class AuthRepository {
  final ApiClient _api;
  final SecureStorageService _storage;

  AuthRepository(this._api, this._storage);

  Future<UserProfile> login(String email, String password) async {
    final json = await _api.post(
      '/auth/login',
      body: {'email': email, 'password': password, 'device_name': 'ChaiLish app'},
      requireAuth: false,
    );
    return _saveSession(json as Map<String, dynamic>);
  }

  Future<UserProfile> register({required String email, required String password, required String fullName}) async {
    final json = await _api.post(
      '/auth/register',
      body: {'email': email, 'password': password, 'full_name': fullName, 'device_name': 'ChaiLish app'},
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
        // Server không gọi được vẫn xoá phiên trên máy.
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
      body: {'email': email.trim(), 'otp': otp.trim(), 'new_password': newPassword},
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
    return _remember(UserProfile.fromJson(json as Map<String, dynamic>));
  }

  /// Người dùng của token đang lưu; null nếu chưa đăng nhập / phiên hết hạn.
  /// Mất mạng hoặc server lỗi thì trả hồ sơ lưu lần gần nhất, để Trang chủ và thống kê
  /// vẫn hiện đúng tên và không phải chờ thử lại.
  Future<UserProfile?> currentUser() async {
    if ((await _storage.getToken()) == null) return null;
    try {
      return await _remember(UserProfile.fromJson(await _api.get('/me') as Map<String, dynamic>));
    } on UnauthorizedException {
      await _storage.clearAuth();
      return null;
    } on Exception {
      final cached = await _cachedProfile();
      if (cached == null) rethrow;
      return cached;
    }
  }

  Future<UserProfile> _remember(UserProfile user) async {
    try {
      await _storage.writeString(AppConstants.cachedProfileKey, jsonEncode(user.toJson()));
      // Dữ liệu học đang có trên máy chưa ghi chủ (học khi là khách, hoặc bản app cũ).
      if (await _storage.readString(AppConstants.localDataOwnerKey) == null) {
        await _storage.writeString(AppConstants.localDataOwnerKey, user.id);
      }
    } catch (_) {
      // Không lưu được bản dự phòng thì vẫn dùng hồ sơ vừa tải.
    }
    return user;
  }

  Future<UserProfile?> _cachedProfile() async {
    try {
      final raw = await _storage.readString(AppConstants.cachedProfileKey);
      return raw == null ? null : UserProfile.fromJson(jsonDecode(raw) as Map<String, dynamic>);
    } catch (_) {
      return null;
    }
  }

  Future<UserProfile> _saveSession(Map<String, dynamic> json) async {
    await _storage.saveToken(json['access_token'] as String);
    await _storage.saveRefreshToken(json['refresh_token'] as String);
    final user = UserProfile.fromJson(json['user'] as Map<String, dynamic>);
    await _storage.saveUserId(user.id);
    return _remember(user);
  }
}

final authRepositoryProvider = Provider<AuthRepository>(
  (ref) => AuthRepository(ref.watch(apiClientProvider), ref.watch(secureStorageProvider)),
);

/// Người dùng hiện tại. Sau khi đăng nhập/đăng xuất gọi `ref.invalidate(currentUserProvider)`.
final currentUserProvider = FutureProvider<UserProfile?>((ref) => ref.watch(authRepositoryProvider).currentUser());

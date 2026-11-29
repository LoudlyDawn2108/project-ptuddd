import '../../../../core/network/api_client.dart';

final _emailRegex = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');
final _letterRegex = RegExp(r'[A-Za-z]');
final _digitRegex = RegExp(r'[0-9]');
final _otpRegex = RegExp(r'^\d{6}$');

/// Bộ kiểm tra hợp lệ dùng chung cho Đăng nhập, Đăng ký và Quên mật khẩu.
class AuthValidators {
  static String? email(String? value) {
    final v = value?.trim() ?? '';
    if (v.isEmpty) return 'Vui lòng nhập email';
    if (!_emailRegex.hasMatch(v)) return 'Email không hợp lệ';
    return null;
  }

  static String? password(String? value) {
    final v = value ?? '';
    if (v.isEmpty) return 'Vui lòng nhập mật khẩu';
    if (v.length < 8) return 'Mật khẩu phải có ít nhất 8 ký tự';
    if (!_letterRegex.hasMatch(v) || !_digitRegex.hasMatch(v)) {
      return 'Mật khẩu phải gồm cả chữ và số';
    }
    return null;
  }

  static String? confirmPassword(String? value, String password) {
    if ((value ?? '').isEmpty) return 'Vui lòng xác nhận mật khẩu';
    if (value != password) return 'Mật khẩu xác nhận không khớp';
    return null;
  }

  static String? fullName(String? value) {
    final v = value?.trim() ?? '';
    if (v.isEmpty) return 'Vui lòng nhập họ tên';
    if (v.length > 120) return 'Họ tên tối đa 120 ký tự';
    return null;
  }

  static String? otp(String? value) {
    final v = value?.trim() ?? '';
    if (v.isEmpty) return 'Vui lòng nhập mã OTP';
    if (!_otpRegex.hasMatch(v)) return 'Mã OTP gồm 6 chữ số';
    return null;
  }

  static String errorMessage(Object error) {
    if (error is ApiException) return error.message;
    if (error is NetworkException) return error.message;
    return 'Đã có lỗi xảy ra. Vui lòng thử lại.';
  }
}

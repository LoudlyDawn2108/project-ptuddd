import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/constants/app_constants.dart';
import '../../../../core/contracts/auth_repository.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/glass.dart';
import '../auth_validators.dart';
import '../widgets/auth_widgets.dart';

class ForgotPasswordScreen extends ConsumerStatefulWidget {
  const ForgotPasswordScreen({super.key});

  @override
  ConsumerState<ForgotPasswordScreen> createState() => _ForgotPasswordScreenState();
}

class _ForgotPasswordScreenState extends ConsumerState<ForgotPasswordScreen> {
  final _requestFormKey = GlobalKey<FormState>();
  final _resetFormKey = GlobalKey<FormState>();
  final _emailController = TextEditingController();
  final _otpController = TextEditingController();
  final _newPasswordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();

  bool _otpSent = false;
  bool _submitting = false;
  String? _error;
  String? _infoMessage;

  @override
  void dispose() {
    _emailController.dispose();
    _otpController.dispose();
    _newPasswordController.dispose();
    _confirmPasswordController.dispose();
    super.dispose();
  }

  Future<void> _sendOtp() async {
    if (_submitting) return;
    if (!(_requestFormKey.currentState?.validate() ?? false)) return;

    setState(() {
      _submitting = true;
      _error = null;
    });

    try {
      final msg = await ref.read(authRepositoryProvider).forgotPassword(_emailController.text.trim());
      if (!mounted) return;
      setState(() {
        _otpSent = true;
        _infoMessage = msg;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = AuthValidators.errorMessage(e));
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  Future<void> _resetPassword() async {
    if (_submitting) return;
    if (!(_resetFormKey.currentState?.validate() ?? false)) return;

    setState(() {
      _submitting = true;
      _error = null;
    });

    try {
      final msg = await ref.read(authRepositoryProvider).resetPassword(
        email: _emailController.text.trim(),
        otp: _otpController.text.trim(),
        newPassword: _newPasswordController.text,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
      if (context.canPop()) {
        context.pop();
      } else {
        context.go(AppConstants.loginRoute);
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = AuthValidators.errorMessage(e));
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return GlassScaffold(
      appBar: const GlassAppBar(),
      body: Builder(
        builder: (context) {
          final pad = MediaQuery.paddingOf(context);
          return Center(
            child: SingleChildScrollView(
              padding: EdgeInsets.fromLTRB(20, pad.top + 12, 20, pad.bottom + 24),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 440),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const EntranceAnimation(
                      child: CookieIcon(icon: Icons.mark_email_read_outlined, color: AppColors.sky, size: 88, lobes: 6),
                    ),
                    const SizedBox(height: 18),
                    EntranceAnimation(
                      index: 1,
                      child: Text('Quên Mật Khẩu', style: theme.textTheme.headlineMedium),
                    ),
                    const SizedBox(height: 4),
                    EntranceAnimation(
                      index: 2,
                      child: Text(
                        _otpSent
                            ? 'Nhập mã OTP 6 chữ số đã gửi tới ${_emailController.text.trim()}'
                            : 'Nhập email đã đăng ký để nhận mã OTP đặt lại mật khẩu',
                        textAlign: TextAlign.center,
                        style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                      ),
                    ),
                    const SizedBox(height: 24),
                    EntranceAnimation(
                      index: 3,
                      child: GlassCard(
                        thick: true,
                        padding: const EdgeInsets.all(20),
                        child: _otpSent ? _buildResetStep(theme) : _buildRequestStep(),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildRequestStep() {
    return Form(
      key: _requestFormKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (_error != null) ...[
            AuthMessageBanner(message: _error!),
            const SizedBox(height: 14),
          ],
          TextFormField(
            controller: _emailController,
            enabled: !_submitting,
            keyboardType: TextInputType.emailAddress,
            textInputAction: TextInputAction.done,
            validator: AuthValidators.email,
            onFieldSubmitted: (_) => _sendOtp(),
            decoration: const InputDecoration(
              labelText: 'Email',
              prefixIcon: Icon(Icons.mail_outline),
            ),
          ),
          const SizedBox(height: 18),
          GlassButton(
            key: const Key('forgot-send-otp'),
            label: _submitting ? 'Đang gửi...' : 'Gửi Mã OTP',
            icon: _submitting ? null : Icons.send_outlined,
            prominent: true,
            expand: true,
            onPressed: _submitting ? null : _sendOtp,
          ),
        ],
      ),
    );
  }

  Widget _buildResetStep(ThemeData theme) {
    return Form(
      key: _resetFormKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (_infoMessage != null) ...[
            AuthMessageBanner(message: _infoMessage!, isError: false),
            const SizedBox(height: 12),
          ],
          if (_error != null) ...[
            AuthMessageBanner(message: _error!),
            const SizedBox(height: 12),
          ],
          TextFormField(
            controller: _otpController,
            enabled: !_submitting,
            keyboardType: TextInputType.number,
            textInputAction: TextInputAction.next,
            maxLength: 6,
            validator: AuthValidators.otp,
            decoration: const InputDecoration(
              labelText: 'Mã OTP (6 chữ số)',
              prefixIcon: Icon(Icons.pin_outlined),
              counterText: '',
            ),
          ),
          const SizedBox(height: 14),
          AuthPasswordField(
            controller: _newPasswordController,
            enabled: !_submitting,
            labelText: 'Mật khẩu mới',
            textInputAction: TextInputAction.next,
            validator: AuthValidators.password,
          ),
          const SizedBox(height: 14),
          AuthPasswordField(
            controller: _confirmPasswordController,
            enabled: !_submitting,
            labelText: 'Xác nhận mật khẩu mới',
            validator: (v) => AuthValidators.confirmPassword(v, _newPasswordController.text),
            onFieldSubmitted: (_) => _resetPassword(),
          ),
          const SizedBox(height: 18),
          GlassButton(
            key: const Key('forgot-reset-submit'),
            label: _submitting ? 'Đang cập nhật...' : 'Đặt Lại Mật Khẩu',
            icon: _submitting ? null : Icons.lock_reset_rounded,
            prominent: true,
            expand: true,
            onPressed: _submitting ? null : _resetPassword,
          ),
          const SizedBox(height: 10),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              TextButton(
                onPressed: _submitting
                    ? null
                    : () => setState(() {
                        _otpSent = false;
                        _error = null;
                        _infoMessage = null;
                      }),
                child: const Text('Đổi email'),
              ),
              TextButton(
                onPressed: _submitting ? null : _sendOtp,
                child: const Text('Gửi lại OTP'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

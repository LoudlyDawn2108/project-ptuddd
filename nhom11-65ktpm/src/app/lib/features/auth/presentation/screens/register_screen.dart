import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../application/local_account_data.dart';
import '../../../../core/constants/app_constants.dart';
import '../../../../core/contracts/auth_repository.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/glass.dart';
import '../auth_validators.dart';
import '../widgets/auth_widgets.dart';

class RegisterScreen extends ConsumerStatefulWidget {
  const RegisterScreen({super.key});

  @override
  ConsumerState<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends ConsumerState<RegisterScreen> {
  final _formKey = GlobalKey<FormState>();
  final _fullNameController = TextEditingController();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _confirmController = TextEditingController();
  bool _submitting = false;
  String? _error;

  @override
  void dispose() {
    _fullNameController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    _confirmController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_submitting) return;
    if (!(_formKey.currentState?.validate() ?? false)) return;

    setState(() {
      _submitting = true;
      _error = null;
    });

    try {
      final user = await ref.read(authRepositoryProvider).register(
        email: _emailController.text.trim(),
        password: _passwordController.text,
        fullName: _fullNameController.text.trim(),
      );
      final accountData = ref.read(localAccountDataProvider);
      await accountData.switchTo(user.id);
      ref.invalidate(currentUserProvider);
      unawaited(accountData.restore());
      if (!mounted) return;
      context.go(AppConstants.homeRoute);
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
                      child: CookieIcon(icon: Icons.person_add_outlined, color: AppColors.olive, size: 88, lobes: 9),
                    ),
                    const SizedBox(height: 18),
                    EntranceAnimation(
                      index: 1,
                      child: Text('Tạo Tài Khoản', style: theme.textTheme.headlineMedium),
                    ),
                    const SizedBox(height: 4),
                    EntranceAnimation(
                      index: 2,
                      child: Text(
                        'Đồng bộ tiến độ học và bảng xếp hạng',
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
                        child: Form(
                          key: _formKey,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              if (_error != null) ...[
                                AuthMessageBanner(message: _error!),
                                const SizedBox(height: 14),
                              ],
                              TextFormField(
                                controller: _fullNameController,
                                enabled: !_submitting,
                                textCapitalization: TextCapitalization.words,
                                textInputAction: TextInputAction.next,
                                validator: AuthValidators.fullName,
                                decoration: const InputDecoration(
                                  labelText: 'Họ và tên',
                                  prefixIcon: Icon(Icons.badge_outlined),
                                ),
                              ),
                              const SizedBox(height: 14),
                              TextFormField(
                                controller: _emailController,
                                enabled: !_submitting,
                                keyboardType: TextInputType.emailAddress,
                                textInputAction: TextInputAction.next,
                                validator: AuthValidators.email,
                                decoration: const InputDecoration(
                                  labelText: 'Email',
                                  prefixIcon: Icon(Icons.mail_outline),
                                ),
                              ),
                              const SizedBox(height: 14),
                              AuthPasswordField(
                                controller: _passwordController,
                                enabled: !_submitting,
                                textInputAction: TextInputAction.next,
                                validator: AuthValidators.password,
                              ),
                              const SizedBox(height: 14),
                              AuthPasswordField(
                                controller: _confirmController,
                                enabled: !_submitting,
                                labelText: 'Xác nhận mật khẩu',
                                validator: (v) => AuthValidators.confirmPassword(v, _passwordController.text),
                                onFieldSubmitted: (_) => _submit(),
                              ),
                              const SizedBox(height: 8),
                              Text(
                                'Mật khẩu tối thiểu 8 ký tự, gồm cả chữ và số.',
                                style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                              ),
                              const SizedBox(height: 18),
                              GlassButton(
                                key: const Key('register-submit'),
                                label: _submitting ? 'Đang đăng ký...' : 'Đăng Ký',
                                icon: _submitting ? null : Icons.check_circle_outline,
                                prominent: true,
                                expand: true,
                                onPressed: _submitting ? null : _submit,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    EntranceAnimation(
                      index: 4,
                      child: Wrap(
                        alignment: WrapAlignment.center,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(
                            'Đã có tài khoản?',
                            style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                          ),
                          TextButton(
                            onPressed: _submitting
                                ? null
                                : () {
                                    if (context.canPop()) {
                                      context.pop();
                                    } else {
                                      context.go(AppConstants.loginRoute);
                                    }
                                  },
                            child: const Text('Đăng nhập'),
                          ),
                        ],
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
}

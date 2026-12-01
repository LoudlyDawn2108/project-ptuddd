
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/constants/app_constants.dart';
import '../../../../core/contracts/auth_repository.dart';
import '../../../../core/storage/sync_service.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/glass.dart';
import '../auth_validators.dart';
import '../widgets/auth_widgets.dart';

class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key});

  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
  final _formKey = GlobalKey<FormState>();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  bool _submitting = false;
  String? _error;

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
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
      await ref.read(authRepositoryProvider).login(
        _emailController.text.trim(),
        _passwordController.text,
      );

      // Pull local and remote data after successful login.
      // A sync failure must not cause login to fail.
      try {
        await ref.read(syncServiceProvider).pullAll();
      } catch (_) {
        // Ignore sync failure and continue login.
      }

      ref.invalidate(currentUserProvider);
      if (!mounted) return;
      if (context.canPop()) {
        context.pop();
      } else {
        context.go(AppConstants.homeRoute);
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
                      child: CookieIcon(icon: Icons.lock_outline, color: AppColors.primary, size: 88, lobes: 12),
                    ),
                    const SizedBox(height: 18),
                    EntranceAnimation(
                      index: 1,
                      child: Text('Đăng Nhập', style: theme.textTheme.headlineMedium),
                    ),
                    const SizedBox(height: 4),
                    EntranceAnimation(
                      index: 2,
                      child: Text(
                        'Tiếp tục hành trình học tiếng Trung',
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
                                controller: _emailController,
                                enabled: !_submitting,
                                keyboardType: TextInputType.emailAddress,
                                textInputAction: TextInputAction.next,
                                autofillHints: const [AutofillHints.email],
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
                                validator: AuthValidators.password,
                                onFieldSubmitted: (_) => _submit(),
                              ),
                              const SizedBox(height: 6),
                              Align(
                                alignment: Alignment.centerRight,
                                child: TextButton(
                                  onPressed: _submitting
                                      ? null
                                      : () => context.push(AppConstants.forgotPasswordRoute),
                                  child: const Text('Quên mật khẩu?'),
                                ),
                              ),
                              const SizedBox(height: 12),
                              GlassButton(
                                key: const Key('login-submit'),
                                label: _submitting ? 'Đang đăng nhập...' : 'Đăng Nhập',
                                icon: _submitting ? null : Icons.login_rounded,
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
                            'Chưa có tài khoản?',
                            style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                          ),
                          TextButton(
                            onPressed: _submitting ? null : () => context.push(AppConstants.registerRoute),
                            child: const Text('Đăng ký ngay'),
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

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../providers/auth_provider.dart';
import '../utils/validation.dart';
import '../widgets/auth_ui_common.dart';
import '../widgets/modern_background.dart';
import '../core/i18n/app_strings.dart';

class RegisterScreen extends ConsumerStatefulWidget {
  const RegisterScreen({super.key});

  @override
  ConsumerState<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends ConsumerState<RegisterScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _phoneCodeController = TextEditingController(text: '+251');
  final _phoneController = TextEditingController();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  bool _obscurePassword = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      ref.read(authProvider.notifier).clearError();
    });
  }

  @override
  void dispose() {
    _nameController.dispose();
    _phoneCodeController.dispose();
    _phoneController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  String _normalizeLocalPhone(String raw, String phoneCode) {
    var local = raw.trim().replaceAll(RegExp(r'[\s\-\(\)]'), '');
    if (local.startsWith('+')) {
      return local;
    }
    if (local.startsWith('0') && phoneCode.isNotEmpty) {
      local = local.substring(1);
    }
    return local;
  }

  Future<void> _submit() async {
    ref.read(authProvider.notifier).clearError();
    if (!_formKey.currentState!.validate()) return;

    var phoneCode = _phoneCodeController.text.trim();
    if (phoneCode.isNotEmpty && !phoneCode.startsWith('+')) {
      phoneCode = '+$phoneCode';
    }

    final phone = _normalizeLocalPhone(_phoneController.text, phoneCode);

    await ref.read(authProvider.notifier).register(
          name: _nameController.text.trim(),
          phone: phone,
          phoneCode: phoneCode,
          country: 'Ethiopia'.tr,
          email: _emailController.text.trim(),
          password: _passwordController.text,
        );
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<AuthState>(authProvider, (prev, next) {
      if (next.user != null && context.mounted) {
        Navigator.of(context).pushNamedAndRemoveUntil('/', (route) => false);
      }
    });
    final authState = ref.watch(authProvider);
    final theme = Theme.of(context);

    return Scaffold(
      body: ModernBackground(
        child: SafeArea(
          child: Form(
            key: _formKey,
            child: AuthScaffold(
              title: 'Create account'.tr,
              subtitle: 'Join Evtopia with your details'.tr,
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
              children: [
                if (authState.errorMessage != null) ...[
                  AuthErrorBanner(message: authState.errorMessage!),
                  const SizedBox(height: 20),
                ],
                TextFormField(
                  controller: _nameController,
                  textInputAction: TextInputAction.next,
                  textCapitalization: TextCapitalization.words,
                  decoration: AuthUiCommon.inputDecoration(context,
                    labelText: 'Name'.tr,
                    hintText: 'John Doe'.tr,
                    prefixIcon: const Icon(
                      Icons.person_outline,
                      color: AuthUiCommon.primaryGreen,
                    ),
                  ),
                  validator: (v) => Validation.required(v, 'Name'.tr),
                  enabled: !authState.isLoading,
                ),
                const SizedBox(height: 16),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(
                      width: 92,
                      child: TextFormField(
                        controller: _phoneCodeController,
                        keyboardType: TextInputType.phone,
                        textInputAction: TextInputAction.next,
                        textAlign: TextAlign.center,
                        decoration: AuthUiCommon.inputDecoration(context,
                          labelText: 'Code'.tr,
                          hintText: '+251',
                        ),
                        enabled: !authState.isLoading,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: TextFormField(
                        controller: _phoneController,
                        keyboardType: TextInputType.phone,
                        textInputAction: TextInputAction.next,
                        decoration: AuthUiCommon.inputDecoration(context,
                          labelText: 'Phone'.tr,
                          hintText: '912345678',
                          prefixIcon: const Icon(
                            Icons.phone_outlined,
                            color: AuthUiCommon.primaryGreen,
                          ),
                        ),
                        validator: Validation.phone,
                        enabled: !authState.isLoading,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                TextFormField(
                  controller: _emailController,
                  keyboardType: TextInputType.emailAddress,
                  textInputAction: TextInputAction.next,
                  decoration: AuthUiCommon.inputDecoration(context,
                    labelText: 'Email'.tr,
                    hintText: 'user@example.com',
                    prefixIcon: const Icon(
                      Icons.email_outlined,
                      color: AuthUiCommon.primaryGreen,
                    ),
                  ),
                  validator: Validation.email,
                  enabled: !authState.isLoading,
                ),
                const SizedBox(height: 16),
                TextFormField(
                  controller: _passwordController,
                  obscureText: _obscurePassword,
                  textInputAction: TextInputAction.done,
                  onFieldSubmitted: (_) => _submit(),
                  decoration: AuthUiCommon.inputDecoration(context,
                    labelText: 'Password'.tr,
                    hintText: '8+ chars, letter, number, symbol'.tr,
                    prefixIcon: const Icon(
                      Icons.lock_outline,
                      color: AuthUiCommon.primaryGreen,
                    ),
                    suffixIcon: IconButton(
                      icon: Icon(
                        _obscurePassword
                            ? Icons.visibility_off_outlined
                            : Icons.visibility_outlined,
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                      onPressed: () {
                        setState(() => _obscurePassword = !_obscurePassword);
                      },
                    ),
                  ),
                  validator: Validation.registrationPassword,
                  enabled: !authState.isLoading,
                ),
                const SizedBox(height: 32),
                FilledButton(
                  onPressed: authState.isLoading ? null : _submit,
                  style: AuthUiCommon.primaryButtonStyle(),
                  child: authState.isLoading
                      ? const SizedBox(
                          height: 24,
                          width: 24,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : Text(
                          'Create account'.tr,
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                ),
                const SizedBox(height: 24),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      'Already have an account? '.tr,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: Colors.black54,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    TextButton(
                      onPressed: authState.isLoading
                          ? null
                          : () {
                              ref.read(authProvider.notifier).clearError();
                              Navigator.of(context).pop();
                            },
                      style: TextButton.styleFrom(
                        padding: const EdgeInsets.symmetric(horizontal: 4),
                        minimumSize: Size.zero,
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        foregroundColor: AuthUiCommon.primaryGreen,
                        textStyle: const TextStyle(fontWeight: FontWeight.bold),
                      ),
                      child: Text('Sign in'.tr),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}


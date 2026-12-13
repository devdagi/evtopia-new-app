import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';

import '../core/constants/countries.dart';
import '../models/user_model.dart';
import '../providers/auth_provider.dart';
import '../utils/image_url.dart';
import '../utils/validation.dart';
import '../widgets/auth_ui_common.dart';
import '../widgets/optimized_network_image.dart';
import '../widgets/skeleton_loader.dart';
import '../core/i18n/app_strings.dart';

class EditProfileScreen extends ConsumerStatefulWidget {
  const EditProfileScreen({super.key});

  @override
  ConsumerState<EditProfileScreen> createState() => _EditProfileScreenState();
}

class _EditProfileScreenState extends ConsumerState<EditProfileScreen> {
  final _formKey = GlobalKey<FormState>();
  bool _isInitializing = true;

  late TextEditingController _nameController;
  late TextEditingController _phoneCodeController;
  late TextEditingController _phoneController;
  late TextEditingController _dateOfBirthController;
  late TextEditingController _emailController;

  String? _country;
  String? _gender;

  static const List<String> _genders = ['Male', 'Female', 'Other'];

  /// Returns a value that matches one of [_genders], or null. Handles API lowercase (e.g. "male").
  static String? _genderDropdownValue(String? raw) {
    if (raw == null || raw.isEmpty) return null;
    final lower = raw.toLowerCase();
    for (final g in _genders) {
      if (g.toLowerCase() == lower) return g;
    }
    return null;
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      ref.read(authProvider.notifier).clearError();
    });

    final user = ref.read(authProvider).user;
    _nameController = TextEditingController(text: user?.name ?? '');
    _phoneCodeController = TextEditingController(text: user?.phoneCode ?? '+251');
    _phoneController = TextEditingController(text: user?.phone ?? '');
    _dateOfBirthController = TextEditingController(
      text: _formatDisplayDate(user?.dateOfBirth),
    );
    _emailController = TextEditingController(text: user?.email ?? '');
    _country = user?.country;
    _gender = user?.gender;

    // Delay showing the heavy form to allow smooth transition
    Future.delayed(const Duration(milliseconds: 350), () {
      if (mounted) setState(() => _isInitializing = false);
    });
  }

  static String? _formatDisplayDate(String? iso) {
    if (iso == null || iso.isEmpty) return null;
    final parts = iso.split(RegExp(r'[-/]'));
    if (parts.length >= 3) {
      final y = parts[0].length == 4 ? parts[0] : parts[2];
      final m = parts[1].padLeft(2, '0');
      final d = (parts[0].length == 4 ? parts[2] : parts[0]).padLeft(2, '0');
      return '$m/$d/$y';
    }
    return iso;
  }

  static String? _toIsoDate(String? display) {
    if (display == null || display.isEmpty) return null;
    final parts = display.split(RegExp(r'[/]'));
    if (parts.length >= 3) {
      final m = parts[0].padLeft(2, '0');
      final d = parts[1].padLeft(2, '0');
      final y = parts[2];
      return '$y-$m-$d';
    }
    return null;
  }

  @override
  void dispose() {
    _nameController.dispose();
    _phoneCodeController.dispose();
    _phoneController.dispose();
    _dateOfBirthController.dispose();
    _emailController.dispose();
    super.dispose();
  }

  void _safeBack() {
    if (Navigator.of(context).canPop()) {
      Navigator.of(context).pop();
    } else {
      Navigator.of(context).pushNamedAndRemoveUntil('/home', (route) => false);
    }
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    ref.read(authProvider.notifier).clearError();

    final phoneCode = _phoneCodeController.text.trim();
    final number = _phoneController.text.trim();
    final phone = number.isNotEmpty ? number : null;

    final success = await ref.read(authProvider.notifier).updateProfile(
          name: _nameController.text.trim(),
          phone: phone,
          phoneCode: phoneCode.isNotEmpty ? phoneCode : null,
          gender: _gender,
          dateOfBirth: _toIsoDate(_dateOfBirthController.text.trim()),
          country: _country,
          email: _emailController.text.trim().isNotEmpty ? _emailController.text.trim() : null,
        );

    if (success && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Profile updated successfully'.tr),
          backgroundColor: AuthUiCommon.primaryGreen,
          behavior: SnackBarBehavior.floating,
        ),
      );
      _safeBack();
    }
  }

  Future<void> _onChangePhoto() async {
    final picker = ImagePicker();
    final XFile? picked = await picker.pickImage(
      source: ImageSource.gallery,
      maxWidth: 1024,
      maxHeight: 1024,
      imageQuality: 85,
    );
    if (picked == null || !mounted) return;

    final file = File(picked.path);
    if (!await file.exists() || !mounted) return;

    final success = await ref.read(authProvider.notifier).updateProfile(
          name: _nameController.text.trim().isEmpty ? (ref.read(authProvider).user?.name ?? '') : _nameController.text.trim(),
          phone: _phoneController.text.trim().isEmpty ? null : _phoneController.text.trim(),
          phoneCode: _phoneCodeController.text.trim().isEmpty ? null : _phoneCodeController.text.trim(),
          gender: _gender,
          dateOfBirth: _toIsoDate(_dateOfBirthController.text.trim()),
          country: _country,
          email: _emailController.text.trim().isNotEmpty ? _emailController.text.trim() : null,
          profileImage: file,
        );

    if (!mounted) return;
    if (success) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Profile photo updated'.tr),
          backgroundColor: AuthUiCommon.primaryGreen,
          behavior: SnackBarBehavior.floating,
        ),
      );
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(ref.read(authProvider).errorMessage ?? 'Failed to update photo'.tr),
          backgroundColor: Colors.red.shade700,
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  /// Share of the profile fields that are filled in (name, phone, gender, birth date, country).
  double _completeness() {
    final checks = [
      _nameController.text.trim().isNotEmpty,
      _phoneController.text.trim().isNotEmpty,
      _genderDropdownValue(_gender) != null,
      _dateOfBirthController.text.trim().isNotEmpty,
      (_country ?? '').isNotEmpty,
    ];
    return checks.where((c) => c).length / checks.length;
  }

  @override
  Widget build(BuildContext context) {
    final authState = ref.watch(authProvider);
    final t = _Tone(context);
    final theme = Theme.of(context);
    final user = authState.user;
    final profilePhotoUrl =
        user?.profilePhoto != null && user!.profilePhoto!.isNotEmpty ? imageUrl(user.profilePhoto) : '';
    final displayName = _nameController.text.trim().isNotEmpty ? _nameController.text.trim() : (user?.name ?? '');
    final completeness = _completeness();
    final topPad = MediaQuery.paddingOf(context).top;

    return Scaffold(
      backgroundColor: t.bg,
      body: Column(
        children: [
          // Header
          Padding(
            padding: EdgeInsets.fromLTRB(16, topPad + 10, 16, 6),
            child: Row(
              children: [
                Material(
                  color: t.card,
                  shape: CircleBorder(side: BorderSide(color: t.line)),
                  child: InkWell(
                    onTap: _safeBack,
                    customBorder: const CircleBorder(),
                    child: SizedBox(width: 44, height: 44, child: Icon(Icons.arrow_back_rounded, size: 21, color: t.text)),
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Text(
                    'My Profile'.tr,
                    style: TextStyle(color: t.text, fontSize: 22, fontWeight: FontWeight.w800, letterSpacing: -0.5),
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: _isInitializing
                ? const SkeletonEditProfile()
                : SingleChildScrollView(
                    physics: const BouncingScrollPhysics(),
                    padding: const EdgeInsets.fromLTRB(16, 10, 16, 24),
                    child: Form(
                      key: _formKey,
                      onChanged: () => setState(() {}),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          if (user?.profileIncomplete == true)
                            Container(
                              margin: const EdgeInsets.only(bottom: 14),
                              padding: const EdgeInsets.all(16),
                              decoration: BoxDecoration(
                                color: t.accent.withValues(alpha: t.isDark ? 0.14 : 0.08),
                                borderRadius: BorderRadius.circular(20),
                                border: Border.all(color: t.accent.withValues(alpha: 0.25)),
                              ),
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Text('👋', style: TextStyle(fontSize: 22)),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          'Welcome to Evtopia!'.tr,
                                          style: TextStyle(color: t.text, fontSize: 15.5, fontWeight: FontWeight.w800),
                                        ),
                                        const SizedBox(height: 4),
                                        Text(
                                          'To continue, please complete your profile details below, especially your full name, phone number, and country.'.tr,
                                          style: TextStyle(color: t.muted, fontSize: 13, height: 1.4),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),

                          if (authState.errorMessage != null) _ErrorBanner(message: authState.errorMessage!),

                          // Identity card
                          Container(
                            padding: const EdgeInsets.all(18),
                            decoration: BoxDecoration(
                              color: t.card,
                              borderRadius: BorderRadius.circular(26),
                              border: Border.all(color: t.line),
                              boxShadow: t.shadow,
                            ),
                            child: Column(
                              children: [
                                Row(
                                  children: [
                                    Container(
                                      padding: const EdgeInsets.all(3),
                                      decoration: BoxDecoration(
                                        shape: BoxShape.circle,
                                        gradient: LinearGradient(colors: [t.accent, t.accent.withValues(alpha: 0.3)]),
                                      ),
                                      child: ClipOval(
                                        child: SizedBox(
                                          width: 74,
                                          height: 74,
                                          child: profilePhotoUrl.isNotEmpty
                                              ? OptimizedNetworkImage(
                                                  url: profilePhotoUrl,
                                                  fit: BoxFit.cover,
                                                  width: 74,
                                                  height: 74,
                                                  cacheWidth: 110,
                                                  errorBuilder: (_, __, ___) => _initialAvatar(t, displayName),
                                                )
                                              : _initialAvatar(t, displayName),
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 16),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            displayName.isNotEmpty ? displayName : 'Your name'.tr,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(
                                              color: displayName.isNotEmpty ? t.text : t.faint,
                                              fontSize: 19,
                                              fontWeight: FontWeight.w800,
                                              letterSpacing: -0.3,
                                            ),
                                          ),
                                          const SizedBox(height: 2),
                                          Text(
                                            user?.email ?? '',
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(color: t.muted, fontSize: 13),
                                          ),
                                          const SizedBox(height: 8),
                                          if (user != null)
                                            Container(
                                              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                                              decoration: BoxDecoration(
                                                color: (user.emailVerified ? t.accent : const Color(0xFFE2A21B))
                                                    .withValues(alpha: 0.12),
                                                borderRadius: BorderRadius.circular(10),
                                              ),
                                              child: Row(
                                                mainAxisSize: MainAxisSize.min,
                                                children: [
                                                  Icon(
                                                    user.emailVerified
                                                        ? Icons.verified_rounded
                                                        : Icons.mark_email_unread_outlined,
                                                    size: 13,
                                                    color: user.emailVerified ? t.accent : const Color(0xFFE2A21B),
                                                  ),
                                                  const SizedBox(width: 4),
                                                  Text(
                                                    user.emailVerified ? 'Verified'.tr : 'Email not verified'.tr,
                                                    style: TextStyle(
                                                      color: user.emailVerified ? t.accent : const Color(0xFFE2A21B),
                                                      fontSize: 11.5,
                                                      fontWeight: FontWeight.w700,
                                                    ),
                                                  ),
                                                ],
                                              ),
                                            ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 16),
                                Row(
                                  children: [
                                    Text('Profile completeness'.tr, style: TextStyle(color: t.muted, fontSize: 12.5)),
                                    const Spacer(),
                                    Text(
                                      '${(completeness * 100).round()}%',
                                      style: TextStyle(
                                        color: completeness >= 1 ? t.accent : t.text,
                                        fontSize: 13,
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 7),
                                ClipRRect(
                                  borderRadius: BorderRadius.circular(6),
                                  child: LinearProgressIndicator(
                                    value: completeness,
                                    minHeight: 7,
                                    backgroundColor: t.field,
                                    color: completeness >= 1 ? t.accent : const Color(0xFFE2A21B),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 14),

                          // Personal
                          _section(
                            t,
                            icon: Icons.person_outline_rounded,
                            title: 'Personal'.tr,
                            children: [
                              _label(t, 'Full name'.tr),
                              TextFormField(
                                controller: _nameController,
                                textCapitalization: TextCapitalization.words,
                                style: TextStyle(color: t.text, fontWeight: FontWeight.w600),
                                decoration: _inputDecoration(theme, 'Enter your name'.tr, Icons.badge_outlined),
                                validator: (v) => Validation.required(v, 'Name'.tr),
                              ),
                              const SizedBox(height: 14),
                              _label(t, 'Gender'.tr),
                              Row(
                                children: [
                                  for (final g in _genders) ...[
                                    Expanded(
                                      child: _GenderChip(
                                        label: g.tr,
                                        icon: switch (g) {
                                          'Male' => Icons.male_rounded,
                                          'Female' => Icons.female_rounded,
                                          _ => Icons.person_outline_rounded,
                                        },
                                        selected: _genderDropdownValue(_gender) == g,
                                        onTap: () => setState(() => _gender = g),
                                      ),
                                    ),
                                    if (g != _genders.last) const SizedBox(width: 8),
                                  ],
                                ],
                              ),
                            ],
                          ),

                          // Contact
                          _section(
                            t,
                            icon: Icons.contact_phone_outlined,
                            title: 'Contact'.tr,
                            children: [
                              _label(t, 'Email address'.tr),
                              TextFormField(
                                controller: _emailController,
                                readOnly: true,
                                style: TextStyle(color: t.muted),
                                decoration: _inputDecoration(theme, 'Email'.tr, Icons.email_outlined).copyWith(
                                  suffixIcon: Icon(Icons.lock_outline_rounded, size: 18, color: t.faint),
                                ),
                              ),
                              const SizedBox(height: 14),
                              _label(t, 'Phone number'.tr),
                              Row(
                                children: [
                                  SizedBox(
                                    width: 92,
                                    child: TextFormField(
                                      controller: _phoneCodeController,
                                      style: TextStyle(color: t.text, fontWeight: FontWeight.w600),
                                      decoration: _inputDecoration(theme, '+251', null),
                                      keyboardType: TextInputType.phone,
                                      textAlign: TextAlign.center,
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: TextFormField(
                                      controller: _phoneController,
                                      style: TextStyle(color: t.text, fontWeight: FontWeight.w600),
                                      decoration: _inputDecoration(theme, '912345678', Icons.phone_android_rounded),
                                      keyboardType: TextInputType.phone,
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),

                          // More about you
                          _section(
                            t,
                            icon: Icons.info_outline_rounded,
                            title: 'More about you'.tr,
                            children: [
                              _label(t, 'Date of birth'.tr),
                              TextFormField(
                                controller: _dateOfBirthController,
                                readOnly: true,
                                style: TextStyle(color: t.text, fontWeight: FontWeight.w600),
                                decoration: _inputDecoration(theme, 'MM/DD/YYYY', Icons.cake_outlined).copyWith(
                                  suffixIcon: Icon(Icons.calendar_month_rounded, size: 19, color: t.muted),
                                ),
                                onTap: () async {
                                  final date = await showDatePicker(
                                    context: context,
                                    initialDate: DateTime.now().subtract(const Duration(days: 365 * 18)),
                                    firstDate: DateTime(1920),
                                    lastDate: DateTime.now(),
                                  );
                                  if (date != null && mounted) {
                                    _dateOfBirthController.text =
                                        '${date.month.toString().padLeft(2, '0')}/${date.day.toString().padLeft(2, '0')}/${date.year}';
                                    setState(() {});
                                  }
                                },
                              ),
                              const SizedBox(height: 14),
                              _label(t, 'Country'.tr),
                              DropdownButtonFormField<String>(
                                initialValue: _country != null && _country!.isNotEmpty ? _country : null,
                                isExpanded: true,
                                dropdownColor: t.card,
                                borderRadius: BorderRadius.circular(16),
                                menuMaxHeight: 380,
                                style: TextStyle(color: t.text, fontWeight: FontWeight.w600, fontSize: 15),
                                decoration: _inputDecoration(theme, 'Select country'.tr, Icons.public_rounded),
                                items: Countries.all.map((c) => DropdownMenuItem(value: c, child: Text(c))).toList(),
                                onChanged: (v) => setState(() => _country = v),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
          ),
        ],
      ),
      bottomNavigationBar: _isInitializing
          ? null
          : Container(
              padding: EdgeInsets.fromLTRB(16, 10, 16, 12 + MediaQuery.paddingOf(context).bottom),
              decoration: BoxDecoration(
                color: t.card,
                border: Border(top: BorderSide(color: t.line)),
              ),
              child: SizedBox(
                height: 54,
                child: FilledButton.icon(
                  onPressed: authState.isLoading ? null : _submit,
                  style: FilledButton.styleFrom(
                    backgroundColor: t.accent,
                    foregroundColor: t.onAccent,
                    disabledBackgroundColor: t.accent.withValues(alpha: 0.5),
                    elevation: 0,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
                  ),
                  icon: authState.isLoading
                      ? SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(color: t.onAccent, strokeWidth: 2.4),
                        )
                      : const Icon(Icons.check_rounded),
                  label: Text(
                    authState.isLoading ? 'Saving…' : 'Save changes'.tr,
                    style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
                  ),
                ),
              ),
            ),
    );
  }

  Widget _initialAvatar(_Tone t, String name) => Container(
        color: t.accent.withValues(alpha: 0.14),
        alignment: Alignment.center,
        child: Text(
          name.isNotEmpty ? name[0].toUpperCase() : '?',
          style: TextStyle(color: t.accent, fontSize: 28, fontWeight: FontWeight.w800),
        ),
      );

  Widget _label(_Tone t, String text) => Padding(
        padding: const EdgeInsets.only(left: 4, bottom: 7),
        child: Text(text, style: TextStyle(color: t.muted, fontSize: 12.5, fontWeight: FontWeight.w600)),
      );

  Widget _section(_Tone t, {required IconData icon, required String title, required List<Widget> children}) {
    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 16),
      decoration: BoxDecoration(
        color: t.card,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: t.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 32,
                height: 32,
                decoration: BoxDecoration(color: t.accent.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(10)),
                child: Icon(icon, size: 18, color: t.accent),
              ),
              const SizedBox(width: 10),
              Text(title, style: TextStyle(color: t.text, fontSize: 16, fontWeight: FontWeight.w800)),
            ],
          ),
          const SizedBox(height: 14),
          ...children,
        ],
      ),
    );
  }

  InputDecoration _inputDecoration(ThemeData theme, String hint, IconData? prefixIcon) {
    final t = _Tone(context);
    OutlineInputBorder border(Color c, [double w = 1]) => OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: c, width: w),
        );
    return InputDecoration(
      hintText: hint,
      hintStyle: TextStyle(color: t.faint),
      prefixIcon: prefixIcon != null ? Icon(prefixIcon, size: 20, color: t.muted) : null,
      filled: true,
      fillColor: t.field,
      border: border(Colors.transparent),
      enabledBorder: border(Colors.transparent),
      focusedBorder: border(t.accent, 1.5),
      errorBorder: border(const Color(0xFFE5484D)),
      focusedErrorBorder: border(const Color(0xFFE5484D), 1.5),
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 15),
    );
  }
}

// ─────────────────────────── Design tokens ───────────────────────────

class _Tone {
  _Tone(BuildContext context) : isDark = Theme.of(context).brightness == Brightness.dark;

  final bool isDark;

  Color get bg => isDark ? const Color(0xFF0F1216) : const Color(0xFFF4F5F7);
  Color get card => isDark ? const Color(0xFF1A1F24) : Colors.white;
  Color get field => isDark ? const Color(0xFF232A31) : const Color(0xFFF1F3F5);
  Color get line => isDark ? Colors.white.withValues(alpha: 0.08) : const Color(0xFFE8EAED);
  Color get text => isDark ? const Color(0xFFE8EAED) : const Color(0xFF111316);
  Color get muted => isDark ? Colors.white.withValues(alpha: 0.62) : const Color(0xFF5F6872);
  Color get faint => isDark ? Colors.white.withValues(alpha: 0.35) : const Color(0xFF9AA2AC);
  Color get accent => isDark ? const Color(0xFF4ADE80) : const Color(0xFF16A05A);
  Color get onAccent => isDark ? const Color(0xFF04140A) : Colors.white;

  List<BoxShadow> get shadow => isDark
      ? const []
      : [BoxShadow(color: Colors.black.withValues(alpha: 0.06), blurRadius: 16, offset: const Offset(0, 6))];
}

class _GenderChip extends StatelessWidget {
  const _GenderChip({required this.label, required this.icon, required this.selected, required this.onTap});

  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = _Tone(context);
    return Material(
      color: selected ? t.accent.withValues(alpha: t.isDark ? 0.2 : 0.12) : t.field,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: selected ? t.accent : Colors.transparent, width: 1.5),
      ),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 13),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 18, color: selected ? t.accent : t.muted),
              const SizedBox(width: 5),
              Text(
                label,
                style: TextStyle(
                  color: selected ? t.accent : t.text,
                  fontSize: 13.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ErrorBanner extends StatelessWidget {
  final String message;
  const _ErrorBanner({required this.message});

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFFE5484D).withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFE5484D).withValues(alpha: 0.25)),
      ),
      child: Row(
        children: [
          const Icon(Icons.error_outline_rounded, color: Color(0xFFE5484D), size: 20),
          const SizedBox(width: 10),
          Expanded(child: Text(message, style: const TextStyle(color: Color(0xFFE5484D), fontSize: 13))),
        ],
      ),
    );
  }
}

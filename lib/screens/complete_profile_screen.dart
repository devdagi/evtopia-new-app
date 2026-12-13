import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/constants/countries.dart';
import '../providers/auth_provider.dart';
import '../widgets/auth_ui_common.dart';
import '../widgets/modern_background.dart';
import '../core/i18n/app_strings.dart';

class CompleteProfileScreen extends ConsumerStatefulWidget {
  const CompleteProfileScreen({super.key});

  @override
  ConsumerState<CompleteProfileScreen> createState() => _CompleteProfileScreenState();
}

class _CompleteProfileScreenState extends ConsumerState<CompleteProfileScreen> {
  int _currentStep = 0; // 0: name, 1: country, 2: phone

  final _nameController = TextEditingController();
  final _phoneController = TextEditingController();
  final _phoneCodeController = TextEditingController(text: '+251');

  String? _selectedCountry;
  bool _isSubmitting = false;

  @override
  void dispose() {
    _nameController.dispose();
    _phoneController.dispose();
    _phoneCodeController.dispose();
    super.dispose();
  }

  void _nextStep() {
    if (_currentStep == 0) {
      if (_nameController.text.trim().isEmpty || _nameController.text.trim().length < 2) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Please enter your full name'.tr)),
        );
        return;
      }
      setState(() => _currentStep = 1);
    } else if (_currentStep == 1) {
      if (_selectedCountry == null || _selectedCountry!.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Please select your country'.tr)),
        );
        return;
      }
      _updatePhoneCodeForCountry(_selectedCountry!);
      setState(() => _currentStep = 2);
    }
  }

  void _previousStep() {
    if (_currentStep > 0) setState(() => _currentStep--);
  }

  void _updatePhoneCodeForCountry(String country) {
    const Map<String, String> d = {
      'Afghanistan':'+93','Albania':'+355','Algeria':'+213','Andorra':'+376',
      'Angola':'+244','Antigua and Barbuda':'+1268','Argentina':'+54','Armenia':'+374',
      'Australia':'+61','Austria':'+43','Azerbaijan':'+994','Bahamas':'+1242',
      'Bahrain':'+973','Bangladesh':'+880','Barbados':'+1246','Belarus':'+375',
      'Belgium':'+32','Belize':'+501','Benin':'+229','Bhutan':'+975',
      'Bolivia':'+591','Bosnia and Herzegovina':'+387','Botswana':'+267',
      'Brazil':'+55','Brunei':'+673','Bulgaria':'+359','Burkina Faso':'+226',
      'Burundi':'+257','Cabo Verde':'+238','Cambodia':'+855','Cameroon':'+237',
      'Canada':'+1','Central African Republic':'+236','Chad':'+235','Chile':'+56',
      'China':'+86','Colombia':'+57','Comoros':'+269','Congo':'+242',
      'Costa Rica':'+506','Croatia':'+385','Cuba':'+53','Cyprus':'+357',
      'Czech Republic':'+420','Denmark':'+45','Djibouti':'+253','Dominica':'+1767',
      'Dominican Republic':'+1809','Ecuador':'+593','Egypt':'+20','El Salvador':'+503',
      'Equatorial Guinea':'+240','Eritrea':'+291','Estonia':'+372','Eswatini':'+268',
      'Ethiopia':'+251','Fiji':'+679','Finland':'+358','France':'+33',
      'Gabon':'+241','Gambia':'+220','Georgia':'+995','Germany':'+49',
      'Ghana':'+233','Greece':'+30','Grenada':'+1473','Guatemala':'+502',
      'Guinea':'+224','Guinea-Bissau':'+245','Guyana':'+592','Haiti':'+509',
      'Honduras':'+504','Hungary':'+36','Iceland':'+354','India':'+91',
      'Indonesia':'+62','Iran':'+98','Iraq':'+964','Ireland':'+353',
      'Israel':'+972','Italy':'+39','Jamaica':'+1876','Japan':'+81',
      'Jordan':'+962','Kazakhstan':'+7','Kenya':'+254','Kiribati':'+686',
      'Kuwait':'+965','Kyrgyzstan':'+996','Laos':'+856','Latvia':'+371',
      'Lebanon':'+961','Lesotho':'+266','Liberia':'+231','Libya':'+218',
      'Liechtenstein':'+423','Lithuania':'+370','Luxembourg':'+352',
      'Madagascar':'+261','Malawi':'+265','Malaysia':'+60','Maldives':'+960',
      'Mali':'+223','Malta':'+356','Marshall Islands':'+692','Mauritania':'+222',
      'Mauritius':'+230','Mexico':'+52','Micronesia':'+691','Moldova':'+373',
      'Monaco':'+377','Mongolia':'+976','Montenegro':'+382','Morocco':'+212',
      'Mozambique':'+258','Myanmar':'+95','Namibia':'+264','Nauru':'+674',
      'Nepal':'+977','Netherlands':'+31','New Zealand':'+64','Nicaragua':'+505',
      'Niger':'+227','Nigeria':'+234','North Korea':'+850','North Macedonia':'+389',
      'Norway':'+47','Oman':'+968','Pakistan':'+92','Palau':'+680',
      'Palestine':'+970','Panama':'+507','Papua New Guinea':'+675','Paraguay':'+595',
      'Peru':'+51','Philippines':'+63','Poland':'+48','Portugal':'+351',
      'Qatar':'+974','Romania':'+40','Russia':'+7','Rwanda':'+250',
      'Saint Kitts and Nevis':'+1869','Saint Lucia':'+1758',
      'Saint Vincent and the Grenadines':'+1784','Samoa':'+685',
      'San Marino':'+378','Sao Tome and Principe':'+239','Saudi Arabia':'+966',
      'Senegal':'+221','Serbia':'+381','Seychelles':'+248','Sierra Leone':'+232',
      'Singapore':'+65','Slovakia':'+421','Slovenia':'+386','Solomon Islands':'+677',
      'Somalia':'+252','South Africa':'+27','South Korea':'+82','South Sudan':'+211',
      'Spain':'+34','Sri Lanka':'+94','Sudan':'+249','Suriname':'+597',
      'Sweden':'+46','Switzerland':'+41','Syria':'+963','Taiwan':'+886',
      'Tajikistan':'+992','Tanzania':'+255','Thailand':'+66','Timor-Leste':'+670',
      'Togo':'+228','Tonga':'+676','Trinidad and Tobago':'+1868','Tunisia':'+216',
      'Turkey':'+90','Turkmenistan':'+993','Tuvalu':'+688','Uganda':'+256',
      'Ukraine':'+380','United Arab Emirates':'+971','United Kingdom':'+44',
      'United States':'+1','Uruguay':'+598','Uzbekistan':'+998','Vanuatu':'+678',
      'Vatican City':'+39','Venezuela':'+58','Vietnam':'+84','Yemen':'+967',
      'Zambia':'+260','Zimbabwe':'+263',
    };
    _phoneCodeController.text = d[country] ?? '+251';
  }

  Future<void> _submitProfile() async {
    if (_phoneController.text.trim().isEmpty || _phoneController.text.trim().length < 9) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Please enter a valid phone number'.tr)),
      );
      return;
    }
    setState(() => _isSubmitting = true);
    final success = await ref.read(authProvider.notifier).updateProfile(
      name: _nameController.text.trim(),
      phone: _phoneController.text.trim(),
      phoneCode: _phoneCodeController.text.trim(),
      country: _selectedCountry,
    );
    if (!mounted) return;
    setState(() => _isSubmitting = false);
    if (success) {
      // AuthWrapper will automatically navigate to MainShellScreen
      // once profileIncomplete is false in the updated user state.
      // Force navigation in case AuthWrapper doesn't re-evaluate.
      if (mounted) {
        Navigator.of(context).pushNamedAndRemoveUntil('/home', (route) => false);
      }
    } else {
      final error = ref.read(authProvider).errorMessage ?? 'Failed to update profile'.tr;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(error), backgroundColor: Colors.red),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      body: ModernBackground(
        child: SafeArea(
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: AuthUiCommon.primaryGreen.withValues(alpha: 0.1),
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(Icons.person_outline_rounded, size: 40, color: AuthUiCommon.primaryGreen),
                    ),
                    const SizedBox(height: 16),
                    Text('Complete Your Profile'.tr,
                      style: theme.textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.bold)),
                    const SizedBox(height: 8),
                    Text('Just a few more details to get started'.tr,
                      style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                      textAlign: TextAlign.center),
                    const SizedBox(height: 8),
                    TextButton(
                      onPressed: () => Navigator.of(context).pushNamedAndRemoveUntil('/home', (route) => false),
                      child: Text('Skip for now'.tr,
                        style: TextStyle(color: theme.colorScheme.onSurfaceVariant, fontSize: 13)),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 48),
                child: Row(
                  children: [
                    _buildProgressDot(0),
                    Expanded(child: _buildProgressLine(0)),
                    _buildProgressDot(1),
                    Expanded(child: _buildProgressLine(1)),
                    _buildProgressDot(2),
                  ],
                ),
              ),
              const SizedBox(height: 32),
              Expanded(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.symmetric(horizontal: 24),
                  child: AnimatedSwitcher(
                    duration: const Duration(milliseconds: 300),
                    transitionBuilder: (child, animation) => FadeTransition(
                      opacity: animation,
                      child: SlideTransition(
                        position: Tween<Offset>(begin: const Offset(0.1, 0), end: Offset.zero).animate(animation),
                        child: child,
                      ),
                    ),
                    child: _buildStepContent(),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(24),
                child: _buildBottomButtons(),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildProgressDot(int step) {
    final cs = Theme.of(context).colorScheme;
    final inactive = cs.outlineVariant;
    return Container(
      width: 12,
      height: 12,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: _currentStep >= step ? AuthUiCommon.primaryGreen : inactive,
      ),
    );
  }

  Widget _buildProgressLine(int step) {
    final cs = Theme.of(context).colorScheme;
    final inactive = cs.outlineVariant;
    return Container(
      height: 2,
      color: _currentStep > step ? AuthUiCommon.primaryGreen : inactive,
    );
  }

  InputDecoration _fieldDecoration({String? hintText, Widget? prefixIcon}) {
    return InputDecoration(
      hintText: hintText,
      prefixIcon: prefixIcon,
      filled: true,
      fillColor: AuthUiCommon.fieldFillColor(context),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: BorderSide.none,
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: BorderSide.none,
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: const BorderSide(color: AuthUiCommon.primaryGreen, width: 2),
      ),
    );
  }

  Widget _buildStepContent() {
    switch (_currentStep) {
      case 0: return _buildNameStep();
      case 1: return _buildCountryStep();
      case 2: return _buildPhoneStep();
      default: return const SizedBox.shrink();
    }
  }

  Widget _buildNameStep() {
    return Column(
      key: const ValueKey('name'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Full Name'.tr, style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600)),
        const SizedBox(height: 16),
        TextField(
          controller: _nameController,
          autofocus: true,
          textInputAction: TextInputAction.next,
          onSubmitted: (_) => _nextStep(),
          decoration: _fieldDecoration(
            hintText: 'Enter your full name'.tr,
            prefixIcon: const Icon(Icons.person_outline_rounded),
          ),
        ),
      ],
    );
  }

  Widget _buildCountryStep() {
    return Column(
      key: const ValueKey('country'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Country'.tr, style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600)),
        const SizedBox(height: 16),
        DropdownButtonFormField<String>(
          initialValue: _selectedCountry,
          decoration: _fieldDecoration(
            hintText: 'Select your country'.tr,
            prefixIcon: const Icon(Icons.public_rounded),
          ),
          items: Countries.all.map((c) => DropdownMenuItem(value: c, child: Text(c))).toList(),
          onChanged: (v) => setState(() => _selectedCountry = v),
          isExpanded: true,
          menuMaxHeight: 300,
        ),
      ],
    );
  }

  Widget _buildPhoneStep() {
    return Column(
      key: const ValueKey('phone'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Phone Number'.tr, style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600)),
        const SizedBox(height: 16),
        Row(
          children: [
            SizedBox(
              width: 100,
              child: TextField(
                controller: _phoneCodeController,
                readOnly: true,
                textAlign: TextAlign.center,
                style: const TextStyle(fontWeight: FontWeight.w600),
                decoration: InputDecoration(
                  filled: true,
                  fillColor: Theme.of(context).colorScheme.surfaceContainerHigh,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(16),
                    borderSide: BorderSide.none,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: TextField(
                controller: _phoneController,
                autofocus: true,
                keyboardType: TextInputType.phone,
                textInputAction: TextInputAction.done,
                onSubmitted: (_) => _submitProfile(),
                decoration: _fieldDecoration(
                  hintText: 'Enter phone number'.tr,
                  prefixIcon: const Icon(Icons.phone_android_rounded),
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildBottomButtons() {
    final btnStyle = FilledButton.styleFrom(
      backgroundColor: AuthUiCommon.primaryGreen,
      padding: const EdgeInsets.symmetric(vertical: 16),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
    );
    final outStyle = OutlinedButton.styleFrom(
      padding: const EdgeInsets.symmetric(vertical: 16),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      side: const BorderSide(color: AuthUiCommon.primaryGreen),
    );

    if (_currentStep == 0) {
      return FilledButton(onPressed: _nextStep, style: btnStyle,
        child: Text('Continue'.tr, style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)));
    }
    return Row(
      children: [
        Expanded(flex: 2,
          child: OutlinedButton(onPressed: _isSubmitting ? null : _previousStep, style: outStyle,
            child: Text('Back'.tr, style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600)))),
        const SizedBox(width: 12),
        Expanded(flex: 3,
          child: FilledButton(
            onPressed: _isSubmitting ? null : (_currentStep == 1 ? _nextStep : _submitProfile),
            style: btnStyle,
            child: _isSubmitting
                ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
                : Text(_currentStep == 1 ? 'Continue'.tr : 'Complete Profile'.tr,
                    style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
          )),
      ],
    );
  }
}

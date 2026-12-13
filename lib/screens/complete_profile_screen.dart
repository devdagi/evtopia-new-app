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
  final _nameController = TextEditingController();
  final _phoneController = TextEditingController();
  final _phoneFocus = FocusNode();

  /// Most people are in Ethiopia; the code button changes it.
  String _country = 'Ethiopia';
  bool _isSubmitting = false;

  String get _dialCode => _dialCodes[_country] ?? '+251';

  @override
  void dispose() {
    _nameController.dispose();
    _phoneController.dispose();
    _phoneFocus.dispose();
    super.dispose();
  }

  static const Map<String, String> _dialCodes = {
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

  Future<void> _pickCountry() async {
    FocusScope.of(context).unfocus();
    final picked = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _CountrySheet(selected: _country, dialCodes: _dialCodes),
    );
    if (picked != null && mounted) {
      setState(() => _country = picked);
      _phoneFocus.requestFocus();
    }
  }

  void _snack(String text) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> _submitProfile() async {
    final name = _nameController.text.trim();
    final phone = _phoneController.text.replaceAll(RegExp(r'[\s-]'), '');
    if (name.length < 2) {
      _snack('Please enter your full name'.tr);
      return;
    }
    if (phone.length < 9) {
      _snack('Please enter a valid phone number'.tr);
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() => _isSubmitting = true);
    final success = await ref.read(authProvider.notifier).updateProfile(
      name: name,
      phone: phone,
      phoneCode: _dialCode,
      country: _country,
    );
    if (!mounted) return;
    setState(() => _isSubmitting = false);
    if (success) {
      Navigator.of(context).pushNamedAndRemoveUntil('/home', (route) => false);
    } else {
      final error = ref.read(authProvider).errorMessage ?? 'Failed to update profile'.tr;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(error), backgroundColor: Colors.red),
      );
    }
  }

  InputDecoration _fieldDecoration({String? hintText, Widget? prefixIcon}) {
    return InputDecoration(
      hintText: hintText,
      prefixIcon: prefixIcon,
      filled: true,
      fillColor: AuthUiCommon.fieldFillColor(context),
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide.none),
      enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide.none),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: const BorderSide(color: AuthUiCommon.primaryGreen, width: 2),
      ),
    );
  }

  Widget _label(String text) => Padding(
        padding: const EdgeInsets.only(bottom: 10, left: 4),
        child: Text(text, style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w600)),
      );

  /// One screen: name and phone. The country comes from the phone code.
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      body: ModernBackground(
        child: SafeArea(
          child: Column(
            children: [
              Expanded(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(24, 32, 24, 16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Center(
                        child: Container(
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(
                            color: AuthUiCommon.primaryGreen.withValues(alpha: 0.1),
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(Icons.person_outline_rounded, size: 40, color: AuthUiCommon.primaryGreen),
                        ),
                      ),
                      const SizedBox(height: 16),
                      Text('Almost done'.tr,
                          textAlign: TextAlign.center,
                          style: theme.textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.bold)),
                      const SizedBox(height: 8),
                      Text('Your name and phone so showrooms and our service team can reach you.'.tr,
                          style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                          textAlign: TextAlign.center),
                      const SizedBox(height: 32),
                      _label('Full Name'.tr),
                      TextField(
                        controller: _nameController,
                        autofocus: true,
                        textCapitalization: TextCapitalization.words,
                        autofillHints: const [AutofillHints.name],
                        textInputAction: TextInputAction.next,
                        onSubmitted: (_) => _phoneFocus.requestFocus(),
                        decoration: _fieldDecoration(
                          hintText: 'Enter your full name'.tr,
                          prefixIcon: const Icon(Icons.person_outline_rounded),
                        ),
                      ),
                      const SizedBox(height: 20),
                      _label('Phone Number'.tr),
                      Row(
                        children: [
                          // Country code: tap to change the country.
                          Material(
                            color: AuthUiCommon.fieldFillColor(context),
                            borderRadius: BorderRadius.circular(16),
                            child: InkWell(
                              onTap: _pickCountry,
                              borderRadius: BorderRadius.circular(16),
                              child: Container(
                                height: 56,
                                padding: const EdgeInsets.symmetric(horizontal: 14),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text(_dialCode, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
                                    const SizedBox(width: 2),
                                    Icon(Icons.expand_more_rounded, size: 20, color: theme.colorScheme.onSurfaceVariant),
                                  ],
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: TextField(
                              controller: _phoneController,
                              focusNode: _phoneFocus,
                              keyboardType: TextInputType.phone,
                              autofillHints: const [AutofillHints.telephoneNumberNational],
                              textInputAction: TextInputAction.done,
                              onSubmitted: (_) => _submitProfile(),
                              decoration: _fieldDecoration(hintText: '912345678'),
                            ),
                          ),
                        ],
                      ),
                      Padding(
                        padding: const EdgeInsets.only(top: 8, left: 4),
                        child: Text(
                          _country.tr,
                          style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 8, 24, 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    FilledButton(
                      onPressed: _isSubmitting ? null : _submitProfile,
                      style: FilledButton.styleFrom(
                        backgroundColor: AuthUiCommon.primaryGreen,
                        padding: const EdgeInsets.symmetric(vertical: 16),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                      ),
                      child: _isSubmitting
                          ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
                          : Text('Continue'.tr, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                    ),
                    TextButton(
                      onPressed: _isSubmitting ? null : () => Navigator.of(context).pushNamedAndRemoveUntil('/home', (route) => false),
                      child: Text('Skip for now'.tr,
                          style: TextStyle(color: theme.colorScheme.onSurfaceVariant, fontSize: 13)),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Searchable list of countries with their phone codes.
class _CountrySheet extends StatefulWidget {
  const _CountrySheet({required this.selected, required this.dialCodes});

  final String selected;
  final Map<String, String> dialCodes;

  @override
  State<_CountrySheet> createState() => _CountrySheetState();
}

class _CountrySheetState extends State<_CountrySheet> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final q = _query.trim().toLowerCase();
    final all = Countries.all.where((c) => widget.dialCodes.containsKey(c)).toList();
    final list = q.isEmpty
        ? all
        : all.where((c) => c.toLowerCase().contains(q) || (widget.dialCodes[c] ?? '').contains(q)).toList();
    return SizedBox(
      height: MediaQuery.sizeOf(context).height * 0.75,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: TextField(
              autofocus: true,
              onChanged: (v) => setState(() => _query = v),
              decoration: InputDecoration(
                hintText: 'Search country or code'.tr,
                prefixIcon: const Icon(Icons.search_rounded),
                filled: true,
                fillColor: AuthUiCommon.fieldFillColor(context),
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
              ),
            ),
          ),
          Expanded(
            child: ListView.builder(
              itemCount: list.length,
              itemBuilder: (context, i) {
                final c = list[i];
                final selected = c == widget.selected;
                return ListTile(
                  title: Text(c, style: TextStyle(fontWeight: selected ? FontWeight.w700 : FontWeight.w500)),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(widget.dialCodes[c]!, style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant)),
                      if (selected) ...[
                        const SizedBox(width: 8),
                        const Icon(Icons.check_rounded, color: AuthUiCommon.primaryGreen, size: 20),
                      ],
                    ],
                  ),
                  onTap: () => Navigator.of(context).pop(c),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

import 'package:flutter/material.dart';
import 'package:flutter_widget_from_html/flutter_widget_from_html.dart';

class LegalPageScreen extends StatelessWidget {
  const LegalPageScreen({super.key, required this.slug, required this.title});

  final String slug;
  final String title;

  static const _terms = '''
<h2>Terms and Conditions</h2>
<p><strong>Effective Date:</strong> January 1, 2024</p>

<p>Welcome to <strong>Evtopia</strong>. By using our app and services, you agree to the following terms and conditions. Please read them carefully.</p>

<h3>1. Acceptance of Terms</h3>
<p>By accessing or using the Evtopia platform, you agree to be bound by these Terms and Conditions and our Privacy Policy. If you do not agree, please do not use our services.</p>

<h3>2. Use of the Platform</h3>
<p>Evtopia provides a marketplace for electric vehicles (EVs) in East Africa. You may use the platform to browse, list, and purchase EVs. You agree not to misuse the platform for fraudulent, illegal, or harmful activities.</p>

<h3>3. User Accounts</h3>
<p>You are responsible for maintaining the confidentiality of your account credentials. You agree to notify us immediately of any unauthorized use of your account.</p>

<h3>4. Listings and Transactions</h3>
<p>Sellers are responsible for the accuracy of their listings. Evtopia does not guarantee the condition, legality, or availability of any listed vehicle. All transactions are between buyers and sellers directly.</p>

<h3>5. Intellectual Property</h3>
<p>All content on the Evtopia platform, including logos, text, and images, is the property of Evtopia Innovation and Technology PLC and may not be reproduced without permission.</p>

<h3>6. Limitation of Liability</h3>
<p>Evtopia is not liable for any direct, indirect, or consequential damages arising from the use of our platform or services.</p>

<h3>7. Changes to Terms</h3>
<p>We reserve the right to update these terms at any time. Continued use of the platform after changes constitutes acceptance of the new terms.</p>

<h3>8. Contact</h3>
<p>For questions about these terms, contact us at <strong>info@evtopia.co</strong>.</p>
''';

  static const _privacy = '''
<h2>Privacy Policy</h2>
<p><strong>Effective Date:</strong> January 1, 2024</p>

<p>Evtopia Innovation and Technology PLC ("Evtopia", "we", "us") is committed to protecting your privacy. This policy explains how we collect, use, and safeguard your information.</p>

<h3>1. Information We Collect</h3>
<ul>
  <li><strong>Personal Information:</strong> Name, email address, phone number, and profile photo when you register.</li>
  <li><strong>Usage Data:</strong> Pages visited, products viewed, and interactions within the app.</li>
  <li><strong>Device Information:</strong> Device type, operating system, and app version.</li>
</ul>

<h3>2. How We Use Your Information</h3>
<ul>
  <li>To provide and improve our services.</li>
  <li>To process transactions and send related notifications.</li>
  <li>To personalize your experience on the platform.</li>
  <li>To communicate updates, offers, and support.</li>
</ul>

<h3>3. Sharing of Information</h3>
<p>We do not sell your personal information. We may share data with trusted service providers who assist in operating our platform, subject to confidentiality agreements.</p>

<h3>4. Data Security</h3>
<p>We implement industry-standard security measures to protect your data. However, no method of transmission over the internet is 100% secure.</p>

<h3>5. Your Rights</h3>
<p>You have the right to access, correct, or delete your personal data. To exercise these rights, contact us at <strong>info@evtopia.co</strong>.</p>

<h3>6. Cookies</h3>
<p>Our app may use cookies and similar technologies to enhance your experience and analyze usage patterns.</p>

<h3>7. Changes to This Policy</h3>
<p>We may update this Privacy Policy from time to time. We will notify you of significant changes through the app or by email.</p>

<h3>8. Contact Us</h3>
<p>If you have any questions about this Privacy Policy, please contact us at <strong>info@evtopia.co</strong> or visit our website at <strong>evtopia.co</strong>.</p>
''';

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final content = slug == 'privacy-policy' ? _privacy : _terms;

    return Scaffold(
      backgroundColor: theme.colorScheme.surface,
      appBar: AppBar(
        title: Text(title, style: const TextStyle(fontWeight: FontWeight.w700)),
        centerTitle: false,
        elevation: 0,
        scrolledUnderElevation: 1,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 48),
        child: HtmlWidget(
          content,
          textStyle: theme.textTheme.bodyMedium?.copyWith(height: 1.75),
        ),
      ),
    );
  }
}

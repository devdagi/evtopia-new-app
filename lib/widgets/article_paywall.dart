import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/post_model.dart';
import '../providers/auth_provider.dart';
import '../providers/home_provider.dart';
import '../screens/chapa_checkout_screen.dart';
import '../services/home_service.dart';
import 'auth_required.dart';

/// Shown under the free part of a paid article, in a calm reading-app style: what you get, the price and one button.
/// The reader pays on Chapa's page inside the app; the article unlocks as soon as Chapa confirms it.
class ArticlePaywall extends ConsumerStatefulWidget {
  const ArticlePaywall({super.key, required this.post, this.purchase});

  final PostModel post;
  final ArticlePurchaseInfo? purchase;

  @override
  ConsumerState<ArticlePaywall> createState() => _ArticlePaywallState();
}

class _ArticlePaywallState extends ConsumerState<ArticlePaywall> {
  bool _starting = false;
  bool _checking = false;
  String? _message;
  bool _messageIsError = false;
  String? _txRef; // the last checkout, so "Check my payment" works

  @override
  void initState() {
    super.initState();
    _applyPurchase(widget.purchase);
  }

  @override
  void didUpdateWidget(covariant ArticlePaywall oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.purchase != widget.purchase) _applyPurchase(widget.purchase);
  }

  void _applyPurchase(ArticlePurchaseInfo? p) {
    if (p == null || p.isPaid) return;
    _txRef = p.txRef;
    if (p.isFailed) {
      _message = _t('Your last payment did not go through. You can try again.', 'የመጨረሻው ክፍያዎ አልተሳካም። እንደገና መሞከር ይችላሉ።');
      _messageIsError = true;
    }
  }

  /// The paywall speaks the article's language (EN / አማ toggle).
  bool get _am => widget.post.language == 'am';
  String _t(String en, String am) => _am ? am : en;

  String get _price {
    final n = double.tryParse(widget.post.price ?? '') ?? 0;
    return n == n.roundToDouble() ? n.toStringAsFixed(0) : n.toStringAsFixed(2);
  }

  Future<void> _pay() async {
    setState(() {
      _starting = true;
      _message = null;
    });
    try {
      final checkout = await ref.read(homeServiceProvider).startArticleCheckout(widget.post.id);
      if (!mounted) return;
      _txRef = checkout.txRef;
      setState(() => _starting = false);
      await Navigator.of(context).push<bool>(
        MaterialPageRoute(builder: (_) => ChapaCheckoutScreen(checkoutUrl: checkout.checkoutUrl), fullscreenDialog: true),
      );
      if (!mounted) return;
      // Whether Chapa sent them back or they closed the page, ask the server: they may have paid.
      await _verify(quietIfPending: true);
    } on ArticlePurchaseException catch (e) {
      if (!mounted) return;
      if (e.alreadyUnlocked) {
        ref.invalidate(blogDetailProvider(widget.post.id));
        return;
      }
      setState(() {
        _message = e.message;
        _messageIsError = true;
      });
    } finally {
      if (mounted && _starting) setState(() => _starting = false);
    }
  }

  Future<void> _verify({bool quietIfPending = false}) async {
    final txRef = _txRef;
    if (txRef == null || txRef.isEmpty) return;
    setState(() {
      _checking = true;
      _message = null;
    });
    try {
      final result = await ref.read(homeServiceProvider).verifyArticlePayment(txRef);
      if (!mounted) return;
      if (result.unlocked) {
        HapticFeedback.mediumImpact();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(_t('Payment received. The whole article is unlocked.', 'ክፍያው ደርሷል። ጽሁፉ ሙሉ በሙሉ ተከፍቷል።'))),
        );
        ref.invalidate(blogDetailProvider(widget.post.id));
        return;
      }
      final failed = result.purchase?.isFailed ?? false;
      setState(() {
        _messageIsError = failed;
        _message = failed
            ? _t('The payment did not go through. You can try again.', 'ክፍያው አልተሳካም። እንደገና መሞከር ይችላሉ።')
            : (quietIfPending
                ? _t('Payment not finished. If you already paid, tap "Check my payment".',
                    'ክፍያው አልተጠናቀቀም። ከፍለው ከሆነ «ክፍያዬን አረጋግጥ»ን ይጫኑ።')
                : _t('Chapa has not confirmed this payment yet. If you finished paying, check again in a minute.',
                    'ቻፓ ይህን ክፍያ ገና አላረጋገጠም። ክፍያውን ጨርሰው ከሆነ ከአንድ ደቂቃ በኋላ እንደገና ያረጋግጡ።'));
      });
    } on ArticlePurchaseException catch (e) {
      if (!mounted) return;
      setState(() {
        _message = e.message;
        _messageIsError = true;
      });
    } finally {
      if (mounted) setState(() => _checking = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final text = dark ? const Color(0xFFE8EAED) : const Color(0xFF111316);
    final muted = dark ? Colors.white.withValues(alpha: 0.62) : const Color(0xFF5F6872);
    final faint = dark ? Colors.white.withValues(alpha: 0.4) : const Color(0xFF9AA2AC);
    final line = dark ? Colors.white.withValues(alpha: 0.1) : const Color(0xFFE8EAED);
    // The main button is ink-black on light, white on dark (like a reading app, not a store).
    final buttonBg = dark ? Colors.white : const Color(0xFF111316);
    final buttonFg = dark ? const Color(0xFF111316) : Colors.white;
    final signedIn = ref.watch(authProvider.select((a) => a.isAuthenticated));
    final busy = _starting || _checking;

    final buttonStyle = FilledButton.styleFrom(
      minimumSize: const Size(240, 52),
      padding: const EdgeInsets.symmetric(horizontal: 28),
      shape: const StadiumBorder(),
      backgroundColor: buttonBg,
      foregroundColor: buttonFg,
      disabledBackgroundColor: buttonBg.withValues(alpha: 0.5),
    );

    return Padding(
      padding: const EdgeInsets.only(top: 4, bottom: 16),
      child: Column(
        children: [
          Row(mainAxisSize: MainAxisSize.min, children: [
            const Icon(Icons.star_rounded, size: 18, color: Color(0xFFF59E0B)),
            const SizedBox(width: 4),
            Text(_t('Paid article', 'የሚከፈልበት ጽሁፍ'), style: TextStyle(color: muted, fontSize: 13, fontWeight: FontWeight.w600)),
          ]),
          const SizedBox(height: 14),
          Text(
            _t('Read the rest of this article', 'የዚህን ጽሁፍ ቀሪ ክፍል ያንብቡ'),
            textAlign: TextAlign.center,
            style: TextStyle(
              color: text,
              fontSize: 26,
              height: 1.2,
              fontWeight: FontWeight.w500,
              fontFamily: 'Georgia',
              fontFamilyFallback: const ['Noto Serif', 'serif'],
            ),
          ),
          const SizedBox(height: 10),
          Text(
            _t('Unlock the full article for a one-time payment of $_price ETB. It stays yours in the app and on the website.',
                'ሙሉውን ጽሁፍ በአንድ ጊዜ $_price ብር ክፍያ ይክፈቱ። በመተግበሪያውም በድረ-ገጹም ለዘለቄታው የእርስዎ ይሆናል።'),
            textAlign: TextAlign.center,
            style: TextStyle(color: muted, fontSize: 15, height: 1.5),
          ),
          if (_message != null) ...[
            const SizedBox(height: 18),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: (_messageIsError ? Colors.red : Colors.amber).withValues(alpha: dark ? 0.15 : 0.09),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(
                _message!,
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: _messageIsError
                      ? (dark ? Colors.red.shade200 : Colors.red.shade800)
                      : (dark ? Colors.amber.shade200 : Colors.amber.shade900),
                  fontSize: 13,
                  height: 1.4,
                ),
              ),
            ),
          ],
          const SizedBox(height: 24),
          if (_checking)
            Row(mainAxisSize: MainAxisSize.min, children: [
              SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: text)),
              const SizedBox(width: 12),
              Text(_t('Checking your payment with Chapa...', 'ክፍያዎን ከቻፓ ጋር በማረጋገጥ ላይ...'), style: TextStyle(color: muted, fontSize: 14)),
            ])
          else if (!signedIn) ...[
            FilledButton(
              onPressed: () => requireAuth(context, ref),
              style: buttonStyle,
              child: Text(_t('Sign in to unlock', 'ለመክፈት ይግቡ'), style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
            ),
            const SizedBox(height: 12),
            Text(_t('Sign in first so the article stays unlocked on your account.', 'ጽሁፉ በአካውንትዎ ተከፍቶ እንዲቆይ መጀመሪያ ይግቡ።'),
                textAlign: TextAlign.center, style: TextStyle(color: faint, fontSize: 13)),
          ] else ...[
            FilledButton(
              onPressed: busy ? null : _pay,
              style: buttonStyle,
              child: _starting
                  ? SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2.2, color: buttonFg))
                  : Text(_t('Unlock for $_price ETB', 'በ$_price ብር ይክፈቱ'), style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
            ),
            if ((_txRef ?? '').isNotEmpty) ...[
              const SizedBox(height: 6),
              TextButton(
                onPressed: busy ? null : () => _verify(),
                style: TextButton.styleFrom(foregroundColor: text),
                child: Text.rich(TextSpan(children: [
                  TextSpan(text: _t('Already paid? ', 'ከፍለዋል? '), style: TextStyle(color: muted)),
                  TextSpan(text: _t('Check my payment', 'ክፍያዬን አረጋግጥ'), style: const TextStyle(decoration: TextDecoration.underline, fontWeight: FontWeight.w600)),
                ])),
              ),
            ],
          ],
          const SizedBox(height: 26),
          Divider(height: 1, color: line),
          const SizedBox(height: 18),
          _Benefit(icon: Icons.article_outlined, title: _t('The whole article', 'ሙሉው ጽሁፍ'), text: _t('Every section, picture and file', 'እያንዳንዱ ክፍል፣ ምስል እና ፋይል'), color: text, muted: muted, faint: faint),
          _Benefit(icon: Icons.devices_outlined, title: _t('App and website', 'መተግበሪያ እና ድረ-ገጽ'), text: _t('Read it on any device', 'በማንኛውም መሳሪያ ያንብቡ'), color: text, muted: muted, faint: faint),
          _Benefit(icon: Icons.verified_outlined, title: _t('Pay once', 'አንድ ጊዜ ይክፈሉ'), text: _t('No subscription, yours to keep', 'ምዝገባ የለም፣ ለዘለቄታው የእርስዎ ነው'), color: text, muted: muted, faint: faint),
          const SizedBox(height: 14),
          Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            Icon(Icons.lock_outline_rounded, size: 13, color: faint),
            const SizedBox(width: 5),
            Flexible(
              child: Text(_t('Secure payment by Chapa: telebirr, CBE Birr, M-Pesa, bank or card', 'ደህንነቱ የተጠበቀ ክፍያ በቻፓ፦ ቴሌብር፣ ሲቢኢ ብር፣ ኤም-ፔሳ፣ ባንክ ወይም ካርድ'),
                  textAlign: TextAlign.center, style: TextStyle(color: faint, fontSize: 11.5)),
            ),
          ]),
        ],
      ),
    );
  }
}

class _Benefit extends StatelessWidget {
  const _Benefit({required this.icon, required this.title, required this.text, required this.color, required this.muted, required this.faint});

  final IconData icon;
  final String title;
  final String text;
  final Color color, muted, faint;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 7),
      child: Row(
        children: [
          Icon(icon, size: 21, color: faint),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: TextStyle(color: color, fontSize: 14, fontWeight: FontWeight.w600)),
                const SizedBox(height: 1),
                Text(text, style: TextStyle(color: muted, fontSize: 12.5)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

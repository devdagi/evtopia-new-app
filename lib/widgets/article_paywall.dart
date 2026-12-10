import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/post_model.dart';
import '../providers/auth_provider.dart';
import '../providers/home_provider.dart';
import '../screens/chapa_checkout_screen.dart';
import '../services/home_service.dart';
import 'auth_required.dart';

/// Shown under the free part of a paid article: price and a "Pay with Chapa" button.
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
      _message = 'Your last payment did not go through. You can try again.';
      _messageIsError = true;
    }
  }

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
          const SnackBar(content: Text('Payment received. The whole article is unlocked.')),
        );
        ref.invalidate(blogDetailProvider(widget.post.id));
        return;
      }
      final failed = result.purchase?.isFailed ?? false;
      setState(() {
        _messageIsError = failed;
        _message = failed
            ? 'The payment did not go through. You can try again.'
            : (quietIfPending
                ? 'Payment not finished. If you already paid, tap "Check my payment".'
                : 'Chapa has not confirmed this payment yet. If you finished paying, check again in a minute.');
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
    final accent = dark ? const Color(0xFF4ADE80) : const Color(0xFF16A05A);
    final text = dark ? const Color(0xFFE8EAED) : const Color(0xFF111316);
    final muted = dark ? Colors.white.withValues(alpha: 0.62) : const Color(0xFF5F6872);
    final line = dark ? Colors.white.withValues(alpha: 0.1) : const Color(0xFFE8EAED);
    final card = dark ? const Color(0xFF1A1F24) : Colors.white;
    final soft = dark ? const Color(0xFF232A31) : const Color(0xFFF6F7F8);
    final signedIn = ref.watch(authProvider.select((a) => a.isAuthenticated));
    final busy = _starting || _checking;

    Widget body;
    if (!signedIn) {
      body = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Sign in first so the article stays unlocked on your account.', style: TextStyle(color: muted, fontSize: 14, height: 1.45)),
          const SizedBox(height: 14),
          FilledButton(
            onPressed: () => requireAuth(context, ref),
            style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(48), backgroundColor: text, foregroundColor: card),
            child: const Text('Sign in to buy', style: TextStyle(fontWeight: FontWeight.w700)),
          ),
        ],
      );
    } else {
      final warn = dark ? Colors.amber.shade200 : Colors.amber.shade900;
      final err = dark ? Colors.red.shade200 : Colors.red.shade800;
      body = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (_message != null) ...[
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: (_messageIsError ? Colors.red : Colors.amber).withValues(alpha: dark ? 0.15 : 0.08),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: (_messageIsError ? Colors.red : Colors.amber).withValues(alpha: 0.35)),
              ),
              child: Text(_message!, style: TextStyle(color: _messageIsError ? err : warn, fontSize: 13, height: 1.4)),
            ),
            const SizedBox(height: 14),
          ],
          FilledButton(
            onPressed: busy ? null : _pay,
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(50),
              backgroundColor: accent,
              foregroundColor: dark ? const Color(0xFF04140A) : Colors.white,
            ),
            child: busy
                ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2.2))
                : Text('Pay $_price ETB with Chapa', style: const TextStyle(fontWeight: FontWeight.w800)),
          ),
          const SizedBox(height: 8),
          Text('telebirr, CBE Birr, M-Pesa, bank or card. The article unlocks right after payment.',
              textAlign: TextAlign.center, style: TextStyle(color: muted, fontSize: 12, height: 1.4)),
          if ((_txRef ?? '').isNotEmpty) ...[
            const SizedBox(height: 6),
            TextButton(
              onPressed: busy ? null : () => _verify(),
              child: const Text('Already paid? Check my payment'),
            ),
          ],
        ],
      );
    }

    return Container(
      margin: const EdgeInsets.only(top: 8, bottom: 8),
      decoration: BoxDecoration(
        color: card,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: line),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            color: soft,
            padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(children: [
                        Icon(Icons.lock_outline_rounded, size: 15, color: accent),
                        const SizedBox(width: 4),
                        Text('Paid article', style: TextStyle(color: accent, fontSize: 12, fontWeight: FontWeight.w700)),
                      ]),
                      const SizedBox(height: 4),
                      Text('Keep reading this article', style: TextStyle(color: text, fontSize: 18, fontWeight: FontWeight.w800)),
                      const SizedBox(height: 2),
                      Text('Pay once and read it anytime.', style: TextStyle(color: muted, fontSize: 13)),
                    ],
                  ),
                ),
                Text.rich(TextSpan(children: [
                  TextSpan(text: _price, style: TextStyle(color: text, fontSize: 26, fontWeight: FontWeight.w900)),
                  TextSpan(text: ' ETB', style: TextStyle(color: muted, fontSize: 13, fontWeight: FontWeight.w700)),
                ])),
              ],
            ),
          ),
          Padding(padding: const EdgeInsets.all(18), child: body),
        ],
      ),
    );
  }
}

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';

import '../models/post_model.dart';
import '../providers/auth_provider.dart';
import '../providers/home_provider.dart';
import '../services/home_service.dart';
import 'auth_required.dart';

/// Where readers pay for paid articles (loaded once per screen).
final articlePaymentAccountsProvider = FutureProvider.autoDispose<List<ArticlePaymentAccount>>((ref) {
  return ref.watch(homeServiceProvider).getArticlePaymentAccounts();
});

/// Shown under the free part of a paid article: price, where to pay, and the receipt form.
/// After the receipt is sent it shows "waiting for approval"; an admin approves it to unlock the article.
class ArticlePaywall extends ConsumerStatefulWidget {
  const ArticlePaywall({super.key, required this.post, this.purchase});

  final PostModel post;
  final ArticlePurchaseInfo? purchase;

  @override
  ConsumerState<ArticlePaywall> createState() => _ArticlePaywallState();
}

class _ArticlePaywallState extends ConsumerState<ArticlePaywall> {
  final _reference = TextEditingController();
  int? _accountId;
  XFile? _receipt;
  bool _sending = false;
  String? _error;
  String? _referenceError;
  String? _receiptError;
  ArticlePurchaseInfo? _purchase;

  @override
  void initState() {
    super.initState();
    _purchase = widget.purchase;
  }

  @override
  void didUpdateWidget(covariant ArticlePaywall oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.purchase != widget.purchase) _purchase = widget.purchase;
  }

  @override
  void dispose() {
    _reference.dispose();
    super.dispose();
  }

  String get _price {
    final n = double.tryParse(widget.post.price ?? '') ?? 0;
    return n == n.roundToDouble() ? n.toStringAsFixed(0) : n.toStringAsFixed(2);
  }

  Future<void> _pickReceipt() async {
    final picked = await ImagePicker().pickImage(source: ImageSource.gallery, maxWidth: 2000, imageQuality: 85);
    if (picked == null || !mounted) return;
    final size = await File(picked.path).length();
    if (!mounted) return;
    setState(() {
      if (size > 5 * 1024 * 1024) {
        _receipt = null;
        _receiptError = 'The receipt picture must be 5 MB or smaller.';
      } else {
        _receipt = picked;
        _receiptError = null;
      }
    });
  }

  Future<void> _submit() async {
    final reference = _reference.text.trim();
    setState(() {
      _error = null;
      _referenceError = reference.length < 4 ? 'Enter the transaction number from your receipt.' : null;
      _receiptError = _receipt == null ? 'Attach a screenshot of your receipt.' : _receiptError;
    });
    if (_referenceError != null || _receiptError != null || _accountId == null) return;

    setState(() => _sending = true);
    try {
      final info = await ref.read(homeServiceProvider).submitArticlePurchase(
            postId: widget.post.id,
            accountId: _accountId!,
            reference: reference,
            receiptPath: _receipt!.path,
          );
      if (!mounted) return;
      HapticFeedback.mediumImpact();
      setState(() {
        _purchase = info;
        _reference.clear();
        _receipt = null;
      });
    } on ArticlePurchaseException catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.message;
        if (e.alreadyPending) _purchase = ArticlePurchaseInfo(status: 'pending', reference: reference);
      });
    } finally {
      if (mounted) setState(() => _sending = false);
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

    Widget body;
    if (_purchase?.isPending ?? false) {
      body = _Waiting(purchase: _purchase!, text: text, muted: muted);
    } else if (!signedIn) {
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
      final accounts = ref.watch(articlePaymentAccountsProvider);
      body = accounts.when(
        loading: () => const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator())),
        error: (e, st) => Text('Payment is not available right now. Please try again later.', style: TextStyle(color: muted)),
        data: (list) {
          if (list.isEmpty) {
            return Text('Payment is not available right now. Please try again later.', style: TextStyle(color: muted));
          }
          _accountId ??= list.first.id;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (_purchase?.isRejected ?? false) ...[
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Colors.red.withValues(alpha: dark ? 0.15 : 0.07),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: Colors.red.withValues(alpha: 0.3)),
                  ),
                  child: Text(
                    'Your last payment was not approved${(_purchase!.note ?? '').isNotEmpty ? ': ${_purchase!.note}' : '.'} You can send it again below.',
                    style: TextStyle(color: dark ? Colors.red.shade200 : Colors.red.shade800, fontSize: 13, height: 1.4),
                  ),
                ),
                const SizedBox(height: 16),
              ],
              Text('1. Send $_price ETB to one of these accounts',
                  style: TextStyle(color: text, fontWeight: FontWeight.w700, fontSize: 14)),
              const SizedBox(height: 10),
              for (final a in list) ...[
                _AccountTile(
                  account: a,
                  selected: _accountId == a.id,
                  onTap: () => setState(() => _accountId = a.id),
                  accent: accent,
                  text: text,
                  muted: muted,
                  line: line,
                  soft: soft,
                ),
                const SizedBox(height: 8),
              ],
              const SizedBox(height: 12),
              Text('2. Send us the receipt', style: TextStyle(color: text, fontWeight: FontWeight.w700, fontSize: 14)),
              const SizedBox(height: 10),
              TextField(
                controller: _reference,
                textCapitalization: TextCapitalization.characters,
                maxLength: 64,
                decoration: InputDecoration(
                  labelText: 'Transaction number',
                  hintText: 'e.g. FT24350ABCD',
                  helperText: 'It is on the SMS or receipt from telebirr or your bank.',
                  errorText: _referenceError,
                  counterText: '',
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                ),
              ),
              const SizedBox(height: 12),
              OutlinedButton.icon(
                onPressed: _sending ? null : _pickReceipt,
                icon: Icon(_receipt == null ? Icons.add_photo_alternate_outlined : Icons.check_circle, color: _receipt == null ? null : accent),
                label: Text(_receipt == null ? 'Add receipt screenshot' : 'Receipt added · change'),
                style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(48), alignment: Alignment.centerLeft),
              ),
              if (_receiptError != null)
                Padding(
                  padding: const EdgeInsets.only(top: 6, left: 4),
                  child: Text(_receiptError!, style: TextStyle(color: Theme.of(context).colorScheme.error, fontSize: 12)),
                ),
              if (_error != null)
                Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error, fontSize: 13)),
                ),
              const SizedBox(height: 16),
              FilledButton(
                onPressed: _sending ? null : _submit,
                style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(50), backgroundColor: accent, foregroundColor: dark ? const Color(0xFF04140A) : Colors.white),
                child: _sending
                    ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2.2))
                    : const Text('Send payment for approval', style: TextStyle(fontWeight: FontWeight.w800)),
              ),
              const SizedBox(height: 8),
              Text('We unlock the article after checking your payment.',
                  textAlign: TextAlign.center, style: TextStyle(color: muted, fontSize: 12)),
            ],
          );
        },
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

class _AccountTile extends StatelessWidget {
  const _AccountTile({
    required this.account,
    required this.selected,
    required this.onTap,
    required this.accent,
    required this.text,
    required this.muted,
    required this.line,
    required this.soft,
  });

  final ArticlePaymentAccount account;
  final bool selected;
  final VoidCallback onTap;
  final Color accent, text, muted, line, soft;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      selected: selected,
      button: true,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          padding: const EdgeInsets.fromLTRB(14, 12, 8, 12),
          decoration: BoxDecoration(
            color: selected ? accent.withValues(alpha: 0.08) : Colors.transparent,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: selected ? accent : line, width: selected ? 1.5 : 1),
          ),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(account.methodLabel, style: TextStyle(color: muted, fontSize: 11, fontWeight: FontWeight.w700)),
                    Text(account.provider, style: TextStyle(color: text, fontSize: 15, fontWeight: FontWeight.w800)),
                    Text(account.accountName, style: TextStyle(color: muted, fontSize: 13)),
                    const SizedBox(height: 4),
                    SelectableText(account.accountNumber,
                        style: TextStyle(color: text, fontSize: 16, fontFamily: 'monospace', fontWeight: FontWeight.w600)),
                    if ((account.instructions ?? '').isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Text(account.instructions!, style: TextStyle(color: muted, fontSize: 12)),
                      ),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'Copy number',
                icon: Icon(Icons.copy_rounded, size: 20, color: muted),
                onPressed: () {
                  Clipboard.setData(ClipboardData(text: account.accountNumber));
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Account number copied'), duration: Duration(seconds: 2)),
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Waiting extends StatelessWidget {
  const _Waiting({required this.purchase, required this.text, required this.muted});

  final ArticlePurchaseInfo purchase;
  final Color text, muted;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Icon(Icons.schedule_rounded, color: Color(0xFFF59E0B), size: 30),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Payment sent, waiting for approval', style: TextStyle(color: text, fontWeight: FontWeight.w800, fontSize: 15)),
              const SizedBox(height: 4),
              Text('We check that the money arrived and then unlock the article. You will get a notification.',
                  style: TextStyle(color: muted, fontSize: 13, height: 1.45)),
              if ((purchase.reference ?? '').isNotEmpty) ...[
                const SizedBox(height: 8),
                Text('Transaction number: ${purchase.reference}', style: TextStyle(color: muted, fontSize: 12)),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

import 'dart:ui' show ImageFilter;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_widget_from_html/flutter_widget_from_html.dart';

import '../models/post_model.dart';
import '../providers/home_provider.dart';
import '../widgets/article_language_toggle.dart';
import '../widgets/article_paywall.dart';
import '../utils/force_refresh.dart';
import '../utils/image_url.dart';
import '../utils/safe_url.dart';
import '../widgets/optimized_network_image.dart';
import '../widgets/skeleton_loader.dart';
import '../core/i18n/app_strings.dart';

// ─────────────────────────── Design tokens ───────────────────────────

class _Tone {
  _Tone(BuildContext context) : isDark = Theme.of(context).brightness == Brightness.dark;

  final bool isDark;

  Color get bg => isDark ? const Color(0xFF0F1216) : Colors.white;
  Color get card => isDark ? const Color(0xFF1A1F24) : Colors.white;
  Color get soft => isDark ? const Color(0xFF232A31) : const Color(0xFFF1F3F5);
  Color get line => isDark ? Colors.white.withValues(alpha: 0.08) : const Color(0xFFE8EAED);
  Color get text => isDark ? const Color(0xFFE8EAED) : const Color(0xFF111316);
  Color get body => isDark ? const Color(0xFFD5D9DE) : const Color(0xFF2B3138);
  Color get muted => isDark ? Colors.white.withValues(alpha: 0.62) : const Color(0xFF5F6872);
  Color get faint => isDark ? Colors.white.withValues(alpha: 0.35) : const Color(0xFF9AA2AC);
  Color get accent => isDark ? const Color(0xFF4ADE80) : const Color(0xFF16A05A);
  Color get onAccent => isDark ? const Color(0xFF04140A) : Colors.white;

  String get accentHex => isDark ? '#4ADE80' : '#16A05A';

  List<BoxShadow> get shadow => isDark
      ? const []
      : [BoxShadow(color: Colors.black.withValues(alpha: 0.06), blurRadius: 16, offset: const Offset(0, 6))];
}

/// Rough reading time (about 200 words a minute); null for very short text.
int? _readMinutes(PostModel post) {
  final raw = (post.description ?? post.shortDescription ?? '').replaceAll(RegExp(r'<[^>]*>'), ' ');
  final words = raw.split(RegExp(r'\s+')).where((w) => w.isNotEmpty).length;
  if (words < 40) return null;
  return (words / 200).ceil();
}

/// Shows a single blog post with a focused reading experience.
class BlogDetailScreen extends ConsumerStatefulWidget {
  const BlogDetailScreen({super.key, required this.postId});

  final int postId;

  @override
  ConsumerState<BlogDetailScreen> createState() => _BlogDetailScreenState();
}

class _BlogDetailScreenState extends ConsumerState<BlogDetailScreen> {
  final _scroll = ScrollController();
  final _progress = ValueNotifier<double>(0);

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_onScroll);
  }

  @override
  void dispose() {
    _scroll.dispose();
    _progress.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (!_scroll.hasClients) return;
    final max = _scroll.position.maxScrollExtent;
    _progress.value = max <= 0 ? 0 : (_scroll.offset / max).clamp(0.0, 1.0);
  }

  Future<void> _reload() async {
    await ForceRefresh.clearImageCaches();
    ref.invalidate(blogDetailProvider(widget.postId));
  }

  @override
  Widget build(BuildContext context) {
    final t = _Tone(context);
    final async = ref.watch(blogDetailProvider(widget.postId));
    final topPad = MediaQuery.paddingOf(context).top;

    return Scaffold(
      backgroundColor: t.bg,
      body: async.when(
        data: (detail) {
          if (detail == null) return _ErrorState(onRetry: _reload);
          final post = detail.post;
          final minutes = _readMinutes(post);
          final hasBody = post.description != null && post.description!.isNotEmpty;

          return AnnotatedRegion<SystemUiOverlayStyle>(
            value: SystemUiOverlayStyle.light,
            child: Stack(
              children: [
                CustomScrollView(
                  controller: _scroll,
                  physics: const BouncingScrollPhysics(),
                  slivers: [
                    SliverAppBar(
                      // Room for the toolbar, a full 16:9 picture, and the sheet's 28px overlap.
                      expandedHeight: kToolbarHeight + MediaQuery.sizeOf(context).width * 9 / 16 + 28,
                      pinned: true,
                      stretch: true,
                      backgroundColor: t.isDark ? const Color(0xFF0B0E11) : const Color(0xFF0E1A14),
                      surfaceTintColor: Colors.transparent,
                      elevation: 0,
                      automaticallyImplyLeading: false,
                      leading: Padding(
                        padding: const EdgeInsets.only(left: 12),
                        child: Center(
                          child: _GlassButton(
                            icon: Icons.arrow_back_rounded,
                            tooltip: 'Back'.tr,
                            onTap: () => Navigator.of(context).pop(),
                          ),
                        ),
                      ),
                      leadingWidth: 60,
                      actions: [
                        if (post.hasAmharic) ...[
                          const Center(child: ArticleLanguageToggle()),
                          const SizedBox(width: 8),
                        ],
                        _GlassButton(icon: Icons.refresh_rounded, tooltip: 'Refresh'.tr, onTap: _reload),
                        const SizedBox(width: 12),
                      ],
                      flexibleSpace: FlexibleSpaceBar(
                        stretchModes: const [StretchMode.zoomBackground],
                        background: Stack(
                          fit: StackFit.expand,
                          children: [
                            _BannerImage(url: imageUrl(post.banner)),
                            DecoratedBox(
                              decoration: BoxDecoration(
                                gradient: LinearGradient(
                                  begin: Alignment.topCenter,
                                  end: Alignment.bottomCenter,
                                  colors: [
                                    Colors.black.withValues(alpha: 0.45),
                                    Colors.transparent,
                                    Colors.black.withValues(alpha: 0.35),
                                  ],
                                  stops: const [0, 0.4, 1],
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    SliverToBoxAdapter(
                      child: Transform.translate(
                        offset: const Offset(0, -28),
                        child: Container(
                          decoration: BoxDecoration(
                            color: t.bg,
                            borderRadius: const BorderRadius.vertical(top: Radius.circular(30)),
                          ),
                          padding: const EdgeInsets.fromLTRB(22, 26, 22, 0),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              // Category chips
                              if (post.categories.isNotEmpty)
                                Wrap(
                                  spacing: 8,
                                  runSpacing: 8,
                                  children: [
                                    for (final c in post.categories.take(3))
                                      Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 5),
                                        decoration: BoxDecoration(
                                          color: t.accent.withValues(alpha: 0.12),
                                          borderRadius: BorderRadius.circular(10),
                                        ),
                                        child: Text(
                                          c,
                                          style: TextStyle(color: t.accent, fontSize: 12, fontWeight: FontWeight.w700),
                                        ),
                                      ),
                                  ],
                                ).animate().fadeIn(delay: 80.ms),
                              if (post.categories.isNotEmpty) const SizedBox(height: 16),

                              // Paid article marker above the title
                              if (post.isPaid) ...[
                                Row(children: [
                                  const Icon(Icons.star_rounded, size: 17, color: Color(0xFFF59E0B)),
                                  const SizedBox(width: 4),
                                  Text(post.language == 'am' ? 'የሚከፈልበት ጽሁፍ' : 'Paid article'.tr, style: TextStyle(color: t.muted, fontSize: 13, fontWeight: FontWeight.w600)),
                                  if (!post.locked) ...[
                                    Text('  ·  ', style: TextStyle(color: t.faint, fontSize: 13)),
                                    Text(post.language == 'am' ? 'ተከፍቷል' : 'Unlocked'.tr, style: TextStyle(color: t.accent, fontSize: 13, fontWeight: FontWeight.w600)),
                                  ],
                                ]).animate().fadeIn(delay: 90.ms),
                                const SizedBox(height: 8),
                              ],

                              // Title
                              Text(
                                post.title,
                                style: TextStyle(
                                  color: t.text,
                                  fontSize: 27,
                                  height: 1.2,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: -0.7,
                                ),
                              ).animate().fadeIn(delay: 140.ms).slideY(begin: 0.06, curve: Curves.easeOutCubic),

                              const SizedBox(height: 18),

                              // Author + meta
                              Row(
                                children: [
                                  Container(
                                    width: 42,
                                    height: 42,
                                    padding: const EdgeInsets.all(6),
                                    decoration: BoxDecoration(
                                      color: Colors.white,
                                      shape: BoxShape.circle,
                                      border: Border.all(color: t.line),
                                    ),
                                    child: Image.asset(
                                      'assets/images/evtopia.png',
                                      fit: BoxFit.contain,
                                      errorBuilder: (_, __, ___) =>
                                          Icon(Icons.bolt_rounded, color: t.accent, size: 20),
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          'EVTOPIA Knowledge Hub'.tr,
                                          style: TextStyle(color: t.text, fontSize: 14, fontWeight: FontWeight.w700),
                                        ),
                                        const SizedBox(height: 2),
                                        Text(
                                          [
                                            if ((post.createdAt ?? '').isNotEmpty) post.createdAt!,
                                            if (minutes != null) '{n} min read'.trf({'n': minutes}),
                                          ].join('  ·  '),
                                          style: TextStyle(color: t.muted, fontSize: 12.5),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ).animate().fadeIn(delay: 200.ms),

                              // Summary (lead paragraph)
                              if ((post.shortDescription ?? '').trim().isNotEmpty) ...[
                                const SizedBox(height: 22),
                                Container(
                                  padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
                                  decoration: BoxDecoration(
                                    color: t.accent.withValues(alpha: t.isDark ? 0.1 : 0.07),
                                    borderRadius: BorderRadius.circular(16),
                                    border: Border(left: BorderSide(color: t.accent, width: 3)),
                                  ),
                                  child: Text(
                                    post.shortDescription!.trim(),
                                    style: TextStyle(color: t.body, fontSize: 15, height: 1.55, fontWeight: FontWeight.w500),
                                  ),
                                ),
                              ],

                              const SizedBox(height: 22),
                              Divider(height: 1, color: t.line),
                              const SizedBox(height: 22),

                              // Article body
                              if (hasBody)
                                (post.locked
                                        // A locked article fades out into the paywall.
                                        ? ShaderMask(
                                            blendMode: BlendMode.dstIn,
                                            shaderCallback: (rect) => LinearGradient(
                                              begin: Alignment.topCenter,
                                              end: Alignment.bottomCenter,
                                              colors: const [Colors.black, Colors.black, Colors.transparent],
                                              stops: [0, rect.height <= 0 ? 0.6 : (1 - 170 / rect.height).clamp(0.0, 1.0), 1],
                                            ).createShader(rect),
                                            child: _ArticleBody(html: post.description!),
                                          )
                                        : _ArticleBody(html: post.description!))
                                    .animate()
                                    .fadeIn(delay: 260.ms),

                              // Paid article: price and the Chapa pay button.
                              if (post.locked)
                                ArticlePaywall(key: ValueKey('paywall-${post.id}'), post: post, purchase: detail.purchase),

                              // Attachments (PDFs / videos)
                              if ((post.pdfs?.isNotEmpty ?? false) || (post.videoLinks?.isNotEmpty ?? false))
                                _AttachmentsSection(post: post),

                              // Gallery
                              if (post.images != null && post.images!.isNotEmpty) _ImageGallery(images: post.images!),

                              // Related
                              if (detail.relatedPosts.isNotEmpty) _RelatedSection(posts: detail.relatedPosts),

                              SizedBox(height: 24 + MediaQuery.paddingOf(context).bottom),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ),

                // Reading progress bar
                Positioned(
                  top: topPad + kToolbarHeight,
                  left: 0,
                  right: 0,
                  child: IgnorePointer(
                    child: ValueListenableBuilder<double>(
                      valueListenable: _progress,
                      builder: (_, v, __) => AnimatedOpacity(
                        opacity: v > 0.02 ? 1 : 0,
                        duration: const Duration(milliseconds: 200),
                        child: LinearProgressIndicator(
                          value: v,
                          minHeight: 3,
                          backgroundColor: Colors.transparent,
                          color: t.accent,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          );
        },
        loading: () => const SkeletonProductDetail(),
        error: (err, _) => _ErrorState(onRetry: _reload),
      ),
    );
  }
}

// ─────────────────────────── Article body ───────────────────────────

class _ArticleBody extends StatelessWidget {
  const _ArticleBody({required this.html});

  final String html;

  @override
  Widget build(BuildContext context) {
    final t = _Tone(context);
    final screenW = MediaQuery.sizeOf(context).width;

    return HtmlWidget(
      html,
      textStyle: TextStyle(color: t.body, fontSize: 16.5, height: 1.75),
      customStylesBuilder: (element) {
        switch (element.localName) {
          case 'img':
            return {'display': 'block', 'margin': '1.2em auto'.tr, 'max-width': '100%', 'height': 'auto'};
          case 'a':
            return {'color': t.accentHex, 'text-decoration': 'underline'};
          case 'p':
            return {'margin-bottom': '1.1em'};
          case 'h1':
          case 'h2':
            return {'font-size': '1.35em', 'font-weight': '800', 'margin': '1.4em 0 0.5em'.tr, 'line-height': '1.3'};
          case 'h3':
          case 'h4':
            return {'font-size': '1.15em', 'font-weight': '800', 'margin': '1.2em 0 0.4em'.tr, 'line-height': '1.3'};
          case 'li':
            return {'margin-bottom': '0.45em'};
          case 'blockquote':
            return {
              'border-left': '3px solid ${t.accentHex}',
              'padding-left': '14px',
              'margin': '1.2em 0'.tr,
              'font-style': 'italic',
            };
          case 'strong':
          case 'b':
            return {'font-weight': '700'};
        }
        if (element.classes.contains('ql-align-center')) return {'text-align': 'center'};
        return null;
      },
      customWidgetBuilder: (element) {
        if (element.localName != 'img') return null;
        final src = element.attributes['src'];
        if (src == null || src.isEmpty) return null;

        final parent = element.parent;
        final href = parent?.localName == 'a' ? parent!.attributes['href'] : null;
        final w = double.tryParse(element.attributes['width'] ?? '');
        final h = double.tryParse(element.attributes['height'] ?? '');
        final ratio = (w != null && h != null && w > 0 && h > 0) ? w / h : 16 / 9;

        Widget image = Padding(
          padding: const EdgeInsets.symmetric(vertical: 14),
          child: _InlineArticleImage(url: imageUrl(src), placeholderRatio: ratio, cacheWidth: screenW),
        );

        // Only tappable when the editor wrapped the image in a link.
        if (href != null && href.trim().isNotEmpty) {
          image = GestureDetector(
            onTap: () async {
              var raw = href.trim();
              if (!raw.startsWith('http://') &&
                  !raw.startsWith('https://') &&
                  !raw.startsWith('/') &&
                  !raw.startsWith('mailto:') &&
                  !raw.startsWith('tel:')) {
                raw = 'https://$raw';
              }
              await launchAllowedUrl(raw);
            },
            child: image,
          );
        }
        return image;
      },
      onTapUrl: (url) async => launchAllowedUrl(url),
    );
  }
}

/// Image inside the article text.
///
/// The shared OptimizedNetworkImage shows a SizedBox.expand placeholder; inside
/// HTML there is no height limit, so that placeholder overlapped the text until
/// the image finished loading. Here the placeholder keeps a fixed aspect ratio
/// (from the <img> width/height when given), and the loaded image then lays out
/// at its own size — nothing overlaps.
class _InlineArticleImage extends StatelessWidget {
  const _InlineArticleImage({required this.url, required this.placeholderRatio, required this.cacheWidth});

  final String url;
  final double placeholderRatio;
  final double cacheWidth;

  @override
  Widget build(BuildContext context) {
    final t = _Tone(context);
    final dpr = MediaQuery.devicePixelRatioOf(context);

    Widget box(Widget child) => AspectRatio(
          aspectRatio: placeholderRatio,
          child: ColoredBox(color: t.soft, child: Center(child: child)),
        );

    if (url.isEmpty) return const SizedBox.shrink();

    return ClipRRect(
      borderRadius: BorderRadius.circular(14),
      child: CachedNetworkImage(
        imageUrl: url,
        width: double.infinity,
        fit: BoxFit.fitWidth,
        memCacheWidth: (cacheWidth * dpr).round().clamp(1, 2400).toInt(),
        fadeInDuration: const Duration(milliseconds: 200),
        placeholder: (_, __) => box(
          SizedBox(
            width: 22,
            height: 22,
            child: CircularProgressIndicator(strokeWidth: 2, color: t.accent),
          ),
        ),
        errorWidget: (_, __, ___) => box(Icon(Icons.broken_image_outlined, color: t.faint, size: 32)),
      ),
    );
  }
}

// ─────────────────────────── Pieces ───────────────────────────

class _GlassButton extends StatelessWidget {
  const _GlassButton({required this.icon, required this.tooltip, required this.onTap});

  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Material(
        color: Colors.black.withValues(alpha: 0.35),
        shape: CircleBorder(side: BorderSide(color: Colors.white.withValues(alpha: 0.25))),
        child: InkWell(
          onTap: onTap,
          customBorder: const CircleBorder(),
          child: SizedBox(width: 42, height: 42, child: Icon(icon, color: Colors.white, size: 21)),
        ),
      ),
    );
  }
}

class _BannerImage extends StatelessWidget {
  const _BannerImage({required this.url});
  final String url;

  @override
  Widget build(BuildContext context) {
    final t = _Tone(context);
    if (url.isEmpty) {
      return ColoredBox(
        color: t.soft,
        child: Center(child: Icon(Icons.article_rounded, size: 64, color: t.faint)),
      );
    }
    final width = MediaQuery.sizeOf(context).width;
    final top = MediaQuery.paddingOf(context).top + kToolbarHeight;
    // The whole picture stays visible between the toolbar and the sheet; a blurred copy
    // fills the rest, so square or portrait covers are not cut off.
    return Stack(
      fit: StackFit.expand,
      children: [
        ImageFiltered(
          imageFilter: ImageFilter.blur(sigmaX: 24, sigmaY: 24),
          child: Opacity(
            opacity: 0.75,
            child: OptimizedNetworkImage(url: url, cacheWidth: width * 0.5, fit: BoxFit.cover),
          ),
        ),
        Padding(
          padding: EdgeInsets.only(top: top, bottom: 28),
          child: OptimizedNetworkImage(url: url, cacheWidth: width * 1.4, fit: BoxFit.contain),
        ),
      ],
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.text);
  final String text;

  @override
  Widget build(BuildContext context) {
    final t = _Tone(context);
    return Padding(
      padding: const EdgeInsets.only(top: 34, bottom: 14),
      child: Row(
        children: [
          Container(
            width: 4,
            height: 18,
            decoration: BoxDecoration(color: t.accent, borderRadius: BorderRadius.circular(4)),
          ),
          const SizedBox(width: 10),
          Text(text, style: TextStyle(color: t.text, fontSize: 18, fontWeight: FontWeight.w800, letterSpacing: -0.3)),
        ],
      ),
    );
  }
}

class _AttachmentsSection extends StatelessWidget {
  const _AttachmentsSection({required this.post});
  final PostModel post;

  @override
  Widget build(BuildContext context) {
    final t = _Tone(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _SectionTitle('Explore more'.tr),
        if (post.pdfs != null)
          ...post.pdfs!.map((pdf) => _AttachmentTile(
                icon: Icons.picture_as_pdf_rounded,
                title: pdf.name ?? 'Document'.tr,
                subtitle: pdf.size ?? 'View PDF'.tr,
                color: const Color(0xFFE5484D),
                onTap: pdf.url != null ? () => launchAllowedUrl(pdf.url!) : null,
              )),
        if (post.videoLinks != null)
          ...post.videoLinks!.map((url) => _AttachmentTile(
                icon: Icons.play_circle_fill_rounded,
                title: 'Watch video'.tr,
                subtitle: url,
                color: t.accent,
                onTap: () => launchAllowedUrl(url),
              )),
      ],
    );
  }
}

class _AttachmentTile extends StatelessWidget {
  const _AttachmentTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.color,
    this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final Color color;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final t = _Tone(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Container(
        decoration: BoxDecoration(
          color: t.card,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: t.line),
          boxShadow: t.shadow,
        ),
        child: Material(
          color: Colors.transparent,
          borderRadius: BorderRadius.circular(18),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Row(
                children: [
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(color: color.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(13)),
                    child: Icon(icon, color: color, size: 23),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(title, style: TextStyle(color: t.text, fontSize: 14.5, fontWeight: FontWeight.w700)),
                        const SizedBox(height: 2),
                        Text(
                          subtitle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(color: t.muted, fontSize: 12),
                        ),
                      ],
                    ),
                  ),
                  Icon(Icons.chevron_right_rounded, color: t.faint),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ImageGallery extends StatelessWidget {
  const _ImageGallery({required this.images});
  final List<String> images;

  @override
  Widget build(BuildContext context) {
    final t = _Tone(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _SectionTitle('Gallery'.tr),
        SizedBox(
          height: 170,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            clipBehavior: Clip.none,
            itemCount: images.length,
            physics: const BouncingScrollPhysics(),
            separatorBuilder: (_, __) => const SizedBox(width: 12),
            itemBuilder: (context, i) => ClipRRect(
              borderRadius: BorderRadius.circular(18),
              child: SizedBox(
                width: 250,
                child: ColoredBox(
                  color: t.soft,
                  // Width only, so photos keep their shape.
                  child: OptimizedNetworkImage(url: imageUrl(images[i]), cacheWidth: 260, fit: BoxFit.cover),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _RelatedSection extends StatelessWidget {
  const _RelatedSection({required this.posts});
  final List<PostModel> posts;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _SectionTitle('Related stories'.tr),
        SizedBox(
          height: 236,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            clipBehavior: Clip.none,
            padding: const EdgeInsets.only(bottom: 14),
            itemCount: posts.length > 6 ? 6 : posts.length,
            separatorBuilder: (_, __) => const SizedBox(width: 12),
            itemBuilder: (context, i) => _RelatedCard(post: posts[i]),
          ),
        ),
      ],
    );
  }
}

class _RelatedCard extends StatelessWidget {
  const _RelatedCard({required this.post});
  final PostModel post;

  @override
  Widget build(BuildContext context) {
    final t = _Tone(context);
    final category = post.categories.isNotEmpty ? post.categories.first : null;

    return Container(
      width: 220,
      decoration: BoxDecoration(
        color: t.card,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: t.line),
        boxShadow: t.shadow,
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(20),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => Navigator.of(context).pushReplacementNamed('/blog-detail', arguments: post.id),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(
                height: 118,
                child: ColoredBox(
                  color: t.soft,
                  child: OptimizedNetworkImage(url: imageUrl(post.banner), cacheWidth: 230, fit: BoxFit.cover),
                ),
              ),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (category != null)
                        Text(
                          category.toUpperCase(),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(color: t.accent, fontSize: 10, fontWeight: FontWeight.w800, letterSpacing: 1),
                        ),
                      const SizedBox(height: 3),
                      Text(
                        post.title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(color: t.text, fontSize: 14, height: 1.25, fontWeight: FontWeight.w700),
                      ),
                      const Spacer(),
                      if (post.createdAt != null)
                        Text(post.createdAt!, style: TextStyle(color: t.faint, fontSize: 11.5)),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ErrorState extends StatelessWidget {
  const _ErrorState({this.onRetry});
  final Future<void> Function()? onRetry;

  @override
  Widget build(BuildContext context) {
    final t = _Tone(context);
    return SafeArea(
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 84,
                height: 84,
                decoration: BoxDecoration(color: t.soft, shape: BoxShape.circle),
                child: Icon(Icons.article_outlined, size: 38, color: t.faint),
              ),
              const SizedBox(height: 16),
              Text(
                'Article not found or failed to load'.tr,
                textAlign: TextAlign.center,
                style: TextStyle(color: t.text, fontSize: 16, fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 20),
              if (onRetry != null)
                FilledButton(
                  onPressed: onRetry,
                  style: FilledButton.styleFrom(
                    backgroundColor: t.accent,
                    foregroundColor: t.onAccent,
                    padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 14),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                  ),
                  child: Text('Retry'.tr, style: TextStyle(fontWeight: FontWeight.w700)),
                ),
              TextButton(
                onPressed: () => Navigator.of(context).pop(),
                style: TextButton.styleFrom(foregroundColor: t.muted),
                child: Text('Back'.tr),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

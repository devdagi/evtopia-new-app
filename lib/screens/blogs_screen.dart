import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/post_model.dart';
import '../providers/home_provider.dart';
import '../widgets/article_language_toggle.dart';
import '../utils/force_refresh.dart';
import '../utils/image_url.dart';
import '../widgets/optimized_network_image.dart';
import '../widgets/skeleton_loader.dart';

// ─────────────────────────── Design tokens ───────────────────────────
// Magazine layout: soft grey page, featured story, compact article cards,
// green for categories and actions. Follows light / dark.

class _Tone {
  _Tone(BuildContext context) : isDark = Theme.of(context).brightness == Brightness.dark;

  final bool isDark;

  Color get bg => isDark ? const Color(0xFF0F1216) : const Color(0xFFF4F5F7);
  Color get card => isDark ? const Color(0xFF1A1F24) : Colors.white;
  Color get soft => isDark ? const Color(0xFF232A31) : const Color(0xFFECEEF1);
  Color get line => isDark ? Colors.white.withValues(alpha: 0.08) : const Color(0xFFE8EAED);
  Color get text => isDark ? const Color(0xFFE8EAED) : const Color(0xFF111316);
  Color get muted => isDark ? Colors.white.withValues(alpha: 0.62) : const Color(0xFF5F6872);
  Color get faint => isDark ? Colors.white.withValues(alpha: 0.35) : const Color(0xFF9AA2AC);
  Color get accent => isDark ? const Color(0xFF4ADE80) : const Color(0xFF16A05A);
  /// Dark "Read" button (charcoal on light, white on dark).
  Color get ink => isDark ? Colors.white : const Color(0xFF22272A);
  Color get onInk => isDark ? const Color(0xFF111316) : Colors.white;
  Color get onAccent => isDark ? const Color(0xFF04140A) : Colors.white;

  List<BoxShadow> get shadow => isDark
      ? const []
      : [BoxShadow(color: Colors.black.withValues(alpha: 0.05), blurRadius: 24, offset: const Offset(0, 10))];
}

/// Rough reading time (about 200 words a minute); null for very short text.
int? _readMinutes(PostModel post) {
  final raw = (post.description ?? post.shortDescription ?? '').replaceAll(RegExp(r'<[^>]*>'), ' ');
  final words = raw.split(RegExp(r'\s+')).where((w) => w.isNotEmpty).length;
  if (words < 40) return null;
  return (words / 200).ceil();
}

/// Date, reading time and language, shown with dots between them.
List<String> _metaParts(PostModel post) => [
      if ((post.createdAt ?? '').isNotEmpty) post.createdAt!,
      if (_readMinutes(post) != null) '${_readMinutes(post)} min read',
      if (post.categories.length > 1) post.categories[1] else post.language == 'am' ? 'Amharic' : 'English',
    ];

/// Coloured round badge for a category, like a company logo.
({IconData icon, Color bg, Color fg}) _categoryBadge(String? name) {
  final n = (name ?? '').toLowerCase();
  if (n.contains('battery')) return (icon: Icons.battery_charging_full_rounded, bg: const Color(0xFFFFD02F), fg: const Color(0xFF1B1B1B));
  if (n.contains('charg')) return (icon: Icons.ev_station_rounded, bg: const Color(0xFF2AA6F5), fg: Colors.white);
  if (n.contains('buy') || n.contains('price') || n.contains('market')) return (icon: Icons.shopping_bag_rounded, bg: const Color(0xFF16A05A), fg: Colors.white);
  if (n.contains('tech')) return (icon: Icons.memory_rounded, bg: const Color(0xFF7C5CFF), fg: Colors.white);
  if (n.contains('news')) return (icon: Icons.newspaper_rounded, bg: const Color(0xFFFF6B3D), fg: Colors.white);
  if (n.contains('maint') || n.contains('service') || n.contains('repair')) return (icon: Icons.build_rounded, bg: const Color(0xFF22272A), fg: Colors.white);
  if (n.contains('safe')) return (icon: Icons.shield_rounded, bg: const Color(0xFFE5484D), fg: Colors.white);
  return (icon: Icons.auto_stories_rounded, bg: const Color(0xFF16A05A), fg: Colors.white);
}

String _ago(DateTime? at) {
  if (at == null) return '…';
  final d = DateTime.now().difference(at);
  if (d.inSeconds < 10) return 'just now';
  if (d.inMinutes < 1) return '${d.inSeconds}s ago';
  if (d.inHours < 1) return '${d.inMinutes}m ago';
  return '${d.inHours}h ago';
}

/// Lists all blogs (paginated).
class BlogsScreen extends ConsumerStatefulWidget {
  const BlogsScreen({super.key});

  @override
  ConsumerState<BlogsScreen> createState() => _BlogsScreenState();
}

class _BlogsScreenState extends ConsumerState<BlogsScreen> {
  final ScrollController _scrollController = ScrollController();
  final TextEditingController _searchCtrl = TextEditingController();
  Timer? _searchDebounce;
  Timer? _clock;
  DateTime? _updatedAt;

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
    // Keeps "Last update … ago" current.
    _clock = Timer.periodic(const Duration(seconds: 20), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _clock?.cancel();
    _searchDebounce?.cancel();
    _searchCtrl.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  /// Blog and knowledge are one set of articles: chips pick a category on the server.
  void _pickCategory(String? slug) {
    ref.read(blogsListProvider.notifier).setFilter(category: slug);
    if (_scrollController.hasClients) {
      _scrollController.animateTo(0, duration: const Duration(milliseconds: 300), curve: Curves.easeOutCubic);
    }
  }

  void _onSearchChanged(String value) {
    _searchDebounce?.cancel();
    _searchDebounce = Timer(const Duration(milliseconds: 450), () {
      ref.read(blogsListProvider.notifier).setFilter(category: ref.read(blogsListProvider.notifier).category, search: value);
    });
    setState(() {});
  }

  void _clearSearch() {
    _searchCtrl.clear();
    _searchDebounce?.cancel();
    ref.read(blogsListProvider.notifier).setFilter(category: ref.read(blogsListProvider.notifier).category, search: '');
    setState(() {});
  }

  void _onScroll() {
    final notifier = ref.read(blogsListProvider.notifier);
    if (!notifier.hasMore) return;
    if (_scrollController.position.pixels >= _scrollController.position.maxScrollExtent - 200) {
      notifier.loadMore();
    }
  }

  Future<void> _refresh() async {
    ref.invalidate(blogDetailProvider);
    ref.invalidate(articleCategoriesProvider);
    await ForceRefresh.clearImageCaches();
    await ref.read(blogsListProvider.notifier).refresh();
  }

  @override
  Widget build(BuildContext context) {
    final t = _Tone(context);
    final async = ref.watch(blogsListProvider);
    ref.listen<AsyncValue<List<PostModel>>>(blogsListProvider, (_, next) {
      if (next is AsyncData) setState(() => _updatedAt = DateTime.now());
    });
    if (_updatedAt == null && async is AsyncData && async.valueOrNull?.isNotEmpty == true) _updatedAt = DateTime.now();
    final notifier = ref.read(blogsListProvider.notifier);
    final selected = notifier.category;
    final searching = notifier.search.isNotEmpty;
    final cats = ref.watch(articleCategoriesProvider).valueOrNull ?? const <ArticleCategory>[];
    ArticleCategory? selectedCat;
    for (final c in cats) {
      if (c.slug == selected) selectedCat = c;
    }
    final topPad = MediaQuery.paddingOf(context).top;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: t.bg,
        body: RefreshIndicator(
          onRefresh: _refresh,
          color: t.accent,
          edgeOffset: topPad,
          child: CustomScrollView(
            controller: _scrollController,
            physics: const AlwaysScrollableScrollPhysics(parent: BouncingScrollPhysics()),
            slivers: [
              // ── Header: the Articles photo behind the big title, last update, language and refresh ──
              SliverToBoxAdapter(
                child: ClipRRect(
                  borderRadius: const BorderRadius.vertical(bottom: Radius.circular(32)),
                  child: Stack(
                    children: [
                      Positioned.fill(
                        child: Image.asset('assets/images/blog.png', fit: BoxFit.cover, filterQuality: FilterQuality.medium),
                      ),
                      Positioned.fill(
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              colors: [Colors.black.withValues(alpha: 0.35), Colors.black.withValues(alpha: 0.78)],
                            ),
                          ),
                        ),
                      ),
                      Padding(
                        padding: EdgeInsets.fromLTRB(20, topPad + 8, 12, 22),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                if (Navigator.canPop(context))
                                  _RoundIcon(
                                    icon: Icons.arrow_back_ios_new_rounded,
                                    onTap: () => Navigator.of(context).maybePop(),
                                    onPhoto: true,
                                  ),
                                const Spacer(),
                                const ArticleLanguageToggle(),
                                const SizedBox(width: 8),
                                _RoundIcon(icon: Icons.refresh_rounded, onTap: _refresh, onPhoto: true),
                              ],
                            ),
                            const SizedBox(height: 46),
                            Text(
                              selectedCat?.name ?? 'Articles',
                              style: const TextStyle(color: Colors.white, fontSize: 40, height: 1.05, fontWeight: FontWeight.w400, letterSpacing: -1.4),
                            ),
                            const SizedBox(height: 8),
                            Row(
                              children: [
                                Text('Last update ', style: TextStyle(color: Colors.white.withValues(alpha: 0.7), fontSize: 14)),
                                Text(_ago(_updatedAt), style: const TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.w700)),
                                const Spacer(),
                                if (notifier.total > 0)
                                  Padding(
                                    padding: const EdgeInsets.only(right: 8),
                                    child: Text(
                                      '${notifier.total} article${notifier.total == 1 ? '' : 's'}',
                                      style: TextStyle(color: Colors.white.withValues(alpha: 0.85), fontSize: 14, fontWeight: FontWeight.w600),
                                    ),
                                  ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),

              // Search across all articles
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 18, 16, 0),
                  child: TextField(
                    controller: _searchCtrl,
                    onChanged: _onSearchChanged,
                    textInputAction: TextInputAction.search,
                    style: TextStyle(color: t.text, fontSize: 15),
                    decoration: InputDecoration(
                      hintText: 'Search articles',
                      hintStyle: TextStyle(color: t.faint),
                      prefixIcon: Icon(Icons.search_rounded, color: t.faint),
                      suffixIcon: _searchCtrl.text.isEmpty
                          ? null
                          : IconButton(icon: Icon(Icons.close_rounded, color: t.faint), onPressed: _clearSearch),
                      filled: true,
                      fillColor: t.card,
                      contentPadding: const EdgeInsets.symmetric(vertical: 16),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(30), borderSide: BorderSide(color: t.line)),
                      enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(30), borderSide: BorderSide(color: t.line)),
                      focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(30), borderSide: BorderSide(color: t.ink, width: 1.2)),
                    ),
                  ),
                ),
              ),

              // Categories from the server, with how many articles each has
              if (cats.isNotEmpty)
                SliverToBoxAdapter(
                  child: SizedBox(
                    height: 62,
                    child: ListView(
                      scrollDirection: Axis.horizontal,
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 6),
                      children: [
                        _CategoryChip(label: 'All', selected: selected == null, onTap: () => _pickCategory(null)),
                        for (final c in cats)
                          _CategoryChip(label: '${c.name}  ${c.count}', selected: selected == c.slug, onTap: () => _pickCategory(c.slug)),
                      ],
                    ),
                  ),
                ),

              if (selectedCat != null && (selectedCat.description ?? '').isNotEmpty && !searching)
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(20, 4, 20, 0),
                    child: Text(selectedCat.description!, style: TextStyle(color: t.faint, fontSize: 13.5, height: 1.35)),
                  ),
                ),

              ...async.when<List<Widget>>(
                data: (posts) {
                  if (posts.isEmpty) {
                    return [
                      SliverFillRemaining(
                        hasScrollBody: false,
                        child: searching || selected != null
                            ? const _EmptyState(message: 'No articles found')
                            : const _EmptyState(),
                      ),
                    ];
                  }
                  final visible = posts;
                  final featured = (visible.isNotEmpty && !searching) ? visible.first : null;
                  final rest = searching ? visible : (visible.length > 1 ? visible.sublist(1) : const <PostModel>[]);

                  return [
                    if (featured == null && rest.isEmpty)
                      const SliverToBoxAdapter(
                        child: Padding(
                          padding: EdgeInsets.all(32),
                          child: _EmptyState(message: 'No articles found'),
                        ),
                      )
                    else ...[
                      if (featured != null)
                      // Featured story
                      SliverToBoxAdapter(
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
                          child: _ArticleCard(
                            featured: true,
                            post: featured,
                            onTap: () => Navigator.of(context).pushNamed('/blog-detail', arguments: featured.id),
                          ).animate().fadeIn(duration: 350.ms).slideY(begin: 0.04, curve: Curves.easeOutCubic),
                        ),
                      ),

                      if (rest.isNotEmpty || searching)
                        SliverToBoxAdapter(
                          child: Padding(
                            padding: const EdgeInsets.fromLTRB(22, 28, 20, 14),
                            child: Text(
                              searching ? '${notifier.total} result${notifier.total == 1 ? '' : 's'}' : 'Latest',
                              style: TextStyle(color: t.text, fontSize: 26, fontWeight: FontWeight.w400, letterSpacing: -0.8),
                            ),
                          ),
                        ),

                      SliverPadding(
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        sliver: SliverList.separated(
                          itemCount: rest.length,
                          separatorBuilder: (_, __) => const SizedBox(height: 14),
                          itemBuilder: (context, i) => RepaintBoundary(
                            child: _ArticleCard(
                              post: rest[i],
                              onTap: () => Navigator.of(context).pushNamed('/blog-detail', arguments: rest[i].id),
                            ),
                          ),
                        ),
                      ),
                    ],

                    SliverToBoxAdapter(child: _LoadMoreFooter(notifier: notifier)),
                  ];
                },
                loading: () => [
                  const SliverFillRemaining(child: SkeletonProductList(itemCount: 6)),
                ],
                error: (err, _) => [
                  SliverFillRemaining(
                    hasScrollBody: false,
                    child: _ErrorState(onRetry: () => ref.read(blogsListProvider.notifier).refresh()),
                  ),
                ],
              ),

              const SliverToBoxAdapter(child: SizedBox(height: 120)),
            ],
          ),
        ),
      ),
    );
  }
}

// ─────────────────────────── Pieces ───────────────────────────

class _CategoryChip extends StatelessWidget {
  const _CategoryChip({required this.label, required this.selected, required this.onTap});

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = _Tone(context);
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: Material(
        color: selected ? t.ink : t.card,
        shape: StadiumBorder(side: BorderSide(color: selected ? t.ink : t.line)),
        child: InkWell(
          onTap: onTap,
          customBorder: const StadiumBorder(),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 18),
            child: Center(
              child: Text(
                label,
                style: TextStyle(
                  color: selected ? t.onInk : t.text,
                  fontSize: 13.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Cover extends StatelessWidget {
  const _Cover({required this.url, required this.cacheWidth, this.iconSize = 40});

  final String url;
  final double cacheWidth;
  final double iconSize;

  @override
  Widget build(BuildContext context) {
    final t = _Tone(context);
    final fallback = ColoredBox(
      color: t.soft,
      child: Center(child: Icon(Icons.article_rounded, size: iconSize, color: t.faint)),
    );
    if (url.isEmpty) return fallback;
    // Width only, so the photo keeps its shape (cover crops it).
    return ColoredBox(
      color: t.soft,
      child: OptimizedNetworkImage(
        url: url,
        cacheWidth: cacheWidth,
        fit: BoxFit.cover,
        errorBuilder: (_, __, ___) => fallback,
      ),
    );
  }
}

class _RoundIcon extends StatelessWidget {
  const _RoundIcon({required this.icon, required this.onTap, this.onPhoto = false});

  final IconData icon;
  final VoidCallback onTap;
  final bool onPhoto;

  @override
  Widget build(BuildContext context) {
    final t = _Tone(context);
    return Material(
      color: onPhoto ? Colors.black.withValues(alpha: 0.28) : t.card,
      shape: CircleBorder(side: BorderSide(color: onPhoto ? Colors.white.withValues(alpha: 0.35) : t.line)),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: SizedBox(width: 42, height: 42, child: Icon(icon, size: 19, color: onPhoto ? Colors.white : t.text)),
      ),
    );
  }
}

/// Article card: category badge like a company logo, a big light title,
/// details with dots, and a soft pill (photo + extras) next to a dark Read button.
class _ArticleCard extends StatelessWidget {
  const _ArticleCard({required this.post, required this.onTap, this.featured = false});

  final PostModel post;
  final VoidCallback onTap;
  final bool featured;

  @override
  Widget build(BuildContext context) {
    final t = _Tone(context);
    final category = post.categories.isNotEmpty ? post.categories.first : 'EVTOPIA Knowledge';
    final badge = _categoryBadge(category);
    final meta = _metaParts(post);
    final width = MediaQuery.sizeOf(context).width;
    final banner = imageUrl(post.banner);
    final bilingual = post.languages.length > 1;
    final price = (post.price ?? '').trim().replaceFirst(RegExp(r'\.0+$'), '');

    // What else the article has, for the pill.
    final videos = post.videoLinks?.length ?? 0;
    final pdfs = post.pdfs?.length ?? 0;
    final extras = [
      if (videos > 0) '$videos video${videos == 1 ? '' : 's'}',
      if (pdfs > 0) '$pdfs PDF${pdfs == 1 ? '' : 's'}',
    ];
    final pillText = extras.isNotEmpty ? extras.join(' + ') : (post.shortDescription ?? '').trim();
    final thumbs = <String>[
      if (banner.isNotEmpty) banner,
      for (final i in post.images ?? const <String>[]) imageUrl(i),
    ].where((u) => u.isNotEmpty).take(3).toList();

    return Container(
      decoration: BoxDecoration(color: t.card, borderRadius: BorderRadius.circular(32), boxShadow: t.shadow),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(32),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 18, 16, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Category like a company line, plus price / language badges
                Row(
                  children: [
                    Container(
                      width: 30,
                      height: 30,
                      decoration: BoxDecoration(color: badge.bg, shape: BoxShape.circle),
                      child: Icon(badge.icon, size: 16, color: badge.fg),
                    ),
                    const SizedBox(width: 9),
                    Expanded(
                      child: Text(
                        category,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(color: t.text, fontSize: 15, fontWeight: FontWeight.w600, letterSpacing: -0.2),
                      ),
                    ),
                    if (post.isPaid) _Tag(icon: Icons.lock_rounded, label: price.isEmpty ? 'Premium' : 'ETB $price'),
                    if (bilingual && !post.isPaid) const _Tag(label: 'EN · አማ'),
                  ],
                ),
                // Big photo only when ticked in admin ("Show the big image in the app").
                if (post.showBigImage && banner.isNotEmpty) ...[
                  const SizedBox(height: 16),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(22),
                    child: AspectRatio(aspectRatio: 16 / 9, child: _Cover(url: banner, cacheWidth: width, iconSize: 48)),
                  ),
                ],
                const SizedBox(height: 14),
                Text(
                  post.title,
                  maxLines: featured ? 4 : 3,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: t.text,
                    fontSize: featured ? 31 : 27,
                    height: 1.1,
                    fontWeight: FontWeight.w400,
                    letterSpacing: -0.9,
                  ),
                ),
                const SizedBox(height: 10),
                Wrap(
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 8,
                  runSpacing: 4,
                  children: [
                    for (var i = 0; i < meta.length; i++) ...[
                      if (i > 0) Container(width: 4, height: 4, decoration: BoxDecoration(color: t.faint, shape: BoxShape.circle)),
                      Text(meta[i], style: TextStyle(color: t.faint, fontSize: 14, fontWeight: FontWeight.w500)),
                    ],
                  ],
                ),
                const SizedBox(height: 16),
                Divider(height: 1, thickness: 1, color: t.line),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: Container(
                          padding: EdgeInsets.fromLTRB(thumbs.isEmpty ? 14 : 5, 5, 14, 5),
                          decoration: BoxDecoration(color: t.soft, borderRadius: BorderRadius.circular(30)),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (thumbs.isNotEmpty) ...[
                                SizedBox(
                                  width: 34.0 + (thumbs.length - 1) * 20,
                                  height: 34,
                                  child: Stack(
                                    children: [
                                      for (var i = 0; i < thumbs.length; i++)
                                        Positioned(
                                          left: i * 20.0,
                                          child: Container(
                                            width: 34,
                                            height: 34,
                                            decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: t.soft, width: 2)),
                                            child: ClipOval(child: _Cover(url: thumbs[i], cacheWidth: 80, iconSize: 14)),
                                          ),
                                        ),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 8),
                              ],
                              if (extras.isNotEmpty) ...[
                                Icon(videos > 0 ? Icons.play_circle_fill_rounded : Icons.picture_as_pdf_rounded, size: 16, color: t.muted),
                                const SizedBox(width: 5),
                              ],
                              Flexible(
                                child: Text(
                                  pillText.isEmpty ? 'Read the full story' : pillText,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(color: t.muted, fontSize: 13, fontWeight: FontWeight.w500),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Container(
                      height: 46,
                      padding: const EdgeInsets.symmetric(horizontal: 18),
                      decoration: BoxDecoration(color: t.ink, borderRadius: BorderRadius.circular(30)),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text('Read', style: TextStyle(color: t.onInk, fontSize: 15, fontWeight: FontWeight.w600)),
                          const SizedBox(width: 6),
                          Icon(Icons.north_east_rounded, size: 17, color: t.onInk),
                        ],
                      ),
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

class _Tag extends StatelessWidget {
  const _Tag({required this.label, this.icon});

  final String label;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final t = _Tone(context);
    final fg = t.text;
    return Container(
      margin: const EdgeInsets.only(left: 6),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(color: t.soft, borderRadius: BorderRadius.circular(20)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[Icon(icon, size: 13, color: fg), const SizedBox(width: 4)],
          Text(label, style: TextStyle(color: fg, fontSize: 12, fontWeight: FontWeight.w700)),
        ],
      ),
    );
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState({this.message = 'New stories coming soon'});

  final String message;

  @override
  Widget build(BuildContext context) {
    final t = _Tone(context);
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 84,
            height: 84,
            decoration: BoxDecoration(color: t.soft, shape: BoxShape.circle),
            child: Icon(Icons.auto_stories_rounded, size: 38, color: t.faint),
          ),
          const SizedBox(height: 16),
          Text(message, textAlign: TextAlign.center, style: TextStyle(color: t.muted, fontSize: 15, fontWeight: FontWeight.w600)),
        ],
      ).animate().fadeIn().scale(begin: const Offset(0.95, 0.95)),
    );
  }
}

class _ErrorState extends StatelessWidget {
  const _ErrorState({required this.onRetry});

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final t = _Tone(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 84,
              height: 84,
              decoration: BoxDecoration(color: t.soft, shape: BoxShape.circle),
              child: Icon(Icons.cloud_off_rounded, size: 38, color: t.faint),
            ),
            const SizedBox(height: 16),
            Text("Couldn't load stories", style: TextStyle(color: t.text, fontSize: 17, fontWeight: FontWeight.w800)),
            const SizedBox(height: 6),
            Text('Check your connection and try again.', style: TextStyle(color: t.muted, fontSize: 13.5)),
            const SizedBox(height: 20),
            FilledButton(
              onPressed: onRetry,
              style: FilledButton.styleFrom(
                backgroundColor: t.accent,
                foregroundColor: t.onAccent,
                padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 14),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
              ),
              child: const Text('Retry', style: TextStyle(fontWeight: FontWeight.w700)),
            ),
          ],
        ),
      ),
    );
  }
}

class _LoadMoreFooter extends StatelessWidget {
  const _LoadMoreFooter({required this.notifier});
  final BlogsNotifier notifier;

  @override
  Widget build(BuildContext context) {
    final t = _Tone(context);
    if (!notifier.hasMore) {
      return Padding(
        padding: const EdgeInsets.only(top: 24),
        child: Center(
          child: Text("You're all caught up", style: TextStyle(color: t.faint, fontSize: 12.5)),
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 24),
      child: Center(
        child: SizedBox(
          width: 22,
          height: 22,
          child: CircularProgressIndicator(strokeWidth: 2, color: t.accent),
        ),
      ),
    );
  }
}

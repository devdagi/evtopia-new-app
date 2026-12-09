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
  Color get onAccent => isDark ? const Color(0xFF04140A) : Colors.white;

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

String _meta(PostModel post) => [
      if ((post.createdAt ?? '').isNotEmpty) post.createdAt!,
      if (_readMinutes(post) != null) '${_readMinutes(post)} min read',
    ].join('  ·  ');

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

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
  }

  @override
  void dispose() {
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
          edgeOffset: topPad + kToolbarHeight,
          child: CustomScrollView(
            controller: _scrollController,
            physics: const AlwaysScrollableScrollPhysics(parent: BouncingScrollPhysics()),
            slivers: [
              // ── Header (original photo banner) ──
              SliverAppBar(
                expandedHeight: 160.0,
                floating: false,
                pinned: true,
                stretch: true,
                backgroundColor: Colors.transparent,
                elevation: 0,
                leading: Navigator.canPop(context)
                    ? IconButton(
                        icon: const Icon(Icons.arrow_back_ios_new_rounded, color: Colors.white, size: 20),
                        onPressed: () => Navigator.of(context).maybePop(),
                      )
                    : null,
                automaticallyImplyLeading: false,
                actions: [
                  const Center(child: ArticleLanguageToggle()),
                  IconButton(
                    icon: const Icon(Icons.refresh_rounded, color: Colors.white),
                    onPressed: _refresh,
                  ),
                  const SizedBox(width: 8),
                ],
                flexibleSpace: FlexibleSpaceBar(
                  stretchModes: const [StretchMode.zoomBackground, StretchMode.fadeTitle],
                  centerTitle: true,
                  title: Text(
                    'Articles',
                    style: TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w900,
                      fontSize: 20,
                      letterSpacing: -0.5,
                      shadows: [
                        Shadow(color: Colors.black.withValues(alpha: 0.2), offset: const Offset(0, 2), blurRadius: 4),
                      ],
                    ),
                  ),
                  background: Stack(
                    fit: StackFit.expand,
                    children: [
                      Image.asset(
                        'assets/images/blog.png',
                        fit: BoxFit.cover,
                        alignment: Alignment.center,
                        filterQuality: FilterQuality.medium,
                      ),
                      DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.bottomCenter,
                            end: Alignment.topCenter,
                            colors: [
                              Colors.black.withValues(alpha: 0.65),
                              Colors.black.withValues(alpha: 0.20),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),

              // Search across all articles
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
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
                      contentPadding: const EdgeInsets.symmetric(vertical: 12),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide(color: t.line)),
                      enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide(color: t.line)),
                      focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide(color: t.accent, width: 1.5)),
                    ),
                  ),
                ),
              ),

              // Categories from the server, with how many articles each has
              if (cats.isNotEmpty)
                SliverToBoxAdapter(
                  child: SizedBox(
                    height: 54,
                    child: ListView(
                      scrollDirection: Axis.horizontal,
                      padding: const EdgeInsets.fromLTRB(16, 10, 16, 6),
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
                          child: _FeaturedCard(
                            post: featured,
                            onTap: () => Navigator.of(context).pushNamed('/blog-detail', arguments: featured.id),
                          ).animate().fadeIn(duration: 350.ms).slideY(begin: 0.04, curve: Curves.easeOutCubic),
                        ),
                      ),

                      if (rest.isNotEmpty || searching)
                        SliverToBoxAdapter(
                          child: Padding(
                            padding: const EdgeInsets.fromLTRB(20, 26, 20, 12),
                            child: Text(
                              searching ? '${notifier.total} result${notifier.total == 1 ? '' : 's'}' : (selectedCat?.name ?? 'Latest articles'),
                              style: TextStyle(color: t.text, fontSize: 18, fontWeight: FontWeight.w800, letterSpacing: -0.3),
                            ),
                          ),
                        ),

                      SliverPadding(
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        sliver: SliverList.separated(
                          itemCount: rest.length,
                          separatorBuilder: (_, __) => const SizedBox(height: 16),
                          itemBuilder: (context, i) => RepaintBoundary(
                            child: _ArticleRow(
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
        color: selected ? t.accent : t.card,
        shape: StadiumBorder(side: BorderSide(color: selected ? t.accent : t.line)),
        child: InkWell(
          onTap: onTap,
          customBorder: const StadiumBorder(),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 15),
            child: Center(
              child: Text(
                label,
                style: TextStyle(
                  color: selected ? t.onAccent : t.text,
                  fontSize: 13,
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

class _FeaturedCard extends StatelessWidget {
  const _FeaturedCard({required this.post, required this.onTap});

  final PostModel post;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = _Tone(context);
    final category = post.categories.isNotEmpty ? post.categories.first : null;
    final meta = _meta(post);
    final width = MediaQuery.sizeOf(context).width;

    return Container(
      decoration: BoxDecoration(borderRadius: BorderRadius.circular(26), boxShadow: t.shadow),
      child: Material(
        borderRadius: BorderRadius.circular(26),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: AspectRatio(
            aspectRatio: 4 / 3.6,
            child: Stack(
              fit: StackFit.expand,
              children: [
                _Cover(url: imageUrl(post.banner), cacheWidth: width, iconSize: 56),
                DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [Colors.transparent, Colors.black.withValues(alpha: 0.88)],
                      stops: const [0.25, 1],
                    ),
                  ),
                ),
                Positioned(
                  top: 14,
                  left: 14,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                    decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(10)),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.auto_awesome_rounded, size: 13, color: Color(0xFF16A05A)),
                        SizedBox(width: 4),
                        Text(
                          'Featured',
                          style: TextStyle(color: Color(0xFF111316), fontSize: 11.5, fontWeight: FontWeight.w800),
                        ),
                      ],
                    ),
                  ),
                ),
                Positioned(
                  left: 18,
                  right: 18,
                  bottom: 18,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (category != null)
                        Container(
                          margin: const EdgeInsets.only(bottom: 10),
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                          decoration: BoxDecoration(color: t.accent, borderRadius: BorderRadius.circular(8)),
                          child: Text(
                            category,
                            style: TextStyle(color: t.onAccent, fontSize: 11, fontWeight: FontWeight.w800),
                          ),
                        ),
                      Text(
                        post.title,
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 22,
                          height: 1.2,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -0.5,
                        ),
                      ),
                      if ((post.shortDescription ?? '').trim().isNotEmpty) ...[
                        const SizedBox(height: 8),
                        Text(
                          post.shortDescription!.trim(),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(color: Colors.white.withValues(alpha: 0.78), fontSize: 13.5, height: 1.4),
                        ),
                      ],
                      if (meta.isNotEmpty) ...[
                        const SizedBox(height: 10),
                        Row(
                          children: [
                            Icon(Icons.schedule_rounded, size: 13, color: Colors.white.withValues(alpha: 0.7)),
                            const SizedBox(width: 5),
                            Text(meta, style: TextStyle(color: Colors.white.withValues(alpha: 0.7), fontSize: 12)),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ArticleRow extends StatelessWidget {
  const _ArticleRow({required this.post, required this.onTap});

  final PostModel post;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = _Tone(context);
    final category = post.categories.isNotEmpty ? post.categories.first : null;
    final meta = _meta(post);
    final summary = (post.shortDescription ?? '').trim();
    final width = MediaQuery.sizeOf(context).width;

    return Container(
      decoration: BoxDecoration(
        color: t.card,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: t.line),
        boxShadow: t.shadow,
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(24),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Big photo with category tag
                AspectRatio(
                  aspectRatio: 16 / 9,
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(18),
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        _Cover(url: imageUrl(post.banner), cacheWidth: width, iconSize: 44),
                        if (category != null)
                          Positioned(
                            top: 10,
                            left: 10,
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                              decoration: BoxDecoration(
                                color: Colors.white.withValues(alpha: 0.94),
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Text(
                                category.toUpperCase(),
                                style: const TextStyle(
                                  color: Color(0xFF16A05A),
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: 0.8,
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(6, 14, 6, 4),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        post.title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: t.text,
                          fontSize: 18,
                          height: 1.25,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -0.4,
                        ),
                      ),
                      if (summary.isNotEmpty) ...[
                        const SizedBox(height: 6),
                        Text(
                          summary,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(color: t.muted, fontSize: 13.5, height: 1.45),
                        ),
                      ],
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Icon(Icons.schedule_rounded, size: 14, color: t.faint),
                          const SizedBox(width: 5),
                          Expanded(
                            child: Text(
                              meta.isEmpty ? 'EVTOPIA Knowledge Hub' : meta,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(color: t.faint, fontSize: 12, fontWeight: FontWeight.w500),
                            ),
                          ),
                          Container(
                            width: 34,
                            height: 34,
                            decoration: BoxDecoration(color: t.accent.withValues(alpha: 0.14), shape: BoxShape.circle),
                            child: Icon(Icons.arrow_forward_rounded, size: 17, color: t.accent),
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

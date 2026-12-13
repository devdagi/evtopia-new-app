import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'article_language_provider.dart';
import 'auth_provider.dart';
import 'connectivity_provider.dart';
import '../models/contact_us_model.dart';
import '../models/home_data_model.dart';
import '../models/latest_ev_model.dart';
import '../models/post_model.dart';
import '../models/product_detail_model.dart';
import '../models/service_detail_model.dart';
import '../models/product_model.dart';
import '../services/dealer_service.dart';
import '../services/home_service.dart';
import '../core/i18n/app_strings.dart';

final homeServiceProvider = Provider<HomeService>((ref) {
  return HomeService(ref.watch(apiClientProvider));
});

final dealerServiceProvider = Provider<DealerService>((ref) {
  return DealerService(ref.watch(apiClientProvider));
});

final homeDataProvider = FutureProvider<HomeDataModel?>((ref) async {
  invalidateOnReconnect(ref);
  return ref.watch(homeServiceProvider).getHome(forceRefresh: true);
});

final latestEvsProvider = FutureProvider<List<LatestEvModel>>((ref) async {
  invalidateOnReconnect(ref);
  return ref.watch(homeServiceProvider).getLatestEvs(forceRefresh: true);
});

/// GET /api/products?page=1&per_page=12 (no default price cap — matches web)
final productsProvider = FutureProvider<ProductsResponse?>((ref) async {
  invalidateOnReconnect(ref);
  return ref.watch(homeServiceProvider).getProducts(
        page: 1,
        perPage: 12,
        search: '',
        forceRefresh: true,
      );
});

/// Latest products for home "Our Latest EV's" (same endpoint as web: GET /api/latest-products).
final latestProductsProvider = FutureProvider<ProductsResponse?>((ref) async {
  invalidateOnReconnect(ref);
  return ref.watch(homeServiceProvider).getLatestProducts(
        limit: 10,
        forceRefresh: true,
      );
});

/// Top 10 most liked EVs for home page (GET /api/products with sort_by=most_liked).
final topLikedProductsProvider = FutureProvider<ProductsResponse?>((ref) async {
  invalidateOnReconnect(ref);
  return ref.watch(homeServiceProvider).getProducts(
        page: 1,
        perPage: 10,
        search: '',
        sortBy: 'most_liked',
        forceRefresh: true,
      );
});

/// Request a tab switch from child screens. Set to desired index (0-3); MainShellScreen listens and resets to null.
final mainTabRequestNotifier = ValueNotifier<int?>(null);

/// Search query passed to EVs ProductsScreen (e.g. from Home search bar)
final productSearchQueryNotifier = ValueNotifier<String>('');

/// Sort filters passed to EVs ProductsScreen (e.g. from Home page See All buttons)
final productSortByNotifier = ValueNotifier<String?>(null);
final productSortTypeNotifier = ValueNotifier<String?>(null);

/// User's favorite (liked) products. Returns empty list if not authenticated.
final favoriteProductsProvider = FutureProvider<List<ProductModel>>((ref) async {
  invalidateOnReconnect(ref);
  final auth = ref.watch(authProvider);
  if (auth.user == null || !auth.isAuthenticated) return [];
  return ref.watch(homeServiceProvider).getFavoriteProducts(forceRefresh: true);
});

/// GET /api/product-details?product_id=X
final productDetailProvider =
    FutureProvider.autoDispose.family<ProductDetailModel?, int>((ref, productId) async {
  invalidateOnReconnect(ref);
  return ref.watch(homeServiceProvider).getProductDetails(productId, forceRefresh: true);
});

/// GET /api/service-details?service_id=X
final serviceDetailProvider = FutureProvider.family<ServiceDetailModel?, int>((ref, serviceId) async {
  invalidateOnReconnect(ref);
  return ref.watch(homeServiceProvider).getServiceDetails(serviceId, forceRefresh: true);
});

/// GET /api/shops
final shopsProvider = FutureProvider<ShopsResponse?>((ref) async {
  invalidateOnReconnect(ref);
  return ref.watch(homeServiceProvider).getShops(page: 1, perPage: 10, forceRefresh: true);
});

/// GET /api/contact-us – from old app (product detail Contact Us bottom sheet).
final contactUsProvider = FutureProvider<ContactUsModel?>((ref) async {
  invalidateOnReconnect(ref);
  return ref.watch(homeServiceProvider).getContactUs(forceRefresh: true);
});

/// GET /api/blog-details?post_id=X
final blogDetailProvider = FutureProvider.family<BlogDetailModel?, int>((ref, postId) async {
  invalidateOnReconnect(ref);
  // Always bypass HTTP/image stale reads when (re)loading a post.
  final lang = ref.watch(articleLanguageProvider);
  // Signing in or out changes what a paid article shows.
  ref.watch(authProvider.select((a) => a.user?.id));
  return ref.watch(homeServiceProvider).getBlogDetails(postId, lang: lang, forceRefresh: true);
});

/// Paginated blogs list for Blogs screen. Loads page 1 then loadMore() for next pages.
class BlogsNotifier extends StateNotifier<AsyncValue<List<PostModel>>> {
  BlogsNotifier(this._service, {String lang = 'en'})
      : _lang = lang,
        super(const AsyncValue.data([])) {
    loadMore();
  }

  final HomeService _service;
  int _page = 0;
  int _total = 0;
  bool _hasMore = true;
  bool _loading = false;
  static const int _perPage = 10;

  /// Current filter: category slug (null = all articles) and search words.
  String? _category;
  String _search = '';
  /// Bumped on every filter change so a late answer for an old filter is ignored.
  int _gen = 0;
  /// Article language: 'en' or 'am'.
  String _lang;

  int get total => _total;
  bool get hasMore => _hasMore;
  String? get category => _category;
  String get search => _search;

  /// Show one category (slug) or all (null), optionally searched. Reloads from page 1.
  Future<void> setFilter({String? category, String? search}) async {
    final nextSearch = (search ?? _search).trim();
    if (category == _category && nextSearch == _search) return;
    _category = category;
    _search = nextSearch;
    _gen++;
    _page = 0;
    _hasMore = true;
    _loading = false;
    state = const AsyncValue.loading();
    await loadMore();
  }

  /// Reload in another language, keeping the category and search.
  Future<void> setLanguage(String lang) async {
    if (lang == _lang) return;
    _lang = lang;
    _gen++;
    _page = 0;
    _hasMore = true;
    _loading = false;
    state = const AsyncValue.loading();
    await loadMore();
  }

  Future<void> refresh() async {
    _gen++;
    _page = 0;
    _hasMore = true;
    _loading = false;
    state = const AsyncValue.loading();
    await loadMore(forceRefresh: true);
  }

  Future<void> loadMore({bool forceRefresh = false}) async {
    if (!_hasMore || _loading) return;
    _loading = true;
    final current = state.value ?? [];
    final isInitial = current.isEmpty || forceRefresh;
    if (isInitial && state is! AsyncLoading) {
      state = const AsyncValue.loading();
    }
    final gen = _gen;
    try {
      final res = await _service.getArticles(
        page: _page + 1,
        perPage: _perPage,
        category: _category,
        search: _search,
        lang: _lang,
        forceRefresh: forceRefresh,
      );
      if (gen != _gen) return; // the filter changed while this page was loading
      if (res == null) {
        if (isInitial) {
          state = AsyncValue.error(
            Exception('Failed to load blogs'.tr),
            StackTrace.current,
          );
        } else {
          state = AsyncValue.data(current);
        }
        return;
      }
      _total = res.total;
      _page = _page + 1;
      final merged = forceRefresh || current.isEmpty
          ? res.posts
          : [...current, ...res.posts];
      _hasMore = merged.length < res.total;
      state = AsyncValue.data(merged);
    } catch (e, st) {
      if (isInitial) {
        state = AsyncValue.error(e, st);
      } else {
        state = AsyncValue.data(current);
      }
    } finally {
      if (gen == _gen) _loading = false;
    }
  }
}

/// Article categories with counts (blog and knowledge in one).
final articleCategoriesProvider = FutureProvider<List<ArticleCategory>>((ref) async {
  invalidateOnReconnect(ref);
  final lang = ref.watch(articleLanguageProvider);
  return ref.watch(homeServiceProvider).getArticleCategories(lang: lang, forceRefresh: true);
});

final blogsListProvider = StateNotifierProvider<BlogsNotifier, AsyncValue<List<PostModel>>>((ref) {
  final notifier = BlogsNotifier(ref.watch(homeServiceProvider), lang: ref.read(articleLanguageProvider));
  ref.listen<String>(articleLanguageProvider, (previous, next) => notifier.setLanguage(next));
  ref.listen<bool>(connectivityProvider, (previous, next) {
    if (previous == false && next == true) {
      notifier.refresh();
    }
  });
  return notifier;
});

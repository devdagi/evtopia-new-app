import 'package:dio/dio.dart';

import '../core/constants/api_constants.dart';
import '../core/network/api_client.dart';
import '../models/home_data_model.dart';
import '../models/latest_ev_model.dart';
import '../models/post_model.dart';
import '../models/product_model.dart';
import '../models/contact_us_model.dart';
import '../models/product_detail_model.dart'; // ProductDetailModel, RelatedProductModel
import '../models/service_detail_model.dart';
import '../models/service_model.dart';
import '../models/shop_model.dart';
import '../utils/force_refresh.dart';
import '../core/i18n/app_strings.dart';

/// Fetches home, services, and blogs from evtopia-ecom API.
class HomeService {
  HomeService(this._api);

  final ApiClient _api;

  /// GET /api/home - returns banners, popular_products, popular_services, posts. Backend wraps in { message, data }.
  Future<HomeDataModel?> getHome({bool forceRefresh = false}) async {
    try {
      final response = await _api.dio.get<Map<String, dynamic>>(
        ApiConstants.homePath,
        queryParameters: ForceRefresh.queryParams(forceRefresh: forceRefresh),
        options: ForceRefresh.dioOptions(forceRefresh: forceRefresh),
      );
      if (response.statusCode != 200 || response.data == null) return null;
      final data = response.data!['data'];
      if (data is! Map<String, dynamic>) return null;
      return HomeDataModel.fromJson(data);
    } on DioException catch (_) {
      return null;
    } catch (_) {
      return null;
    }
  }

  /// GET /api/services - optional page, per_page. Backend: { data: { total, services } }.
  Future<ServicesResponse?> getServices({
    int page = 1,
    int perPage = 10,
    bool forceRefresh = false,
  }) async {
    try {
      final response = await _api.dio.get<Map<String, dynamic>>(
        ApiConstants.servicesPath,
        queryParameters: ForceRefresh.queryParams(
          forceRefresh: forceRefresh,
          base: {'page': page, 'per_page': perPage},
        ),
        options: ForceRefresh.dioOptions(forceRefresh: forceRefresh),
      );
      if (response.statusCode != 200 || response.data == null) return null;
      final data = response.data!['data'];
      if (data is! Map<String, dynamic>) return null;
      final list = data['services'];
      final total = data['total'] as int? ?? 0;
      final services = list is List
          ? list.whereType<Map<String, dynamic>>().map(ServiceModel.fromJson).toList()
          : <ServiceModel>[];
      return ServicesResponse(total: total, services: services);
    } on DioException catch (_) {
      return null;
    }
  }

  /// GET /api/latest-evs - returns raw JSON array (no data wrapper).
  Future<List<LatestEvModel>> getLatestEvs({bool forceRefresh = false}) async {
    try {
      final response = await _api.dio.get<dynamic>(
        ApiConstants.latestEvsPath,
        queryParameters: ForceRefresh.queryParams(forceRefresh: forceRefresh),
        options: ForceRefresh.dioOptions(forceRefresh: forceRefresh),
      );
      if (response.statusCode != 200 || response.data == null) return [];
      final list = response.data;
      if (list is! List) return [];
      return list
          .whereType<Map<String, dynamic>>()
          .map(LatestEvModel.fromJson)
          .toList();
    } on DioException catch (_) {
      return [];
    } catch (_) {
      return [];
    }
  }

  /// GET /api/latest-products - returns { message, data: { products: [...] } }. Latest products for home section.
  /// Returns null if server returns non-JSON (e.g. HTML when route is not deployed).
  Future<ProductsResponse?> getLatestProducts({
    int limit = 8,
    bool forceRefresh = false,
  }) async {
    try {
      final response = await _api.dio.get<dynamic>(
        ApiConstants.latestProductsPath,
        queryParameters: ForceRefresh.queryParams(
          forceRefresh: forceRefresh,
          base: {'limit': limit},
        ),
        options: ForceRefresh.dioOptions(forceRefresh: forceRefresh),
      );
      if (response.statusCode != 200 || response.data == null) return null;
      final body = response.data;
      if (body is! Map<String, dynamic>) return null;
      final data = body['data'];
      if (data is! Map<String, dynamic>) return null;
      final raw = data['products'];
      if (raw is! List) return ProductsResponse(total: 0, products: []);
      final products = <ProductModel>[];
      for (final e in raw) {
        final map = _toMapStringDynamic(e);
        if (map != null) {
          try {
            products.add(ProductModel.fromJson(map));
          } catch (_) {
            // skip invalid item
          }
        }
      }
      return ProductsResponse(total: products.length, products: products);
    } on DioException catch (_) {
      return null;
    } catch (_) {
      return null;
    }
  }

  static Map<String, dynamic>? _toMapStringDynamic(dynamic value) {
    if (value == null) return null;
    if (value is Map<String, dynamic>) return value;
    if (value is Map) {
      return Map<String, dynamic>.from(
        value.map((k, v) => MapEntry(k?.toString() ?? '', v)),
      );
    }
    return null;
  }

  /// GET /api/mobile_blogs - optional page, per_page. Backend: { data: { total, posts } }.
  Future<PostsResponse?> getBlogs({
    int page = 1,
    int perPage = 10,
    bool forceRefresh = false,
  }) async {
    try {
      final response = await _api.dio.get<Map<String, dynamic>>(
        ApiConstants.blogsPath,
        queryParameters: ForceRefresh.queryParams(
          forceRefresh: forceRefresh,
          base: {'page': page, 'per_page': perPage},
        ),
        options: ForceRefresh.dioOptions(forceRefresh: forceRefresh),
      );
      if (response.statusCode != 200 || response.data == null) return null;
      final data = response.data!['data'];
      if (data is! Map<String, dynamic>) return null;
      final list = data['posts'];
      final total = data['total'] as int? ?? 0;
      final posts = list is List
          ? list.whereType<Map<String, dynamic>>().map(PostModel.fromJson).toList()
          : <PostModel>[];
      return PostsResponse(total: total, posts: posts);
    } on DioException catch (_) {
      return null;
    }
  }

  /// GET /api/articles - blog and knowledge in one, optional category (slug) and search.
  /// Backend: { data: { total, posts, ... } }.
  Future<PostsResponse?> getArticles({
    int page = 1,
    int perPage = 10,
    String? category,
    String? search,
    String? lang,
    bool forceRefresh = false,
  }) async {
    try {
      final response = await _api.dio.get<Map<String, dynamic>>(
        ApiConstants.articlesPath,
        queryParameters: ForceRefresh.queryParams(
          forceRefresh: forceRefresh,
          base: {
            'page': page,
            'per_page': perPage,
            if (category != null && category.isNotEmpty) 'category': category,
            if (search != null && search.trim().isNotEmpty) 'search': search.trim(),
            if (lang != null) 'lang': lang,
          },
        ),
        options: ForceRefresh.dioOptions(forceRefresh: forceRefresh),
      );
      if (response.statusCode != 200 || response.data == null) return null;
      final data = response.data!['data'];
      if (data is! Map<String, dynamic>) return null;
      final list = data['posts'];
      final total = data['total'] as int? ?? 0;
      final posts = list is List
          ? list.whereType<Map<String, dynamic>>().map(PostModel.fromJson).toList()
          : <PostModel>[];
      return PostsResponse(total: total, posts: posts);
    } on DioException catch (e) {
      // Server not updated yet: fall back to the older list (no filters).
      if (e.response?.statusCode == 404 && (category == null || category.isEmpty) && (search == null || search.trim().isEmpty)) {
        return getBlogs(page: page, perPage: perPage, forceRefresh: forceRefresh);
      }
      return null;
    }
  }

  /// GET /api/article-categories. Backend: { data: { categories: [{ id, name, slug, description, count }] } }.
  Future<List<ArticleCategory>> getArticleCategories({String? lang, bool forceRefresh = false}) async {
    try {
      final response = await _api.dio.get<Map<String, dynamic>>(
        ApiConstants.articleCategoriesPath,
        queryParameters: ForceRefresh.queryParams(forceRefresh: forceRefresh, base: {if (lang != null) 'lang': lang}),
        options: ForceRefresh.dioOptions(forceRefresh: forceRefresh),
      );
      final data = response.data?['data'];
      final list = data is Map ? data['categories'] : null;
      if (list is! List) return const [];
      return list
          .whereType<Map>()
          .map((m) => ArticleCategory.fromJson(Map<String, dynamic>.from(m)))
          .where((c) => c.name.isNotEmpty)
          .toList();
    } on DioException catch (_) {
      return const [];
    }
  }

  /// POST /api/articles/{id}/purchase: starts a Chapa checkout. Throws [ArticlePurchaseException] with a readable message.
  Future<ArticleCheckout> startArticleCheckout(int postId) async {
    try {
      final response = await _api.dio.post<Map<String, dynamic>>(
        ApiConstants.articlePurchasePath(postId),
        data: {'source': 'app'},
      );
      final data = response.data?['data'];
      final url = data is Map ? data['checkout_url']?.toString() : null;
      final txRef = data is Map ? data['tx_ref']?.toString() : null;
      if (url == null || url.isEmpty || txRef == null || txRef.isEmpty) {
        throw ArticlePurchaseException('Could not open Chapa. Please try again.'.tr);
      }
      return ArticleCheckout(checkoutUrl: url, txRef: txRef);
    } on DioException catch (e) {
      throw _purchaseError(e, 'Could not open Chapa. Check your connection and try again.'.tr);
    }
  }

  /// POST /api/article-payments/{txRef}/verify: asks the server to confirm the payment with Chapa.
  /// Returns true when the article is unlocked.
  Future<({bool unlocked, ArticlePurchaseInfo? purchase})> verifyArticlePayment(String txRef) async {
    try {
      final response = await _api.dio.post<Map<String, dynamic>>(ApiConstants.articlePaymentVerifyPath(txRef));
      final data = response.data?['data'];
      return (
        unlocked: data is Map && data['unlocked'] == true,
        purchase: data is Map ? ArticlePurchaseInfo.fromJson(data['purchase']) : null,
      );
    } on DioException catch (e) {
      throw _purchaseError(e, 'Could not check the payment. Please try again.'.tr);
    }
  }

  ArticlePurchaseException _purchaseError(DioException e, String fallback) {
    final body = e.response?.data;
    String? message;
    if (body is Map) {
      final errors = body['errors'];
      if (errors is Map && errors.isNotEmpty) {
        final first = errors.values.first;
        message = first is List && first.isNotEmpty ? first.first.toString() : first.toString();
      }
      message ??= body['message']?.toString();
    }
    if (e.response?.statusCode == 401) message = 'Please sign in again to pay.'.tr;
    return ArticlePurchaseException(
      message ?? fallback,
      alreadyUnlocked: e.response?.statusCode == 409,
    );
  }

  /// GET /api/blog-details?post_id=X. Backend: { data: { post, related_posts } }.
  /// Returns null only when the post is genuinely missing (404).
  /// Network/parse failures throw so Riverpod can show Retry instead of caching null.
  Future<BlogDetailModel?> getBlogDetails(
    int postId, {
    String? lang,
    bool forceRefresh = false,
  }) async {
    try {
      final response = await _api.dio.get<Map<String, dynamic>>(
        ApiConstants.blogDetailsPath,
        queryParameters: ForceRefresh.queryParams(
          forceRefresh: forceRefresh,
          base: {'post_id': postId, 'all': 1, if (lang != null) 'lang': lang},
        ),
        options: ForceRefresh.dioOptions(forceRefresh: forceRefresh),
      );
      if (response.statusCode != 200 || response.data == null) {
        throw StateError('Blog details request failed (${response.statusCode})');
      }
      final data = _toMapStringDynamic(response.data!['data']);
      if (data == null) {
        throw StateError('Invalid blog details response'.tr);
      }
      final postJson = _toMapStringDynamic(data['post']);
      if (postJson == null) {
        throw StateError('Blog post missing in response'.tr);
      }
      final post = PostModel.fromJson(postJson);
      final relatedList = data['related_posts'];
      final related = <PostModel>[];
      if (relatedList is List) {
        for (final item in relatedList) {
          final map = _toMapStringDynamic(item);
          if (map != null) {
            related.add(PostModel.fromJson(map));
          }
        }
      }
      return BlogDetailModel(
        post: post,
        relatedPosts: related,
        purchase: ArticlePurchaseInfo.fromJson(data['purchase']),
      );
    } on DioException catch (e) {
      if (e.response?.statusCode == 404) return null;
      rethrow;
    }
  }

  /// GET /api/products. Backend: { data: { total, products, dealers? } }.
  /// Only sends min_price/max_price when the caller sets a real filter (matches web Product.vue).
  /// sort_by: newest, low_to_high, heigh_to_low, top_selling, most_liked
  /// sort_type: popular_products (by visits)
  Future<ProductsResponse?> getProducts({
    int page = 1,
    int perPage = 12,
    String search = '',
    double? minPrice,
    double? maxPrice,
    String? sortBy,
    String? sortType,
    bool includeDealers = false,
    bool forceRefresh = false,
  }) async {
    try {
      final params = <String, dynamic>{
        'page': page,
        'per_page': perPage,
        'search': search,
      };
      // Match web: omit default range so cars priced above 10M still appear.
      if (minPrice != null && minPrice > 0) params['min_price'] = minPrice;
      if (maxPrice != null) params['max_price'] = maxPrice;
      if (sortBy != null && sortBy.isNotEmpty) params['sort_by'] = sortBy;
      if (sortType != null && sortType.isNotEmpty) params['sort_type'] = sortType;
      if (includeDealers) params['include_dealers'] = 1;
      final response = await _api.dio.get<Map<String, dynamic>>(
        ApiConstants.productsPath,
        queryParameters: ForceRefresh.queryParams(
          forceRefresh: forceRefresh,
          base: params,
        ),
        options: ForceRefresh.dioOptions(forceRefresh: forceRefresh),
      );
      if (response.statusCode != 200 || response.data == null) return null;
      final data = response.data!['data'];
      if (data is! Map<String, dynamic>) return null;
      final list = data['products'];
      final total = data['total'] as int? ?? 0;
      final products = <ProductModel>[];
      if (list is List) {
        for (final e in list) {
          final map = _toMapStringDynamic(e);
          if (map != null) {
            try {
              products.add(ProductModel.fromJson(map));
            } catch (_) {}
          }
        }
      }
      return ProductsResponse(total: total, products: products);
    } on DioException catch (_) {
      return null;
    }
  }

  /// GET /api/product-details?product_id=X. Backend: { data: { product, related_products } } – full UI/API from old app.
  /// Returns null only on 404. Network/parse failures throw so providers can Retry.
  Future<ProductDetailModel?> getProductDetails(
    int productId, {
    bool forceRefresh = false,
  }) async {
    try {
      final response = await _api.dio.get<Map<String, dynamic>>(
        ApiConstants.productDetailsPath,
        queryParameters: ForceRefresh.queryParams(
          forceRefresh: forceRefresh,
          base: {'product_id': productId},
        ),
        options: ForceRefresh.dioOptions(forceRefresh: forceRefresh),
      );
      if (response.statusCode != 200 || response.data == null) {
        throw StateError('Product details request failed (${response.statusCode})');
      }
      final data = _toMapStringDynamic(response.data!['data']);
      if (data == null) {
        throw StateError('Invalid product details response'.tr);
      }
      final product = _toMapStringDynamic(data['product']);
      if (product == null) {
        throw StateError('Product missing in response'.tr);
      }
      final main = ProductDetailModel.fromJson(product);
      final relatedList = data['related_products'];
      final related = <RelatedProductModel>[];
      if (relatedList is List) {
        for (final e in relatedList) {
          final map = _toMapStringDynamic(e);
          if (map != null) {
            related.add(RelatedProductModel.fromJson(map));
          }
        }
      }
      return ProductDetailModel(
        id: main.id,
        name: main.name,
        shortDescription: main.shortDescription,
        description: main.description,
        price: main.price,
        discountPrice: main.discountPrice,
        discountPercentage: main.discountPercentage,
        rating: main.rating,
        brand: main.brand,
        model: main.model,
        year: main.year,
        drivingRange: main.drivingRange,
        batteryCapacity: main.batteryCapacity,
        peakPower: main.peakPower,
        thumbnails: main.thumbnails,
        shopName: main.shopName,
        shopLogo: main.shopLogo,
        shopId: main.shopId,
        sellerEmail: main.sellerEmail,
        sellerPhone: main.sellerPhone,
        relatedProducts: related,
        visitCount: main.visitCount,
        favoritesCount: main.favoritesCount,
        isFavorite: main.isFavorite,
        verifiedByEvtopia: main.verifiedByEvtopia,
      );
    } on DioException catch (e) {
      if (e.response?.statusCode == 404) return null;
      rethrow;
    }
  }

  /// POST /api/favorite-add-or-remove - toggle favorite. Auth required.
  /// Supports marketplace products and dealer inventory.
  Future<void> toggleFavorite(int productId) async {
    await _api.dio.post(
      ApiConstants.favoriteAddOrRemovePath,
      data: {'product_id': productId},
    );
  }

  /// Toggle favorite for a catalog card (marketplace or dealer inventory).
  Future<void> toggleCatalogFavorite(ProductModel product) async {
    if (product.isDealerListing) {
      await toggleDealerInventoryFavorite(product.inventoryId ?? product.id);
      return;
    }
    await toggleFavorite(product.id);
  }

  /// POST /api/favorite-add-or-remove with dealer_inventory_id.
  Future<void> toggleDealerInventoryFavorite(int inventoryId) async {
    await _api.dio.post(
      ApiConstants.favoriteAddOrRemovePath,
      data: {'dealer_inventory_id': inventoryId},
    );
  }

  /// GET /api/favorite-products - list of user's favorite products. Auth required.
  Future<List<ProductModel>> getFavoriteProducts({bool forceRefresh = false}) async {
    final response = await _api.dio.get<Map<String, dynamic>>(
      ApiConstants.favoriteProductsPath,
      queryParameters: ForceRefresh.queryParams(forceRefresh: forceRefresh),
      options: ForceRefresh.dioOptions(forceRefresh: forceRefresh),
    );
    if (response.statusCode != 200 || response.data == null) return [];
    final data = response.data!['data'];
    if (data is! Map<String, dynamic>) return [];
    final list = data['products'];
    if (list is! List) return [];
    return list
        .whereType<Map<String, dynamic>>()
        .map(ProductModel.fromJson)
        .toList();
  }

  /// GET /api/contact-us – contact info (phone, email, social_links). From old app.
  Future<ContactUsModel?> getContactUs({bool forceRefresh = false}) async {
    try {
      final response = await _api.dio.get<Map<String, dynamic>>(
        ApiConstants.contactUsPath,
        queryParameters: ForceRefresh.queryParams(forceRefresh: forceRefresh),
        options: ForceRefresh.dioOptions(forceRefresh: forceRefresh),
      );
      if (response.statusCode != 200 || response.data == null) return null;
      final data = response.data!;
      final inner = data['data'];
      if (inner is Map<String, dynamic>) {
        return ContactUsModel(
          message: data['message'] as String? ?? '',
          data: ContactUsData.fromMap(inner),
        );
      }
      return ContactUsModel.fromJson(data);
    } on DioException catch (_) {
      return null;
    } catch (_) {
      return null;
    }
  }

  /// GET /api/service-details?service_id=X. Backend: { data: { product, related_products, popular_products } }.
  /// Returns null only on 404. Network/parse failures throw so providers can Retry.
  Future<ServiceDetailModel?> getServiceDetails(
    int serviceId, {
    bool forceRefresh = false,
  }) async {
    try {
      final response = await _api.dio.get<Map<String, dynamic>>(
        ApiConstants.serviceDetailsPath,
        queryParameters: ForceRefresh.queryParams(
          forceRefresh: forceRefresh,
          base: {'service_id': serviceId},
        ),
        options: ForceRefresh.dioOptions(forceRefresh: forceRefresh),
      );
      if (response.statusCode != 200 || response.data == null) {
        throw StateError('Service details request failed (${response.statusCode})');
      }
      final data = _toMapStringDynamic(response.data!['data']);
      if (data == null) {
        throw StateError('Invalid service details response'.tr);
      }
      final product = _toMapStringDynamic(data['product']);
      if (product == null) {
        throw StateError('Service missing in response'.tr);
      }
      final main = ServiceDetailModel.fromJson(product);
      final relatedList = data['related_products'];
      final related = <ServiceModel>[];
      if (relatedList is List) {
        for (final e in relatedList) {
          final map = _toMapStringDynamic(e);
          if (map != null) {
            related.add(ServiceModel.fromJson(map));
          }
        }
      }
      return ServiceDetailModel(
        id: main.id,
        name: main.name,
        duration: main.duration,
        shortDescription: main.shortDescription,
        description: main.description,
        price: main.price,
        discountPrice: main.discountPrice,
        discountPercentage: main.discountPercentage,
        thumbnails: main.thumbnails,
        categories: main.categories,
        relatedServices: related,
      );
    } on DioException catch (e) {
      if (e.response?.statusCode == 404) return null;
      rethrow;
    }
  }

  /// GET /api/shops - optional page, per_page. Backend: { data: { total, shops } }.
  Future<ShopsResponse?> getShops({
    int page = 1,
    int perPage = 10,
    bool forceRefresh = false,
  }) async {
    try {
      final response = await _api.dio.get<Map<String, dynamic>>(
        ApiConstants.shopsPath,
        queryParameters: ForceRefresh.queryParams(
          forceRefresh: forceRefresh,
          base: {'page': page, 'per_page': perPage},
        ),
        options: ForceRefresh.dioOptions(forceRefresh: forceRefresh),
      );
      if (response.statusCode != 200 || response.data == null) return null;
      final data = response.data!['data'];
      if (data is! Map<String, dynamic>) return null;
      final list = data['shops'];
      final total = data['total'] as int? ?? 0;
      final shops = list is List
          ? list.whereType<Map<String, dynamic>>().map(ShopModel.fromJson).toList()
          : <ShopModel>[];
      return ShopsResponse(total: total, shops: shops);
    } on DioException catch (_) {
      return null;
    }
  }
}

class ServicesResponse {
  const ServicesResponse({required this.total, required this.services});
  final int total;
  final List<ServiceModel> services;
}

class PostsResponse {
  const PostsResponse({required this.total, required this.posts});
  final int total;
  final List<PostModel> posts;
}

class BlogDetailModel {
  const BlogDetailModel({required this.post, this.relatedPosts = const [], this.purchase});
  final PostModel post;
  final List<PostModel> relatedPosts;
  /// Paid article: the reader's latest payment, if any.
  final ArticlePurchaseInfo? purchase;
}

class ProductsResponse {
  const ProductsResponse({required this.total, required this.products});
  final int total;
  final List<ProductModel> products;
}

class ShopsResponse {
  const ShopsResponse({required this.total, required this.shops});
  final int total;
  final List<ShopModel> shops;
}

class ArticlePurchaseException implements Exception {
  ArticlePurchaseException(this.message, {this.alreadyUnlocked = false});
  final String message;
  final bool alreadyUnlocked;
  @override
  String toString() => message;
}

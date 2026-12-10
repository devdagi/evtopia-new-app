/// API configuration constants.
/// Base URL can be overridden via --dart-define=API_BASE_URL=https://example.com
class ApiConstants {
  ApiConstants._();

  static const String baseUrl = String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: 'https://evtopia.co',
  );

  static const String registerPath = '/api/registration';
  static const String loginPath = '/api/login';
  static const String emailOtpSendPath = '/api/email-otp/send';
  static const String emailOtpVerifyPath = '/api/email-otp/verify';
  
  static const String logoutPath = '/api/logout';
  static const String mePath = '/api/me';
  static const String refreshPath = '/api/refresh';
  static const String updateProfilePath = '/api/update-profile';
  static const String changePasswordPath = '/api/change-password';
  static const String registerDeviceKeyPath = '/api/device-key';

  static const String homePath = '/api/home';
  static const String bannersPath = '/api/banners';
  static const String servicesPath = '/api/services';
  static const String serviceDetailsPath = '/api/service-details';
  static const String blogsPath = '/api/mobile_blogs';
  static const String blogDetailsPath = '/api/blog-details';
  /// Blog + Knowledge Center as one set of articles, by category.
  static const String articlesPath = '/api/articles';
  static const String articleCategoriesPath = '/api/article-categories';
  // Paid articles: start a Chapa checkout, then confirm it after the reader pays.
  static String articlePurchasePath(int postId) => '/api/articles/$postId/purchase';
  static String articlePaymentVerifyPath(String txRef) => '/api/article-payments/${Uri.encodeComponent(txRef)}/verify';
  /// Chapa sends the reader here after paying; the in-app checkout closes when it sees this path.
  static const String articlePaymentReturnPath = '/article-payments/chapa/return';
  static const String latestEvsPath = '/api/latest-evs';
  static const String latestProductsPath = '/api/latest-products';
  static const String serviceRequestsPath = '/api/service-requests';
  static const String productsPath = '/api/products';
  static const String productDetailsPath = '/api/product-details';
  static const String favoriteAddOrRemovePath = '/api/favorite-add-or-remove';
  static const String favoriteProductsPath = '/api/favorite-products';
  static const String shopsPath = '/api/shops';
  static const String dealersPath = '/api/dealers';
  static String dealerPath(String slug) => '/api/dealers/$slug';
  static String dealerInventoryPath(String slug) => '/api/dealers/$slug/inventory';
  static String dealerInventoryShowPath(String slug, String inventorySlug) =>
      '/api/dealers/$slug/inventory/$inventorySlug';
  static const String contactUsPath = '/api/contact-us';
  static const String appVersionCheckPath = '/api/app-version-check';
  static const String mobileAppsPath = '/api/mobile-apps';

  // Notifications (backend: user_id query param)
  static const String mobileNotificationsPath = '/api/mobile-notifications';
  static const String countNotificationPath = '/api/count_notification';
  static const String notificationReadAllPath = '/api/notification/read-all';
  static String notificationReadPath(int id) => '/api/notification/$id/read';
  static String notificationDestroyPath(int id) => '/api/notification/$id/destroy';

  static const String tokenKey = 'auth_token';
  static const String refreshTokenKey = 'refresh_token';
  static const String cachedUserKey = 'cached_user';

  // User publish product (sell your car)
  static const String userProductStatsPath = '/api/user/product/stats';
  static const String userProductMyProductsPath = '/api/user/product/my-products';
  static const String userProductCreateDataPath = '/api/user/product/create-data';
  static const String userProductStorePath = '/api/user/product/store';
  static String userProductDeletePath(int id) => '/api/user/product/$id';

  // My Car / My EV + diagnose reports
  static const String myCarPath = '/api/my-car';
  static const String myShowroomPath = '/api/my-car/showroom';
  static const String myVehiclePath = '/api/my-vehicle';
  static const String brandLogosPath = '/api/brand-logos';
}

import 'dart:async';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:permission_handler/permission_handler.dart';

import '../core/constants/api_constants.dart';
import '../core/navigation/notification_router.dart';
import '../core/network/api_client.dart';
import '../firebase_options.dart';
import '../core/i18n/app_strings.dart';

const String _highImportanceChannelId = 'high_importance_channel';

@pragma('vm:entry-point')
Future<void> firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);

  final n = message.notification;
  // iOS already shows pushes that carry a notification; showing our own copy
  // would give the user two.
  if (Platform.isIOS && n != null) return;
  final d = message.data;
  final title = (n?.title != null && n!.title!.isNotEmpty)
      ? n.title!
      : (d['title']?.toString().isNotEmpty == true
          ? d['title'].toString()
          : 'Evtopia');
  final body = (n?.body != null && n!.body!.isNotEmpty)
      ? n.body!
      : (d['body']?.toString() ?? '');
  if (body.isEmpty) return;

  final plugin = FlutterLocalNotificationsPlugin();
  const androidInit = AndroidInitializationSettings('@mipmap/ic_launcher');
  const iosInit = DarwinInitializationSettings();
  await plugin.initialize(
    const InitializationSettings(android: androidInit, iOS: iosInit),
  );
  final androidPlugin = plugin.resolvePlatformSpecificImplementation<
      AndroidFlutterLocalNotificationsPlugin>();
  await androidPlugin?.createNotificationChannel(
    AndroidNotificationChannel(
      _highImportanceChannelId,
      'High Importance Notifications'.tr,
      description: 'Used for important notifications.'.tr,
      importance: Importance.high,
    ),
  );
  await plugin.show(
    message.hashCode,
    title,
    body,
    NotificationDetails(
      android: AndroidNotificationDetails(
        _highImportanceChannelId,
        'High Importance Notifications'.tr,
        channelDescription: 'Used for important notifications.'.tr,
        importance: Importance.high,
        priority: Priority.high,
      ),
      iOS: DarwinNotificationDetails(),
    ),
    payload: d['type']?.toString(),
  );
}

class FcmService {
  FcmService._();

  static final FcmService instance = FcmService._();

  final FirebaseMessaging _messaging = FirebaseMessaging.instance;
  final FlutterLocalNotificationsPlugin _localNotifications =
      FlutterLocalNotificationsPlugin();

  bool _initialized = false;
  Future<void>? _initializing;

  Future<void> initialize() {
    if (_initialized) {
      return Future.value();
    }
    return _initializing ??= _initialize();
  }

  Future<void> _initialize() async {
    try {
      FirebaseMessaging.onBackgroundMessage(firebaseMessagingBackgroundHandler);
      await _requestPermission().timeout(
        const Duration(seconds: 8),
        onTimeout: () {},
      );
      await _setupLocalNotifications();

      FirebaseMessaging.onMessage.listen((message) async {
        if (NotificationRouter.isShowroom(message.data['type']?.toString())) {
          NotificationRouter.notifyShowroomUpdate(); // My EV reloads if it is open
        }
        await _showForegroundNotification(message);
      });

      // Tapped a push while the app was in the background.
      FirebaseMessaging.onMessageOpenedApp.listen((message) {
        NotificationRouter.openFromNotification(message.data['type']?.toString());
      });

      // Tapped a push that started the app.
      unawaited(_messaging.getInitialMessage().then((message) {
        if (message != null) {
          NotificationRouter.openFromNotification(message.data['type']?.toString());
        }
      }).catchError((_) {}));

      _messaging.onTokenRefresh.listen((_) async {
        await syncTokenWithBackend();
      });

      // Mark ready before syncing — syncTokenWithBackend() calls _syncOnce() which
      // would await initialize() again and deadlock if _initialized is still false.
      _initialized = true;
      unawaited(syncTokenWithBackend());
    } catch (e) {
      if (kDebugMode) {
        debugPrint('FCM init failed: $e');
      }
      rethrow;
    } finally {
      _initializing = null;
    }
  }

  Future<void> _requestPermission() async {
    await _messaging.requestPermission(
      alert: true,
      badge: true,
      sound: true,
      provisional: false,
    );
    if (Platform.isAndroid) {
      await Permission.notification.request().timeout(
        const Duration(seconds: 5),
        onTimeout: () => PermissionStatus.denied,
      );
    }
    if (Platform.isIOS) {
      await _messaging.setForegroundNotificationPresentationOptions(
        alert: true,
        badge: true,
        sound: true,
      );
    }
  }

  Future<void> _setupLocalNotifications() async {
    const androidInit = AndroidInitializationSettings('@mipmap/ic_launcher');
    const iosInit = DarwinInitializationSettings();
    const settings =
        InitializationSettings(android: androidInit, iOS: iosInit);

    // Tapping one of our own (local) notifications.
    await _localNotifications.initialize(
      settings,
      onDidReceiveNotificationResponse: (response) =>
          NotificationRouter.openFromNotification(response.payload),
    );
    try {
      final launch = await _localNotifications.getNotificationAppLaunchDetails();
      if (launch?.didNotificationLaunchApp == true) {
        NotificationRouter.openFromNotification(launch!.notificationResponse?.payload);
      }
    } catch (_) {
      // not available on this platform
    }

    final androidPlugin = _localNotifications
        .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin>();
    await androidPlugin?.createNotificationChannel(
      AndroidNotificationChannel(
        _highImportanceChannelId,
        'High Importance Notifications'.tr,
        description: 'Used for important notifications.'.tr,
        importance: Importance.high,
      ),
    );
  }

  Future<void> _showForegroundNotification(RemoteMessage message) async {
    final n = message.notification;
    // On iOS the system shows it in the foreground too (see
    // setForegroundNotificationPresentationOptions), so don't add a second one.
    if (Platform.isIOS && n != null) return;
    final d = message.data;
    String dataStr(String key) {
      final v = d[key];
      if (v == null) return '';
      return v.toString();
    }

    final titleFromN = n?.title;
    final bodyFromN = n?.body;
    final title = (titleFromN != null && titleFromN.isNotEmpty)
        ? titleFromN
        : (dataStr('title').isNotEmpty ? dataStr('title') : 'Evtopia');
    final body = (bodyFromN != null && bodyFromN.isNotEmpty)
        ? bodyFromN
        : dataStr('body');
    if (body.isEmpty) return;

    await _localNotifications.show(
      message.hashCode,
      title,
      body,
      NotificationDetails(
        android: AndroidNotificationDetails(
          _highImportanceChannelId,
          'High Importance Notifications'.tr,
          channelDescription: 'Used for important notifications.'.tr,
          importance: Importance.high,
          priority: Priority.high,
        ),
        iOS: DarwinNotificationDetails(),
      ),
      payload: dataStr('type'),
    );
  }

  Future<String?> currentToken({int attempts = 5}) async {
    try {
      if (!_initialized) {
        await initialize();
      }

      for (var attempt = 0; attempt < attempts; attempt++) {
        if (Platform.isIOS) {
          // FCM on iOS needs an APNs token first; without it getToken() returns null.
          for (var apnsAttempt = 0; apnsAttempt < 5; apnsAttempt++) {
            final apnsToken = await _messaging.getAPNSToken();
            if (apnsToken != null && apnsToken.isNotEmpty) break;
            await Future<void>.delayed(const Duration(seconds: 1));
          }
        }

        final token = await _messaging.getToken();
        if (token != null && token.isNotEmpty) {
          return token;
        }

        await Future<void>.delayed(const Duration(milliseconds: 600));
      }

      return null;
    } catch (_) {
      return null;
    }
  }

  Future<void> syncTokenWithBackend({bool scheduleRetries = false}) async {
    final synced = await _syncOnce();
    if (scheduleRetries) {
      _scheduleBackendSyncRetries();
    } else if (!synced && kDebugMode) {
      debugPrint('FCM token sync skipped (no token or not logged in yet)');
    }
  }

  /// Call after login or when restoring a session so the token is registered on the server.
  Future<void> syncPendingToken() async {
    final synced = await _syncOnce();
    if (!synced) {
      _scheduleBackendSyncRetries();
    }
  }

  Future<bool> _syncOnce() async {
    if (!_initialized) {
      try {
        // If init is already running, wait for it — do not call initialize() again.
        if (_initializing != null) {
          await _initializing;
        } else {
          await initialize();
        }
      } catch (_) {
        return false;
      }
    }

    final token = await currentToken();
    if (token == null || token.isEmpty) return false;

    final client = ApiClient();
    if (client.token == null || client.token!.isEmpty) return false;

    return _doSync(client, token);
  }

  void _scheduleBackendSyncRetries() {
    for (final delay in const [2, 5, 10]) {
      Future<void>.delayed(Duration(seconds: delay), () async {
        await _syncOnce();
      });
    }
  }

  Future<bool> _doSync(ApiClient client, String token) async {
    try {
      final response = await client.dio.post(
        ApiConstants.registerDeviceKeyPath,
        data: {
          'device_key': token,
          'device_type': _deviceType(),
        },
      );
      if (response.statusCode == 200) {
        if (kDebugMode) {
          debugPrint('FCM token synced with backend');
        }
        return true;
      }
      if (kDebugMode) {
        debugPrint('FCM token sync unexpected status: ${response.statusCode}');
      }
    } on DioException catch (e) {
      if (kDebugMode) {
        final data = e.response?.data;
        debugPrint(
          'FCM token sync failed: ${e.message} status=${e.response?.statusCode} body=$data',
        );
      }
    }
    return false;
  }

  String _deviceType() {
    if (Platform.isIOS) return 'ios';
    if (Platform.isAndroid) return 'android';
    return 'unknown';
  }
}

import 'dart:io';

import 'package:dio/dio.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:permission_handler/permission_handler.dart';

import '../core/constants/api_constants.dart';
import '../core/network/api_client.dart';
import '../firebase_options.dart';

const String _highImportanceChannelId = 'high_importance_channel';

@pragma('vm:entry-point')
Future<void> firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);

  final n = message.notification;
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
    const AndroidNotificationChannel(
      _highImportanceChannelId,
      'High Importance Notifications',
      description: 'Used for important notifications.',
      importance: Importance.high,
    ),
  );
  await plugin.show(
    message.hashCode,
    title,
    body,
    const NotificationDetails(
      android: AndroidNotificationDetails(
        _highImportanceChannelId,
        'High Importance Notifications',
        channelDescription: 'Used for important notifications.',
        importance: Importance.high,
        priority: Priority.high,
      ),
      iOS: DarwinNotificationDetails(),
    ),
  );
}

class FcmService {
  FcmService._();

  static final FcmService instance = FcmService._();

  final FirebaseMessaging _messaging = FirebaseMessaging.instance;
  final FlutterLocalNotificationsPlugin _localNotifications =
      FlutterLocalNotificationsPlugin();

  bool _initialized = false;

  Future<void> initialize() async {
    if (_initialized) return;
    _initialized = true;

    try {
      FirebaseMessaging.onBackgroundMessage(firebaseMessagingBackgroundHandler);
      await _requestPermission().timeout(
        const Duration(seconds: 8),
        onTimeout: () {},
      );
      await _setupLocalNotifications();
      await syncTokenWithBackend();

      FirebaseMessaging.onMessage.listen((message) async {
        await _showForegroundNotification(message);
      });

      _messaging.onTokenRefresh.listen((_) async {
        await syncTokenWithBackend();
      });
    } catch (e) {
      if (kDebugMode) {
        debugPrint('FCM init failed: $e');
      }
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
      await Permission.notification.request();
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

    await _localNotifications.initialize(settings);

    final androidPlugin = _localNotifications
        .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin>();
    await androidPlugin?.createNotificationChannel(
      const AndroidNotificationChannel(
        _highImportanceChannelId,
        'High Importance Notifications',
        description: 'Used for important notifications.',
        importance: Importance.high,
      ),
    );
  }

  Future<void> _showForegroundNotification(RemoteMessage message) async {
    final n = message.notification;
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
      const NotificationDetails(
        android: AndroidNotificationDetails(
          _highImportanceChannelId,
          'High Importance Notifications',
          channelDescription: 'Used for important notifications.',
          importance: Importance.high,
          priority: Priority.high,
        ),
        iOS: DarwinNotificationDetails(),
      ),
    );
  }

  Future<String?> currentToken() async {
    try {
      if (Platform.isIOS) {
        // FCM on iOS needs an APNs token first; without it getToken() returns null.
        for (var attempt = 0; attempt < 5; attempt++) {
          final apnsToken = await _messaging.getAPNSToken();
          if (apnsToken != null && apnsToken.isNotEmpty) break;
          await Future<void>.delayed(const Duration(seconds: 1));
        }
      }
      return await _messaging.getToken();
    } catch (_) {
      return null;
    }
  }

  Future<void> syncTokenWithBackend() async {
    final token = await currentToken();
    if (token == null || token.isEmpty) return;
    final client = ApiClient();
    // If not authenticated yet, store the token locally and sync later via syncPendingToken()
    if (client.token == null || client.token!.isEmpty) return;

    await _doSync(client, token);
  }

  /// Call this after a successful login to register any pending FCM token.
  Future<void> syncPendingToken() async {
    final token = await currentToken();
    if (token == null || token.isEmpty) return;
    final client = ApiClient();
    if (client.token == null || client.token!.isEmpty) return;
    await _doSync(client, token);
  }

  Future<void> _doSync(ApiClient client, String token) async {
    try {
      await client.dio.post(
        ApiConstants.registerDeviceKeyPath,
        data: {
          'device_key': token,
          'device_type': _deviceType(),
        },
      );
    } on DioException catch (e) {
      if (kDebugMode) {
        debugPrint('FCM token sync failed: ${e.message}');
      }
    }
  }

  String _deviceType() {
    if (Platform.isIOS) return 'ios';
    if (Platform.isAndroid) return 'android';
    return 'unknown';
  }
}

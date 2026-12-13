import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_crashlytics/firebase_crashlytics.dart';
import 'package:firebase_performance/firebase_performance.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app.dart';
import 'screens/onboarding_screen.dart';
import 'core/network/api_client.dart';
import 'providers/app_language_provider.dart';
import 'firebase_options.dart';
import 'services/fcm_service.dart';

void _recordError(Object error, StackTrace stack, {bool fatal = false}) {
  try {
    FirebaseCrashlytics.instance.recordError(error, stack, fatal: fatal);
  } catch (_) {
    if (kDebugMode) {
      debugPrint('Crashlytics record failed: $error');
    }
  }
}

Future<void> main() async {
  await runZonedGuarded(() async {
    WidgetsFlutterBinding.ensureInitialized();

    var firebaseReady = false;
    try {
      await Firebase.initializeApp(
        options: DefaultFirebaseOptions.currentPlatform,
      );
      firebaseReady = true;
      await FirebaseCrashlytics.instance
          .setCrashlyticsCollectionEnabled(!kDebugMode);
      // Touch Performance so the plugin initializes in release builds.
      if (!kDebugMode) {
        FirebasePerformance.instance;
      }
    } catch (e, st) {
      if (kDebugMode) {
        debugPrint('Firebase init failed: $e\n$st');
      }
    }

    FlutterError.onError = (details) {
      FlutterError.presentError(details);
      if (firebaseReady) {
        FirebaseCrashlytics.instance.recordFlutterFatalError(details);
      }
    };
    PlatformDispatcher.instance.onError = (error, stack) {
      if (firebaseReady) {
        _recordError(error, stack, fatal: true);
      }
      return true;
    };

    await loadAppLanguage();
    await loadOnboardingSeen();

    try {
      await ApiClient.init();
    } catch (e) {
      if (kDebugMode) {
        debugPrint('ApiClient init failed: $e');
      }
    }

    // Do not block runApp on FCM — init continues in background after first frame.
    unawaited(
      FcmService.instance.initialize().catchError((Object e) {
        if (kDebugMode) {
          debugPrint('FCM init failed: $e');
        }
      }),
    );

    runApp(
      const ProviderScope(
        child: EvtopiaApp(),
      ),
    );
  }, (error, stack) {
    _recordError(error, stack, fatal: true);
  });
}

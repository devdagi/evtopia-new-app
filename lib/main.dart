import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:firebase_core/firebase_core.dart';

import 'app.dart';
import 'core/network/api_client.dart';
import 'firebase_options.dart';
import 'services/fcm_service.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  try {
    await Firebase.initializeApp(
      options: DefaultFirebaseOptions.currentPlatform,
    );
  } catch (_) {
    // Already initialized (e.g. hot restart on iOS)
  }
  try {
    await ApiClient.init();
  } catch (e) {
    if (kDebugMode) {
      debugPrint('ApiClient init failed: $e');
    }
  }

  runApp(
    const ProviderScope(
      child: EvtopiaApp(),
    ),
  );

  // Do not block first frame on notification permission / FCM setup.
  unawaited(FcmService.instance.initialize());
}

import 'package:flutter/foundation.dart';

import 'root_navigator.dart';

/// Opens the right page when the customer taps a notification, and tells
/// open pages that something changed.
///
/// Showroom notifications (type `showroom_visit`) open My EV, where the
/// showroom card shows the car's progress.
class NotificationRouter {
  NotificationRouter._();

  static const String showroomType = 'showroom_visit';

  /// Goes up by one whenever a showroom update arrives, so My EV can reload at once.
  static final ValueNotifier<int> showroomUpdates = ValueNotifier<int>(0);

  /// True while the My EV page is open (it sets this itself).
  static bool myEvOpen = false;

  /// How many signed-in home screens are up (two can overlap while one replaces
  /// the other). Pages are opened on top of them only when at least one is.
  static int _homes = 0;

  /// A tap that arrived before the home screen was ready (e.g. it launched the app).
  static String? _pendingType;

  static bool isShowroom(String? type) => type == showroomType;

  /// A showroom message arrived (app open): refresh My EV if it is on screen.
  static void notifyShowroomUpdate() => showroomUpdates.value++;

  /// The customer tapped a notification with this [type].
  static void openFromNotification(String? type) {
    if (!isShowroom(type)) return;
    notifyShowroomUpdate();
    if (_homes <= 0) {
      _pendingType = type;
      return;
    }
    _openMyEv();
  }

  /// Called by the home screen once it is on screen.
  static void homeReady() {
    _homes++;
    final pending = _pendingType;
    _pendingType = null;
    if (pending != null) _openMyEv();
  }

  /// Called when the home screen goes away (sign out).
  static void homeGone() {
    if (_homes > 0) _homes--;
  }

  static void _openMyEv() {
    if (myEvOpen) return; // already open: it reloads itself from [showroomUpdates]
    final nav = rootNavigatorKey.currentState;
    if (nav == null) {
      _pendingType = showroomType;
      return;
    }
    nav.pushNamed('/my-car');
  }
}

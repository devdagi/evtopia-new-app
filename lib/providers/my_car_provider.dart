import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/my_car_model.dart';
import '../models/showroom_visit_model.dart';
import '../providers/auth_provider.dart';
import '../providers/connectivity_provider.dart';
import '../services/my_car_service.dart';

final myCarServiceProvider = Provider<MyCarService>((ref) {
  return MyCarService(ref.watch(apiClientProvider));
});

final myCarProvider = FutureProvider.autoDispose<MyCarModel>((ref) async {
  invalidateOnReconnect(ref);
  return ref.watch(myCarServiceProvider).fetchMyCar(forceRefresh: true);
});

/// The customer's car at the EVTOPIA showroom (shown on My EV).
/// Never fails the page: if it cannot load, My EV simply shows no showroom card.
final showroomProvider = FutureProvider.autoDispose<ShowroomData>((ref) async {
  invalidateOnReconnect(ref);
  try {
    return await ref.watch(myCarServiceProvider).fetchShowroom();
  } catch (_) {
    return ShowroomData.empty;
  }
});

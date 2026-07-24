import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/my_car_model.dart';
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

import 'package:flutter/material.dart';

import '../models/product_model.dart';
import '../screens/dealer_profile_screen.dart';
import '../screens/dealer_vehicle_detail_screen.dart';
import '../screens/product_detail_screen.dart';

/// Open marketplace product detail or dealer vehicle detail from a catalog card.
Future<void> openCatalogProduct(BuildContext context, ProductModel product) async {
  if (product.isDealerListing) {
    final dealerSlug = product.dealerSlug;
    final vehicleSlug = product.vehicleSlug;
    if (dealerSlug == null || dealerSlug.isEmpty || vehicleSlug == null || vehicleSlug.isEmpty) {
      return;
    }
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => DealerVehicleDetailScreen(
          dealerSlug: dealerSlug,
          vehicleSlug: vehicleSlug,
        ),
      ),
    );
    return;
  }

  if (product.id <= 0) return;
  await Navigator.of(context).push(
    MaterialPageRoute(
      builder: (_) => ProductDetailScreen(productId: product.id),
    ),
  );
}

Future<void> openDealerProfile(BuildContext context, String slug) async {
  if (slug.isEmpty) return;
  await Navigator.of(context).push(
    MaterialPageRoute(
      builder: (_) => DealerProfileScreen(slug: slug),
    ),
  );
}

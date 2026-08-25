import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../models/dealer_model.dart';
import '../providers/home_provider.dart';
import '../utils/image_url.dart';
import '../widgets/optimized_network_image.dart';
import 'dealer_profile_screen.dart';

class DealerVehicleDetailScreen extends ConsumerStatefulWidget {
  const DealerVehicleDetailScreen({
    super.key,
    required this.dealerSlug,
    required this.vehicleSlug,
  });

  final String dealerSlug;
  final String vehicleSlug;

  @override
  ConsumerState<DealerVehicleDetailScreen> createState() =>
      _DealerVehicleDetailScreenState();
}

class _DealerVehicleDetailScreenState extends ConsumerState<DealerVehicleDetailScreen> {
  DealerVehicleDetail? _detail;
  bool _loading = true;
  String? _error;
  int _imageIndex = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final detail = await ref.read(dealerServiceProvider).getVehicle(
            widget.dealerSlug,
            widget.vehicleSlug,
            forceRefresh: true,
          );
      if (!mounted) return;
      setState(() {
        _detail = detail;
        _loading = false;
        if (detail == null) _error = 'Vehicle not found';
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = 'Failed to load vehicle';
      });
    }
  }

  Future<void> _call(String? phone) async {
    if (phone == null || phone.isEmpty) return;
    final uri = Uri(scheme: 'tel', path: phone);
    if (await canLaunchUrl(uri)) await launchUrl(uri);
  }

  Future<void> _inquire(DealerModel dealer, DealerInventoryItem vehicle) async {
    final phone = dealer.contactPhone;
    final email = dealer.contactEmail;
    if (phone != null && phone.isNotEmpty) {
      final uri = Uri(
        scheme: 'sms',
        path: phone,
        queryParameters: {
          'body': 'Hi, I\'m interested in ${vehicle.title} listed on EVTOPIA.',
        },
      );
      if (await canLaunchUrl(uri)) {
        await launchUrl(uri);
        return;
      }
    }
    if (email != null && email.isNotEmpty) {
      final uri = Uri(
        scheme: 'mailto',
        path: email,
        queryParameters: {
          'subject': 'Inquiry: ${vehicle.title}',
          'body': 'Hi, I\'m interested in ${vehicle.title} listed on EVTOPIA.',
        },
      );
      if (await canLaunchUrl(uri)) await launchUrl(uri);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;

    if (_loading) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    if (_error != null || _detail == null) {
      return Scaffold(
        appBar: AppBar(),
        body: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(_error ?? 'Vehicle not found'),
              const SizedBox(height: 12),
              FilledButton(onPressed: _load, child: const Text('Retry')),
            ],
          ),
        ),
      );
    }

    final dealer = _detail!.dealer;
    final vehicle = _detail!.vehicle;
    final images = vehicle.images.isNotEmpty
        ? vehicle.images
        : (vehicle.thumbnailUrl != null ? [vehicle.thumbnailUrl!] : <String>[]);
    final active = images.isNotEmpty ? imageUrl(images[_imageIndex.clamp(0, images.length - 1)]) : '';
    final logo = imageUrl(dealer.logo);

    return Scaffold(
      appBar: AppBar(
        title: Text(vehicle.title, maxLines: 1, overflow: TextOverflow.ellipsis),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 100),
        children: [
          AspectRatio(
            aspectRatio: 4 / 3,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(20),
              child: active.isEmpty
                  ? ColoredBox(
                      color: cs.surfaceContainerHighest,
                      child: const Icon(Icons.electric_car_rounded, size: 48),
                    )
                  : OptimizedNetworkImage(url: active, cacheWidth: 900, fit: BoxFit.cover),
            ),
          ),
          if (images.length > 1) ...[
            const SizedBox(height: 10),
            SizedBox(
              height: 64,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: images.length,
                separatorBuilder: (_, __) => const SizedBox(width: 8),
                itemBuilder: (context, i) {
                  final url = imageUrl(images[i]);
                  final selected = i == _imageIndex;
                  return GestureDetector(
                    onTap: () => setState(() => _imageIndex = i),
                    child: Container(
                      width: 72,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: selected ? cs.primary : cs.outlineVariant,
                          width: selected ? 2 : 1,
                        ),
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: OptimizedNetworkImage(url: url, cacheWidth: 144, fit: BoxFit.cover),
                    ),
                  );
                },
              ),
            ),
          ],
          const SizedBox(height: 16),
          if (vehicle.categoryLabel != null)
            Text(
              vehicle.categoryLabel!.toUpperCase(),
              style: theme.textTheme.labelSmall?.copyWith(
                letterSpacing: 1,
                fontWeight: FontWeight.w700,
                color: cs.onSurfaceVariant,
              ),
            ),
          const SizedBox(height: 4),
          Text(
            vehicle.title,
            style: theme.textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w800),
          ),
          if (vehicle.model != null || vehicle.year != null) ...[
            const SizedBox(height: 4),
            Text(
              [if (vehicle.year != null) '${vehicle.year}', if (vehicle.model != null) vehicle.model]
                  .join(' · '),
              style: theme.textTheme.bodyMedium?.copyWith(color: cs.onSurfaceVariant),
            ),
          ],
          const SizedBox(height: 10),
          Text(
            vehicle.price != null
                ? 'ETB ${vehicle.price!.toStringAsFixed(0).replaceAllMapped(RegExp(r"(\d{1,3})(?=(\d{3})+(?!\d))"), (m) => "${m[1]},")}'
                : 'Ask for price',
            style: theme.textTheme.headlineSmall?.copyWith(
              color: const Color(0xFF2E7D32),
              fontWeight: FontWeight.w900,
            ),
          ),
          if (vehicle.description != null && vehicle.description!.isNotEmpty) ...[
            const SizedBox(height: 14),
            Text(vehicle.description!, style: theme.textTheme.bodyMedium?.copyWith(height: 1.45)),
          ],
          const SizedBox(height: 16),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              if (vehicle.drivingRange != null)
                _stat('Range', '${vehicle.drivingRange!.toStringAsFixed(0)} km'),
              if (vehicle.batteryCapacity != null)
                _stat('Battery', '${vehicle.batteryCapacity!.toStringAsFixed(1)} kWh'),
              if (vehicle.peakPower != null)
                _stat('Power', '${vehicle.peakPower!.toStringAsFixed(0)} kW'),
              if (vehicle.accelerationTime != null)
                _stat('0-100', '${vehicle.accelerationTime!.toStringAsFixed(1)} s'),
            ],
          ),
          const SizedBox(height: 20),
          Material(
            color: cs.surfaceContainerHighest.withValues(alpha: 0.45),
            borderRadius: BorderRadius.circular(16),
            child: InkWell(
              borderRadius: BorderRadius.circular(16),
              onTap: () {
                Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => DealerProfileScreen(slug: dealer.slug),
                  ),
                );
              },
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Row(
                  children: [
                    Container(
                      width: 48,
                      height: 48,
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: cs.outlineVariant),
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: logo.isEmpty
                          ? Center(
                              child: Text(
                                dealer.name.isNotEmpty ? dealer.name[0].toUpperCase() : '?',
                                style: const TextStyle(fontWeight: FontWeight.w800),
                              ),
                            )
                          : OptimizedNetworkImage(url: logo, cacheWidth: 96, fit: BoxFit.cover),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Sold by',
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: cs.onSurfaceVariant,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          Text(
                            dealer.name,
                            style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
                          ),
                          if (dealer.contactPhone != null)
                            Text(
                              dealer.contactPhone!,
                              style: theme.textTheme.bodySmall?.copyWith(color: cs.onSurfaceVariant),
                            ),
                        ],
                      ),
                    ),
                    Icon(Icons.chevron_right_rounded, color: cs.onSurfaceVariant),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: Row(
            children: [
              Expanded(
                child: FilledButton(
                  onPressed: () => _inquire(dealer, vehicle),
                  child: const Text('Inquire'),
                ),
              ),
              if (dealer.contactPhone != null && dealer.contactPhone!.isNotEmpty) ...[
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => _call(dealer.contactPhone),
                    child: const Text('Call showroom'),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _stat(String label, String value) {
    return Container(
      width: 140,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Theme.of(context).colorScheme.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: Theme.of(context).textTheme.labelSmall),
          const SizedBox(height: 2),
          Text(value, style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w800)),
        ],
      ),
    );
  }
}

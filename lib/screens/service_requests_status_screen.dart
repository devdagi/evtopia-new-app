import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../providers/service_request_provider.dart';
import '../services/service_request_service.dart';
import '../widgets/skeleton_loader.dart';
import 'service_request_sheet.dart';
import '../core/i18n/app_strings.dart';

const _kDarkBackground = Color(0xFF0B1015);
const _kDarkSurface = Color(0xFF131920);
const _kGreen700 = Color(0xFF1B5E20);
const _kGreen300 = Color(0xFF4ADE80);

enum _StatusFilter { all, pending, approved, cancelled }

/// Screen displaying the user's submitted EV service requests and real-time status.
class ServiceRequestsStatusScreen extends ConsumerStatefulWidget {
  const ServiceRequestsStatusScreen({super.key});

  @override
  ConsumerState<ServiceRequestsStatusScreen> createState() =>
      _ServiceRequestsStatusScreenState();
}

class _ServiceRequestsStatusScreenState
    extends ConsumerState<ServiceRequestsStatusScreen> {
  _StatusFilter _selectedFilter = _StatusFilter.all;

  String _formatDate(String? raw) {
    if (raw == null || raw.isEmpty) return '—';
    final dt = DateTime.tryParse(raw);
    if (dt == null) return raw;
    final months = [
      'Jan'.tr, 'Feb'.tr, 'Mar'.tr, 'Apr'.tr, 'May'.tr, 'Jun'.tr,
      'Jul'.tr, 'Aug'.tr, 'Sep'.tr, 'Oct'.tr, 'Nov'.tr, 'Dec'.tr,
    ];
    return '${months[dt.month - 1]} ${dt.day}, ${dt.year}';
  }

  Color _getStatusColor(String? status) {
    final s = status?.trim().toLowerCase() ?? '';
    if (s == 'approved' || s == 'confirmed') return _kGreen300;
    if (s == 'completed') return const Color(0xFF06B6D4);
    if (s == 'cancelled' || s == 'rejected') return Colors.red.shade400;
    return Colors.amber.shade400;
  }

  String _getStatusLabel(String? status) {
    final s = status?.trim().toLowerCase() ?? '';
    if (s == 'approved' || s == 'confirmed') return 'Approved'.tr;
    if (s == 'completed') return 'Completed'.tr;
    if (s == 'cancelled' || s == 'rejected') return 'Cancelled'.tr;
    return 'Under Review'.tr;
  }

  IconData _getStatusIcon(String? status) {
    final s = status?.trim().toLowerCase() ?? '';
    if (s == 'approved' || s == 'confirmed') return Icons.check_circle_rounded;
    if (s == 'completed') return Icons.task_alt_rounded;
    if (s == 'cancelled' || s == 'rejected') return Icons.cancel_rounded;
    return Icons.hourglass_top_rounded;
  }

  List<ServiceRequestItem> _filterRequests(List<ServiceRequestItem> list) {
    if (_selectedFilter == _StatusFilter.all) return list;
    return list.where((item) {
      final s = item.status?.trim().toLowerCase() ?? '';
      switch (_selectedFilter) {
        case _StatusFilter.pending:
          return s == 'pending' || s == '' || s == 'under_review';
        case _StatusFilter.approved:
          return s == 'approved' || s == 'confirmed';
        case _StatusFilter.cancelled:
          return s == 'cancelled' || s == 'rejected';
        case _StatusFilter.all:
          return true;
      }
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final asyncRequests = ref.watch(myServiceRequestsProvider);
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;

    return Scaffold(
      backgroundColor: isDark ? _kDarkBackground : colorScheme.surface,
      appBar: AppBar(
        centerTitle: true,
        backgroundColor: Colors.transparent,
        elevation: 0,
        surfaceTintColor: Colors.transparent,
        leading: Padding(
          padding: const EdgeInsets.all(8),
          child: Material(
            color: isDark
                ? Colors.white.withValues(alpha: 0.08)
                : colorScheme.surfaceContainerHighest,
            shape: const CircleBorder(),
            child: InkWell(
              customBorder: const CircleBorder(),
              onTap: () => Navigator.pop(context),
              child: Icon(Icons.arrow_back_rounded,
                  size: 20,
                  color: isDark ? Colors.white : colorScheme.onSurface),
            ),
          ),
        ),
        title: Column(
          children: [
            Text(
              'SERVICE STATUS'.tr,
              style: TextStyle(
                fontWeight: FontWeight.w900,
                fontSize: 15,
                letterSpacing: 1.8,
                color: isDark ? Colors.white : colorScheme.onSurface,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              'My Service Requests'.tr,
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: isDark ? _kGreen300 : _kGreen700,
              ),
            ),
          ],
        ),
        flexibleSpace: ClipRect(
          child: BackdropFilter(
            filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
            child: Container(
              color: (isDark ? _kDarkBackground : Colors.white)
                  .withValues(alpha: 0.82),
            ),
          ),
        ),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: IconButton(
              icon: const Icon(Icons.refresh_rounded, size: 22),
              color: colorScheme.onSurface.withValues(alpha: 0.7),
              tooltip: 'Refresh Requests'.tr,
              onPressed: () => ref.invalidate(myServiceRequestsProvider),
            ),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () async {
          await ServiceRequestSheet.show(context);
          ref.invalidate(myServiceRequestsProvider);
        },
        backgroundColor: isDark ? _kGreen300 : _kGreen700,
        foregroundColor: isDark ? Colors.black : Colors.white,
        icon: const Icon(Icons.add_rounded, size: 20),
        label: Text('New Request'.tr,
            style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13)),
        elevation: 4,
      ),
      body: asyncRequests.when(
        loading: () => _buildSkeleton(isDark),
        error: (err, _) => _buildError(context, isDark),
        data: (requests) {
          final filtered = _filterRequests(requests);

          return RefreshIndicator(
            color: _kGreen300,
            backgroundColor: isDark ? _kDarkSurface : colorScheme.surface,
            onRefresh: () async {
              ref.invalidate(myServiceRequestsProvider);
              await ref.read(myServiceRequestsProvider.future);
            },
            child: CustomScrollView(
              physics: const AlwaysScrollableScrollPhysics(
                  parent: BouncingScrollPhysics()),
              slivers: [
                const SliverToBoxAdapter(child: SizedBox(height: 16)),

                // Filter Tabs Bar
                SliverToBoxAdapter(
                  child: SizedBox(
                    height: 42,
                    child: ListView(
                      scrollDirection: Axis.horizontal,
                      padding: const EdgeInsets.symmetric(horizontal: 20),
                      physics: const BouncingScrollPhysics(),
                      children: [
                        _buildFilterChip('All ({n})'.trf({'n': requests.length}),
                            _StatusFilter.all, isDark),
                        const SizedBox(width: 8),
                        _buildFilterChip('Pending'.tr, _StatusFilter.pending, isDark),
                        const SizedBox(width: 8),
                        _buildFilterChip('Approved'.tr, _StatusFilter.approved, isDark),
                        const SizedBox(width: 8),
                        _buildFilterChip('Cancelled'.tr, _StatusFilter.cancelled, isDark),
                      ],
                    ),
                  ),
                ),

                const SliverToBoxAdapter(child: SizedBox(height: 18)),

                if (filtered.isEmpty)
                  SliverFillRemaining(
                    hasScrollBody: false,
                    child: _buildEmptyState(context, isDark, requests.isEmpty),
                  )
                else
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(20, 0, 20, 80),
                    sliver: SliverList.separated(
                      itemCount: filtered.length,
                      separatorBuilder: (_, __) => const SizedBox(height: 14),
                      itemBuilder: (context, i) {
                        final item = filtered[i];
                        final statusColor = _getStatusColor(item.status);
                        final statusLabel = _getStatusLabel(item.status);
                        final statusIcon = _getStatusIcon(item.status);

                        return Container(
                          padding: const EdgeInsets.all(18),
                          decoration: BoxDecoration(
                            color: isDark ? _kDarkSurface : Colors.white,
                            borderRadius: BorderRadius.circular(22),
                            border: Border.all(
                              color: isDark
                                  ? Colors.white.withValues(alpha: 0.08)
                                  : theme.dividerColor.withValues(alpha: 0.25),
                            ),
                            boxShadow: [
                              BoxShadow(
                                color: isDark
                                    ? Colors.black.withValues(alpha: 0.3)
                                    : Colors.black.withValues(alpha: 0.04),
                                blurRadius: 12,
                                offset: const Offset(0, 4),
                              ),
                            ],
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              // Top Row: Vehicle / Car Model + Status Pill
                              Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Container(
                                    padding: const EdgeInsets.all(10),
                                    decoration: BoxDecoration(
                                      color: (isDark ? _kGreen300 : _kGreen700)
                                          .withValues(alpha: 0.12),
                                      borderRadius: BorderRadius.circular(14),
                                    ),
                                    child: Icon(Icons.electric_car_rounded,
                                        size: 22,
                                        color: isDark ? _kGreen300 : _kGreen700),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          item.carModel?.isNotEmpty == true
                                              ? item.carModel!
                                              : 'EV Service Request'.tr,
                                          style: theme.textTheme.titleMedium
                                              ?.copyWith(
                                            fontWeight: FontWeight.w800,
                                            fontSize: 16,
                                            color: isDark
                                                ? Colors.white
                                                : theme.colorScheme.onSurface,
                                          ),
                                        ),
                                        const SizedBox(height: 2),
                                        if (item.serviceTitle?.isNotEmpty == true)
                                          Text(
                                            item.serviceTitle!,
                                            style: TextStyle(
                                              fontSize: 12,
                                              fontWeight: FontWeight.w600,
                                              color: isDark
                                                  ? _kGreen300
                                                  : _kGreen700,
                                            ),
                                          )
                                        else
                                          Text(
                                            'General Maintenance Inspection'.tr,
                                            style: theme.textTheme.bodySmall
                                                ?.copyWith(
                                              color: theme
                                                  .colorScheme.onSurfaceVariant,
                                            ),
                                          ),
                                      ],
                                    ),
                                  ),
                                  // Status Badge Pill
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 10, vertical: 4),
                                    decoration: BoxDecoration(
                                      color:
                                          statusColor.withValues(alpha: 0.15),
                                      borderRadius: BorderRadius.circular(14),
                                      border: Border.all(
                                          color: statusColor
                                              .withValues(alpha: 0.35)),
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Icon(statusIcon,
                                            size: 13, color: statusColor),
                                        const SizedBox(width: 4),
                                        Text(
                                          statusLabel,
                                          style: TextStyle(
                                            color: statusColor,
                                            fontSize: 11,
                                            fontWeight: FontWeight.w800,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),

                              const SizedBox(height: 16),
                              Container(
                                height: 1,
                                color: isDark
                                    ? Colors.white.withValues(alpha: 0.08)
                                    : Colors.black.withValues(alpha: 0.06),
                              ),
                              const SizedBox(height: 14),

                              // Date & Time Details Grid
                              Row(
                                children: [
                                  Expanded(
                                    child: Row(
                                      children: [
                                        Icon(Icons.calendar_today_rounded,
                                            size: 14,
                                            color: theme
                                                .colorScheme.onSurfaceVariant),
                                        const SizedBox(width: 6),
                                        Text(
                                          _formatDate(item.requestedDate),
                                          style: TextStyle(
                                            fontSize: 12.5,
                                            fontWeight: FontWeight.w700,
                                            color: isDark
                                                ? Colors.white70
                                                : theme.colorScheme.onSurface,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  if (item.requestedTime?.isNotEmpty == true)
                                    Row(
                                      children: [
                                        Icon(Icons.schedule_rounded,
                                            size: 14,
                                            color: theme
                                                .colorScheme.onSurfaceVariant),
                                        const SizedBox(width: 6),
                                        Text(
                                          item.requestedTime!,
                                          style: TextStyle(
                                            fontSize: 12.5,
                                            fontWeight: FontWeight.w700,
                                            color: isDark
                                                ? Colors.white70
                                                : theme.colorScheme.onSurface,
                                          ),
                                        ),
                                      ],
                                    ),
                                ],
                              ),

                              if (item.description?.isNotEmpty == true) ...[
                                const SizedBox(height: 10),
                                Container(
                                  width: double.infinity,
                                  padding: const EdgeInsets.all(12),
                                  decoration: BoxDecoration(
                                    color: isDark
                                        ? Colors.white.withValues(alpha: 0.04)
                                        : const Color(0xFFF8FAF8),
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  child: Text(
                                    item.description!,
                                    maxLines: 3,
                                    overflow: TextOverflow.ellipsis,
                                    style: theme.textTheme.bodySmall?.copyWith(
                                      color: theme.colorScheme.onSurfaceVariant,
                                      height: 1.35,
                                    ),
                                  ),
                                ),
                              ],

                              const SizedBox(height: 12),
                              Row(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                children: [
                                  if (item.name?.isNotEmpty == true)
                                    Text(
                                      'Contact: {name}'.trf({'name': item.name}),
                                      style: TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w600,
                                        color: theme.colorScheme.onSurfaceVariant,
                                      ),
                                    ),
                                  if (item.createdAt?.isNotEmpty == true)
                                    Text(
                                      'Submitted {date}'.trf({'date': _formatDate(item.createdAt)}),
                                      style: TextStyle(
                                        fontSize: 10.5,
                                        color: theme.colorScheme.onSurfaceVariant
                                            .withValues(alpha: 0.7),
                                      ),
                                    ),
                                ],
                              ),
                            ],
                          ),
                        )
                            .animate(delay: Duration(milliseconds: 50 * i))
                            .fadeIn(duration: 350.ms)
                            .slideY(begin: 0.08, curve: Curves.easeOut);
                      },
                    ),
                  ),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _buildFilterChip(
      String label, _StatusFilter filter, bool isDark) {
    final isSelected = _selectedFilter == filter;
    return GestureDetector(
      onTap: () => setState(() => _selectedFilter = filter),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        decoration: BoxDecoration(
          color: isSelected
              ? (isDark ? _kGreen300 : _kGreen700)
              : (isDark ? _kDarkSurface : Colors.grey.shade100),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: isSelected
                ? Colors.transparent
                : (isDark
                    ? Colors.white.withValues(alpha: 0.1)
                    : Colors.black.withValues(alpha: 0.08)),
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 12,
            fontWeight: isSelected ? FontWeight.w800 : FontWeight.w600,
            color: isSelected
                ? (isDark ? Colors.black : Colors.white)
                : (isDark ? Colors.white70 : Colors.black87),
          ),
        ),
      ),
    );
  }

  Widget _buildEmptyState(
      BuildContext context, bool isDark, bool noRequestsAtAll) {
    final theme = Theme.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(22),
              decoration: BoxDecoration(
                color: (isDark ? _kGreen300 : _kGreen700)
                    .withValues(alpha: 0.12),
                shape: BoxShape.circle,
              ),
              child: Icon(
                Icons.assignment_turned_in_rounded,
                size: 42,
                color: isDark ? _kGreen300 : _kGreen700,
              ),
            ),
            const SizedBox(height: 18),
            Text(
              noRequestsAtAll
                  ? 'No Service Requests Submitted'.tr
                  : 'No Requests Found'.tr,
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w800,
                color: isDark ? Colors.white : theme.colorScheme.onSurface,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              noRequestsAtAll
                  ? 'You haven\'t submitted any EV service check-up requests yet.'.tr
                  : 'No service requests match the selected status filter.'.tr,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
                height: 1.45,
              ),
            ),
            const SizedBox(height: 24),
            FilledButton.icon(
              onPressed: () async {
                await ServiceRequestSheet.show(context);
                ref.invalidate(myServiceRequestsProvider);
              },
              style: FilledButton.styleFrom(
                backgroundColor: isDark ? _kGreen300 : _kGreen700,
                foregroundColor: isDark ? Colors.black : Colors.white,
                padding:
                    const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14)),
              ),
              icon: const Icon(Icons.add_rounded, size: 18),
              label: Text('Book EV Service'.tr,
                  style: TextStyle(fontWeight: FontWeight.bold)),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSkeleton(bool isDark) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 80, 20, 40),
      children: [
        SkeletonBox(height: 120, borderRadius: BorderRadius.circular(22)),
        const SizedBox(height: 16),
        SkeletonBox(height: 120, borderRadius: BorderRadius.circular(22)),
        const SizedBox(height: 16),
        SkeletonBox(height: 120, borderRadius: BorderRadius.circular(22)),
      ],
    );
  }

  Widget _buildError(BuildContext context, bool isDark) {
    final theme = Theme.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.cloud_off_rounded, size: 48, color: theme.colorScheme.error),
            const SizedBox(height: 16),
            Text(
              'Could not load service requests'.tr,
              style: theme.textTheme.titleMedium
                  ?.copyWith(fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            Text(
              'Check your connection and try again.'.tr,
              style: theme.textTheme.bodySmall
                  ?.copyWith(color: theme.colorScheme.onSurfaceVariant),
            ),
            const SizedBox(height: 20),
            FilledButton.icon(
              onPressed: () => ref.invalidate(myServiceRequestsProvider),
              style: FilledButton.styleFrom(backgroundColor: _kGreen700),
              icon: const Icon(Icons.refresh_rounded),
              label: Text('Try Again'.tr),
            ),
          ],
        ),
      ),
    );
  }
}

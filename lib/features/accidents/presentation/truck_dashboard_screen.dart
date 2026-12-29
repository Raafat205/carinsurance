import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/config/app_config.dart';
import '../../../core/errors/app_exception.dart';
import '../../../core/widgets/state_views.dart';
import '../../auth/domain/app_user.dart';
import '../../auth/presentation/auth_providers.dart';
import '../../tracking/data/truck_location_service.dart';
import '../domain/accident.dart';
import 'accident_providers.dart';

class TruckDashboardScreen extends ConsumerStatefulWidget {
  const TruckDashboardScreen({super.key, required this.user});

  final AppUser user;

  @override
  ConsumerState<TruckDashboardScreen> createState() =>
      _TruckDashboardScreenState();
}

class _TruckDashboardScreenState extends ConsumerState<TruckDashboardScreen> {
  int _tabIndex = 0;

  @override
  Widget build(BuildContext context) {
    final jobsAsync = ref.watch(truckAccidentsProvider(widget.user.uid));

    return Scaffold(
      appBar: AppBar(
        title: Text(_tabIndex == 0 ? 'Assigned Jobs' : 'Past Jobs'),
        actions: [
          IconButton(
            tooltip: 'Sign Out',
            onPressed: () =>
                ref.read(authControllerProvider.notifier).signOut(),
            icon: const Icon(Icons.logout),
          ),
        ],
      ),
      body: jobsAsync.when(
        loading: () => const LoadingView(),
        error: (e, _) => ErrorView(message: mapErrorToMessage(e)),
        data: (jobs) {
          final filtered = _tabIndex == 0
              ? jobs
                    .where(
                      (j) =>
                          j.status == AccidentStatus.accepted ||
                          j.status == AccidentStatus.truckOnWay ||
                          j.status == AccidentStatus.toMechanic,
                    )
                    .toList()
              : jobs
                    .where(
                      (j) =>
                          j.status != AccidentStatus.accepted &&
                          j.status != AccidentStatus.truckOnWay &&
                          j.status != AccidentStatus.toMechanic,
                    )
                    .toList();

          if (filtered.isEmpty) {
            return EmptyView(
              icon: Icons.local_shipping_outlined,
              title: _tabIndex == 0 ? 'No assigned jobs' : 'No past jobs yet',
            );
          }

          return ListView.separated(
            padding: const EdgeInsets.all(16),
            itemCount: filtered.length,
            separatorBuilder: (_, _) => const SizedBox(height: 10),
            itemBuilder: (context, i) {
              final job = filtered[i];
              return Card(
                child: ListTile(
                  title: Text(job.customerName),
                  subtitle: Text(job.mechanicShopName ?? 'Mechanic TBD'),
                  trailing: Chip(label: Text(job.status.label)),
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => TruckJobDetailScreen(accidentId: job.id),
                    ),
                  ),
                ),
              );
            },
          );
        },
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tabIndex,
        onDestinationSelected: (i) => setState(() => _tabIndex = i),
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.local_shipping_outlined),
            label: 'Assigned',
          ),
          NavigationDestination(icon: Icon(Icons.history), label: 'Past Jobs'),
        ],
      ),
    );
  }
}

class TruckJobDetailScreen extends ConsumerWidget {
  const TruckJobDetailScreen({super.key, required this.accidentId});

  final String accidentId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final accAsync = ref.watch(accidentDetailProvider(accidentId));
    final loading = ref.watch(accidentControllerProvider).isLoading;

    return Scaffold(
      appBar: AppBar(title: const Text('Job Details')),
      body: accAsync.when(
        loading: () => const LoadingView(),
        error: (e, _) => ErrorView(message: mapErrorToMessage(e)),
        data: (job) {
          if (job == null) {
            return const EmptyView(
              icon: Icons.local_shipping_outlined,
              title: 'Job not found',
            );
          }

          final targetPoint =
              job.status == AccidentStatus.toMechanic &&
                  job.mechanicLocation != null
              ? LatLng(job.mechanicLocation!.lat, job.mechanicLocation!.lng)
              : LatLng(job.location.lat, job.location.lng);

          AccidentStatus? nextStatus;
          String? buttonLabel;
          if (job.status == AccidentStatus.accepted) {
            nextStatus = AccidentStatus.truckOnWay;
            buttonLabel = 'Start Driving to Accident';
          } else if (job.status == AccidentStatus.truckOnWay) {
            nextStatus = AccidentStatus.toMechanic;
            buttonLabel = 'Picked Up — Heading to Mechanic';
          }

          return Column(
            children: [
              Expanded(
                child: FlutterMap(
                  options: MapOptions(
                    initialCenter: targetPoint,
                    initialZoom: 14,
                  ),
                  children: [
                    TileLayer(
                      urlTemplate:
                          'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                      userAgentPackageName: AppConfig.osmUserAgent,
                    ),
                    MarkerLayer(
                      markers: [
                        Marker(
                          point: targetPoint,
                          width: 40,
                          height: 40,
                          child: const Icon(
                            Icons.location_pin,
                            color: Colors.red,
                            size: 40,
                          ),
                        ),
                      ],
                    ),
                    Align(
                      alignment: Alignment.bottomRight,
                      child: Container(
                        margin: const EdgeInsets.all(6),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: Theme.of(context).colorScheme.surface
                              .withValues(alpha: 0.85),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          '© OpenStreetMap contributors',
                          style: Theme.of(context).textTheme.labelSmall,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      '${job.customerName} • ${job.customerPhone}',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const SizedBox(height: 4),
                    Text('Status: ${job.status.label}'),
                    if (job.mechanicShopName != null)
                      Text('Mechanic: ${job.mechanicShopName}'),
                    if (job.status.isLiveTrackingStage &&
                        job.assignedTruckId != null)
                      TextButton.icon(
                        icon: const Icon(Icons.my_location),
                        label: const Text('Start or resume GPS sharing'),
                        onPressed: () async {
                          final warning =
                              await TruckLocationService.startSharing(
                                accidentId: job.id,
                                truckId: job.assignedTruckId!,
                              );
                          if (!context.mounted) return;
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(warning ?? 'GPS sharing started.'),
                            ),
                          );
                        },
                      ),
                    if (nextStatus != null && buttonLabel != null) ...[
                      const SizedBox(height: 16),
                      FilledButton(
                        onPressed: loading
                            ? null
                            : () async {
                                final ok = await ref
                                    .read(accidentControllerProvider.notifier)
                                    .updateStatus(
                                      accidentId: job.id,
                                      nextStatus: nextStatus!,
                                    );
                                if (ok) {
                                  if (nextStatus!.isLiveTrackingStage &&
                                      job.assignedTruckId != null) {
                                    final warn =
                                        await TruckLocationService.startSharing(
                                          accidentId: job.id,
                                          truckId: job.assignedTruckId!,
                                        );
                                    if (warn != null && context.mounted) {
                                      ScaffoldMessenger.of(context)
                                          .showSnackBar(
                                            SnackBar(content: Text(warn)),
                                          );
                                    }
                                  } else {
                                    await TruckLocationService.stopSharing();
                                  }
                                } else if (context.mounted) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(
                                      content: Text(
                                        mapErrorToMessage(
                                          ref
                                                  .read(
                                                    accidentControllerProvider,
                                                  )
                                                  .error ??
                                              'Failed',
                                        ),
                                      ),
                                    ),
                                  );
                                }
                              },
                        style: FilledButton.styleFrom(
                          minimumSize: const Size.fromHeight(56),
                        ),
                        child: Text(buttonLabel),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

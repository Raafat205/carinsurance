import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';
import '../../../core/utils/date_format.dart';
import '../../../core/errors/app_exception.dart';
import '../../../core/widgets/state_views.dart';
import '../../auth/domain/app_user.dart';
import '../../tracking/presentation/live_tracking_map.dart';
import '../../tracking/presentation/navigation_map_style.dart';
import '../domain/accident.dart';
import 'accident_providers.dart';

class AccidentDetailScreen extends ConsumerStatefulWidget {
  const AccidentDetailScreen({
    super.key,
    required this.accidentId,
    required this.viewerRole,
  });

  final String accidentId;
  final UserRole viewerRole;

  @override
  ConsumerState<AccidentDetailScreen> createState() =>
      _AccidentDetailScreenState();
}

class _AccidentDetailScreenState extends ConsumerState<AccidentDetailScreen> {
  String? _selectedTruckId;
  String? _selectedShopId;

  Future<void> _decline(Accident accident) async {
    final formKey = GlobalKey<FormState>();
    var reasonText = '';
    final reason = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Decline Accident Claim'),
        content: Form(
          key: formKey,
          child: TextFormField(
            onChanged: (value) => reasonText = value,
            maxLines: 3,
            decoration: const InputDecoration(labelText: 'Reason (required)'),
            validator: (value) => (value == null || value.trim().length < 3)
                ? 'Please write a reason (at least 3 characters)'
                : null,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () {
              if (formKey.currentState!.validate()) {
                Navigator.pop(ctx, reasonText.trim());
              }
            },
            child: const Text('Decline'),
          ),
        ],
      ),
    );
    if (reason == null || !mounted) return;
    await _moveStatus(accident.id, AccidentStatus.declined, reason: reason);
  }

  Future<void> _moveStatus(
    String id,
    AccidentStatus next, {
    String reason = '',
  }) async {
    final ok = await ref
        .read(accidentControllerProvider.notifier)
        .updateStatus(accidentId: id, nextStatus: next, reason: reason);
    if (!mounted) return;
    if (!ok) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            mapErrorToMessage(
              ref.read(accidentControllerProvider).error ?? 'Action failed',
            ),
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final accAsync = ref.watch(accidentDetailProvider(widget.accidentId));
    final loading = ref.watch(accidentControllerProvider).isLoading;
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(title: const Text('Claim Details')),
      body: accAsync.when(
        loading: () => const LoadingView(),
        error: (e, _) => ErrorView(message: mapErrorToMessage(e)),
        data: (accident) {
          if (accident == null) {
            return const EmptyView(
              icon: Icons.car_crash_outlined,
              title: 'Claim not found',
            );
          }

          final point = accident.location.hasCoordinates
              ? LatLng(accident.location.lat, accident.location.lng)
              : null;
          return SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              accident.customerName,
                              style: theme.textTheme.titleMedium?.copyWith(
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            Chip(label: Text(accident.status.label)),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Text(accident.description),
                        const SizedBox(height: 6),
                        Text('Incident: ${formatDateTime(accident.incidentAt)}'),
                        if (accident.location.address.isNotEmpty) ...[
                          const SizedBox(height: 6),
                          Text('Location: ${accident.location.address}'),
                        ],
                        if (accident.declineReason?.isNotEmpty == true) ...[
                          const SizedBox(height: 8),
                          Text(
                            'Decline reason: ${accident.declineReason}',
                            style: TextStyle(color: theme.colorScheme.error),
                          ),
                        ],
                        if (accident.assignedTruckName != null) ...[
                          const SizedBox(height: 8),
                          Text('Truck: ${accident.assignedTruckName}'),
                        ],
                        if (accident.mechanicShopName != null)
                          Text('Mechanic: ${accident.mechanicShopName}'),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                if (accident.status.isLiveTrackingStage)
                  LiveTrackingMap(accident: accident)
                else if (point == null)
                  const Text('Accident location is unavailable.')
                else
                  ClipRRect(
                    borderRadius: BorderRadius.circular(16),
                    child: SizedBox(
                      height: 180,
                      child: FlutterMap(
                        options: MapOptions(
                          initialCenter: point,
                          initialZoom: 14,
                        ),
                        children: [
                          NavigationMapLayer(
                            children: [
                              MarkerLayer(
                                markers: [
                                  Marker(
                                    point: point,
                                    width: 36,
                                    height: 36,
                                    child: const Icon(
                                      Icons.location_pin,
                                      color: Colors.red,
                                      size: 36,
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                          Align(
                            alignment: Alignment.bottomRight,
                            child: const NavigationMapAttribution(),
                          ),
                        ],
                      ),
                    ),
                  ),
                if (accident.photoUrls.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  SizedBox(
                    height: 90,
                    child: ListView.separated(
                      scrollDirection: Axis.horizontal,
                      itemCount: accident.photoUrls.length,
                      separatorBuilder: (_, _) => const SizedBox(width: 8),
                      itemBuilder: (_, i) => ClipRRect(
                        borderRadius: BorderRadius.circular(10),
                        child: Image.network(
                          accident.photoUrls[i],
                          width: 120,
                          height: 90,
                          fit: BoxFit.cover,
                        ),
                      ),
                    ),
                  ),
                ],
                if (widget.viewerRole == UserRole.company) ...[
                  const SizedBox(height: 16),
                  _buildCompanyActions(accident, loading),
                ],
                const SizedBox(height: 16),
                Text(
                  'Status Timeline',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 8),
                ...accident.statusHistory.map(
                  (h) => ListTile(
                    dense: true,
                    leading: const Icon(Icons.check_circle_outline, size: 20),
                    title: Text(h.status.label),
                    subtitle: Text('${h.note} • ${formatDateTime(h.at)}'),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _buildCompanyActions(Accident accident, bool loading) {
    if (accident.status == AccidentStatus.submitted) {
      return Row(
        children: [
          Expanded(
            child: OutlinedButton(
              onPressed: loading ? null : () => _decline(accident),
              child: const Text('Decline'),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: FilledButton(
              onPressed: loading
                  ? null
                  : () => _moveStatus(accident.id, AccidentStatus.accepted),
              child: const Text('Accept Claim'),
            ),
          ),
        ],
      );
    }

    if (accident.status == AccidentStatus.accepted) {
      final trucks = ref.watch(trucksProvider).value ?? const [];
      final shops = ref.watch(mechanicShopsProvider).value ?? const [];
      final busyTruckIds = (ref.watch(allAccidentsProvider).value ?? const [])
          .where(
            (a) =>
        a.id != accident.id &&
            (a.status == AccidentStatus.accepted ||
                a.status.isLiveTrackingStage),
      )
          .map((a) => a.assignedTruckId)
          .whereType<String>()
          .toSet();
      final freeTrucks = trucks.where((t) => !busyTruckIds.contains(t.uid));
      _selectedTruckId ??=
          accident.assignedTruckId ??
              (freeTrucks.isNotEmpty ? freeTrucks.first.uid : null);
      _selectedShopId ??=
          accident.mechanicShopId ?? (shops.isNotEmpty ? shops.first.id : null);

      return Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                'Assign Tow Truck & Mechanic Shop',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                initialValue: _selectedTruckId,
                decoration: const InputDecoration(labelText: 'Tow Truck'),
                isExpanded: true,
                items: trucks.map((t) {
                  final busy = busyTruckIds.contains(t.uid);
                  return DropdownMenuItem(
                    value: t.uid,
                    enabled: !busy,
                    child: Text(busy ? '${t.name} (busy)' : t.name),
                  );
                }).toList(),
                onChanged: (v) => setState(() => _selectedTruckId = v),
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                initialValue: _selectedShopId,
                decoration: const InputDecoration(labelText: 'Mechanic Shop'),
                items: shops
                    .map(
                      (s) => DropdownMenuItem(value: s.id, child: Text(s.name)),
                    )
                    .toList(),
                onChanged: (v) => setState(() => _selectedShopId = v),
              ),
              const SizedBox(height: 12),
              FilledButton(
                onPressed:
                loading ||
                    busyTruckIds.contains(_selectedTruckId) ||
                    _selectedTruckId == null ||
                        _selectedShopId == null
                    ? null
                    : () async {
                        final ok = await ref
                            .read(accidentControllerProvider.notifier)
                            .assignTruckAndMechanic(
                              accidentId: accident.id,
                              truckId: _selectedTruckId!,
                              mechanicShopId: _selectedShopId!,
                            );
                        if (!mounted) return;
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(
                              ok
                                  ? 'Truck and mechanic assigned.'
                                  : mapErrorToMessage(
                                ref
                                    .read(accidentControllerProvider)
                                    .error ??
                                    'Failed',
                              ),
                            ),
                          ),
                        );
                      },
                child: const Text('Save Assignment'),
              ),
            ],
          ),
        ),
      );
    }

    if (accident.status == AccidentStatus.toMechanic) {
      return FilledButton(
        onPressed: loading
            ? null
            : () => _moveStatus(accident.id, AccidentStatus.beingFixed),
        child: const Text('Mark Being Fixed'),
      );
    }
    if (accident.status == AccidentStatus.beingFixed) {
      return FilledButton(
        onPressed: loading
            ? null
            : () => _moveStatus(accident.id, AccidentStatus.readyForPickup),
        child: const Text('Mark Ready for Pickup'),
      );
    }
    if (accident.status == AccidentStatus.readyForPickup) {
      return FilledButton(
        onPressed: loading
            ? null
            : () => _moveStatus(accident.id, AccidentStatus.completed),
        child: const Text('Mark Completed'),
      );
    }
    return const SizedBox.shrink();
  }
}

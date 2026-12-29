import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';
import '../../../core/config/app_config.dart';
import '../../accidents/domain/accident.dart';
import '../data/osrm_service.dart';

class LiveTrackingMap extends StatefulWidget {
  const LiveTrackingMap({super.key, required this.accident});

  final Accident accident;

  @override
  State<LiveTrackingMap> createState() => _LiveTrackingMapState();
}

class _LiveTrackingMapState extends State<LiveTrackingMap> {
  final _osrm = OsrmService();
  OsrmRoute? _route;
  DateTime? _lastRouteFetch;
  LatLng? _prevTruckPos;
  LatLng? _currTruckPos;

  LatLng get _destination {
    if (widget.accident.status == AccidentStatus.toMechanic &&
        widget.accident.mechanicLocation != null) {
      return LatLng(
        widget.accident.mechanicLocation!.lat,
        widget.accident.mechanicLocation!.lng,
      );
    }
    return LatLng(widget.accident.location.lat, widget.accident.location.lng);
  }

  Future<void> _maybeUpdateRoute(LatLng truckPos) async {
    final now = DateTime.now();
    final elapsedOk = _lastRouteFetch == null ||
        now.difference(_lastRouteFetch!) >= const Duration(seconds: 60);
    final offRoute =
        _route == null || OsrmService.isOffRoute(truckPos, _route!.points);

    if (!elapsedOk && !offRoute) return;
    _lastRouteFetch = now;
    final fetched = await _osrm.fetchRoute(
      origin: truckPos,
      destination: _destination,
    );
    if (fetched != null && mounted) {
      setState(() => _route = fetched);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final destination = _destination;

    return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      stream: FirebaseFirestore.instance
          .collection('liveLocations')
          .doc(widget.accident.id)
          .snapshots(),
      builder: (context, snapshot) {
        final data = snapshot.data?.data();
        LatLng? truckPos;
        if (data != null && data['lat'] is num && data['lng'] is num) {
          truckPos = LatLng(
            (data['lat'] as num).toDouble(),
            (data['lng'] as num).toDouble(),
          );
          if (_currTruckPos == null ||
              _currTruckPos!.latitude != truckPos.latitude ||
              _currTruckPos!.longitude != truckPos.longitude) {
            _prevTruckPos = _currTruckPos ?? truckPos;
            _currTruckPos = truckPos;
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (mounted && truckPos != null) {
                _maybeUpdateRoute(truckPos);
              }
            });
          }
        }

        final center = truckPos ?? destination;

        return ClipRRect(
          borderRadius: BorderRadius.circular(16),
          child: SizedBox(
            height: 260,
            child: Stack(
              children: [
                TweenAnimationBuilder<double>(
                  key: ValueKey('${_currTruckPos?.latitude}_${_currTruckPos?.longitude}'),
                  tween: Tween(begin: 0, end: 1),
                  duration: const Duration(milliseconds: 900),
                  builder: (context, t, _) {
                    LatLng? animatedTruck;
                    if (_currTruckPos != null) {
                      final from = _prevTruckPos ?? _currTruckPos!;
                      final to = _currTruckPos!;
                      animatedTruck = LatLng(
                        from.latitude + (to.latitude - from.latitude) * t,
                        from.longitude + (to.longitude - from.longitude) * t,
                      );
                    }

                    return FlutterMap(
                      options: MapOptions(
                        initialCenter: center,
                        initialZoom: 13.5,
                      ),
                      children: [
                        TileLayer(
                          urlTemplate:
                              'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                          userAgentPackageName: AppConfig.osmUserAgent,
                        ),
                        if (_route != null && _route!.points.isNotEmpty)
                          PolylineLayer(
                            polylines: [
                              Polyline(
                                points: _route!.points,
                                strokeWidth: 4.5,
                                color: theme.colorScheme.primary,
                              ),
                            ],
                          ),
                        MarkerLayer(
                          markers: [
                            Marker(
                              point: destination,
                              width: 40,
                              height: 40,
                              child: const Icon(
                                Icons.flag,
                                color: Colors.red,
                                size: 34,
                              ),
                            ),
                            if (animatedTruck != null)
                              Marker(
                                point: animatedTruck,
                                width: 44,
                                height: 44,
                                child: Container(
                                  decoration: BoxDecoration(
                                    color: theme.colorScheme.primary,
                                    shape: BoxShape.circle,
                                  ),
                                  padding: const EdgeInsets.all(6),
                                  child: Icon(
                                    Icons.local_shipping,
                                    color: theme.colorScheme.onPrimary,
                                    size: 22,
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ],
                    );
                  },
                ),
                if (_route != null)
                  Positioned(
                    left: 8,
                    top: 8,
                    child: Chip(
                      label: Text('ETA: ${_route!.etaLabel}'),
                    ),
                  )
                else if (truckPos == null)
                  const Positioned(
                    left: 8,
                    top: 8,
                    child: Chip(label: Text('Waiting for truck GPS...')),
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
                      color: theme.colorScheme.surface.withValues(alpha: 0.85),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      '© OpenStreetMap contributors',
                      style: theme.textTheme.labelSmall,
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

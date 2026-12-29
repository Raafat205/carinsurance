import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';

import '../../accidents/domain/accident.dart';
import '../data/osrm_service.dart';

class LiveTrackingMap extends StatelessWidget {
  const LiveTrackingMap({
    super.key,
    required this.accident,
    this.expanded = false,
  });

  final Accident accident;
  final bool expanded;

  @override
  Widget build(BuildContext context) {
    if (expanded) return _TrackingMapView(accident: accident, expanded: true);
    return SizedBox(
      height: 320,
      child: _TrackingMapView(accident: accident, expanded: false),
    );
  }
}

class _TrackingMapView extends StatefulWidget {
  const _TrackingMapView({required this.accident, required this.expanded});

  final Accident accident;
  final bool expanded;

  @override
  State<_TrackingMapView> createState() => _TrackingMapViewState();
}

class _TrackingMapViewState extends State<_TrackingMapView>
    with SingleTickerProviderStateMixin {
  final _map = MapController();
  final _osrm = OsrmService();
  late final Stream<DocumentSnapshot<Map<String, dynamic>>> _locations;
  late final AnimationController _animation;
  LatLng? _from;
  LatLng? _truck;
  OsrmRoute? _route;
  DateTime? _lastRouteFetch;
  DateTime? _updated;
  DocumentSnapshot<Map<String, dynamic>>? _lastSnapshot;
  bool _fetching = false;
  bool _follow = true;
  bool _mapReady = false;

  LatLng get _destination {
    final mechanic = widget.accident.mechanicLocation;
    if (widget.accident.status == AccidentStatus.toMechanic &&
        mechanic != null) {
      return LatLng(mechanic.lat, mechanic.lng);
    }
    return LatLng(widget.accident.location.lat, widget.accident.location.lng);
  }

  @override
  void initState() {
    super.initState();
    _locations = FirebaseFirestore.instance
        .collection('liveLocations')
        .doc(widget.accident.id)
        .snapshots();
    _animation = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    )..value = 1;
  }

  @override
  void didUpdateWidget(covariant _TrackingMapView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.accident.status != widget.accident.status) {
      _route = null;
      _lastRouteFetch = null;
      if (_truck != null) _updateRoute(_truck!);
    }
  }

  LatLng? get _animatedPosition {
    if (_truck == null) return null;
    final from = _from ?? _truck!;
    final t = Curves.easeInOut.transform(_animation.value);
    return LatLng(
      from.latitude + (_truck!.latitude - from.latitude) * t,
      from.longitude + (_truck!.longitude - from.longitude) * t,
    );
  }

  void _receiveLocation(Map<String, dynamic>? data) {
    if (data == null || data['lat'] is! num || data['lng'] is! num) return;
    final next = LatLng(
      (data['lat'] as num).toDouble(),
      (data['lng'] as num).toDouble(),
    );
    final timestamp = data['updatedAt'];
    _updated = timestamp is Timestamp ? timestamp.toDate() : null;
    if (_truck?.latitude == next.latitude &&
        _truck?.longitude == next.longitude) {
      _updateRoute(next);
      return;
    }
    final first = _truck == null;
    _from = _animatedPosition ?? next;
    _truck = next;
    _animation.forward(from: 0);
    if (_mapReady && _follow) {
      if (first) {
        _fitJourney();
      } else {
        _map.move(next, _map.camera.zoom);
      }
    }
    _updateRoute(next);
  }

  Future<void> _updateRoute(LatLng position) async {
    final now = DateTime.now();
    if (_fetching ||
        (_lastRouteFetch != null &&
            now.difference(_lastRouteFetch!) < const Duration(seconds: 60))) {
      return;
    }
    _lastRouteFetch = now;
    _fetching = true;
    final route = await _osrm.fetchRoute(
      origin: position,
      destination: _destination,
    );
    if (!mounted) return;
    setState(() {
      _fetching = false;
      if (route != null) _route = route;
    });
  }

  void _fitJourney() {
    if (!_mapReady) return;
    final truck = _truck;
    if (truck == null) {
      _map.move(_destination, 15);
      return;
    }
    final bounds = LatLngBounds.fromPoints([truck, _destination]);
    if (truck.latitude == _destination.latitude &&
        truck.longitude == _destination.longitude) {
      _map.move(truck, 15);
    } else {
      _map.fitCamera(
        CameraFit.bounds(
          bounds: bounds,
          padding: const EdgeInsets.all(55),
          maxZoom: 16,
        ),
      );
    }
  }

  void _zoom(double delta) {
    if (!_mapReady) return;
    final camera = _map.camera;
    _map.move(camera.center, (camera.zoom + delta).clamp(3.0, 19.0));
  }

  @override
  void dispose() {
    _animation.dispose();
    _map.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      stream: _locations,
      builder: (context, snapshot) {
        if (snapshot.hasData && !identical(_lastSnapshot, snapshot.data)) {
          _lastSnapshot = snapshot.data;
          final data = snapshot.data!.data();
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) {
              _receiveLocation(data);
              if (mounted) setState(() {});
            }
          });
        }
        final stale =
            _updated != null &&
            DateTime.now().difference(_updated!) > const Duration(minutes: 2);
        return ClipRRect(
          borderRadius: BorderRadius.circular(widget.expanded ? 0 : 16),
          child: Stack(
            children: [
              FlutterMap(
                mapController: _map,
                options: MapOptions(
                  initialCenter: _destination,
                  initialZoom: 15,
                  minZoom: 3,
                  maxZoom: 19,
                  onMapReady: () {
                    _mapReady = true;
                    if (_truck != null) _fitJourney();
                  },
                  onPositionChanged: (camera, hasGesture) {
                    if (hasGesture && _follow) setState(() => _follow = false);
                  },
                  interactionOptions: const InteractionOptions(
                    flags: InteractiveFlag.all,
                  ),
                ),
                children: [
                  TileLayer(
                    urlTemplate:
                        'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                    userAgentPackageName: 'com.carinsurance.demo',
                    maxNativeZoom: 19,
                  ),
                  if (_route != null)
                    PolylineLayer(
                      polylines: [
                        Polyline(
                          points: _route!.points,
                          strokeWidth: 7,
                          color: Colors.white,
                        ),
                        Polyline(
                          points: _route!.points,
                          strokeWidth: 4,
                          color: theme.colorScheme.primary,
                        ),
                      ],
                    ),
                  MarkerLayer(
                    markers: [
                      Marker(
                        point: _destination,
                        width: 42,
                        height: 42,
                        child: const Icon(
                          Icons.location_pin,
                          color: Colors.red,
                          size: 40,
                        ),
                      ),
                    ],
                  ),
                  AnimatedBuilder(
                    animation: _animation,
                    builder: (context, _) {
                      final point = _animatedPosition;
                      return MarkerLayer(
                        markers: [
                          if (point != null)
                            Marker(
                              point: point,
                              width: 48,
                              height: 48,
                              child: Container(
                                decoration: BoxDecoration(
                                  color: theme.colorScheme.primary,
                                  shape: BoxShape.circle,
                                  border: Border.all(
                                    color: Colors.white,
                                    width: 3,
                                  ),
                                  boxShadow: const [
                                    BoxShadow(
                                      color: Colors.black26,
                                      blurRadius: 5,
                                    ),
                                  ],
                                ),
                                child: Icon(
                                  Icons.local_shipping,
                                  color: theme.colorScheme.onPrimary,
                                  size: 25,
                                ),
                              ),
                            ),
                        ],
                      );
                    },
                  ),
                ],
              ),
              Positioned(
                left: 10,
                top: 10,
                child: Material(
                  color: theme.colorScheme.surface,
                  borderRadius: BorderRadius.circular(12),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                    child: Text(
                      snapshot.hasError
                          ? 'GPS unavailable'
                          : _truck == null
                          ? 'Waiting for truck GPS'
                          : stale
                          ? 'Last known location'
                          : _route != null
                          ? 'ETA ${_route!.etaLabel}'
                          : 'Truck location live',
                      style: theme.textTheme.labelLarge,
                    ),
                  ),
                ),
              ),
              Positioned(
                right: 10,
                top: 10,
                child: Material(
                  color: theme.colorScheme.surface,
                  elevation: 2,
                  borderRadius: BorderRadius.circular(12),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        tooltip: 'Zoom in',
                        onPressed: () => _zoom(1),
                        icon: const Icon(Icons.add),
                      ),
                      IconButton(
                        tooltip: 'Zoom out',
                        onPressed: () => _zoom(-1),
                        icon: const Icon(Icons.remove),
                      ),
                      IconButton(
                        tooltip: 'Show journey',
                        onPressed: () {
                          setState(() => _follow = true);
                          _fitJourney();
                        },
                        icon: Icon(
                          _follow ? Icons.my_location : Icons.gps_fixed,
                        ),
                      ),
                      if (!widget.expanded)
                        IconButton(
                          tooltip: 'Expand map',
                          onPressed: () => Navigator.of(context).push(
                            MaterialPageRoute(
                              builder: (_) => Scaffold(
                                appBar: AppBar(
                                  title: const Text('Live truck tracking'),
                                ),
                                body: LiveTrackingMap(
                                  accident: widget.accident,
                                  expanded: true,
                                ),
                              ),
                            ),
                          ),
                          icon: const Icon(Icons.fullscreen),
                        ),
                    ],
                  ),
                ),
              ),
              const Positioned(
                bottom: 4,
                right: 4,
                child: IgnorePointer(
                  child: ColoredBox(
                    color: Colors.white,
                    child: Padding(
                      padding: EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                      child: Text(
                        '© OpenStreetMap contributors',
                        style: TextStyle(color: Colors.black87, fontSize: 10),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

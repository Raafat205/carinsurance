import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';

import '../../accidents/domain/accident.dart';
import '../data/osrm_service.dart';
import 'navigation_map_style.dart';

class LiveTrackingMap extends StatelessWidget {
  const LiveTrackingMap({
    super.key,
    required this.accident,
    this.expanded = false,
    this.deviceLocation = false,
  });

  final Accident accident;
  final bool expanded;
  final bool deviceLocation;

  @override
  Widget build(BuildContext context) {
    final destination = accident.status == AccidentStatus.toMechanic
        ? accident.mechanicLocation
        : accident.location;
    if (destination == null || !destination.hasCoordinates) {
      return const Center(child: Text('Destination location is unavailable.'));
    }
    final map = _TrackingMapView(
      key: ValueKey('${accident.id}-$deviceLocation'),
      accident: accident,
      expanded: expanded,
      deviceLocation: deviceLocation,
    );
    return expanded ? map : SizedBox(height: 320, child: map);
  }
}

class _TrackingMapView extends StatefulWidget {
  const _TrackingMapView({
    super.key,
    required this.accident,
    required this.expanded,
    required this.deviceLocation,
  });

  final Accident accident;
  final bool expanded;
  final bool deviceLocation;

  @override
  State<_TrackingMapView> createState() => _TrackingMapViewState();
}

class _TrackingMapViewState extends State<_TrackingMapView>
    with SingleTickerProviderStateMixin {
  final _map = MapController();
  final _osrm = OsrmService();
  late final AnimationController _animation;
  StreamSubscription<dynamic>? _subscription;
  LatLng? _from;
  LatLng? _truck;
  OsrmRoute? _route;
  DateTime? _lastRouteFetch;
  DateTime? _updated;
  double _heading = 0;
  String? _locationError;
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
    _animation = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    )..value = 1;
    _subscribe();
  }

  Future<void> _subscribe() async {
    await _subscription?.cancel();
    _subscription = null;
    if (!mounted) return;
    setState(() => _locationError = null);
    if (!widget.deviceLocation) {
      _subscription = FirebaseFirestore.instance
          .collection('liveLocations')
          .doc(widget.accident.id)
          .snapshots()
          .listen(
            (snapshot) {
              final data = snapshot.data();
              if (data != null) _receiveLocation(data);
            },
            onError: (Object error) {
              if (mounted) {
                setState(() => _locationError = 'Live GPS is unavailable.');
              }
            },
          );
      return;
    }
    try {
      if (!await Geolocator.isLocationServiceEnabled()) {
        throw const _DeviceGpsException('Turn on location services.');
      }
      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      if (permission == LocationPermission.denied ||
          permission == LocationPermission.deniedForever) {
        throw const _DeviceGpsException('Location permission is required.');
      }
      if (!mounted) return;
      _subscription =
          Geolocator.getPositionStream(
            locationSettings: const LocationSettings(
              accuracy: LocationAccuracy.bestForNavigation,
              distanceFilter: 3,
            ),
          ).listen(
            (Position position) {
              _receiveLocation({
                'lat': position.latitude,
                'lng': position.longitude,
                'heading': position.heading,
                'updatedAt': Timestamp.fromDate(position.timestamp),
              });
            },
            onError: (Object error) {
              if (mounted) {
                setState(() => _locationError = 'Could not read device GPS.');
              }
            },
          );
    } catch (error) {
      if (!mounted) return;
      setState(
        () => _locationError = error is _DeviceGpsException
            ? error.message
            : 'Could not read device GPS.',
      );
    }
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

  void _receiveLocation(Map<String, dynamic> data) {
    if (!mounted || data['lat'] is! num || data['lng'] is! num) return;
    final next = LatLng(
      (data['lat'] as num).toDouble(),
      (data['lng'] as num).toDouble(),
    );
    final timestamp = data['updatedAt'];
    final heading = data['heading'];
    final first = _truck == null;
    final changed = _truck != next;
    if (heading is num && heading.isFinite && heading >= 0) {
      _heading = heading.toDouble() % 360;
    } else if (!first && changed) {
      _heading = Geolocator.bearingBetween(
        _truck!.latitude,
        _truck!.longitude,
        next.latitude,
        next.longitude,
      );
    }
    final from = _animatedPosition ?? next;
    setState(() {
      _updated = timestamp is Timestamp ? timestamp.toDate() : null;
      _locationError = null;
      if (changed) {
        _from = from;
        _truck = next;
      }
    });
    if (changed) {
      _animation.forward(from: 0);
      if (_mapReady && _follow) {
        if (first) {
          _fitJourney();
        } else {
          _map.move(next, _map.camera.zoom);
        }
      }
    }
    _updateRoute(next);
  }

  Future<void> _updateRoute(LatLng position) async {
    final now = DateTime.now();
    if (_fetching ||
        (_lastRouteFetch != null &&
            now.difference(_lastRouteFetch!) < const Duration(seconds: 30))) {
      return;
    }
    _lastRouteFetch = now;
    _fetching = true;
    final destination = _destination;
    final route = await _osrm.fetchRoute(
      origin: position,
      destination: destination,
    );
    if (!mounted) return;
    setState(() {
      _fetching = false;
      if (destination == _destination && route != null) _route = route;
    });
    if (destination != _destination) {
      _lastRouteFetch = null;
      if (_truck != null) _updateRoute(_truck!);
    }
  }

  void _fitJourney() {
    if (!_mapReady) return;
    final truck = _truck;
    if (truck == null || truck == _destination) {
      _map.move(truck ?? _destination, 16);
      return;
    }
    _map.fitCamera(
      CameraFit.bounds(
        bounds: LatLngBounds.fromPoints([truck, _destination]),
        padding: const EdgeInsets.all(55),
        maxZoom: 16,
      ),
    );
  }

  void _zoom(double delta) {
    if (!_mapReady) return;
    final camera = _map.camera;
    _map.move(camera.center, (camera.zoom + delta).clamp(3.0, 19.0));
  }

  @override
  void dispose() {
    _subscription?.cancel();
    _animation.dispose();
    _map.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final stale =
        _updated != null &&
        DateTime.now().difference(_updated!) > const Duration(minutes: 2);
    final status =
        _locationError ??
        (_truck == null
            ? (widget.deviceLocation
                  ? 'Waiting for device GPS'
                  : 'Waiting for truck GPS')
            : stale
            ? 'Last known location'
            : _route != null
            ? 'ETA ${_route!.etaLabel}'
            : widget.deviceLocation
            ? 'Device GPS'
            : 'Truck location live');
    return ClipRRect(
      borderRadius: BorderRadius.circular(widget.expanded ? 0 : 16),
      child: Stack(
        children: [
          FlutterMap(
            mapController: _map,
            options: MapOptions(
              initialCenter: _destination,
              initialZoom: 16,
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
              NavigationMapLayer(
                children: [
                  if (_route != null)
                    PolylineLayer(
                      polylines: [
                        Polyline(
                          points: _route!.points,
                          strokeWidth: 9,
                          color: Colors.white,
                        ),
                        Polyline(
                          points: _route!.points,
                          strokeWidth: 7,
                          color: NavigationMapStyle.routeOutline,
                        ),
                        Polyline(
                          points: _route!.points,
                          strokeWidth: 5,
                          color: NavigationMapStyle.routeBlue,
                        ),
                      ],
                    ),
                  MarkerLayer(
                    markers: [
                      Marker(
                        point: _destination,
                        width: 20,
                        height: 20,
                        child: Container(
                          decoration: BoxDecoration(
                            color: Colors.white,
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: NavigationMapStyle.routeBlue,
                              width: 5,
                            ),
                          ),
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
                              width: 42,
                              height: 42,
                              child: Transform.rotate(
                                angle: _heading * math.pi / 180,
                                child: const CustomPaint(
                                  painter: _NavigationArrowPainter(),
                                ),
                              ),
                            ),
                        ],
                      );
                    },
                  ),
                ],
              ),
            ],
          ),
          Positioned(
            left: 10,
            top: 10,
            right: 64,
            child: Align(
              alignment: Alignment.topLeft,
              child: Material(
                color: theme.colorScheme.surface,
                elevation: 2,
                borderRadius: BorderRadius.circular(12),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 8,
                  ),
                  child: Text(status, style: theme.textTheme.labelLarge),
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
                    icon: Icon(_follow ? Icons.my_location : Icons.gps_fixed),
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
                              deviceLocation: widget.deviceLocation,
                            ),
                          ),
                        ),
                      ),
                      icon: const Icon(Icons.fullscreen),
                    ),
                  if (_locationError != null)
                    IconButton(
                      tooltip: 'Retry GPS',
                      onPressed: _subscribe,
                      icon: const Icon(Icons.refresh),
                    ),
                ],
              ),
            ),
          ),
          const Positioned(
            bottom: 4,
            right: 4,
            child: NavigationMapAttribution(),
          ),
        ],
      ),
    );
  }
}

class _DeviceGpsException implements Exception {
  const _DeviceGpsException(this.message);
  final String message;
}

class _NavigationArrowPainter extends CustomPainter {
  const _NavigationArrowPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final path = ui.Path()
      ..moveTo(w * .5, h * .08)
      ..lineTo(w * .91, h * .88)
      ..lineTo(w * .5, h * .68)
      ..lineTo(w * .09, h * .88)
      ..close();
    canvas.drawShadow(path, Colors.black54, 4, true);
    canvas.drawPath(path, Paint()..color = Colors.white);
    canvas.drawPath(
      path,
      Paint()
        ..color = Colors.white
        ..style = PaintingStyle.stroke
        ..strokeWidth = 4
        ..strokeJoin = StrokeJoin.round,
    );
    canvas.drawPath(path, Paint()..color = NavigationMapStyle.routeBlue);
  }

  @override
  bool shouldRepaint(covariant _NavigationArrowPainter oldDelegate) => false;
}

import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';
import '../../../core/config/app_config.dart';

class OsrmRoute {
  const OsrmRoute({
    required this.points,
    required this.durationSeconds,
    required this.distanceMeters,
  });

  final List<LatLng> points;
  final double durationSeconds;
  final double distanceMeters;

  String get etaLabel {
    final mins = (durationSeconds / 60).ceil();
    if (mins <= 1) return '1 min';
    return '$mins mins';
  }
}

class OsrmService {
  OsrmService({http.Client? client}) : _client = client ?? http.Client();

  final http.Client _client;
  DateTime? _lastRequestAt;
  static const _distance = Distance();

  Future<OsrmRoute?> fetchRoute({
    required LatLng origin,
    required LatLng destination,
  }) async {
    final now = DateTime.now();
    if (_lastRequestAt != null &&
        now.difference(_lastRequestAt!) < const Duration(seconds: 1)) {
      return null;
    }
    _lastRequestAt = now;

    final uri = Uri.parse(
      'https://router.project-osrm.org/route/v1/driving/'
      '${origin.longitude},${origin.latitude};'
      '${destination.longitude},${destination.latitude}'
      '?overview=full&geometries=geojson',
    );

    try {
      final res = await _client.get(
        uri,
        headers: {'User-Agent': AppConfig.osmUserAgent},
      ).timeout(const Duration(seconds: 8));
      if (res.statusCode != 200) return null;

      final json = jsonDecode(res.body) as Map<String, dynamic>;
      final routes = json['routes'] as List<dynamic>?;
      if (routes == null || routes.isEmpty) return null;

      final first = routes.first as Map<String, dynamic>;
      final geometry = first['geometry'] as Map<String, dynamic>?;
      final coords = geometry?['coordinates'] as List<dynamic>? ?? const [];

      final points = coords
          .whereType<List<dynamic>>()
          .where((c) => c.length >= 2)
          .map(
            (c) => LatLng(
              (c[1] as num).toDouble(),
              (c[0] as num).toDouble(),
            ),
          )
          .toList();

      if (points.isEmpty) return null;
      return OsrmRoute(
        points: points,
        durationSeconds: (first['duration'] as num?)?.toDouble() ?? 0,
        distanceMeters: (first['distance'] as num?)?.toDouble() ?? 0,
      );
    } catch (_) {
      return null;
    }
  }

  static bool isOffRoute(LatLng point, List<LatLng> routePoints) {
    if (routePoints.isEmpty) return true;
    var minMeters = double.infinity;
    for (final p in routePoints) {
      final d = _distance.as(LengthUnit.Meter, point, p);
      if (d < minMeters) minMeters = d;
      if (minMeters <= 80) return false;
    }
    return minMeters > 80;
  }
}

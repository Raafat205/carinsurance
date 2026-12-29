import 'package:flutter_map/flutter_map.dart';
import 'package:material_ui/material_ui.dart';

/// A public CARTO basemap key can be supplied with --dart-define.
/// The OpenStreetMap layer remains available without a key.
class NavigationMapStyle {
  static const _cartoKey = String.fromEnvironment('CARTO_BASEMAP_KEY');
  static const routeBlue = Color(0xff2878e5);
  static const routeOutline = Color(0xff1853a5);

  static bool get usesCarto => _cartoKey.isNotEmpty;

  static TileLayer tiles() => TileLayer(
    urlTemplate: usesCarto
        ? 'https://basemaps.cartocdn.com/rastertiles/voyager/{z}/{x}/{y}.png?key=${Uri.encodeQueryComponent(_cartoKey)}'
        : 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
    userAgentPackageName: 'com.carinsurance.demo',
    maxNativeZoom: 19,
    tileBuilder: usesCarto ? null : _mutedTile,
  );

  static Widget _mutedTile(BuildContext context, Widget tile, TileImage image) {
    return ColorFiltered(
      colorFilter: const ColorFilter.matrix([
        0.748,
        0.229,
        0.023,
        0,
        5,
        0.068,
        0.909,
        0.023,
        0,
        5,
        0.068,
        0.229,
        0.703,
        0,
        5,
        0,
        0,
        0,
        1,
        0,
      ]),
      child: tile,
    );
  }
}

class NavigationMapAttribution extends StatelessWidget {
  const NavigationMapAttribution({super.key});

  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: Container(
      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
      color: Colors.white,
      child: Text(
        NavigationMapStyle.usesCarto
            ? '© OpenStreetMap contributors © CARTO'
            : '© OpenStreetMap contributors',
        style: const TextStyle(color: Colors.black87, fontSize: 10),
      ),
    ),
  );
}

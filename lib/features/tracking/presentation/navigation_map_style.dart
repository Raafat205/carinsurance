import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_mapigrade/flutter_mapigrade.dart';
import 'package:material_ui/material_ui.dart';

class NavigationMapStyle {
  static const routeBlue = Color(0xff3457bb);
  static const routeOutline = Color(0xff253c86);
}

/// A vector basemap with separately styled roads, water, land and labels.
class NavigationMapLayer extends StatelessWidget {
  const NavigationMapLayer({super.key, required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    if (!MapigradeLayer.isSupported) {
      return Stack(
        children: [
          TileLayer(
            urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
            userAgentPackageName: 'com.carinsurance.demo',
          ),
          ...children,
        ],
      );
    }
    return MapigradeLayer(
      style: StyleSource.url('asset://assets/maps/navigation.json'),
      defaultUserAgent: 'CarInsurance/1.0 (com.carinsurance.demo)',
      onError: (error) => debugPrint('Navigation map: ${error.message}'),
      children: children,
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
      child: const Text(
        '© OpenStreetMap · © OpenMapTiles · OpenFreeMap',
        style: TextStyle(color: Colors.black87, fontSize: 10),
      ),
    ),
  );
}

import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';

import '../theme/colors.dart';

/// OpenStreetMap with a pin fixed in the middle: drag the map to put the
/// pin on the exact spot. [onPinMoved] fires when the map stops moving.
/// [live] draws a blue dot at the phone's GPS position.
class PinMap extends StatefulWidget {
  const PinMap({
    super.key,
    required this.controller,
    required this.initial,
    required this.onPinMoved,
    this.live,
    this.height = 260,
    this.overlay,
    this.initialZoom = 17,
  });

  final double initialZoom;

  final MapController controller;
  final LatLng initial;
  final ValueChanged<LatLng> onPinMoved;
  final LatLng? live;
  final double height;

  /// Extra widget on top of the map (e.g. the "Use my location" button).
  final Widget? overlay;

  /// Off in screenshots/tests, so they don't download map tiles.
  static bool showTiles = true;

  @override
  State<PinMap> createState() => _PinMapState();
}

class _PinMapState extends State<PinMap> {
  bool _moving = false;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(18),
      child: SizedBox(
        height: widget.height,
        child: Stack(children: [
          FlutterMap(
            mapController: widget.controller,
            options: MapOptions(
              initialCenter: widget.initial,
              initialZoom: widget.initialZoom,
              minZoom: 4,
              maxZoom: 19,
              backgroundColor: const Color(0xFFE8EEEC),
              interactionOptions: const InteractionOptions(
                flags: InteractiveFlag.all & ~InteractiveFlag.rotate,
              ),
              onMapEvent: (e) {
                if (e is MapEventMoveStart && !_moving) setState(() => _moving = true);
                if (e is MapEventMoveEnd || e is MapEventFlingAnimationEnd) {
                  setState(() => _moving = false);
                  widget.onPinMoved(e.camera.center);
                }
              },
            ),
            children: [
              if (PinMap.showTiles)
                TileLayer(
                  // Fine for testing. For launch use a tile provider
                  // (e.g. MapTiler) or our own tile server, per OSM's policy.
                  urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                  userAgentPackageName: 'in.swoopdry.app',
                  maxNativeZoom: 19,
                ),
              if (widget.live != null)
                MarkerLayer(markers: [
                  Marker(
                    point: widget.live!,
                    width: 22,
                    height: 22,
                    child: Container(
                      decoration: BoxDecoration(
                        color: const Color(0xFF2B7BFF),
                        shape: BoxShape.circle,
                        border: Border.all(color: Colors.white, width: 3),
                        boxShadow: const [BoxShadow(color: Color(0x332B7BFF), blurRadius: 10, spreadRadius: 6)],
                      ),
                    ),
                  ),
                ]),
              SimpleAttributionLayer.singleLink(text: '© OpenStreetMap contributors'),
            ],
          ),
          // The pin: its tip sits on the map's centre.
          IgnorePointer(
            child: Center(
              child: Transform.translate(
                offset: Offset(0, _moving ? -26 : -20),
                child: const Icon(Icons.location_on, size: 44, color: SdColors.teal),
              ),
            ),
          ),
          ?widget.overlay,
        ]),
      ),
    );
  }
}

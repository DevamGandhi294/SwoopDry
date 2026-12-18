import 'package:material_ui/material_ui.dart';

import '../theme/colors.dart';

/// Stand-in for Google Maps until a Maps key is set up on the backend/app.
/// Draws a simple street pattern with a pin, like the design canvas.
class MapPlaceholder extends StatelessWidget {
  const MapPlaceholder(
      {super.key, this.height = 260, this.pinActive = true, this.showRider = false, this.child});
  final double height;
  final bool pinActive;
  final bool showRider;
  final Widget? child;

  @override
  Widget build(BuildContext context) => SizedBox(
        height: height,
        width: double.infinity,
        child: Stack(children: [
          Positioned.fill(child: CustomPaint(painter: _MapPainter())),
          Center(
            child: Icon(Icons.location_on,
                size: 54, color: pinActive ? SdColors.teal : SdColors.faint),
          ),
          if (showRider)
            const Positioned(
              left: 70,
              top: 60,
              child: CircleAvatar(
                radius: 18,
                backgroundColor: SdColors.lime,
                child: Icon(Icons.two_wheeler, color: SdColors.night, size: 20),
              ),
            ),
          ?child,
        ]),
      );
}

class _MapPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size s) {
    canvas.drawRect(Offset.zero & s, Paint()..color = const Color(0xFFE6ECEA));
    final park = Paint()..color = const Color(0xFFD3E8C9);
    canvas.drawRRect(
        RRect.fromRectAndRadius(
            Rect.fromLTWH(s.width * 0.62, s.height * 0.12, s.width * 0.3, s.height * 0.22),
            const Radius.circular(10)),
        park);
    final road = Paint()
      ..color = Colors.white
      ..strokeWidth = 16
      ..style = PaintingStyle.stroke;
    canvas.drawLine(Offset(s.width * 0.45, 0), Offset(s.width * 0.35, s.height), road);
    canvas.drawLine(Offset(0, s.height * 0.62), Offset(s.width, s.height * 0.38), road);
    road.strokeWidth = 9;
    canvas.drawLine(Offset(s.width * 0.8, 0), Offset(s.width * 0.9, s.height), road);
    canvas.drawLine(Offset(0, s.height * 0.2), Offset(s.width * 0.6, s.height * 0.05), road);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:geolocator/geolocator.dart';

/// Phone's GPS position, asking for permission if needed.
/// Throws a readable message when location is off or refused.
Future<Position> currentPosition() async {
  if (!await Geolocator.isLocationServiceEnabled()) {
    throw Exception('Turn on location (GPS) and try again.');
  }
  var p = await Geolocator.checkPermission();
  if (p == LocationPermission.denied) p = await Geolocator.requestPermission();
  if (p == LocationPermission.denied) {
    throw Exception('Location permission is needed to set the pin.');
  }
  if (p == LocationPermission.deniedForever) {
    if (kIsWeb) {
      // Browsers (iPhone Safari) can't open settings for the user.
      throw Exception(
          'Location is blocked for this site. On iPhone: Settings > Privacy & '
          'Security > Location Services > Safari Websites > While Using, '
          'then tap the aA button > Website Settings > Location > Allow.');
    }
    await Geolocator.openAppSettings();
    throw Exception('Allow location for Swoopdry in Settings, then try again.');
  }
  return Geolocator.getCurrentPosition(
    locationSettings: const LocationSettings(accuracy: LocationAccuracy.high),
  ).timeout(const Duration(seconds: 20));
}

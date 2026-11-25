import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';

import 'constants.dart';
import 'theme.dart';

/// Device GPS position, or null if the user refused or GPS is off.
Future<LatLng?> currentLocation() async {
  try {
    if (!await Geolocator.isLocationServiceEnabled()) return null;
    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
    }
    if (permission == LocationPermission.denied || permission == LocationPermission.deniedForever) return null;
    // a recent saved fix is enough for "nearby", and it avoids a fresh GPS request,
    // which freezes the Android 16 emulator (its location service hangs on the satellite listener)
    final last = await Geolocator.getLastKnownPosition();
    if (last != null && DateTime.now().difference(last.timestamp) < const Duration(minutes: 30)) {
      return LatLng(last.latitude, last.longitude);
    }
    final p = await Geolocator.getCurrentPosition(
      locationSettings: const LocationSettings(accuracy: LocationAccuracy.high, timeLimit: Duration(seconds: 15)),
    );
    return LatLng(p.latitude, p.longitude);
  } catch (_) {
    return null;
  }
}

/// OpenStreetMap tiles: free and need no API key.
TileLayer osmTiles() => TileLayer(
      urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
      userAgentPackageName: 'sa.edu.bu.hifz_alnama',
    );

Widget osmAttribution() => const RichAttributionWidget(
      attributions: [TextSourceAttribution('OpenStreetMap contributors')],
    );

Marker pin(LatLng point, {Color color = Colors.red, IconData icon = Icons.location_pin, String? label}) {
  return Marker(
    point: point,
    width: 44,
    height: 44,
    child: label == null
        ? Icon(icon, color: color, size: 40)
        : CircleAvatar(
            backgroundColor: color,
            child: Text(label, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
          ),
  );
}

/// Small map: tap to choose a place, or use the GPS button.
class LocationPicker extends StatefulWidget {
  final LatLng? initial;
  final ValueChanged<LatLng> onChanged;
  const LocationPicker({super.key, this.initial, required this.onChanged});

  @override
  State<LocationPicker> createState() => _LocationPickerState();
}

class _LocationPickerState extends State<LocationPicker> {
  final mapController = MapController();
  late LatLng point = widget.initial ?? defaultCenter;
  late bool chosen = widget.initial != null; // false until GPS or a tap gives a real point
  bool locating = false;

  @override
  void initState() {
    super.initState();
    if (widget.initial == null) {
      useMyLocation(quiet: true);
    } else {
      widget.onChanged(point);
    }
  }

  // quiet = the automatic try when the screen opens, so no message if it fails
  Future<void> useMyLocation({bool quiet = false}) async {
    setState(() => locating = true);
    final here = await currentLocation();
    if (!mounted) return;
    setState(() => locating = false);
    if (here == null) {
      // onChanged is not called, so the form still has no location until the user taps the map
      if (!quiet) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('تعذّر تحديد موقعك، اختر الموقع بالضغط على الخريطة')),
        );
      }
      return;
    }
    setState(() {
      point = here;
      chosen = true;
    });
    mapController.move(here, 15);
    widget.onChanged(here);
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(14),
          child: SizedBox(
            height: 220,
            child: FlutterMap(
              mapController: mapController,
              options: MapOptions(
                initialCenter: point,
                initialZoom: 14,
                onTap: (_, p) {
                  setState(() {
                    point = p;
                    chosen = true;
                  });
                  widget.onChanged(p);
                },
              ),
              children: [osmTiles(), MarkerLayer(markers: [pin(point)]), osmAttribution()],
            ),
          ),
        ),
        if (!chosen)
          const Padding(
            padding: EdgeInsets.only(top: 6),
            child: Text('اضغط على الخريطة لتحديد الموقع', textAlign: TextAlign.center, style: TextStyle(fontSize: 12, color: Colors.black54)),
          ),
        TextButton.icon(
          onPressed: locating ? null : () => useMyLocation(),
          icon: locating
              ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator.adaptive())
              : const Icon(Icons.my_location, color: AppColors.olive),
          label: const Text('استخدم موقعي الحالي'),
        ),
      ],
    );
  }
}

/// JSON numbers can arrive as int or double.
LatLng toLatLng(dynamic lat, dynamic lng) => LatLng((lat as num).toDouble(), (lng as num).toDouble());

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../api.dart';
import '../../constants.dart';
import '../../location.dart';
import '../../theme.dart';
import '../../widgets.dart';

/// FR-8: optimized courier route. orderId = one order, null = one trip for all open orders.
class RouteScreen extends StatefulWidget {
  final int? orderId;
  const RouteScreen({super.key, this.orderId});

  @override
  State<RouteScreen> createState() => _RouteScreenState();
}

class _RouteScreenState extends State<RouteScreen> {
  Map? route;
  String? error;

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    // start from the courier's position; charities fall back to their address, individuals to the city centre
    var here = await currentLocation();
    if (here == null && Api.instance.user?['user_type'] != 'CHARITY') here = defaultCenter;
    final query = here == null ? null : {'lat': '${here.latitude}', 'lng': '${here.longitude}'};
    final path = widget.orderId == null ? '/orders/route' : '/orders/${widget.orderId}/route';
    try {
      final res = await Api.instance.get(path, query: query);
      if (mounted) setState(() => route = res);
    } catch (e) {
      if (mounted) setState(() => error = e.toString());
    }
  }

  // Google Maps links take at most 9 waypoints
  static const maxWaypoints = 9;

  void openInGoogleMaps() {
    final polyline = route!['polyline'] as List;
    final start = '${polyline.first[0]},${polyline.first[1]}';
    final end = '${polyline.last[0]},${polyline.last[1]}';
    // Google separates waypoints with |
    final stops = (route!['stops'] as List).take(maxWaypoints);
    final waypoints = stops.map((s) => '${s['lat']},${s['lng']}').join('|');
    final url = Uri.https('www.google.com', '/maps/dir/', {
      'api': '1',
      'origin': start,
      'destination': end,
      'waypoints': waypoints,
      'travelmode': 'driving',
    });
    launchUrl(url, mode: LaunchMode.externalApplication);
  }

  @override
  Widget build(BuildContext context) {
    Widget body;
    if (error != null) {
      body = Center(child: Text(error!));
    } else if (route == null) {
      body = const Center(child: CircularProgressIndicator.adaptive());
    } else {
      body = _body();
    }
    return Scaffold(
      appBar: AppBar(title: Text(widget.orderId == null ? 'مسار اليوم' : 'مسار التوصيل')),
      body: body,
    );
  }

  Widget _body() {
    final line = [for (final p in route!['polyline']) toLatLng(p[0], p[1])];
    final stops = route!['stops'] as List;
    if (stops.isEmpty) {
      return const EmptyState(icon: Icons.local_shipping_outlined, text: 'لا توجد طلبات مفتوحة');
    }
    return Column(
      children: [
        Expanded(
          child: FlutterMap(
            options: MapOptions(
              initialCameraFit: CameraFit.coordinates(coordinates: line, padding: const EdgeInsets.all(48)),
            ),
            children: [
              osmTiles(),
              PolylineLayer(polylines: [Polyline(points: line, strokeWidth: 5, color: AppColors.olive)]),
              MarkerLayer(markers: [
                pin(line.first, color: Colors.blue, icon: Icons.home),
                for (var i = 0; i < stops.length; i++)
                  pin(toLatLng(stops[i]['lat'], stops[i]['lng']), color: AppColors.orange, label: '${i + 1}'),
              ]),
              osmAttribution(),
            ],
          ),
        ),
        Container(
          padding: const EdgeInsets.all(16),
          color: Colors.white,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceAround,
                children: [
                  _info(Icons.straighten, '${route!['distance_km']} كم'),
                  _info(Icons.timer_outlined, '${route!['duration_min']} دقيقة'),
                  _info(Icons.place_outlined, '${stops.length} نقطة استلام'),
                ],
              ),
              if (route!['provider'] == 'local')
                const Padding(
                  padding: EdgeInsets.only(top: 6),
                  child: Text('مسار تقريبي (خط مستقيم). أضف مفتاح Google Maps للخادم لمسار الطرق الفعلي.',
                      textAlign: TextAlign.center, style: TextStyle(fontSize: 12, color: Colors.black54)),
                ),
              if (stops.length > maxWaypoints)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text('خرائط Google تعرض أول $maxWaypoints نقاط فقط.',
                      textAlign: TextAlign.center, style: const TextStyle(fontSize: 12, color: Colors.black54)),
                ),
              const SizedBox(height: 10),
              ElevatedButton.icon(
                onPressed: openInGoogleMaps,
                icon: const Icon(Icons.navigation_outlined),
                label: const Text('ابدأ الملاحة في خرائط Google'),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _info(IconData icon, String text) => Column(children: [
        Icon(icon, color: AppColors.olive),
        Text(text, style: const TextStyle(fontWeight: FontWeight.bold)),
      ]);
}

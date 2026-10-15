import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../../api.dart';
import '../../constants.dart';
import '../../location.dart';
import '../../theme.dart';
import '../../widgets.dart';
import 'route_screen.dart';

/// "Available Donations" (FR-6 / UC-4): nearest first, with filters, as cards or on a map.
class NearbyMealsScreen extends StatefulWidget {
  const NearbyMealsScreen({super.key});

  @override
  State<NearbyMealsScreen> createState() => _NearbyMealsScreenState();
}

class _NearbyMealsScreenState extends State<NearbyMealsScreen> {
  final isCharity = Api.instance.user?['user_type'] == 'CHARITY';
  List meals = [];
  LatLng? center;
  String? category;
  double? minQty;
  double? radius;
  double? coverageRadius; // the radius the server chose on the first load (a charity's coverage area)
  bool showMap = false;
  bool loading = true;

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    setState(() => loading = true);
    try {
      final query = <String, String>{};
      // charities search around their saved location, individuals around their phone
      if (!isCharity) {
        final here = await currentLocation() ?? defaultCenter;
        query['lat'] = '${here.latitude}';
        query['lng'] = '${here.longitude}';
      }
      if (category != null) query['category'] = category!;
      if (minQty != null) query['min_qty'] = '$minQty';
      if (radius != null) query['radius_km'] = '$radius';

      final res = await Api.instance.get('/meals/nearby', query: query);
      if (!mounted) return;
      setState(() {
        meals = res['meals'];
        center = toLatLng(res['center']['lat'], res['center']['lng']);
        // first load only: keep the radius the server chose (the charity's coverage area, otherwise 10 km)
        coverageRadius ??= (res['radius_km'] as num).toDouble();
        radius ??= coverageRadius;
      });
    } catch (e) {
      if (mounted) showMessage(context, e, error: true);
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  Future<void> reserve(BuildContext sheetContext, Map meal) async {
    // close the sheet first, so a late answer can never pop the home screen
    Navigator.pop(sheetContext);
    try {
      final res = await Api.instance.post('/meals/${meal['Meal_ID']}/reserve');
      if (!mounted) return;
      await showSuccessDialog(
        context,
        title: isCharity ? 'تم حجز الوجبة' : 'تم إرسال طلبك',
        message: 'تم إشعار ${meal['Donor_Name']}. تجد الطلب في تبويب "طلباتي".',
        actions: {
          if (res['route'] != null)
            'عرض المسار': () => Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => RouteScreen(orderId: res['order_id'])),
                ),
        },
      );
    } on ApiException catch (e) {
      if (mounted) showMessage(context, e, error: true);
    }
    load();
  }

  String donorLabel(Map meal) => meal['Donor_Type'] == 'INDIVIDUAL' ? 'المتبرع' : 'المطعم';

  Future<void> openMeal(Map listRow) async {
    // fresh copy from the server: current status and the donor's rating
    Map meal = listRow;
    try {
      final fresh = await Api.instance.get('/meals/${listRow['Meal_ID']}');
      // keep the list fields (distance etc.) and put the fresh server fields on top
      meal = Map.from(listRow);
      meal.addAll(fresh);
    } catch (_) {
      // the list row is enough to show the sheet
    }
    if (!mounted) return;
    final description = (meal['Description'] ?? '').toString();
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (sheetContext) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (meal['Image_URL'] != null) ...[
                Center(child: MealImage(path: meal['Image_URL'], size: 160)),
                const SizedBox(height: 12),
              ],
              Text(meal['Title'], style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
              const SizedBox(height: 6),
              Text('الصنف: ${categoryName(meal['AI_Category'])}'),
              Text('الكمية: ${meal['Quantity_KG']} كجم'),
              Text('الانتهاء: ${formatTime(meal['Expiry_Time'])}  (${timeLeft(meal['Expiry_Time'])})'),
              Text('${donorLabel(meal)}: ${meal['Donor_Name']}'),
              if (meal['Donor_Rating'] != null && meal['Donor_Rating'] > 0)
                Row(children: [const Text('تقييم المطعم: '), Stars(meal['Donor_Rating'] as num)]),
              Text('المسافة: ${meal['Distance_KM']} كم'),
              if (description.isNotEmpty) ...[
                const SizedBox(height: 8),
                Text(description, style: const TextStyle(color: Colors.black87)),
              ],
              const SizedBox(height: 20),
              ElevatedButton(onPressed: () => reserve(sheetContext, meal), child: Text(isCharity ? 'حجز الوجبة' : 'طلب الوجبة')),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    Widget content;
    if (loading) {
      content = const Center(child: CircularProgressIndicator.adaptive());
    } else if (showMap) {
      content = _map();
    } else {
      content = RefreshIndicator(
        onRefresh: load,
        child: meals.isEmpty
            ? const EmptyState(icon: Icons.search_off, text: 'لا توجد تبرعات متاحة قريبة الآن')
            : ListView.builder(
                padding: const EdgeInsets.fromLTRB(14, 4, 14, 14),
                itemCount: meals.length,
                itemBuilder: (_, i) => _card(meals[i]),
              ),
      );
    }
    return Column(children: [_filters(), Expanded(child: content)]);
  }

  // same layout as "Available Donations" in docs/report_extracted/figures/pres_sample_input_screens.jpg
  Widget _card(Map meal) {
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 12, 12, 8),
        child: Column(
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                MealImage(path: meal['Image_URL'], size: 72),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(meal['Title'], style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
                      const SizedBox(height: 4),
                      Text('الكمية: ${meal['Quantity_KG']} كجم'),
                      Text('الانتهاء: ${formatDate(meal['Expiry_Time'])}'),
                      Text('${donorLabel(meal)}: ${meal['Donor_Name']}'),
                      Text('${meal['Distance_KM']} كم منك', style: const TextStyle(color: AppColors.olive, fontSize: 12)),
                    ],
                  ),
                ),
              ],
            ),
            Align(
              alignment: AlignmentDirectional.centerEnd,
              child: CardButton(label: 'عرض التفاصيل', onPressed: () => openMeal(meal)),
            ),
          ],
        ),
      ),
    );
  }

  Widget _map() {
    return FlutterMap(
      options: MapOptions(initialCenter: center ?? defaultCenter, initialZoom: 12),
      children: [
        osmTiles(),
        MarkerLayer(markers: [
          if (center != null) pin(center!, color: Colors.blue, icon: Icons.my_location),
          for (final meal in meals)
            Marker(
              point: toLatLng(meal['Location_Lat'], meal['Location_Lng']),
              width: 40,
              height: 40,
              child: GestureDetector(
                onTap: () => openMeal(meal),
                child: const Icon(Icons.location_pin, color: AppColors.orange, size: 40),
              ),
            ),
        ]),
        osmAttribution(),
      ],
    );
  }

  Widget _filters() {
    // the charity's own coverage area is often not one of the fixed choices, so it stays as the first option
    final radiusChoices = <double?, String>{};
    if (coverageRadius != null && ![5.0, 10.0, 25.0, 50.0].contains(coverageRadius)) {
      radiusChoices[coverageRadius] = 'ضمن ${coverageRadius!.round()} كم';
    }
    radiusChoices.addAll({5.0: 'ضمن 5 كم', 10.0: 'ضمن 10 كم', 25.0: 'ضمن 25 كم', 50.0: 'ضمن 50 كم'});
    return Row(
      children: [
        Expanded(
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            child: Row(
              children: [
                _dropdown<String?>(
                  value: category,
                  items: {null: 'كل الأصناف', for (final c in categories.entries) c.key: c.value},
                  onChanged: (v) => category = v,
                ),
                _dropdown<double?>(
                  value: minQty,
                  items: {null: 'أي كمية', 1.0: '1 كجم فأكثر', 3.0: '3 كجم فأكثر', 5.0: '5 كجم فأكثر', 10.0: '10 كجم فأكثر'},
                  onChanged: (v) => minQty = v,
                ),
                _dropdown<double?>(
                  value: radius,
                  items: radiusChoices,
                  onChanged: (v) => radius = v,
                ),
              ],
            ),
          ),
        ),
        IconButton(
          tooltip: showMap ? 'عرض القائمة' : 'عرض الخريطة',
          icon: Icon(showMap ? Icons.view_list : Icons.map_outlined, color: AppColors.olive),
          onPressed: () => setState(() => showMap = !showMap),
        ),
      ],
    );
  }

  // one small dropdown for each filter; T is the type of the chosen value (String? or double?)
  Widget _dropdown<T>({required T value, required Map<T, String> items, required void Function(T) onChanged}) {
    return Container(
      // a fixed width, otherwise the closed button clips the Arabic text
      width: 134,
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: DropdownButton<T>(
        isExpanded: true,
        // DropdownButton throws if the value is not one of the items
        value: items.containsKey(value) ? value : null,
        underline: const SizedBox(),
        items: [for (final e in items.entries) DropdownMenuItem(value: e.key, child: Text(e.value))],
        onChanged: (v) {
          onChanged(v as T); // DropdownButton gives T?, our T is already nullable
          load();
        },
      ),
    );
  }
}

import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:latlong2/latlong.dart';

import '../../api.dart';
import '../../constants.dart';
import '../../location.dart';
import '../../theme.dart';
import '../../widgets.dart';

/// "Add New Donation" (UC-1 / UC-3): photo -> AI fills category and quantity -> user reviews -> publish.
/// Layout from the "Add Donation" sample screen in the presentation.
class AddMealScreen extends StatefulWidget {
  const AddMealScreen({super.key});

  @override
  State<AddMealScreen> createState() => _AddMealScreenState();
}

class _AddMealScreenState extends State<AddMealScreen> {
  final formKey = GlobalKey<FormState>();
  final title = TextEditingController();
  final quantity = TextEditingController();
  final description = TextEditingController();
  final expiryText = TextEditingController();
  String? category;
  DateTime? expiry;
  LatLng? location;
  LatLng? initialLocation; // a restaurant starts from its registered address
  bool loadingLocation = false;

  Uint8List? photo;
  String? imageUrl;
  double? confidence;
  bool lowConfidence = false;
  bool scanning = false;
  bool saving = false;

  @override
  void initState() {
    super.initState();
    if (Api.instance.user?['user_type'] == 'RESTAURANT') {
      loadingLocation = true;
      loadRestaurantLocation();
    }
  }

  Future<void> loadRestaurantLocation() async {
    try {
      final me = await Api.instance.get('/auth/me');
      final r = me['restaurant'];
      if (r != null && r['Location_Lat'] != null) initialLocation = toLatLng(r['Location_Lat'], r['Location_Lng']);
    } catch (_) {
      // the user can still tap the map
    }
    if (mounted) setState(() => loadingLocation = false);
  }

  Future<void> takePhoto(ImageSource source) async {
    final file = await ImagePicker().pickImage(source: source, maxWidth: 1280, imageQuality: 75);
    if (file == null) return;
    final bytes = await file.readAsBytes();
    if (!mounted) return;
    setState(() {
      photo = bytes;
      scanning = true;
    });

    try {
      final res = await Api.instance.post('/meals/scan', {'image_base64': base64Encode(bytes)});
      if (!mounted) return;
      setState(() {
        imageUrl = res['image_url'];
        confidence = (res['confidence'] as num).toDouble();
        lowConfidence = res['low_confidence'] == true;
        // low confidence: leave the fields for manual entry (Table 4.4 alternative flow)
        if (!lowConfidence) {
          category = res['category'];
          quantity.text = '${res['quantity']}';
          // suggest a title only if the user has not typed one yet
          final aiTitle = (res['title'] ?? '').toString();
          if (aiTitle.isNotEmpty && title.text.isEmpty) title.text = aiTitle;
        }
      });
    } catch (e) {
      if (mounted) showMessage(context, e, error: true);
    } finally {
      if (mounted) setState(() => scanning = false);
    }
  }

  Future<void> pickExpiry() async {
    final now = DateTime.now();
    // an expiry picked earlier may already be in the past
    final initial = expiry != null && expiry!.isAfter(now) ? expiry! : now.add(const Duration(hours: 4));
    final picked = await pickDateIOS(
      context,
      initial: initial,
      min: now,
      max: now.add(const Duration(days: 7)),
      withTime: true,
    );
    if (picked == null) return;
    setState(() {
      expiry = picked;
      expiryText.text = formatDateTime(picked);
    });
  }

  Future<void> publish() async {
    if (!formKey.currentState!.validate()) return;
    if (location == null) {
      showMessage(context, 'حدد موقع الاستلام على الخريطة', error: true);
      return;
    }
    setState(() => saving = true);
    try {
      await Api.instance.post('/meals/commit', {
        'title': title.text.trim(),
        if (description.text.trim().isNotEmpty) 'description': description.text.trim(),
        'category': category,
        'quantity_kg': double.parse(quantity.text.trim()),
        'expiry_time': expiry!.toUtc().toIso8601String(),
        'lat': location!.latitude,
        'lng': location!.longitude,
        'image_url': imageUrl,
        'ai_confidence': confidence,
      });
      if (!mounted) return;
      await showSuccessDialog(
        context,
        title: 'تم إدراج الوجبة بنجاح',
        message: 'أصبح التبرع متاحاً للجمعيات والأفراد القريبين.',
      );
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) showMessage(context, e, error: true);
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('إضافة تبرع جديد', style: TextStyle(fontWeight: FontWeight.bold))),
      body: Form(
        key: formKey,
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            _photoBox(),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: scanning ? null : () => takePhoto(ImageSource.camera),
                    icon: const Icon(Icons.photo_camera),
                    label: const Text('التقاط صورة'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: scanning ? null : () => takePhoto(ImageSource.gallery),
                    icon: const Icon(Icons.photo_library_outlined),
                    label: const Text('من المعرض'),
                  ),
                ),
              ],
            ),
            if (confidence != null) _aiResult(),
            const SizedBox(height: 18),
            const FieldLabel('اسم الطعام'),
            TextFormField(controller: title, decoration: const InputDecoration(hintText: 'أدخل اسم الطعام'), validator: requiredField),
            const SizedBox(height: 14),
            const FieldLabel('الصنف'),
            DropdownButtonFormField<String>(
              // new key when the AI picks a category, so the field shows it
              key: ValueKey(category),
              initialValue: category,
              hint: const Text('اختر الصنف'),
              items: [for (final c in categories.entries) DropdownMenuItem(value: c.key, child: Text(c.value))],
              onChanged: (v) => setState(() => category = v),
              validator: (v) => v == null ? 'اختر الصنف' : null,
            ),
            const SizedBox(height: 14),
            const FieldLabel('الكمية'),
            TextFormField(
              controller: quantity,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              inputFormatters: englishDigits,
              decoration: const InputDecoration(hintText: 'أدخل الكمية (مثال: 10 كجم)', suffixText: 'كجم'),
              validator: (v) {
                final n = double.tryParse(v?.trim() ?? '');
                return (n == null || n <= 0 || n > 500) ? 'أدخل كمية بين 0 و 500 كجم' : null;
              },
            ),
            const SizedBox(height: 14),
            const FieldLabel('تاريخ الانتهاء'),
            TextFormField(
              controller: expiryText,
              readOnly: true,
              onTap: pickExpiry,
              decoration: const InputDecoration(
                hintText: 'dd/mm/yyyy',
                suffixIcon: Icon(Icons.calendar_month_outlined, color: AppColors.text),
              ),
              validator: (_) => expiry == null ? 'اختر تاريخ ووقت الانتهاء' : null,
            ),
            const SizedBox(height: 14),
            const FieldLabel('الوصف (اختياري)'),
            TextFormField(
              controller: description,
              maxLines: 4,
              maxLength: 500,
              decoration: const InputDecoration(hintText: 'أدخل الوصف'),
            ),
            const SizedBox(height: 8),
            const FieldLabel('موقع الاستلام'),
            if (loadingLocation)
              const SizedBox(height: 220, child: Center(child: CircularProgressIndicator.adaptive()))
            else
              LocationPicker(initial: initialLocation, onChanged: (p) => location = p),
            const SizedBox(height: 16),
            LoadingButton(label: 'إرسال التبرع', loading: saving, onPressed: scanning ? null : publish),
          ],
        ),
      ),
    );
  }

  Widget _photoBox() {
    return Container(
      height: 180,
      decoration: BoxDecoration(color: AppColors.mint, borderRadius: BorderRadius.circular(16)),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (photo != null)
            Image.memory(photo!, fit: BoxFit.cover)
          else
            const Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(Icons.document_scanner_outlined, size: 52, color: AppColors.olive),
                SizedBox(height: 8),
                Text('صوّر الطعام ليتعرّف عليه الذكاء الاصطناعي'),
                Text('(أو أدخل البيانات يدوياً)', style: TextStyle(color: Colors.black54, fontSize: 12)),
              ],
            ),
          if (scanning)
            Container(
              color: Colors.black45,
              child: const Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  CircularProgressIndicator.adaptive(backgroundColor: Colors.white),
                  SizedBox(height: 12),
                  Text('جاري تحليل الصورة...', style: TextStyle(color: Colors.white)),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _aiResult() {
    final percent = (confidence! * 100).round();
    return Card(
      margin: const EdgeInsets.only(top: 12),
      color: lowConfidence ? const Color(0xFFFFF1E6) : AppColors.mint,
      child: ListTile(
        leading: Icon(lowConfidence ? Icons.warning_amber : Icons.auto_awesome,
            color: lowConfidence ? AppColors.orange : AppColors.olive),
        title: Text(lowConfidence ? 'لم يتمكن الذكاء الاصطناعي من التعرّف بدقة' : 'تمت تعبئة الصنف والكمية تلقائياً'),
        subtitle: Text(lowConfidence
            ? 'نسبة الثقة $percent٪، يرجى إدخال الصنف والكمية يدوياً'
            : 'نسبة الثقة $percent٪، راجع البيانات وعدّلها إذا لزم'),
      ),
    );
  }
}

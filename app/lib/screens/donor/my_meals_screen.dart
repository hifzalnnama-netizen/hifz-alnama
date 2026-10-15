import 'package:flutter/material.dart';

import '../../api.dart';
import '../../constants.dart';
import '../../theme.dart';
import '../../widgets.dart';
import 'add_meal_screen.dart';

/// Restaurant home and the individual's "my donations" tab.
class MyMealsScreen extends StatefulWidget {
  const MyMealsScreen({super.key});

  @override
  State<MyMealsScreen> createState() => _MyMealsScreenState();
}

class _MyMealsScreenState extends State<MyMealsScreen> {
  List meals = [];
  bool loading = true;
  bool offline = false;
  bool history = false; // false = active meals, true = delivered and expired ones

  List get shown {
    return meals.where((m) {
      final finished = m['Status'] == 'DELIVERED' || m['Status'] == 'EXPIRED';
      return history ? finished : !finished;
    }).toList();
  }

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    try {
      final res = await Api.instance.get('/meals/mine');
      if (!mounted) return;
      setState(() {
        meals = res;
        offline = false;
      });
    } catch (e) {
      if (mounted) setState(() => offline = true);
      if (mounted) showMessage(context, e, error: true);
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  Future<void> withdraw(Map meal) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('سحب التبرع'),
        content: Text('سيختفي "${meal['Title']}" من قوائم الجمعيات. هل تريد سحبه؟'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('تراجع')),
          TextButton(onPressed: () => Navigator.pop(context, true), child: const Text('سحب')),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await Api.instance.delete('/meals/${meal['Meal_ID']}');
      load();
    } catch (e) {
      if (mounted) showMessage(context, e, error: true);
    }
  }

  Future<void> addMeal() async {
    final added = await Navigator.push<bool>(context, MaterialPageRoute(builder: (_) => const AddMealScreen()));
    if (added == true) load();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      floatingActionButton: FloatingActionButton.extended(
        onPressed: addMeal,
        backgroundColor: AppColors.olive,
        foregroundColor: Colors.white,
        icon: const Icon(Icons.document_scanner_outlined),
        label: const Text('إضافة تبرع جديد'),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 10, 14, 0),
            child: SegmentedButton<bool>(
              segments: const [
                ButtonSegment(value: false, label: Text('الحالية')),
                ButtonSegment(value: true, label: Text('السجل')),
              ],
              selected: {history},
              onSelectionChanged: (v) => setState(() => history = v.first),
            ),
          ),
          Expanded(
            child: loading
                ? const Center(child: CircularProgressIndicator.adaptive())
                : RefreshIndicator(
                    onRefresh: load,
                    child: shown.isEmpty
                        ? EmptyState(
                            icon: offline ? Icons.cloud_off : Icons.no_food_outlined,
                            text: offline
                                ? 'تعذّر تحميل التبرعات، اسحب للتحديث'
                                : history
                                    ? 'لا توجد تبرعات سابقة'
                                    : 'لم تضف أي تبرع بعد.\nاضغط على "إضافة تبرع جديد" للبدء.')
                        : ListView.builder(
                            padding: const EdgeInsets.fromLTRB(14, 14, 14, 90),
                            itemCount: shown.length,
                            itemBuilder: (_, i) => _MealCard(meal: shown[i], onWithdraw: () => withdraw(shown[i])),
                          ),
                  ),
          ),
        ],
      ),
    );
  }
}

class _MealCard extends StatelessWidget {
  final Map meal;
  final VoidCallback onWithdraw;
  const _MealCard({required this.meal, required this.onWithdraw});

  @override
  Widget build(BuildContext context) {
    final status = meal['Status'] as String;
    final description = (meal['Description'] ?? '').toString();
    var delivery = 'حالة التوصيل: ${orderStatusNames[meal['Logistics_Status']] ?? ''}';
    if (meal['Assigned_Driver'] != null) delivery += ' • المندوب: ${meal['Assigned_Driver']}';
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            MealImage(path: meal['Image_URL'], size: 72),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(child: Text(meal['Title'], style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold))),
                      StatusChip(text: mealStatusNames[status] ?? status, status: status),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text('الكمية: ${meal['Quantity_KG']} كجم'),
                  Text('الصنف: ${categoryName(meal['AI_Category'])}'),
                  Text('الانتهاء: ${formatTime(meal['Expiry_Time'])}'),
                  if (status == 'AVAILABLE') ...[
                    Text(timeLeft(meal['Expiry_Time']), style: const TextStyle(color: AppColors.olive, fontSize: 12)),
                    Align(
                      alignment: AlignmentDirectional.centerEnd,
                      child: CardButton(label: 'سحب التبرع', outlined: true, onPressed: onWithdraw),
                    ),
                  ],
                  if (description.isNotEmpty) Text(description, style: const TextStyle(color: Colors.black54, fontSize: 13)),
                  if (meal['Requester_Name'] != null) ...[
                    const Divider(),
                    Text('المستلم: ${meal['Requester_Name']}  ${meal['Requester_Phone'] ?? ''}'),
                    Text(delivery, style: const TextStyle(color: AppColors.darkGreen, fontWeight: FontWeight.w600)),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

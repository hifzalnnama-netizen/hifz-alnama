import 'package:flutter/material.dart';

import '../../api.dart';
import '../../constants.dart';
import '../../theme.dart';
import '../../widgets.dart';
import 'route_screen.dart';

/// Orders of a charity or an individual: driver, delivery status, route and rating.
class MyOrdersScreen extends StatefulWidget {
  const MyOrdersScreen({super.key});

  @override
  State<MyOrdersScreen> createState() => _MyOrdersScreenState();
}

class _MyOrdersScreenState extends State<MyOrdersScreen> {
  final isCharity = Api.instance.user?['user_type'] == 'CHARITY';
  List orders = [];
  bool loading = true;

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    try {
      final res = await Api.instance.get('/orders/mine');
      if (mounted) setState(() => orders = res);
    } catch (e) {
      if (mounted) showMessage(context, e, error: true);
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  Future<void> update(Map order, Map<String, dynamic> changes) async {
    try {
      await Api.instance.patch('/orders/${order['Order_ID']}', changes);
      load();
    } catch (e) {
      if (mounted) showMessage(context, e, error: true);
    }
  }

  Future<void> cancel(Map order) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('إلغاء الطلب'),
        content: Text('ستعود "${order['Title']}" متاحة للآخرين. هل تريد إلغاء الطلب؟'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('تراجع')),
          TextButton(onPressed: () => Navigator.pop(context, true), child: const Text('إلغاء الطلب')),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await Api.instance.delete('/orders/${order['Order_ID']}');
      load();
    } catch (e) {
      if (mounted) showMessage(context, e, error: true);
    }
  }

  Future<void> assignDriver(Map order) async {
    final controller = TextEditingController(text: order['Assigned_Driver']);
    final name = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('تعيين مندوب'),
        content: TextField(controller: controller, decoration: const InputDecoration(labelText: 'اسم المندوب')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('إلغاء')),
          TextButton(onPressed: () => Navigator.pop(context, controller.text.trim()), child: const Text('حفظ')),
        ],
      ),
    );
    if (name != null && name.isNotEmpty) update(order, {'assigned_driver': name});
  }

  Future<void> rate(Map order) async {
    var score = 5;
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialog) => AlertDialog(
          title: const Text('قيّم المتبرع'),
          content: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              for (var i = 1; i <= 5; i++)
                IconButton(
                  icon: Icon(i <= score ? Icons.star : Icons.star_border, color: AppColors.orange, size: 32),
                  onPressed: () => setDialog(() => score = i),
                ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('لاحقاً')),
            TextButton(onPressed: () => Navigator.pop(context, true), child: const Text('إرسال')),
          ],
        ),
      ),
    );
    if (ok != true) return;
    try {
      await Api.instance.post('/orders/${order['Order_ID']}/rating', {'score': score});
      load();
    } catch (e) {
      if (mounted) showMessage(context, e, error: true);
    }
  }

  void openRoute(int? orderId) {
    Navigator.push(context, MaterialPageRoute(builder: (_) => RouteScreen(orderId: orderId)));
  }

  // a reserved meal whose time ran out before pick-up
  bool expired(Map order) =>
      order['Logistics_Status'] != 'DELIVERED' && DateTime.parse(order['Expiry_Time']).isBefore(DateTime.now());

  @override
  Widget build(BuildContext context) {
    final hasOpenOrders = orders.any((o) => o['Logistics_Status'] != 'DELIVERED' && !expired(o));
    return Scaffold(
      floatingActionButton: isCharity && hasOpenOrders
          ? FloatingActionButton.extended(
              onPressed: () => openRoute(null),
              backgroundColor: AppColors.olive,
              foregroundColor: Colors.white,
              icon: const Icon(Icons.alt_route),
              label: const Text('مسار اليوم'),
            )
          : null,
      body: loading
          ? const Center(child: CircularProgressIndicator.adaptive())
          : RefreshIndicator(
              onRefresh: load,
              child: orders.isEmpty
                  ? const EmptyState(icon: Icons.inventory_2_outlined, text: 'لا توجد طلبات بعد')
                  : ListView.builder(
                      padding: const EdgeInsets.fromLTRB(14, 14, 14, 90),
                      itemCount: orders.length,
                      itemBuilder: (_, i) => _orderCard(orders[i]),
                    ),
            ),
    );
  }

  // same card layout as "Available Donations" in docs/report_extracted/figures/pres_sample_input_screens.jpg
  Widget _orderCard(Map order) {
    final status = order['Logistics_Status'] as String;
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 12, 12, 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                MealImage(path: order['Image_URL'], size: 72),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(child: Text(order['Title'], style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold))),
                          expired(order)
                              ? const StatusChip(text: 'انتهت صلاحيتها', status: 'EXPIRED')
                              : StatusChip(text: orderStatusNames[status] ?? status, status: status),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text('الكمية: ${order['Quantity_KG']} كجم'),
                      Text('المتبرع: ${order['Donor_Name']}'),
                      if (order['Donor_Phone'] != null) Text('الجوال: ${order['Donor_Phone']}'),
                      if (order['Assigned_Driver'] != null) Text('المندوب: ${order['Assigned_Driver']}'),
                      Text('تاريخ الطلب: ${formatDate(order['Order_Date'])}', style: const TextStyle(color: Colors.black54, fontSize: 13)),
                      if (order['Rating_Score'] != null) Row(children: [const Text('تقييمك: '), Stars(order['Rating_Score'] as num)]),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 4,
              alignment: WrapAlignment.end,
              children: [
                if (status == 'PENDING') CardButton(label: 'إلغاء', outlined: true, onPressed: () => cancel(order)),
                if (status != 'DELIVERED') CardButton(label: 'المسار', outlined: true, onPressed: () => openRoute(order['Order_ID'])),
                if (isCharity && status != 'DELIVERED') CardButton(label: 'تعيين مندوب', outlined: true, onPressed: () => assignDriver(order)),
                if (isCharity && status == 'PENDING')
                  CardButton(label: 'بدء التوصيل', onPressed: () => update(order, {'logistics_status': 'EN_ROUTE'})),
                if (status != 'DELIVERED') CardButton(label: 'تم الاستلام', onPressed: () => update(order, {'logistics_status': 'DELIVERED'})),
                if (status == 'DELIVERED' && order['Rating_Score'] == null) CardButton(label: 'تقييم', onPressed: () => rate(order)),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

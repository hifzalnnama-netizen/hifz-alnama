import 'package:flutter/material.dart';

import '../../api.dart';
import '../../theme.dart';
import '../../widgets.dart';

class NotificationsScreen extends StatefulWidget {
  const NotificationsScreen({super.key});

  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends State<NotificationsScreen> {
  List items = [];
  bool loading = true;

  static const icons = {
    'RESERVED': Icons.bookmark_added_outlined,
    'EN_ROUTE': Icons.local_shipping_outlined,
    'DELIVERED': Icons.check_circle_outline,
    'CANCELLED': Icons.undo,
    'NEW_MEAL': Icons.restaurant_outlined,
    'VERIFICATION': Icons.verified_outlined,
  };

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    try {
      final res = await Api.instance.get('/notifications');
      if (mounted) setState(() => items = res['items']);
      // after showing them, mark all as read so the tab badge goes away (the new ones stay highlighted this time)
      await Api.instance.post('/notifications/read-all');
    } catch (e) {
      if (mounted) showMessage(context, e, error: true);
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (loading) return const Center(child: CircularProgressIndicator.adaptive());
    return RefreshIndicator(
      onRefresh: load,
      child: items.isEmpty
          ? const EmptyState(icon: Icons.notifications_none, text: 'لا توجد إشعارات')
          : ListView.separated(
              itemCount: items.length,
              separatorBuilder: (_, _) => const Divider(height: 1),
              itemBuilder: (_, i) {
                final n = items[i];
                final read = n['Is_Read'] == 1 || n['Is_Read'] == true; // MySQL sends booleans as 1/0
                return ListTile(
                  tileColor: read ? null : AppColors.mint,
                  leading: Icon(icons[n['Type']] ?? Icons.notifications_outlined, color: AppColors.olive),
                  title: Text(n['Message']),
                  subtitle: Text(formatTime(n['Created_At'])),
                );
              },
            ),
    );
  }
}

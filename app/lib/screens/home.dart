import 'dart:async';

import 'package:flutter/material.dart';

import '../api.dart';
import '../widgets.dart';
import 'admin/admin_dashboard.dart';
import 'common/notifications_screen.dart';
import 'common/profile_screen.dart';
import 'donor/my_meals_screen.dart';
import 'receiver/my_orders_screen.dart';
import 'receiver/nearby_meals_screen.dart';

/// Opens the right interface for the account type (Figure 5.3).
void openHome(BuildContext context, Map<String, dynamic> user) {
  final page = switch (user['user_type']) {
    'RESTAURANT' => const RoleShell(tabs: [
        TabItem('وجباتي', Icons.restaurant_menu, MyMealsScreen()),
      ]),
    'CHARITY' => const RoleShell(tabs: [
        TabItem('التبرعات المتاحة', Icons.volunteer_activism_outlined, NearbyMealsScreen()),
        TabItem('طلباتي', Icons.local_shipping_outlined, MyOrdersScreen()),
      ]),
    'INDIVIDUAL' => const RoleShell(tabs: [
        TabItem('التبرعات المتاحة', Icons.volunteer_activism_outlined, NearbyMealsScreen()),
        TabItem('تبرعاتي', Icons.restaurant_menu, MyMealsScreen()),
        TabItem('طلباتي', Icons.shopping_bag_outlined, MyOrdersScreen()),
      ]),
    _ => const AdminShell(), // ADMIN
  };
  Navigator.of(context).pushAndRemoveUntil(MaterialPageRoute(builder: (_) => page), (_) => false);
}

class TabItem {
  final String label;
  final IconData icon;
  final Widget page;
  const TabItem(this.label, this.icon, this.page);
}

/// Bottom navigation + notifications check every 15 seconds (FR-4, FR-11).
/// Every role gets the notifications and profile tabs at the end.
class RoleShell extends StatefulWidget {
  final List<TabItem> tabs;
  const RoleShell({super.key, required this.tabs});

  @override
  State<RoleShell> createState() => _RoleShellState();
}

class _RoleShellState extends State<RoleShell> {
  int index = 0;
  int unread = 0;
  int lastId = 0;
  bool firstCheck = true;
  Timer? timer;

  late final tabs = [
    ...widget.tabs,
    const TabItem('الإشعارات', Icons.notifications_outlined, NotificationsScreen()),
    const TabItem('حسابي', Icons.person_outline, ProfileScreen()),
  ];

  @override
  void initState() {
    super.initState();
    checkNotifications();
    timer = Timer.periodic(const Duration(seconds: 15), (_) => checkNotifications());
  }

  @override
  void dispose() {
    timer?.cancel();
    super.dispose();
  }

  Future<void> checkNotifications() async {
    if (Api.instance.token == null) return;
    try {
      final res = await Api.instance.get('/notifications', query: {'after_id': '$lastId'});
      final items = res['items'] as List;
      if (!mounted) return;
      if (items.isNotEmpty) {
        // show only notifications that arrived while the app is open
        if (!firstCheck) showMessage(context, items.first['Message']);
        lastId = items.first['Notification_ID'];
      }
      firstCheck = false;
      setState(() => unread = res['unread']);
    } catch (_) {
      // no connection right now, try again next time
    }
  }

  @override
  Widget build(BuildContext context) {
    // notifications is always the second tab from the end (profile is last)
    final notificationsTab = tabs.length - 2;
    return Scaffold(
      appBar: AppBar(title: Text(tabs[index].label)),
      // a new page each time, so it reloads its data when opened
      body: KeyedSubtree(key: ValueKey(index), child: tabs[index].page),
      bottomNavigationBar: NavigationBar(
        selectedIndex: index,
        onDestinationSelected: (i) {
          setState(() {
            index = i;
            if (i == notificationsTab) unread = 0;
          });
        },
        destinations: [
          for (var i = 0; i < tabs.length; i++)
            NavigationDestination(
              label: tabs[i].label,
              icon: i == notificationsTab && unread > 0
                  ? Badge(label: Text('$unread'), child: Icon(tabs[i].icon))
                  : Icon(tabs[i].icon),
            ),
        ],
      ),
    );
  }
}

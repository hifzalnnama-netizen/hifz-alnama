import 'package:flutter/material.dart';

import '../../api.dart';
import '../../constants.dart';
import '../../theme.dart';
import '../../widgets.dart';
import '../splash_screen.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  Map? me;

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    try {
      final res = await Api.instance.get('/auth/me');
      if (mounted) setState(() => me = res);
    } catch (_) {
      // offline: the saved copy of the user is shown instead
    }
  }

  Future<void> logout() async {
    await Api.instance.logout();
    if (!mounted) return;
    Navigator.of(context).pushAndRemoveUntil(MaterialPageRoute(builder: (_) => const SplashScreen()), (_) => false);
  }

  @override
  Widget build(BuildContext context) {
    // fresh data from the server, or the saved copy until it arrives
    final user = me ?? Api.instance.user ?? {};
    final restaurant = me?['restaurant'];
    final charity = me?['charity'];
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        Center(
          child: EmojiAvatar(
            switch (user['user_type']) {
              'RESTAURANT' => '🏪',
              'CHARITY' => '🤲',
              'ADMIN' => '🛡️',
              _ => '🧑',
            },
            size: 96,
            background: AppColors.mint,
          ),
        ),
        const SizedBox(height: 12),
        Text(user['name'] ?? '', textAlign: TextAlign.center, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
        Text(userTypeNames[user['user_type']] ?? '', textAlign: TextAlign.center),
        const SizedBox(height: 20),
        Card(
          child: Column(
            children: [
              if (user['email'] != null) _row(Icons.email_outlined, 'البريد', user['email']),
              if (user['phone'] != null) _row(Icons.phone_outlined, 'الجوال', user['phone']),
              if (restaurant != null) ...[
                _row(Icons.description_outlined, 'السجل التجاري', restaurant['Commercial_Register']),
                _row(Icons.star_outline, 'التقييم', '${restaurant['Rating'] ?? 0}'),
              ],
              if (charity != null) ...[
                _row(Icons.badge_outlined, 'رقم الترخيص', charity['License_Number']),
                _row(Icons.person_pin_outlined, 'المفوّض', charity['Authorized_Person'] ?? ''),
                _row(Icons.radar, 'نطاق التغطية', '${charity['Coverage_Radius_KM']} كم'),
              ],
              _row(Icons.dns_outlined, 'الخادم', Api.instance.baseUrl),
            ],
          ),
        ),
        const SizedBox(height: 20),
        OutlinedButton.icon(
          onPressed: logout,
          icon: const Icon(Icons.logout, color: Colors.red),
          label: const Text('تسجيل الخروج', style: TextStyle(color: Colors.red)),
          style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(50)),
        ),
      ],
    );
  }

  Widget _row(IconData icon, String label, String value) => ListTile(
        leading: Icon(icon, color: AppColors.olive),
        title: Text(label),
        subtitle: Text(value),
      );
}

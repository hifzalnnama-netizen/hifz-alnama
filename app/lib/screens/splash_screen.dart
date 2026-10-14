import 'package:flutter/material.dart';

import '../api.dart';
import '../theme.dart';
import '../widgets.dart';
import 'auth/login_screen.dart';
import 'home.dart';

/// Splash + user type selection (Figure 5.3).
/// Hidden on purpose so the screen matches the mock-up:
/// long-press the logo = admin login, long-press the name = server address.
class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> {
  bool checking = true;

  @override
  void initState() {
    super.initState();
    checkSavedLogin();
  }

  Future<void> checkSavedLogin() async {
    final api = Api.instance;
    if (api.token != null && api.user != null) {
      try {
        await api.get('/auth/me');
        if (!mounted) return;
        openHome(context, api.user!);
        return;
      } catch (_) {
        // token expired or server is off, show the selection screen
      }
    }
    if (mounted) setState(() => checking = false);
  }

  void openLogin(String userType) {
    Navigator.push(context, MaterialPageRoute(builder: (_) => LoginScreen(userType: userType)));
  }

  Future<void> editServer() async {
    final controller = TextEditingController(text: Api.instance.baseUrl);
    final saved = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('عنوان الخادم'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: controller,
              textDirection: TextDirection.ltr,
              keyboardType: TextInputType.url,
              decoration: const InputDecoration(hintText: 'http://192.168.1.10:8000'),
            ),
            const SizedBox(height: 8),
            const Text(
              'على الجوال الحقيقي استخدم عنوان IP للكمبيوتر الذي يعمل عليه الخادم.',
              style: TextStyle(fontSize: 12, color: Colors.black54),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('إلغاء')),
          TextButton(onPressed: () => Navigator.pop(context, true), child: const Text('حفظ')),
        ],
      ),
    );
    if (saved == true) {
      await Api.instance.saveServer(controller.text);
      if (mounted) showMessage(context, 'تم حفظ عنوان الخادم');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xFFDDEFE3), AppColors.mint],
          ),
        ),
        child: SafeArea(
          bottom: false,
          child: checking
              ? const Center(child: AppLogo(size: 90))
              : Column(
                  children: [
                    const SizedBox(height: 36),
                    GestureDetector(onLongPress: () => openLogin('ADMIN'), child: const AppLogo(size: 76)),
                    const SizedBox(height: 6),
                    GestureDetector(
                      onLongPress: editServer,
                      child: const Text(
                        'حفظ النعمة',
                        style: TextStyle(fontSize: 38, fontWeight: FontWeight.w700, color: AppColors.olive, height: 1.2),
                      ),
                    ),
                    const Text(
                      'معاً لتقليل الهدر وإطعام المحتاج',
                      style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: AppColors.text),
                    ),
                    const SizedBox(height: 28),
                    Expanded(
                      child: Sheet(
                        child: ListView(
                          padding: const EdgeInsets.fromLTRB(18, 24, 18, 24),
                          children: [
                            const Text(
                              'اختر نوع المستخدم',
                              textAlign: TextAlign.center,
                              style: TextStyle(fontSize: 23, fontWeight: FontWeight.w700, color: AppColors.text),
                            ),
                            const SizedBox(height: 18),
                            _RoleCard(
                              title: 'مطعم / متجر أغذية',
                              subtitle: 'مطعم يقلّل الهدر ويوصل فائض الطعام للمحتاج',
                              emoji: '👨‍🍳',
                              color: const Color(0xFF9CB86A),
                              onTap: () => openLogin('RESTAURANT'),
                            ),
                            _RoleCard(
                              title: 'جمعية خيرية',
                              subtitle: 'جمعية خيرية لتقليل الهدر وإطعام المحتاج',
                              emoji: '🤲',
                              color: const Color(0xFFF4A46B),
                              onTap: () => openLogin('CHARITY'),
                            ),
                            _RoleCard(
                              title: 'عميل / أفراد',
                              subtitle: 'أفراد متبرعون ومستفيدون لإطعام المحتاج',
                              emoji: '🧑',
                              color: const Color(0xFF4F8A62),
                              onTap: () => openLogin('INDIVIDUAL'),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
        ),
      ),
    );
  }
}

class _RoleCard extends StatelessWidget {
  final String title;
  final String subtitle;
  final String emoji;
  final Color color;
  final VoidCallback onTap;

  const _RoleCard({required this.title, required this.subtitle, required this.emoji, required this.color, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Material(
        color: color,
        borderRadius: BorderRadius.circular(16),
        elevation: 1,
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            child: Row(
              children: [
                // in right-to-left the first child sits on the right, like the mock-up
                EmojiAvatar(emoji, size: 58),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(title, style: const TextStyle(color: Colors.white, fontSize: 19, fontWeight: FontWeight.w700)),
                      const SizedBox(height: 4),
                      Text(subtitle, style: const TextStyle(color: Colors.white, fontSize: 12.5, height: 1.4)),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

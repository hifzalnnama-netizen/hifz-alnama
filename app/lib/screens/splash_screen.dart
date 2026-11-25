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
        color: AppColors.mint,
        child: SafeArea(
          bottom: false,
          child: checking
              ? const Center(child: AppLogo())
              : Column(
                  children: [
                    const SizedBox(height: 28),
                    _Lockup(onLogoLongPress: () => openLogin('ADMIN'), onNameLongPress: editServer),
                    const SizedBox(height: 22),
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
                              assetPath: roleIcons['RESTAURANT']!,
                              color: AppColors.restaurantCard,
                              textColor: AppColors.onRestaurantCard,
                              onTap: () => openLogin('RESTAURANT'),
                            ),
                            _RoleCard(
                              title: 'جمعية خيرية',
                              subtitle: 'جمعية خيرية لتقليل الهدر وإطعام المحتاج',
                              assetPath: roleIcons['CHARITY']!,
                              color: AppColors.charityCard,
                              textColor: AppColors.onCharityCard,
                              onTap: () => openLogin('CHARITY'),
                            ),
                            _RoleCard(
                              title: 'عميل / أفراد',
                              subtitle: 'أفراد متبرعون ومستفيدون لإطعام المحتاج',
                              assetPath: roleIcons['INDIVIDUAL']!,
                              color: AppColors.individualCard,
                              textColor: AppColors.onIndividualCard,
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

/// Logo, name and tagline as one picture (logo_lockup.png, 134x112), shown at its own size.
/// Two hidden long-presses: the logo part opens the admin login, the name part the server address.
class _Lockup extends StatelessWidget {
  final VoidCallback onLogoLongPress;
  final VoidCallback onNameLongPress;
  const _Lockup({required this.onLogoLongPress, required this.onNameLongPress});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 134,
      height: 112,
      child: Stack(
        children: [
          Image.asset('assets/brand/logo_lockup.png', width: 134, height: 112, fit: BoxFit.contain, semanticLabel: 'حفظ النعمة'),
          Column(
            children: [
              // top 64 px of the picture is the logo mark, the rest is the name and tagline
              SizedBox(
                height: 64,
                width: double.infinity,
                child: GestureDetector(behavior: HitTestBehavior.opaque, onLongPress: onLogoLongPress),
              ),
              Expanded(
                child: GestureDetector(behavior: HitTestBehavior.opaque, onLongPress: onNameLongPress),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _RoleCard extends StatelessWidget {
  final String title;
  final String subtitle;
  final String assetPath;
  final Color color;
  final Color textColor;
  final VoidCallback onTap;

  const _RoleCard({
    required this.title,
    required this.subtitle,
    required this.assetPath,
    required this.color,
    required this.textColor,
    required this.onTap,
  });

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
                RoleIcon(assetPath),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(title, style: TextStyle(color: textColor, fontSize: 19, fontWeight: FontWeight.w700)),
                      const SizedBox(height: 4),
                      Text(subtitle, style: TextStyle(color: textColor, fontSize: 12.5, height: 1.4)),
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

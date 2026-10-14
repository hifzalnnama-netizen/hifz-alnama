import 'package:flutter/material.dart';

import '../../theme.dart';
import '../../widgets.dart';

/// Shown after a restaurant or charity signs up, until the admin approves it (TC-1).
class PendingScreen extends StatelessWidget {
  const PendingScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.mint,
      appBar: const BrandBar(),
      body: Sheet(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(28, 60, 28, 24),
          children: [
            const ScreenHeader(
              emoji: '⏳',
              title: 'حسابك قيد المراجعة',
              subtitle: 'ستقوم إدارة حفظ النعمة بالتحقق من بيانات المنشأة.\nيمكنك تسجيل الدخول بعد توثيق الحساب.',
            ),
            const SizedBox(height: 12),
            ElevatedButton(
              onPressed: () => Navigator.popUntil(context, (route) => route.isFirst),
              child: const Text('العودة للصفحة الرئيسية'),
            ),
          ],
        ),
      ),
    );
  }
}

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:hifz_alnama/api.dart';
import 'package:hifz_alnama/main.dart';

void main() {
  testWidgets('start screen shows the three user types (Figure 5.3)', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await Api.instance.load();

    await tester.pumpWidget(const HifzApp());
    await tester.pumpAndSettle();

    expect(find.text('اختر نوع المستخدم'), findsOneWidget);
    expect(find.text('مطعم / متجر أغذية'), findsOneWidget);
    expect(find.text('جمعية خيرية'), findsOneWidget);
    expect(find.text('عميل / أفراد'), findsOneWidget);
  });

  testWidgets('restaurant login screen opens from its card', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await Api.instance.load();

    await tester.pumpWidget(const HifzApp());
    await tester.pumpAndSettle();
    await tester.tap(find.text('مطعم / متجر أغذية'));
    await tester.pumpAndSettle();

    expect(find.text('تسجيل دخول المطاعم'), findsOneWidget);
    expect(find.text('[إنشاء حساب مطعم جديد]'), findsOneWidget);
    expect(find.text('نسيت كلمة المرور؟'), findsOneWidget);
  });
}

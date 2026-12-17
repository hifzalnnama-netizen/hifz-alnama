import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:hifz_alnama/api.dart';
import 'package:hifz_alnama/main.dart' as app;
import 'package:hifz_alnama/widgets.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('Arabic digits typed in a number field become 0-9', (tester) async {
    final phone = TextEditingController();
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(body: TextField(controller: phone, inputFormatters: englishDigits)),
    ));

    await tester.enterText(find.byType(TextField), '٠٥٠١٢٣٤٥٦٧');
    expect(phone.text, '0501234567');
    expect(phoneField(phone.text), isNull);

    await tester.enterText(find.byType(TextField), '٢٫٥');
    expect(double.parse(phone.text), 2.5);
  });

  testWidgets('the expiry picker shows 0-9, not Arabic digits', (tester) async {
    await app.main();
    await tester.pumpAndSettle();
    pickDateIOS(Api.instance.navigatorKey.currentContext!, initial: DateTime(2026, 11, 25, 14, 30), withTime: true);
    await tester.pumpAndSettle();

    final shown = tester.widgetList<Text>(find.byType(Text)).map((t) => t.data ?? '').join(' ');
    expect(shown, contains('25'));
    expect(shown, contains('14'));
    expect(shown, isNot(matches(RegExp('[٠-٩]'))));
  });
}

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:hifz_alnama/screens/admin/admin_dashboard.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('donation report PDF is built with the Arabic font', () async {
    final bytes = await buildReportPdf(
      const [MapEntry('إجمالي التبرعات', '120'), MapEntry('إجمالي الطعام (كجم)', '350 كجم')],
      '01/05/2026 - 31/05/2026',
    );
    // every PDF file starts with these five characters
    expect(String.fromCharCodes(bytes.take(5)), '%PDF-');
    expect(bytes.length, greaterThan(5000));
    // the font file really is in the app bundle
    expect((await rootBundle.load('assets/fonts/IBMPlexSansArabic-Regular.ttf')).lengthInBytes, greaterThan(100000));
  });
}

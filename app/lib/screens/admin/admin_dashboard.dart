import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

import '../../api.dart';
import '../../constants.dart';
import '../../theme.dart';
import '../../widgets.dart';
import '../common/profile_screen.dart';
import 'admin_screens.dart';

const _monthNames = [
  'يناير', 'فبراير', 'مارس', 'أبريل', 'مايو', 'يونيو',
  'يوليو', 'أغسطس', 'سبتمبر', 'أكتوبر', 'نوفمبر', 'ديسمبر',
];

class _Section {
  final String title;
  final IconData icon;
  final Widget page;
  const _Section(this.title, this.icon, this.page);
}

/// Admin area with the green side menu from docs/report_extracted/figures/pres_sample_dashboard_report.jpg.
/// Phones open the menu from the ☰ button, wide screens keep it open.
class AdminShell extends StatefulWidget {
  const AdminShell({super.key});

  @override
  State<AdminShell> createState() => _AdminShellState();
}

class _AdminShellState extends State<AdminShell> {
  int index = 0;

  final sections = const [
    _Section('لوحة التحكم', Icons.dashboard_outlined, DashboardScreen()),
    _Section('المستخدمون', Icons.people_outline, UsersScreen()),
    _Section('التبرعات', Icons.inventory_2_outlined, AllDonationsScreen()),
    _Section('التقارير', Icons.assessment_outlined, ReportScreen()),
    _Section('طلبات التوثيق', Icons.verified_outlined, VerificationsScreen()),
    _Section('الإعدادات', Icons.settings_outlined, ProfileScreen()),
  ];

  Widget menu({required bool inDrawer}) {
    return Container(
      width: 240,
      color: const Color(0xFF2F5D3A),
      child: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(16, 20, 16, 24),
              child: Row(
                children: [
                  AppLogo(size: 34),
                  SizedBox(width: 10),
                  Text('حفظ النعمة', style: TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w700)),
                ],
              ),
            ),
            for (var i = 0; i < sections.length; i++)
              ListTile(
                selected: i == index,
                selectedTileColor: Colors.white.withValues(alpha: 0.12),
                leading: Icon(sections[i].icon, color: Colors.white),
                title: Text(sections[i].title, style: const TextStyle(color: Colors.white, fontSize: 16)),
                onTap: () {
                  setState(() => index = i);
                  if (inDrawer) Navigator.pop(context);
                },
              ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= 900;
    // a new page each time, so it reloads its data when opened
    final page = KeyedSubtree(key: ValueKey(index), child: sections[index].page);
    return Scaffold(
      appBar: AppBar(title: Text(sections[index].title), automaticallyImplyLeading: !wide),
      drawer: wide ? null : Drawer(width: 260, child: menu(inDrawer: true)),
      body: wide ? Row(children: [menu(inDrawer: false), Expanded(child: page)]) : page,
    );
  }
}

/// Four number tiles + monthly line chart, like the sample dashboard.
class DashboardScreen extends StatefulWidget {
  const DashboardScreen({super.key});

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  Map? stats;
  bool failed = false;

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    setState(() => failed = false);
    try {
      final res = await Api.instance.get('/admin/analytics');
      if (mounted) setState(() => stats = res);
    } catch (e) {
      if (mounted) setState(() => failed = true);
      if (mounted) showMessage(context, e, error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (stats == null && failed) return RetryMessage(onRetry: load);
    if (stats == null) return const Center(child: CircularProgressIndicator.adaptive());
    final monthly = stats!['monthly'] as List;
    // the server sends months as "2026-05"; take the "05" part and look up its Arabic name
    final labels = <String>[];
    for (final m in monthly) {
      final monthNumber = int.parse(m['month'].split('-')[1]);
      labels.add(_monthNames[monthNumber - 1]);
    }
    return RefreshIndicator.adaptive(
      onRefresh: load,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Row(children: [
            Expanded(child: _Tile('إجمالي التبرعات', '${stats!['total_donations']}', const Color(0xFFE4F2E6), const Color(0xFF2F6B3A))),
            const SizedBox(width: 12),
            Expanded(child: _Tile('التبرعات المكتملة', '${stats!['completed_donations']}', const Color(0xFFE3EDFA), const Color(0xFF2F5E9E))),
          ]),
          const SizedBox(height: 12),
          Row(children: [
            Expanded(child: _Tile('التبرعات المعلّقة', '${stats!['pending_donations']}', const Color(0xFFFCEBD7), const Color(0xFFB8641E))),
            const SizedBox(width: 12),
            Expanded(child: _Tile('الجمعيات النشطة', '${stats!['active_charities']}', const Color(0xFFEDE5F6), const Color(0xFF3B2E55))),
          ]),
          const SizedBox(height: 16),
          Card(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('نظرة عامة على التبرعات (شهرياً)', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
                  const SizedBox(height: 16),
                  SizedBox(
                    height: 200,
                    // time runs left to right, like the sample chart
                    child: Directionality(
                      textDirection: TextDirection.ltr,
                      child: CustomPaint(
                        size: Size.infinite,
                        painter: _LineChart(
                          values: [for (final m in monthly) (m['count'] as num).toDouble()],
                          labels: labels,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          Card(
            child: Column(children: [
              _infoRow('الطعام المُنقذ', '${stats!['rescued_kg']} كجم'),
              const Divider(indent: 16, endIndent: 16),
              _infoRow('انبعاثات CO₂ تم تجنبها', '${stats!['co2_avoided_kg']} كجم'),
              const Divider(indent: 16, endIndent: 16),
              _infoRow('طلبات توثيق معلّقة', '${stats!['pending_verifications']}'),
            ]),
          ),
        ],
      ),
    );
  }

  Widget _infoRow(String label, String value) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        child: Row(children: [
          Expanded(child: Text(label)),
          Text(value, style: const TextStyle(fontWeight: FontWeight.w700)),
        ]),
      );
}

class _Tile extends StatelessWidget {
  final String label;
  final String value;
  final Color background;
  final Color color;
  const _Tile(this.label, this.value, this.background, this.color);

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 96,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: color.withValues(alpha: 0.25)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: TextStyle(fontSize: 13, color: color, fontWeight: FontWeight.w500)),
          Text(value, style: TextStyle(fontSize: 30, color: color, fontWeight: FontWeight.w700, height: 1)),
        ],
      ),
    );
  }
}

/// Smooth line chart with dots and light grid lines.
class _LineChart extends CustomPainter {
  final List<double> values;
  final List<String> labels;
  _LineChart({required this.values, required this.labels});

  @override
  void paint(Canvas canvas, Size size) {
    const left = 28.0, right = 8.0, top = 6.0, bottom = 22.0;
    final chartW = size.width - left - right;
    final chartH = size.height - bottom - top;
    var highest = 0.0;
    for (final v in values) {
      if (v > highest) highest = v;
    }
    // 4 equal steps of whole numbers, so the labels stay round (0, 3, 6, 9, 12)
    final step = max(1, (highest / 4).ceil());
    final maxValue = step * 4.0;

    final grid = Paint()
      ..color = const Color(0xFFE5E5EA)
      ..strokeWidth = 1;
    for (var i = 0; i <= 4; i++) {
      final y = top + chartH - chartH * i / 4;
      canvas.drawLine(Offset(left, y), Offset(size.width - right, y), grid);
      _text(canvas, (maxValue * i / 4).round().toString(), Offset(0, y - 7), 10);
    }

    // one point per month, spread evenly; a single month sits in the middle
    final points = <Offset>[];
    for (var i = 0; i < values.length; i++) {
      final x = values.length == 1 ? left + chartW / 2 : left + chartW * i / (values.length - 1);
      final y = top + chartH - chartH * values[i] / maxValue;
      points.add(Offset(x, y));
    }
    for (var i = 0; i < labels.length; i++) {
      _text(canvas, labels[i], Offset(points[i].dx - 14, size.height - 16), 10);
    }
    if (points.isEmpty) return;

    final path = Path()..moveTo(points.first.dx, points.first.dy);
    for (var i = 1; i < points.length; i++) {
      // smooth curve between two dots: both control points sit at the middle x
      final mid = (points[i - 1].dx + points[i].dx) / 2;
      path.cubicTo(mid, points[i - 1].dy, mid, points[i].dy, points[i].dx, points[i].dy);
    }
    canvas.drawPath(
      path,
      Paint()
        ..color = const Color(0xFF2F6B3A)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.5,
    );
    for (final p in points) {
      canvas.drawCircle(p, 4.5, Paint()..color = const Color(0xFF2F6B3A));
      canvas.drawCircle(p, 2, Paint()..color = Colors.white);
    }
  }

  void _text(Canvas canvas, String text, Offset at, double fontSize) {
    final painter = TextPainter(
      text: TextSpan(text: text, style: TextStyle(fontFamily: 'PlexArabic', fontSize: fontSize, color: AppColors.secondary)),
      textDirection: TextDirection.rtl,
    )..layout();
    painter.paint(canvas, at);
  }

  @override
  bool shouldRepaint(covariant _LineChart old) => old.values != values;
}

/// Every donation in the system, filterable by status.
class AllDonationsScreen extends StatefulWidget {
  const AllDonationsScreen({super.key});

  @override
  State<AllDonationsScreen> createState() => _AllDonationsScreenState();
}

class _AllDonationsScreenState extends State<AllDonationsScreen> {
  List meals = [];
  String? status;
  bool loading = true;

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    try {
      final res = await Api.instance.get('/admin/meals', query: status == null ? null : {'status': status!});
      if (mounted) setState(() => meals = res);
    } catch (e) {
      if (mounted) showMessage(context, e, error: true);
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.all(10),
          child: Row(children: [
            for (final entry in {null: 'الكل', ...mealStatusNames}.entries)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: ChoiceChip(
                  label: Text(entry.value),
                  selected: status == entry.key,
                  onSelected: (_) {
                    setState(() => status = entry.key);
                    load();
                  },
                ),
              ),
          ]),
        ),
        Expanded(
          child: loading
              ? const Center(child: CircularProgressIndicator.adaptive())
              : RefreshIndicator.adaptive(
                  onRefresh: load,
                  child: meals.isEmpty
                      ? const EmptyState(icon: Icons.inventory_2_outlined, text: 'لا توجد تبرعات')
                      : ListView.separated(
                          padding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
                          itemCount: meals.length,
                          separatorBuilder: (_, _) => const SizedBox(height: 10),
                          itemBuilder: (_, i) {
                            final m = meals[i];
                            final s = m['Status'] as String;
                            return Card(
                              child: Padding(
                                padding: const EdgeInsets.all(12),
                                child: Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    MealImage(path: m['Image_URL'], size: 60),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Row(children: [
                                            Expanded(child: Text(m['Title'], style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16))),
                                            StatusChip(text: mealStatusNames[s] ?? s, status: s),
                                          ]),
                                          Text('الكمية: ${m['Quantity_KG']} كجم'),
                                          Text('المتبرع: ${m['Donor_Name']}'),
                                          if (m['Requester_Name'] != null) Text('المستلم: ${m['Requester_Name']}'),
                                          Text('التاريخ: ${formatDate(m['Created_At'])}',
                                              style: const TextStyle(color: AppColors.secondary, fontSize: 13)),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            );
                          },
                        ),
                ),
        ),
      ],
    );
  }
}

/// Arabic PDF of the donation report, using the same font as the app.
Future<Uint8List> buildReportPdf(List<MapEntry<String, String>> rows, String period) async {
  final regular = pw.Font.ttf(await rootBundle.load('assets/fonts/IBMPlexSansArabic-Regular.ttf'));
  final bold = pw.Font.ttf(await rootBundle.load('assets/fonts/IBMPlexSansArabic-Bold.ttf'));
  final doc = pw.Document(theme: pw.ThemeData.withFont(base: regular, bold: bold));

  doc.addPage(pw.Page(
    pageFormat: PdfPageFormat.a4,
    textDirection: pw.TextDirection.rtl,
    build: (_) => pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        pw.Text('حفظ النعمة - تقرير التبرعات', style: pw.TextStyle(fontSize: 22, fontWeight: pw.FontWeight.bold)),
        pw.SizedBox(height: 6),
        pw.Text('الفترة: $period', style: const pw.TextStyle(fontSize: 13)),
        pw.SizedBox(height: 20),
        pw.TableHelper.fromTextArray(
          headers: ['البند', 'القيمة'],
          data: [for (final r in rows) [r.key, r.value]],
          headerStyle: pw.TextStyle(fontWeight: pw.FontWeight.bold, color: PdfColors.white),
          headerDecoration: const pw.BoxDecoration(color: PdfColor.fromInt(0xFF2F5D3A)),
          cellAlignment: pw.Alignment.centerRight,
          cellPadding: const pw.EdgeInsets.all(8),
        ),
        pw.SizedBox(height: 16),
        pw.Text('تاريخ الإصدار: ${formatDateTime(DateTime.now())}', style: const pw.TextStyle(fontSize: 10)),
      ],
    ),
  ));
  return doc.save();
}

/// "Donation Report" from the same sample: pick a period, see totals, download a PDF.
class ReportScreen extends StatefulWidget {
  const ReportScreen({super.key});

  @override
  State<ReportScreen> createState() => _ReportScreenState();
}

class _ReportScreenState extends State<ReportScreen> {
  late DateTime from = DateTime(DateTime.now().year, DateTime.now().month, 1);
  DateTime to = DateTime.now();
  Map? report;
  bool failed = false;
  bool exporting = false;

  @override
  void initState() {
    super.initState();
    load();
  }

  // yyyy-mm-dd, the only date format the API accepts
  String apiDay(DateTime d) => '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  Future<void> load() async {
    setState(() => failed = false);
    try {
      final res = await Api.instance.get('/admin/report', query: {'date_from': apiDay(from), 'date_to': apiDay(to)});
      if (mounted) setState(() => report = res);
    } catch (e) {
      if (mounted) setState(() => failed = true);
      if (mounted) showMessage(context, e, error: true);
    }
  }

  Future<void> pickPeriod() async {
    final start = await pickDateIOS(context, initial: from, max: DateTime.now());
    if (start == null || !mounted) return;
    final end = await pickDateIOS(context, initial: to.isBefore(start) ? start : to, min: start, max: DateTime.now());
    if (end == null) return;
    setState(() {
      from = start;
      to = end;
      report = null;
    });
    load();
  }

  Future<void> downloadPdf() async {
    setState(() => exporting = true);
    try {
      final bytes = await buildReportPdf(_rows(), '${formatDay(from)} - ${formatDay(to)}');
      await Printing.sharePdf(bytes: bytes, filename: 'hifz-report-${apiDay(from)}-${apiDay(to)}.pdf');
    } catch (e) {
      if (mounted) showMessage(context, 'تعذّر إنشاء ملف PDF', error: true);
    } finally {
      if (mounted) setState(() => exporting = false);
    }
  }

  List<MapEntry<String, String>> _rows() => [
        MapEntry('إجمالي التبرعات', '${report!['total_donations']}'),
        MapEntry('التبرعات المكتملة', '${report!['completed_donations']}'),
        MapEntry('التبرعات المعلّقة', '${report!['pending_donations']}'),
        MapEntry('التبرعات المنتهية', '${report!['expired_donations']}'),
        MapEntry('إجمالي الطعام (كجم)', '${report!['total_kg']} كجم'),
        MapEntry('الطعام المُنقذ (كجم)', '${report!['rescued_kg']} كجم'),
      ];

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text('تقرير التبرعات', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
                const SizedBox(height: 14),
                InkWell(
                  onTap: pickPeriod,
                  borderRadius: BorderRadius.circular(10),
                  child: InputDecorator(
                    decoration: const InputDecoration(suffixIcon: Icon(Icons.calendar_month_outlined, color: AppColors.text)),
                    child: Text('${formatDay(from)} - ${formatDay(to)}', textDirection: TextDirection.ltr, textAlign: TextAlign.right),
                  ),
                ),
                const SizedBox(height: 6),
                if (report == null && failed)
                  RetryMessage(onRetry: load)
                else if (report == null)
                  const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator.adaptive()))
                else
                  // the card stays short like the sample screen; the PDF has all the rows
                  for (final row in _rows().take(5)) ...[
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      child: Row(children: [
                        Expanded(child: Text(row.key)),
                        Text(row.value, style: const TextStyle(fontWeight: FontWeight.w700)),
                      ]),
                    ),
                    const Divider(),
                  ],
                const SizedBox(height: 18),
                ElevatedButton(
                  style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF2F6B3A)),
                  onPressed: report == null || exporting ? null : downloadPdf,
                  child: Text(exporting ? 'جاري التجهيز...' : 'تحميل التقرير (PDF)'),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

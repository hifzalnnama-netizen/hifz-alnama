import 'package:flutter/material.dart';

import '../../api.dart';
import '../../theme.dart';
import '../../widgets.dart';
import '../home.dart';
import 'pending_screen.dart';

/// Enter the 6 digit code. With [phone] it signs an individual in (FR-9);
/// with [email] it confirms a new restaurant's corporate email (FR-1).
class OtpScreen extends StatefulWidget {
  final String? phone;
  final String? email;
  final String? devCode; // only filled while the server runs in DEV_MODE
  const OtpScreen({super.key, this.phone, this.email, this.devCode});

  @override
  State<OtpScreen> createState() => _OtpScreenState();
}

class _OtpScreenState extends State<OtpScreen> {
  final code = TextEditingController();
  late String? devCode = widget.devCode;
  bool loading = false;

  bool get forEmail => widget.email != null;

  Future<void> resend() async {
    setState(() => loading = true);
    try {
      final res = forEmail
          ? await Api.instance.post('/auth/verify-email/resend', {'identifier': widget.email})
          : await Api.instance.post('/auth/otp/request', {'phone': widget.phone});
      if (mounted) setState(() => devCode = res['dev_code']);
    } catch (e) {
      if (mounted) showMessage(context, e, error: true);
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  Future<void> verify() async {
    setState(() => loading = true);
    try {
      if (forEmail) {
        await Api.instance.post('/auth/verify-email', {'email': widget.email, 'code': code.text.trim()});
        if (mounted) Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => const PendingScreen()));
      } else {
        final res = await Api.instance.post('/auth/otp/verify', {'phone': widget.phone, 'code': code.text.trim()});
        await Api.instance.saveLogin(res);
        if (mounted) openHome(context, Api.instance.user!);
      }
    } catch (e) {
      if (mounted) showMessage(context, e, error: true);
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.mint,
      appBar: const BrandBar(),
      body: Sheet(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(24, 28, 24, 24),
          children: [
            ScreenHeader(
              emoji: forEmail ? '📧' : '📱',
              title: forEmail ? 'تأكيد البريد الإلكتروني' : 'رمز التحقق',
              subtitle: forEmail ? 'أدخل الرمز المرسل إلى ${widget.email}' : 'أدخل الرمز المرسل إلى ${widget.phone}',
            ),
            if (devCode != null) DevCodeBox(code: devCode!),
            const FieldLabel('رمز التحقق'),
            TextField(
              controller: code,
              keyboardType: TextInputType.number,
              inputFormatters: englishDigits,
              maxLength: 6,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 24, letterSpacing: 8),
              decoration: const InputDecoration(hintText: '000000', counterText: ''),
            ),
            const SizedBox(height: 16),
            LoadingButton(label: 'تأكيد', loading: loading, onPressed: verify),
            const SizedBox(height: 8),
            Center(
              child: TextButton(
                onPressed: loading ? null : resend,
                child: const Text('إعادة إرسال الرمز', style: TextStyle(fontWeight: FontWeight.bold)),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

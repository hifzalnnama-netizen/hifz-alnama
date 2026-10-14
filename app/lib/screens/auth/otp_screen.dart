import 'package:flutter/material.dart';

import '../../api.dart';
import '../../theme.dart';
import '../../widgets.dart';
import '../home.dart';

/// Sign in with a one-time code sent to the phone (FR-9).
class OtpScreen extends StatefulWidget {
  final String? phone;
  final String? devCode; // only filled while the server runs in DEV_MODE
  const OtpScreen({super.key, this.phone, this.devCode});

  @override
  State<OtpScreen> createState() => _OtpScreenState();
}

class _OtpScreenState extends State<OtpScreen> {
  late final phone = TextEditingController(text: widget.phone);
  final code = TextEditingController();
  late bool codeSent = widget.phone != null;
  late String? devCode = widget.devCode;
  bool loading = false;

  Future<void> requestCode() async {
    if (phoneField(phone.text) != null) {
      showMessage(context, 'رقم الجوال غير صحيح', error: true);
      return;
    }
    setState(() => loading = true);
    try {
      final res = await Api.instance.post('/auth/otp/request', {'phone': phone.text.trim()});
      setState(() {
        codeSent = true;
        devCode = res['dev_code'];
      });
    } catch (e) {
      if (mounted) showMessage(context, e, error: true);
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  Future<void> verify() async {
    setState(() => loading = true);
    try {
      final res = await Api.instance.post('/auth/otp/verify', {'phone': phone.text.trim(), 'code': code.text.trim()});
      await Api.instance.saveLogin(res);
      if (mounted) openHome(context, Api.instance.user!);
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
              emoji: '📱',
              title: 'رمز التحقق',
              subtitle: codeSent ? 'أدخل الرمز المرسل إلى جوالك' : 'سنرسل رمزاً من 6 أرقام إلى جوالك',
            ),
            const FieldLabel('رقم الجوال'),
            TextField(
              controller: phone,
              enabled: !codeSent,
              keyboardType: TextInputType.phone,
              decoration: const InputDecoration(hintText: '05xxxxxxxx'),
            ),
            const SizedBox(height: 16),
            if (!codeSent)
              LoadingButton(label: 'إرسال الرمز', loading: loading, onPressed: requestCode)
            else ...[
              if (devCode != null) _DevCode(code: devCode!),
              const FieldLabel('رمز التحقق'),
              TextField(
                controller: code,
                keyboardType: TextInputType.number,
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
                  onPressed: loading ? null : requestCode,
                  child: const Text('إعادة إرسال الرمز', style: TextStyle(fontWeight: FontWeight.bold)),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Shows the code while no SMS provider is connected (DEV_MODE on the server).
class _DevCode extends StatelessWidget {
  final String code;
  const _DevCode({required this.code});

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: AppColors.mint, borderRadius: BorderRadius.circular(12)),
      child: Text('وضع التجربة - الرمز: $code', textAlign: TextAlign.center, style: const TextStyle(fontWeight: FontWeight.bold)),
    );
  }
}

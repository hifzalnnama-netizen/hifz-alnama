import 'package:flutter/material.dart';

import '../../api.dart';
import '../../theme.dart';
import '../../widgets.dart';

class ForgotPasswordScreen extends StatefulWidget {
  const ForgotPasswordScreen({super.key});

  @override
  State<ForgotPasswordScreen> createState() => _ForgotPasswordScreenState();
}

class _ForgotPasswordScreenState extends State<ForgotPasswordScreen> {
  final identifier = TextEditingController();
  final code = TextEditingController();
  final newPassword = TextEditingController();
  final confirm = TextEditingController();
  final formKey = GlobalKey<FormState>();
  bool codeSent = false;
  String? devCode;
  bool loading = false;

  Future<void> sendCode() async {
    if (identifier.text.trim().isEmpty) {
      showMessage(context, 'أدخل البريد أو الجوال أو رقم الترخيص', error: true);
      return;
    }
    setState(() => loading = true);
    try {
      final res = await Api.instance.post('/auth/password/forgot', {'identifier': identifier.text.trim()});
      if (!mounted) return;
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

  Future<void> reset() async {
    if (!formKey.currentState!.validate()) return;
    setState(() => loading = true);
    try {
      await Api.instance.post('/auth/password/reset', {
        'identifier': identifier.text.trim(),
        'code': code.text.trim(),
        'new_password': newPassword.text,
      });
      if (!mounted) return;
      showMessage(context, 'تم تغيير كلمة المرور، سجّل الدخول الآن');
      Navigator.pop(context);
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
        child: Form(
          key: formKey,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(24, 28, 24, 24),
            children: [
              ScreenHeader(
                emoji: '🔑',
                title: 'استعادة كلمة المرور',
                subtitle: codeSent ? 'أدخل الرمز المرسل إليك ثم كلمة المرور الجديدة' : 'سنرسل لك رمزاً لتغيير كلمة المرور',
              ),
              const FieldLabel('البريد أو الجوال أو رقم الترخيص'),
              TextField(
                controller: identifier,
                inputFormatters: englishDigits,
                enabled: !codeSent,
                decoration: const InputDecoration(hintText: 'أدخل البريد أو الجوال أو رقم الترخيص'),
              ),
              const SizedBox(height: 16),
              if (!codeSent)
                LoadingButton(label: 'إرسال رمز الاستعادة', loading: loading, onPressed: sendCode)
              else ...[
                if (devCode != null) DevCodeBox(code: devCode!),
                const FieldLabel('رمز الاستعادة'),
                TextFormField(
                  controller: code,
                  keyboardType: TextInputType.number,
                  inputFormatters: englishDigits,
                  decoration: const InputDecoration(hintText: 'أدخل الرمز'),
                  validator: requiredField,
                ),
                const SizedBox(height: 12),
                const FieldLabel('كلمة المرور الجديدة'),
                PasswordField(controller: newPassword, label: 'أدخل كلمة المرور الجديدة', hintOnly: true),
                const SizedBox(height: 12),
                const FieldLabel('تأكيد كلمة المرور'),
                ConfirmPasswordField(controller: confirm, password: newPassword),
                const SizedBox(height: 18),
                LoadingButton(label: 'تغيير كلمة المرور', loading: loading, onPressed: reset),
                Center(
                  child: TextButton(
                    // the server never says whether the account exists, so let the user try another identifier
                    onPressed: loading ? null : () => setState(() => codeSent = false),
                    child: const Text('تغيير البيانات أو إعادة الإرسال', style: TextStyle(fontWeight: FontWeight.bold)),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

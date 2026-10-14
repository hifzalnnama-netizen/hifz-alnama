import 'package:flutter/material.dart';

import '../../api.dart';
import '../../theme.dart';
import '../../widgets.dart';
import '../home.dart';
import 'forgot_password_screen.dart';
import 'otp_screen.dart';
import 'pending_screen.dart';
import 'register_screens.dart';

/// One login screen for all roles, laid out like Figures 5.4, 5.5 and 5.6.
class LoginScreen extends StatefulWidget {
  final String userType;
  const LoginScreen({super.key, required this.userType});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final formKey = GlobalKey<FormState>();
  final identifier = TextEditingController();
  final password = TextEditingController();
  bool hidePassword = true;
  bool loading = false;

  String get type => widget.userType;

  String get title => switch (type) {
        'RESTAURANT' => 'تسجيل دخول المطاعم',
        'CHARITY' => 'تسجيل دخول الجمعيات الخيرية',
        'INDIVIDUAL' => 'تسجيل دخول الأفراد',
        _ => 'دخول مشرف النظام',
      };

  String get label => switch (type) {
        'RESTAURANT' => 'اسم المستخدم / بريد المنشأة',
        'CHARITY' => 'رقم ترخيص الجمعية',
        'INDIVIDUAL' => 'رقم الجوال',
        _ => 'البريد الإلكتروني',
      };

  String get hint => switch (type) {
        'RESTAURANT' => 'اسم المستخدم / بريد المنشأة',
        'CHARITY' => 'رقم ترخيص الجمعية',
        'INDIVIDUAL' => 'رقم الجوال أو البريد الإلكتروني',
        _ => 'البريد الإلكتروني',
      };

  String get picture => switch (type) {
        'RESTAURANT' => '🏪',
        'CHARITY' => '🤲',
        'INDIVIDUAL' => '🧑',
        _ => '🛡️',
      };

  bool get isPhone => RegExp(r'^\+?[0-9]{9,15}$').hasMatch(identifier.text.trim());

  Future<void> login() async {
    if (!formKey.currentState!.validate()) return;

    // FR-9: an individual who leaves the password empty signs in with an OTP code instead
    if (type == 'INDIVIDUAL' && password.text.isEmpty) {
      if (!isPhone) {
        showMessage(context, 'أدخل كلمة المرور، أو رقم الجوال للدخول برمز التحقق', error: true);
        return;
      }
      return sendOtp();
    }

    setState(() => loading = true);
    try {
      final res = await Api.instance.post('/auth/login', {
        'user_type': type,
        'identifier': identifier.text.trim(),
        'password': password.text,
      });
      await Api.instance.saveLogin(res);
      if (mounted) openHome(context, Api.instance.user!);
    } on ApiException catch (e) {
      if (!mounted) return;
      if (e.detail == 'ACCOUNT_PENDING') {
        Navigator.push(context, MaterialPageRoute(builder: (_) => const PendingScreen()));
      } else {
        showMessage(context, e, error: true);
      }
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  Future<void> sendOtp() async {
    setState(() => loading = true);
    try {
      final phone = identifier.text.trim();
      final res = await Api.instance.post('/auth/otp/request', {'phone': phone});
      if (!mounted) return;
      Navigator.push(context, MaterialPageRoute(builder: (_) => OtpScreen(phone: phone, devCode: res['dev_code'])));
    } catch (e) {
      if (mounted) showMessage(context, e, error: true);
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  void openRegister() {
    final page = type == 'INDIVIDUAL' ? const RegisterIndividualScreen() : RegisterScreen(role: type);
    Navigator.push(context, MaterialPageRoute(builder: (_) => page));
  }

  Future<void> socialLogin(String provider) async {
    // the app does not ship Google/Apple keys yet, see README "Optional: real Google services"
    try {
      await Api.instance.post('/auth/oauth/$provider', {'id_token': ''});
    } on ApiException catch (e) {
      if (mounted) showMessage(context, e, error: true);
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
              Center(
                child: EmojiAvatar(
                  picture,
                  size: 100,
                  background: const Color(0xFFDDEFE3),
                  child: type == 'RESTAURANT' ? const ShopPicture(size: 62) : null,
                ),
              ),
              const SizedBox(height: 14),
              Text(
                title,
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w700, color: AppColors.text),
              ),
              const SizedBox(height: 22),
              FieldLabel(label),
              TextFormField(
                controller: identifier,
                decoration: InputDecoration(hintText: hint),
                keyboardType: type == 'CHARITY' ? TextInputType.text : TextInputType.emailAddress,
                validator: requiredField,
              ),
              const SizedBox(height: 14),
              TextFormField(
                controller: password,
                obscureText: hidePassword,
                decoration: InputDecoration(
                  hintText: 'كلمة المرور',
                  suffixIcon: IconButton(
                    icon: Icon(hidePassword ? Icons.visibility_off_outlined : Icons.visibility_outlined, color: Colors.black45),
                    onPressed: () => setState(() => hidePassword = !hidePassword),
                  ),
                ),
                // individuals may leave it empty to get an OTP code
                validator: type == 'INDIVIDUAL' ? null : requiredField,
              ),
              if (type != 'ADMIN')
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: TextButton(
                    style: TextButton.styleFrom(foregroundColor: AppColors.text, padding: EdgeInsets.zero),
                    onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const ForgotPasswordScreen())),
                    child: const Text('نسيت كلمة المرور؟', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                  ),
                ),
              const SizedBox(height: 12),
              LoadingButton(label: 'تسجيل الدخول', loading: loading, onPressed: login),
              if (type == 'INDIVIDUAL') ...[
                const SizedBox(height: 20),
                const Row(children: [
                  Expanded(child: Divider()),
                  Padding(
                    padding: EdgeInsets.symmetric(horizontal: 10),
                    child: Text('أو سجل عبر', style: TextStyle(fontWeight: FontWeight.bold)),
                  ),
                  Expanded(child: Divider()),
                ]),
                const SizedBox(height: 14),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    _SocialButton(onTap: () => socialLogin('apple'), child: const Icon(Icons.apple, size: 32, color: Colors.black)),
                    const SizedBox(width: 18),
                    _SocialButton(
                      onTap: () => socialLogin('google'),
                      child: const Text('G', style: TextStyle(fontSize: 28, fontWeight: FontWeight.bold, color: Color(0xFF4285F4))),
                    ),
                  ],
                ),
              ],
              if (type != 'ADMIN') ...[
                const SizedBox(height: 26),
                BottomLink(
                  question: 'ليس لديك حساب؟',
                  link: switch (type) {
                    'RESTAURANT' => 'إنشاء حساب مطعم جديد',
                    'CHARITY' => 'تقديم طلب انضمام جمعية',
                    _ => 'إنشاء حساب فرد جديد',
                  },
                  onTap: openRegister,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _SocialButton extends StatelessWidget {
  final Widget child;
  final VoidCallback onTap;
  const _SocialButton({required this.child, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        width: 56,
        height: 56,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(12),
          boxShadow: const [BoxShadow(color: Color(0x1F000000), blurRadius: 6, offset: Offset(0, 2))],
        ),
        child: child,
      ),
    );
  }
}

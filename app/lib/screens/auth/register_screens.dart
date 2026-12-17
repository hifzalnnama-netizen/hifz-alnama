import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';

import '../../api.dart';
import '../../location.dart';
import '../../theme.dart';
import '../../widgets.dart';
import 'otp_screen.dart';
import 'pending_screen.dart';

/// "Create Account" for restaurants and charities, laid out like the Register Page in
/// the presentation's sample screens.
/// The extra fields under "Register as" are required by FR-1 (CR number) and FR-5 (license).
class RegisterScreen extends StatefulWidget {
  final String role; // RESTAURANT or CHARITY
  const RegisterScreen({super.key, this.role = 'RESTAURANT'});

  @override
  State<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends State<RegisterScreen> {
  final formKey = GlobalKey<FormState>();
  final name = TextEditingController();
  final email = TextEditingController();
  final password = TextEditingController();
  final confirm = TextEditingController();
  final commercialRegister = TextEditingController();
  final license = TextEditingController();
  final authorizedPerson = TextEditingController();
  final phone = TextEditingController();
  late String role = widget.role;
  LatLng? location;
  double radius = 25;
  bool loading = false;

  bool get isRestaurant => role == 'RESTAURANT';

  Future<void> submit() async {
    if (!formKey.currentState!.validate()) return;
    if (location == null) {
      showMessage(context, 'حدد الموقع على الخريطة', error: true);
      return;
    }
    setState(() => loading = true);
    try {
      if (isRestaurant) {
        final res = await Api.instance.post('/auth/register/restaurant', {
          'name': name.text.trim(),
          'email': email.text.trim(),
          'password': password.text,
          'commercial_register': commercialRegister.text.trim(),
          if (phone.text.trim().isNotEmpty) 'phone': phone.text.trim(),
          'lat': location!.latitude,
          'lng': location!.longitude,
        });
        // FR-1: the corporate email is confirmed with a code before the admin reviews the account
        if (!mounted) return;
        Navigator.pushReplacement(
          context,
          MaterialPageRoute(builder: (_) => OtpScreen(email: email.text.trim(), devCode: res['dev_code'])),
        );
      } else {
        await Api.instance.post('/auth/register/charity', {
          'name': name.text.trim(),
          if (email.text.trim().isNotEmpty) 'email': email.text.trim(),
          'password': password.text,
          'license_number': license.text.trim(),
          'authorized_person': authorizedPerson.text.trim(),
          'phone': phone.text.trim(),
          'lat': location!.latitude,
          'lng': location!.longitude,
          'coverage_radius_km': radius,
        });
        if (!mounted) return;
        Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => const PendingScreen()));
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
        child: Form(
          key: formKey,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(22, 24, 22, 24),
            children: [
              const Text(
                'إنشاء حساب',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700, color: AppColors.text),
              ),
              const SizedBox(height: 16),
              const FieldLabel('الاسم الكامل'),
              TextFormField(controller: name, decoration: const InputDecoration(hintText: 'أدخل الاسم'), validator: requiredField),
              const SizedBox(height: 12),
              FieldLabel(isRestaurant ? 'البريد الإلكتروني' : 'البريد الإلكتروني (اختياري)'),
              TextFormField(
                controller: email,
                keyboardType: TextInputType.emailAddress,
                decoration: const InputDecoration(hintText: 'أدخل البريد الإلكتروني'),
                validator: (v) {
                  if (!isRestaurant) return optionalEmail(v);
                  return (v == null || !looksLikeEmail(v)) ? 'البريد الإلكتروني غير صحيح' : null;
                },
              ),
              const SizedBox(height: 12),
              const FieldLabel('كلمة المرور'),
              PasswordField(controller: password, label: 'أدخل كلمة المرور', hintOnly: true),
              const SizedBox(height: 12),
              const FieldLabel('تأكيد كلمة المرور'),
              ConfirmPasswordField(controller: confirm, password: password),
              const SizedBox(height: 14),
              const FieldLabel('التسجيل كـ:'),
              RadioGroup<String>(
                groupValue: role,
                onChanged: (v) => setState(() => role = v!),
                child: const Row(
                  children: [
                    Expanded(child: RadioListTile(value: 'RESTAURANT', title: Text('مطعم'), contentPadding: EdgeInsets.zero)),
                    Expanded(child: RadioListTile(value: 'CHARITY', title: Text('جمعية خيرية'), contentPadding: EdgeInsets.zero)),
                  ],
                ),
              ),
              if (isRestaurant) ...[
                const FieldLabel('رقم السجل التجاري'),
                TextFormField(
                  controller: commercialRegister,
                  keyboardType: TextInputType.number,
                  inputFormatters: englishDigits,
                  decoration: const InputDecoration(hintText: '10 أرقام'),
                  validator: (v) => RegExp(r'^[0-9]{10}$').hasMatch(v?.trim() ?? '') ? null : 'السجل التجاري 10 أرقام',
                ),
                const SizedBox(height: 12),
                const FieldLabel('رقم الجوال (اختياري)'),
                TextFormField(
                  controller: phone,
                  keyboardType: TextInputType.phone,
                  inputFormatters: englishDigits,
                  decoration: const InputDecoration(hintText: '05xxxxxxxx'),
                  validator: (v) => (v == null || v.trim().isEmpty) ? null : phoneField(v),
                ),
              ] else ...[
                const FieldLabel('رقم ترخيص الجمعية'),
                TextFormField(controller: license, inputFormatters: englishDigits, decoration: const InputDecoration(hintText: 'أدخل رقم الترخيص'), validator: requiredField),
                const SizedBox(height: 12),
                const FieldLabel('اسم المفوّض'),
                TextFormField(controller: authorizedPerson, decoration: const InputDecoration(hintText: 'أدخل اسم المفوّض'), validator: requiredField),
                const SizedBox(height: 12),
                const FieldLabel('رقم الجوال'),
                TextFormField(
                  controller: phone,
                  keyboardType: TextInputType.phone,
                  inputFormatters: englishDigits,
                  decoration: const InputDecoration(hintText: '05xxxxxxxx'),
                  validator: phoneField,
                ),
              ],
              const SizedBox(height: 12),
              // the restaurant's location is offered as the pick-up point of every meal it adds
              FieldLabel(isRestaurant ? 'موقع المطعم' : 'مقر الجمعية'),
              LocationPicker(onChanged: (p) => location = p),
              if (!isRestaurant) ...[
                Text('نطاق التغطية: ${radius.round()} كم'),
                Slider(value: radius, min: 5, max: 100, divisions: 19, onChanged: (v) => setState(() => radius = v)),
              ],
              const SizedBox(height: 10),
              LoadingButton(label: 'تسجيل', loading: loading, onPressed: submit),
              const SizedBox(height: 16),
              _LoginLink(onTap: () => Navigator.pop(context)),
            ],
          ),
        ),
      ),
    );
  }
}

/// Individuals sign up with a phone number. The password is optional because OTP is the main login (FR-9).
class RegisterIndividualScreen extends StatefulWidget {
  const RegisterIndividualScreen({super.key});

  @override
  State<RegisterIndividualScreen> createState() => _RegisterIndividualScreenState();
}

class _RegisterIndividualScreenState extends State<RegisterIndividualScreen> {
  final formKey = GlobalKey<FormState>();
  final name = TextEditingController();
  final phone = TextEditingController();
  final email = TextEditingController();
  final password = TextEditingController();
  final confirm = TextEditingController();
  bool loading = false;

  Future<void> submit() async {
    if (!formKey.currentState!.validate()) return;
    setState(() => loading = true);
    try {
      final res = await Api.instance.post('/auth/register/individual', {
        'name': name.text.trim(),
        'phone': phone.text.trim(),
        if (email.text.trim().isNotEmpty) 'email': email.text.trim(),
        if (password.text.isNotEmpty) 'password': password.text,
      });
      if (!mounted) return;
      Navigator.pushReplacement(
        context,
        MaterialPageRoute(builder: (_) => OtpScreen(phone: phone.text.trim(), devCode: res['dev_code'])),
      );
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
            padding: const EdgeInsets.fromLTRB(22, 24, 22, 24),
            children: [
              const Text(
                'إنشاء حساب فرد جديد',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700, color: AppColors.text),
              ),
              const SizedBox(height: 16),
              const FieldLabel('الاسم الكامل'),
              TextFormField(controller: name, decoration: const InputDecoration(hintText: 'أدخل الاسم'), validator: requiredField),
              const SizedBox(height: 12),
              const FieldLabel('رقم الجوال'),
              TextFormField(
                controller: phone,
                keyboardType: TextInputType.phone,
                inputFormatters: englishDigits,
                decoration: const InputDecoration(hintText: '05xxxxxxxx'),
                validator: phoneField,
              ),
              const SizedBox(height: 12),
              const FieldLabel('البريد الإلكتروني (اختياري)'),
              TextFormField(
                controller: email,
                keyboardType: TextInputType.emailAddress,
                decoration: const InputDecoration(hintText: 'أدخل البريد الإلكتروني'),
                validator: optionalEmail,
              ),
              const SizedBox(height: 12),
              const FieldLabel('كلمة المرور (اختياري)'),
              PasswordField(controller: password, label: 'أدخل كلمة المرور', required: false, hintOnly: true),
              const SizedBox(height: 12),
              const FieldLabel('تأكيد كلمة المرور'),
              ConfirmPasswordField(controller: confirm, password: password),
              const SizedBox(height: 20),
              LoadingButton(label: 'تسجيل', loading: loading, onPressed: submit),
              const SizedBox(height: 16),
              _LoginLink(onTap: () => Navigator.pop(context)),
            ],
          ),
        ),
      ),
    );
  }
}

class _LoginLink extends StatelessWidget {
  final VoidCallback onTap;
  const _LoginLink({required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Wrap(
      alignment: WrapAlignment.center,
      children: [
        const Text('لديك حساب بالفعل؟ '),
        GestureDetector(
          onTap: onTap,
          child: const Text('تسجيل الدخول', style: TextStyle(color: AppColors.olive, fontWeight: FontWeight.bold)),
        ),
      ],
    );
  }
}

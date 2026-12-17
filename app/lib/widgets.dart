import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'api.dart';
import 'theme.dart';

/// The logo mark from the presentation (olive leaves, olives and the orange shape).
/// It is a small PNG (65x64) with its own mint background, so keep it near that size.
class AppLogo extends StatelessWidget {
  final double size;
  const AppLogo({super.key, this.size = 64});

  @override
  Widget build(BuildContext context) {
    return Image.asset(
      'assets/brand/logo_mark.png',
      height: size,
      fit: BoxFit.contain,
      filterQuality: FilterQuality.high,
      semanticLabel: 'حفظ النعمة',
    );
  }
}

/// Role picture from the presentation: chef, charity hands, person (52x55 PNGs).
class RoleIcon extends StatelessWidget {
  final String assetPath;
  final double size;
  const RoleIcon(this.assetPath, {super.key, this.size = 48});

  @override
  Widget build(BuildContext context) {
    return Image.asset(assetPath, width: size, height: size, fit: BoxFit.contain, filterQuality: FilterQuality.high);
  }
}

// the three role pictures, used on the start screen, the login screens and the profile
const roleIcons = {
  'RESTAURANT': 'assets/icons/role_restaurant.png',
  'CHARITY': 'assets/icons/role_charity.png',
  'INDIVIDUAL': 'assets/icons/role_individual.png',
};

/// Role picture in a circle for the login and profile headers. The admin has no picture in the kit.
class RoleAvatar extends StatelessWidget {
  final String? userType;
  final double size;
  const RoleAvatar(this.userType, {super.key, this.size = 72});

  @override
  Widget build(BuildContext context) {
    final path = roleIcons[userType];
    if (path == null) return EmojiAvatar('🛡️', size: size, background: AppColors.mint);
    // the PNG is only 52 px wide, so it is not blown up past ~1.4x
    return ClipOval(child: RoleIcon(path, size: size));
  }
}

/// Top bar of the login screens: "Hifz Al-Na'ma" with the small logo (Figures 5.4 - 5.6).
class BrandBar extends StatelessWidget implements PreferredSizeWidget {
  const BrandBar({super.key});

  @override
  Size get preferredSize => const Size.fromHeight(56);

  @override
  Widget build(BuildContext context) {
    return AppBar(
      backgroundColor: AppColors.mint,
      title: const Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          AppLogo(size: 24),
          SizedBox(width: 6),
          Text("Hifz Al-Na'ma", style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600, color: AppColors.text)),
        ],
      ),
    );
  }
}

/// Light rounded sheet that sits on the mint background, like the mock-ups.
class Sheet extends StatelessWidget {
  final Widget child;
  const Sheet({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      decoration: const BoxDecoration(
        color: AppColors.offWhite,
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      child: child,
    );
  }
}

/// Small bold label above a field.
class FieldLabel extends StatelessWidget {
  final String text;
  const FieldLabel(this.text, {super.key});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6, top: 4),
      child: Text(text, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14, color: AppColors.text)),
    );
  }
}

/// Round picture with an emoji illustration (shop, charity hands, person).
class EmojiAvatar extends StatelessWidget {
  final String emoji;
  final double size;
  final Color background;
  const EmojiAvatar(this.emoji, {super.key, this.size = 56, this.background = AppColors.offWhite});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: background,
        shape: BoxShape.circle,
        border: Border.all(color: Colors.white, width: 2),
      ),
      child: Text(emoji, style: TextStyle(fontSize: size * 0.55)),
    );
  }
}

/// Round picture + bold title at the top of the auth screens.
class ScreenHeader extends StatelessWidget {
  final String emoji;
  final String title;
  final String? subtitle;
  const ScreenHeader({super.key, required this.emoji, required this.title, this.subtitle});

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        EmojiAvatar(emoji, size: 96, background: AppColors.mint),
        const SizedBox(height: 14),
        Text(
          title,
          textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 23, fontWeight: FontWeight.w700, color: AppColors.text),
        ),
        if (subtitle != null) ...[
          const SizedBox(height: 8),
          Text(subtitle!, textAlign: TextAlign.center, style: const TextStyle(color: Colors.black54, height: 1.5)),
        ],
        const SizedBox(height: 20),
      ],
    );
  }
}

/// Small dark green button used inside cards ("عرض التفاصيل" in the presentation's sample screens).
class CardButton extends StatelessWidget {
  final String label;
  final VoidCallback? onPressed;
  final bool outlined;
  const CardButton({super.key, required this.label, this.onPressed, this.outlined = false});

  @override
  Widget build(BuildContext context) {
    final shape = RoundedRectangleBorder(borderRadius: BorderRadius.circular(8));
    if (outlined) {
      return OutlinedButton(
        style: OutlinedButton.styleFrom(
          foregroundColor: AppColors.darkGreen,
          side: const BorderSide(color: AppColors.darkGreen),
          shape: shape,
          visualDensity: VisualDensity.compact,
        ),
        onPressed: onPressed,
        child: Text(label),
      );
    }
    return FilledButton(
      style: FilledButton.styleFrom(backgroundColor: AppColors.darkGreen, shape: shape, visualDensity: VisualDensity.compact),
      onPressed: onPressed,
      child: Text(label),
    );
  }
}

/// "ليس لديك حساب؟ [إنشاء حساب ...]" line at the bottom of the login screens.
class BottomLink extends StatelessWidget {
  final String question;
  final String link;
  final VoidCallback onTap;
  const BottomLink({super.key, required this.question, required this.link, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Wrap(
      alignment: WrapAlignment.center,
      children: [
        Text('$question ', style: const TextStyle(fontWeight: FontWeight.bold)),
        GestureDetector(
          onTap: onTap,
          child: Text('[$link]', style: const TextStyle(color: AppColors.olive, fontWeight: FontWeight.bold)),
        ),
      ],
    );
  }
}

// message is a String or an exception (its toString is the Arabic text)
void showMessage(BuildContext context, Object message, {bool error = false}) {
  ScaffoldMessenger.of(context).showSnackBar(SnackBar(
    content: Text(message.toString()),
    backgroundColor: error ? Colors.red.shade700 : AppColors.darkGreen,
  ));
}

class LoadingButton extends StatelessWidget {
  final String label;
  final bool loading;
  final VoidCallback? onPressed;
  const LoadingButton({super.key, required this.label, required this.loading, this.onPressed});

  @override
  Widget build(BuildContext context) {
    return ElevatedButton(
      onPressed: loading ? null : onPressed,
      child: loading
          ? const SizedBox(width: 24, height: 24, child: CircularProgressIndicator.adaptive(backgroundColor: Colors.white))
          : Text(label),
    );
  }
}

class PasswordField extends StatefulWidget {
  final TextEditingController controller;
  final String label;
  final bool required;
  final bool hintOnly; // label inside the box, for forms that put the label above
  const PasswordField({super.key, required this.controller, this.label = 'كلمة المرور', this.required = true, this.hintOnly = false});

  @override
  State<PasswordField> createState() => _PasswordFieldState();
}

class _PasswordFieldState extends State<PasswordField> {
  bool hidden = true;

  @override
  Widget build(BuildContext context) {
    return TextFormField(
      controller: widget.controller,
      obscureText: hidden,
      decoration: InputDecoration(
        labelText: widget.hintOnly ? null : widget.label,
        hintText: widget.hintOnly ? widget.label : null,
        suffixIcon: IconButton(
          icon: Icon(hidden ? Icons.visibility_off : Icons.visibility),
          onPressed: () => setState(() => hidden = !hidden),
        ),
      ),
      validator: (v) {
        if (!widget.required && (v == null || v.isEmpty)) return null;
        if (v == null || v.length < 8) return 'كلمة المرور 8 أحرف على الأقل';
        return null;
      },
    );
  }
}

/// "تأكيد كلمة المرور": must equal the text in [password].
class ConfirmPasswordField extends StatelessWidget {
  final TextEditingController controller;
  final TextEditingController password;
  const ConfirmPasswordField({super.key, required this.controller, required this.password});

  @override
  Widget build(BuildContext context) {
    return TextFormField(
      controller: controller,
      obscureText: true,
      decoration: const InputDecoration(hintText: 'أعد إدخال كلمة المرور'),
      validator: (v) => (v ?? '') != password.text ? 'كلمتا المرور غير متطابقتين' : null,
    );
  }
}

/// Shows the code while no SMS provider is connected (DEV_MODE on the server).
class DevCodeBox extends StatelessWidget {
  final String code;
  const DevCodeBox({super.key, required this.code});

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

/// Orange stars, e.g. 3 of 5. [value] may be a fraction like 3.5.
class Stars extends StatelessWidget {
  final num value;
  const Stars(this.value, {super.key});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 1; i <= 5; i++)
          Icon(i <= value.round() ? Icons.star : Icons.star_border, size: 16, color: AppColors.orange),
      ],
    );
  }
}

// same rules as the server (min 2 characters), so the user sees the problem before sending
String? requiredField(String? v) {
  if (v == null || v.trim().isEmpty) return 'هذا الحقل مطلوب';
  if (v.trim().length < 2) return 'حرفان على الأقل';
  return null;
}

bool looksLikeEmail(String v) => RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(v.trim());

/// Arabic keyboards type ٠-٩ (or ۰-۹); the server only understands 0-9.
String toEnglishDigits(String text) {
  const arabic = '٠١٢٣٤٥٦٧٨٩';
  const persian = '۰۱۲۳۴۵۶۷۸۹';
  for (var i = 0; i < 10; i++) {
    text = text.replaceAll(arabic[i], '$i').replaceAll(persian[i], '$i');
  }
  return text.replaceAll('٫', '.'); // Arabic decimal point
}

/// Put on every field that takes a number: the digits change to 0-9 while typing.
final englishDigits = [
  TextInputFormatter.withFunction((_, value) => value.copyWith(text: toEnglishDigits(value.text))),
];

String? phoneField(String? v) {
  // optional + then 9 to 15 digits, e.g. 0501234567 or +966501234567
  if (v == null || !RegExp(r'^\+?[0-9]{9,15}$').hasMatch(v.trim())) return 'رقم الجوال غير صحيح';
  return null;
}

String? optionalEmail(String? v) {
  if (v == null || v.trim().isEmpty) return null;
  return looksLikeEmail(v) ? null : 'البريد الإلكتروني غير صحيح';
}

class StatusChip extends StatelessWidget {
  final String text;
  final String status;
  const StatusChip({super.key, required this.text, required this.status});

  @override
  Widget build(BuildContext context) {
    final color = switch (status) {
      'AVAILABLE' || 'PENDING' => AppColors.olive,
      'RESERVED' || 'EN_ROUTE' => AppColors.orange,
      'DELIVERED' => AppColors.darkGreen,
      _ => Colors.grey,
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(color: color.withValues(alpha: 0.15), borderRadius: BorderRadius.circular(20)),
      child: Text(text, style: TextStyle(color: color, fontWeight: FontWeight.bold, fontSize: 12)),
    );
  }
}

class MealImage extends StatelessWidget {
  final String? path;
  final double size;
  const MealImage({super.key, this.path, this.size = 64});

  @override
  Widget build(BuildContext context) {
    final placeholder = Container(
      width: size,
      height: size,
      color: AppColors.mint,
      child: const Icon(Icons.restaurant, color: AppColors.olive),
    );
    return ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: path == null
          ? placeholder
          : Image.network(
              Api.instance.fileUrl(path!),
              width: size,
              height: size,
              fit: BoxFit.cover,
              errorBuilder: (_, _, _) => placeholder,
            ),
    );
  }
}

class EmptyState extends StatelessWidget {
  final IconData icon;
  final String text;
  const EmptyState({super.key, required this.icon, required this.text});

  @override
  Widget build(BuildContext context) {
    // ListView so pull-to-refresh still works when the list is empty
    return ListView(
      children: [
        const SizedBox(height: 120),
        Icon(icon, size: 64, color: AppColors.lightGreen),
        const SizedBox(height: 12),
        Text(text, textAlign: TextAlign.center, style: const TextStyle(fontSize: 16, color: Colors.black54)),
      ],
    );
  }
}

/// Shown instead of an endless spinner when the first load fails.
class RetryMessage extends StatelessWidget {
  final VoidCallback onRetry;
  const RetryMessage({super.key, required this.onRetry});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.cloud_off, size: 48, color: AppColors.lightGreen),
          const SizedBox(height: 8),
          const Text('تعذّر الاتصال بالخادم'),
          TextButton(onPressed: onRetry, child: const Text('إعادة المحاولة')),
        ],
      ),
    );
  }
}

String _two(int n) => n.toString().padLeft(2, '0');

/// 12/05/2026
String formatDay(DateTime t) => '${_two(t.day)}/${_two(t.month)}/${t.year}';

/// 12/05/2026  14:30
String formatDateTime(DateTime t) => '${_two(t.day)}/${_two(t.month)}/${t.year}  ${_two(t.hour)}:${_two(t.minute)}';

/// 12/05/2026, from the ISO text the server sends
String formatDate(String? iso) => iso == null ? '' : formatDay(DateTime.parse(iso).toLocal());

/// 12/05/2026  14:30, from the ISO text the server sends
String formatTime(String? iso) => iso == null ? '' : formatDateTime(DateTime.parse(iso).toLocal());

String timeLeft(String? iso) {
  if (iso == null) return '';
  final left = DateTime.parse(iso).difference(DateTime.now());
  if (left.isNegative) return 'انتهت';
  if (left.inHours >= 1) return 'تنتهي بعد ${left.inHours} ساعة';
  return 'تنتهي بعد ${left.inMinutes} دقيقة';
}

/// iPhone style alert with a green tick. [actions] are extra buttons shown before "حسناً".
Future<void> showSuccessDialog(
  BuildContext context, {
  required String title,
  required String message,
  Map<String, VoidCallback> actions = const {},
}) {
  return showCupertinoDialog(
    context: context,
    builder: (dialogContext) => CupertinoAlertDialog(
      title: Column(
        children: [
          const Icon(CupertinoIcons.check_mark_circled_solid, color: AppColors.olive, size: 44),
          const SizedBox(height: 8),
          Text(title, style: const TextStyle(fontFamily: 'PlexArabic')),
        ],
      ),
      content: Text(message, style: const TextStyle(fontFamily: 'PlexArabic')),
      actions: [
        for (final entry in actions.entries)
          CupertinoDialogAction(
            onPressed: () {
              Navigator.pop(dialogContext);
              entry.value();
            },
            child: Text(entry.key, style: const TextStyle(fontFamily: 'PlexArabic', color: AppColors.olive)),
          ),
        CupertinoDialogAction(
          isDefaultAction: true,
          onPressed: () => Navigator.pop(dialogContext),
          child: const Text('حسناً', style: TextStyle(fontFamily: 'PlexArabic', color: AppColors.olive)),
        ),
      ],
    ),
  );
}

/// iPhone style wheel picker in a bottom sheet. Returns null if the user cancels.
Future<DateTime?> pickDateIOS(
  BuildContext context, {
  required DateTime initial,
  DateTime? min,
  DateTime? max,
  bool withTime = false,
}) {
  var picked = initial;
  return showCupertinoModalPopup<DateTime>(
    context: context,
    builder: (sheetContext) => Container(
      height: 300,
      color: Colors.white,
      child: SafeArea(
        top: false,
        child: Column(
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                CupertinoButton(
                  onPressed: () => Navigator.pop(sheetContext),
                  child: const Text('إلغاء', style: TextStyle(fontFamily: 'PlexArabic', color: AppColors.secondary)),
                ),
                CupertinoButton(
                  onPressed: () => Navigator.pop(sheetContext, picked),
                  child: const Text('تم', style: TextStyle(fontFamily: 'PlexArabic', fontWeight: FontWeight.w700, color: AppColors.olive)),
                ),
              ],
            ),
            const Divider(),
            Expanded(
              child: CupertinoDatePicker(
                mode: withTime ? CupertinoDatePickerMode.dateAndTime : CupertinoDatePickerMode.date,
                initialDateTime: initial,
                minimumDate: min,
                maximumDate: max,
                use24hFormat: true,
                onDateTimeChanged: (value) => picked = value,
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

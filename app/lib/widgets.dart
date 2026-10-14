import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import 'api.dart';
import 'theme.dart';

/// Olive branch + orange heart, drawn in code so it stays sharp at any size.
class AppLogo extends StatelessWidget {
  final double size;
  const AppLogo({super.key, this.size = 72});

  @override
  Widget build(BuildContext context) {
    return SizedBox(width: size * 1.2, height: size, child: CustomPaint(painter: _LogoPainter()));
  }
}

class _LogoPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size s) {
    final w = s.width, h = s.height;

    final heart = Path()
      ..moveTo(w * 0.66, h * 0.97)
      ..cubicTo(w * 0.28, h * 0.72, w * 0.34, h * 0.36, w * 0.52, h * 0.36)
      ..cubicTo(w * 0.60, h * 0.36, w * 0.65, h * 0.42, w * 0.66, h * 0.48)
      ..cubicTo(w * 0.67, h * 0.42, w * 0.72, h * 0.36, w * 0.81, h * 0.36)
      ..cubicTo(w * 0.99, h * 0.36, w * 1.03, h * 0.72, w * 0.66, h * 0.97)
      ..close();
    canvas.drawPath(heart, Paint()..color = AppColors.orange);

    final stem = Path()
      ..moveTo(w * 0.12, h * 0.66)
      ..quadraticBezierTo(w * 0.36, h * 0.34, w * 0.80, h * 0.10);
    canvas.drawPath(
      stem,
      Paint()
        ..color = const Color(0xFF5A6B2C)
        ..style = PaintingStyle.stroke
        ..strokeWidth = h * 0.035
        ..strokeCap = StrokeCap.round,
    );

    void leaf(double x, double y, double angle, double length) {
      canvas.save();
      canvas.translate(w * x, h * y);
      canvas.rotate(angle);
      final p = Path()
        ..moveTo(0, 0)
        ..quadraticBezierTo(length * 0.5, -length * 0.34, length, 0)
        ..quadraticBezierTo(length * 0.5, length * 0.34, 0, 0)
        ..close();
      canvas.drawPath(p, Paint()..color = AppColors.olive);
      canvas.restore();
    }

    leaf(0.28, 0.46, -2.0, h * 0.34);
    leaf(0.42, 0.36, -1.2, h * 0.38);
    leaf(0.56, 0.27, -0.6, h * 0.38);
    leaf(0.52, 0.30, 0.25, h * 0.30);
    leaf(0.70, 0.17, -0.2, h * 0.30);

    final olive = Paint()..color = const Color(0xFF3F5A2B);
    canvas.drawOval(Rect.fromCenter(center: Offset(w * 0.20, h * 0.70), width: h * 0.19, height: h * 0.25), olive);
    canvas.drawOval(Rect.fromCenter(center: Offset(w * 0.36, h * 0.74), width: h * 0.19, height: h * 0.25), olive);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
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

/// Round picture with an emoji illustration (chef, charity hands, person).
/// Pass [child] instead of an emoji to show a drawing, like [ShopPicture].
class EmojiAvatar extends StatelessWidget {
  final String emoji;
  final double size;
  final Color background;
  final Widget? child;
  const EmojiAvatar(this.emoji, {super.key, this.size = 56, this.background = const Color(0xFFFFF4E3), this.child});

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
      child: child ?? Text(emoji, style: TextStyle(fontSize: size * 0.55)),
    );
  }
}

/// Little shop with a striped awning, like the restaurant login mock-up (Figure 5.4).
class ShopPicture extends StatelessWidget {
  final double size;
  const ShopPicture({super.key, this.size = 56});

  @override
  Widget build(BuildContext context) => SizedBox(width: size, height: size, child: CustomPaint(painter: _ShopPainter()));
}

class _ShopPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size s) {
    final w = s.width, h = s.height;
    final outline = Paint()
      ..color = const Color(0xFF4A3B2A)
      ..style = PaintingStyle.stroke
      ..strokeWidth = w * 0.03;

    // building
    final body = Rect.fromLTWH(w * 0.12, h * 0.38, w * 0.76, h * 0.52);
    canvas.drawRect(body, Paint()..color = const Color(0xFFF6E7CC));
    canvas.drawRect(body, outline);

    // awning: red and white stripes with a scalloped edge
    const stripes = 6;
    final stripeW = w * 0.84 / stripes;
    for (var i = 0; i < stripes; i++) {
      final left = w * 0.08 + i * stripeW;
      final color = i.isEven ? const Color(0xFFE2554A) : Colors.white;
      canvas.drawRect(Rect.fromLTWH(left, h * 0.18, stripeW, h * 0.2), Paint()..color = color);
      canvas.drawCircle(Offset(left + stripeW / 2, h * 0.38), stripeW / 2, Paint()..color = color);
    }
    canvas.drawRect(Rect.fromLTWH(w * 0.08, h * 0.18, w * 0.84, h * 0.2), outline);

    // window and door
    final glass = Paint()..color = const Color(0xFF7FC4E8);
    final window = Rect.fromLTWH(w * 0.52, h * 0.52, w * 0.28, h * 0.2);
    final door = Rect.fromLTWH(w * 0.2, h * 0.52, w * 0.22, h * 0.38);
    canvas.drawRect(window, glass);
    canvas.drawRect(window, outline);
    canvas.drawRect(door, glass);
    canvas.drawRect(door, outline);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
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
        EmojiAvatar(emoji, size: 96, background: const Color(0xFFDDEFE3)),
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

/// Small dark green button used inside cards ("عرض التفاصيل" in the sample screens).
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

String? requiredField(String? v) => (v == null || v.trim().isEmpty) ? 'هذا الحقل مطلوب' : null;

String? phoneField(String? v) {
  if (v == null || !RegExp(r'^\+?[0-9]{9,15}$').hasMatch(v.trim())) return 'رقم الجوال غير صحيح';
  return null;
}

String? optionalEmail(String? v) {
  if (v == null || v.trim().isEmpty) return null;
  return v.contains('@') ? null : 'البريد الإلكتروني غير صحيح';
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

String _two(int n) => n.toString().padLeft(2, '0');

/// 12/05/2026  14:30
String formatDateTime(DateTime t) => '${_two(t.day)}/${_two(t.month)}/${t.year}  ${_two(t.hour)}:${_two(t.minute)}';

/// 12/05/2026
String formatDate(String? iso) {
  if (iso == null) return '';
  final t = DateTime.parse(iso).toLocal();
  return '${_two(t.day)}/${_two(t.month)}/${t.year}';
}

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

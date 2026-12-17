import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/intl.dart';

import 'api.dart';
import 'screens/splash_screen.dart';
import 'theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Arabic month names, but 0-9 instead of Arabic digits in the date picker
  DateFormat.useNativeDigitsByDefaultFor('ar', false);
  await Api.instance.load();
  runApp(const HifzApp());
}

class HifzApp extends StatelessWidget {
  const HifzApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'حفظ النعمة',
      debugShowCheckedModeBanner: false,
      navigatorKey: Api.instance.navigatorKey,
      theme: buildTheme(),
      // the whole UI is Arabic, right to left
      locale: const Locale('ar'),
      supportedLocales: const [Locale('ar'), Locale('en')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      home: const SplashScreen(),
    );
  }
}

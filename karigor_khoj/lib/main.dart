import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:provider/provider.dart';
import 'app_router.dart';
import 'services/auth_provider.dart';
import 'services/language_provider.dart';
import 'theme/app_theme.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const KarigorKhojApp());
}

class KarigorKhojApp extends StatelessWidget {
  const KarigorKhojApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => LanguageProvider()),
        ChangeNotifierProxyProvider<LanguageProvider, AuthProvider>(
          create: (_) => AuthProvider(),
          update: (_, lang, auth) {
            auth ??= AuthProvider();
            auth.attachLanguageProvider(lang);
            return auth;
          },
        ),
      ],
      child: Consumer2<LanguageProvider, AuthProvider>(
        builder: (context, lang, auth, _) {
          return MaterialApp(
            title: lang.t('app_name'),
            locale: lang.currentLocale,
            supportedLocales: const [Locale('en'), Locale('bn')],
            localizationsDelegates: const [
              GlobalMaterialLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
              GlobalCupertinoLocalizations.delegate,
            ],
            debugShowCheckedModeBanner: false,
            theme: AppTheme.themeForRole(auth.currentUser?.role),
            onGenerateRoute: AppRouter.generateRoute,
            initialRoute: '/splash',
          );
        },
      ),
    );
  }
}

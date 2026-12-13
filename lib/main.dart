import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'core/config.dart';
import 'core/theme.dart';
import 'screens/admin/admin_shell.dart';
import 'screens/auth/login_screen.dart';
import 'screens/employee/employee_shell.dart';
import 'services/notification_router.dart';
import 'services/push_service.dart';
import 'state/auth_provider.dart';

Future<void> main() async {
  // Needed before using plugins (Firebase, secure storage) in main().
  WidgetsFlutterBinding.ensureInitialized();

  // Firebase reads its settings from android/app/google-services.json.
  await Firebase.initializeApp();
  FirebaseMessaging.onBackgroundMessage(firebaseBackgroundHandler);

  runApp(
    ChangeNotifierProvider(
      create: (_) => AuthProvider()..restore(),
      child: const KreedumCrmApp(),
    ),
  );
}

class KreedumCrmApp extends StatelessWidget {
  const KreedumCrmApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: AppConfig.appName,
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      scaffoldMessengerKey: messengerKey,
      navigatorKey: navigatorKey,
      home: const _Root(),
    );
  }
}

/// Picks the first screen: loading, login, admin app or employee app.
/// It rebuilds automatically on login/logout because it watches AuthProvider.
class _Root extends StatelessWidget {
  const _Root();

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    return switch (auth.status) {
      AuthStatus.checking => const Scaffold(body: Center(child: CircularProgressIndicator())),
      AuthStatus.loggedOut => const LoginScreen(),
      AuthStatus.loggedIn => auth.user!.isAdmin ? const AdminShell() : const EmployeeShell(),
    };
  }
}

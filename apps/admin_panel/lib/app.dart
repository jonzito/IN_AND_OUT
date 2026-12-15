import 'package:material_ui/material_ui.dart';

import 'modules/admin_services.dart';
import 'modules/auth/admin_auth.dart';
import 'modules/auth/login_page.dart';
import 'modules/home_page.dart';

/// Panel web del administrador. Se publica en Firebase Hosting.
class AdminPanelApp extends StatelessWidget {
  const AdminPanelApp({super.key, required this.services});

  final AdminServices services;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'in and out · Panel',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(colorSchemeSeed: const Color(0xFF0B6E4F)),
      home: StreamBuilder<AdminAuthState>(
        stream: services.auth.watch(),
        builder: (context, snap) => switch (snap.data) {
          null => const Scaffold(
            body: Center(child: CircularProgressIndicator()),
          ),
          AdminSignedIn(:final user) => AdminHomePage(
            key: ValueKey(user.id),
            services: services,
            admin: user,
          ),
          AdminRejected(:final message) => AdminLoginPage(
            auth: services.auth,
            rejection: message,
          ),
          AdminSignedOut() => AdminLoginPage(auth: services.auth),
        },
      ),
    );
  }
}

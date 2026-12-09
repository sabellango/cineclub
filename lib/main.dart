import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'clubs_page.dart';
import 'config.dart';
import 'login_page.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Supabase.initialize(url: supabaseUrl, anonKey: supabaseKey);
  runApp(const CineclubApp());
}

class CineclubApp extends StatelessWidget {
  const CineclubApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Cineclub',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(colorSchemeSeed: Colors.deepPurple, useMaterial3: true),
      home: const AuthGate(),
    );
  }
}

/// Decide qué pantalla mostrar: login si no hay sesión, clubs si la hay.
class AuthGate extends StatelessWidget {
  const AuthGate({super.key});

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<AuthState>(
      stream: supabase.auth.onAuthStateChange,
      builder: (context, snapshot) {
        final haySesion = supabase.auth.currentSession != null;
        return haySesion ? const ClubsPage() : const LoginPage();
      },
    );
  }
}

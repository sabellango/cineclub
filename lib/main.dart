import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'clubs_page.dart';
import 'config.dart';
import 'login_page.dart';
import 'tema.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Supabase.initialize(url: supabaseUrl, publishableKey: supabaseKey);
  runApp(const CineclubApp());
}

class CineclubApp extends StatelessWidget {
  const CineclubApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Cineclub',
      debugShowCheckedModeBanner: false,
      theme: Tema.claro(),
      darkTheme: Tema.oscuro(),
      themeMode: ThemeMode.system,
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

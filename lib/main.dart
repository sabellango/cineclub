import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'config.dart';
import 'login_page.dart';
import 'puerta_perfil.dart';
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

/// Decide qué pantalla mostrar: login si no hay sesión; con sesión,
/// el tutorial de primer acceso (una vez) y después los clubs.
class AuthGate extends StatelessWidget {
  const AuthGate({super.key});

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<AuthState>(
      stream: supabase.auth.onAuthStateChange,
      builder: (context, snapshot) {
        final sesion = supabase.auth.currentSession;
        if (sesion == null) return const LoginPage();
        return PuertaPerfil(key: ValueKey(sesion.user.id));
      },
    );
  }
}

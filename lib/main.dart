import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

const supabaseUrl = 'https://njugritbxehwqufkqsxs.supabase.co';
const supabaseKey = 'sb_publishable_wCjl_yluy1n-3JqSNu4c-Q_Zkk1ntH7';
const emailPrueba = 'serjological76@gmail.com';
const passwordPrueba = 'prueba1234'; // mínimo 6 caracteres

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Supabase.initialize(url: supabaseUrl, publishableKey: supabaseKey);
  runApp(const CineclubApp());
}

final supabase = Supabase.instance.client;

class CineclubApp extends StatelessWidget {
  const CineclubApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Cineclub',
      theme: ThemeData(colorSchemeSeed: Colors.deepPurple, useMaterial3: true),
      home: const PruebaConexion(),
    );
  }
}

class PruebaConexion extends StatefulWidget {
  const PruebaConexion({super.key});

  @override
  State<PruebaConexion> createState() => _PruebaConexionState();
}

class _PruebaConexionState extends State<PruebaConexion> {
  String resultado = 'Pulsa el botón para probar';

  Future<void> probar() async {
    try {
      try {
        await supabase.auth
            .signInWithPassword(email: emailPrueba, password: passwordPrueba);
      } on AuthException {
        await supabase.auth
            .signUp(email: emailPrueba, password: passwordPrueba);
      }
      final filas = await supabase.from('peliculas').select();
      final perfil = await supabase.from('profiles').select();
      setState(() => resultado =
          'Conexión OK\nPelículas en caché: ${filas.length}\nPerfiles visibles: ${perfil.length}');
    } catch (e) {
      setState(() => resultado = 'Error: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Cineclub')),
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(resultado, textAlign: TextAlign.center),
            const SizedBox(height: 16),
            FilledButton(onPressed: probar, child: const Text('Probar conexión')),
          ],
        ),
      ),
    );
  }
}
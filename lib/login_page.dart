import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'config.dart';

class LoginPage extends StatefulWidget {
  const LoginPage({super.key});

  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  final _nombre = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _registro = false;
  bool _cargando = false;

  @override
  void dispose() {
    _nombre.dispose();
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  void _aviso(String mensaje) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(mensaje)));
  }

  Future<void> _enviar() async {
    final email = _email.text.trim();
    final password = _password.text;
    final nombre = _nombre.text.trim();

    if (email.isEmpty || password.length < 6 || (_registro && nombre.isEmpty)) {
      _aviso('Rellena todos los campos (contraseña de al menos 6 caracteres).');
      return;
    }

    setState(() => _cargando = true);
    try {
      if (_registro) {
        // El nombre viaja en los metadatos; un trigger de la base de datos
        // lo usa para crear el perfil.
        final res = await supabase.auth.signUp(
          email: email,
          password: password,
          data: {'nombre': nombre},
        );
        if (res.session == null) {
          _aviso('Cuenta creada. Revisa tu correo para confirmarla.');
        }
      } else {
        await supabase.auth.signInWithPassword(email: email, password: password);
      }
    } on AuthException catch (e) {
      _aviso(e.message);
    } catch (e) {
      _aviso('Error: $e');
    } finally {
      if (mounted) setState(() => _cargando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 400),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Cineclub',
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.headlineLarge,
                ),
                const SizedBox(height: 32),
                if (_registro) ...[
                  TextField(
                    controller: _nombre,
                    decoration: const InputDecoration(
                      labelText: 'Tu nombre',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 12),
                ],
                TextField(
                  controller: _email,
                  keyboardType: TextInputType.emailAddress,
                  decoration: const InputDecoration(
                    labelText: 'Email',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _password,
                  obscureText: true,
                  decoration: const InputDecoration(
                    labelText: 'Contraseña',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 20),
                FilledButton(
                  onPressed: _cargando ? null : _enviar,
                  child: Text(_registro ? 'Crear cuenta' : 'Entrar'),
                ),
                TextButton(
                  onPressed: _cargando
                      ? null
                      : () => setState(() => _registro = !_registro),
                  child: Text(_registro
                      ? 'Ya tengo cuenta: entrar'
                      : 'No tengo cuenta: registrarme'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

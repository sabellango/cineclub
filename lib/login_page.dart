import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'usuario_utils.dart';

/// Pantalla de acceso: entrar con usuario o correo, o crear cuenta.
/// No navega: AuthGate reacciona solo al cambio de sesión.
class LoginPage extends StatefulWidget {
  const LoginPage({super.key});

  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  final _db = Supabase.instance.client;
  final _form = GlobalKey<FormState>();

  final _identificador = TextEditingController(); // login: usuario o correo
  final _usuario = TextEditingController(); // registro
  final _correo = TextEditingController(); // registro
  final _clave = TextEditingController();

  bool _registro = false;
  bool _cargando = false;
  bool _verClave = false;
  String? _error;
  String? _aviso;

  @override
  void dispose() {
    _identificador.dispose();
    _usuario.dispose();
    _correo.dispose();
    _clave.dispose();
    super.dispose();
  }

  void _cambiarModo() {
    setState(() {
      _registro = !_registro;
      _error = null;
      _aviso = null;
    });
  }

  Future<void> _enviar() async {
    if (!_form.currentState!.validate()) return;
    setState(() {
      _cargando = true;
      _error = null;
      _aviso = null;
    });
    try {
      if (_registro) {
        await _crearCuenta();
      } else {
        await _entrar();
      }
    } on AuthException catch (e) {
      setState(() => _error = _traducir(e.message));
    } catch (_) {
      setState(() => _error = 'Algo ha fallado. Inténtalo de nuevo.');
    } finally {
      if (mounted) setState(() => _cargando = false);
    }
  }

  Future<void> _entrar() async {
    final id = _identificador.text.trim();
    String email;
    if (id.contains('@') && !id.startsWith('@')) {
      email = id;
    } else {
      final r = await _db.rpc('email_de_usuario',
          params: {'p_username': normalizarUsuario(id)});
      email = (r as String?) ?? '';
      // Mismo mensaje que una contraseña mala, para no dar pistas.
      if (email.isEmpty) throw const AuthException('Invalid login credentials');
    }
    await _db.auth.signInWithPassword(email: email, password: _clave.text);
  }

  Future<void> _crearCuenta() async {
    final usuario = normalizarUsuario(_usuario.text);
    if (!await usuarioDisponible(usuario)) {
      setState(() => _error = 'Ese nombre de usuario ya está cogido.');
      return;
    }
    final res = await _db.auth.signUp(
      email: _correo.text.trim(),
      password: _clave.text,
      data: {'username': usuario},
    );
    if (res.session != null) {
      // Sesión abierta: fijamos el usuario ya. Si falla, el onboarding
      // se lo vuelve a pedir.
      try {
        await _db.rpc('establecer_username', params: {'p_username': usuario});
      } catch (_) {}
    } else {
      setState(() {
        _aviso = 'Cuenta creada. Confirma tu correo y entra; '
            'si no te llega, mira en spam.';
        _registro = false;
      });
    }
  }

  String _traducir(String m) {
    final t = m.toLowerCase();
    if (t.contains('invalid login')) return 'Usuario o contraseña incorrectos.';
    if (t.contains('already registered')) return 'Ese correo ya tiene cuenta.';
    if (t.contains('password')) return 'La contraseña debe tener al menos 6 caracteres.';
    if (t.contains('email not confirmed')) return 'Confirma tu correo antes de entrar.';
    return m;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Form(
                key: _form,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text('Cineclub',
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.headlineLarge),
                    const SizedBox(height: 8),
                    Text(
                      _registro ? 'Hazte socio' : 'Entra con tu usuario o correo',
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 24),
                    if (_registro) ...[
                      TextFormField(
                        controller: _usuario,
                        autocorrect: false,
                        textInputAction: TextInputAction.next,
                        decoration: const InputDecoration(
                          labelText: 'Nombre de usuario',
                          prefixText: '@',
                        ),
                        validator: validarUsuario,
                      ),
                      const SizedBox(height: 12),
                      TextFormField(
                        controller: _correo,
                        keyboardType: TextInputType.emailAddress,
                        autocorrect: false,
                        textInputAction: TextInputAction.next,
                        decoration:
                            const InputDecoration(labelText: 'Correo electrónico'),
                        validator: (v) => (v == null || !v.contains('@'))
                            ? 'Escribe un correo válido'
                            : null,
                      ),
                    ] else
                      TextFormField(
                        controller: _identificador,
                        autocorrect: false,
                        textInputAction: TextInputAction.next,
                        decoration: const InputDecoration(
                            labelText: 'Usuario o correo'),
                        validator: (v) => (v == null || v.trim().isEmpty)
                            ? 'Escribe tu usuario o correo'
                            : null,
                      ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: _clave,
                      obscureText: !_verClave,
                      onFieldSubmitted: (_) => _enviar(),
                      decoration: InputDecoration(
                        labelText: 'Contraseña',
                        suffixIcon: IconButton(
                          icon: Icon(_verClave
                              ? Icons.visibility_off
                              : Icons.visibility),
                          onPressed: () =>
                              setState(() => _verClave = !_verClave),
                        ),
                      ),
                      validator: (v) => (v == null || v.length < 6)
                          ? 'Mínimo 6 caracteres'
                          : null,
                    ),
                    if (_error != null) ...[
                      const SizedBox(height: 12),
                      Text(_error!,
                          style: TextStyle(
                              color: Theme.of(context).colorScheme.error)),
                    ],
                    if (_aviso != null) ...[
                      const SizedBox(height: 12),
                      Text(_aviso!),
                    ],
                    const SizedBox(height: 20),
                    FilledButton(
                      onPressed: _cargando ? null : _enviar,
                      child: _cargando
                          ? const SizedBox(
                              height: 20,
                              width: 20,
                              child: CircularProgressIndicator(strokeWidth: 2))
                          : Text(_registro ? 'Crear cuenta' : 'Entrar'),
                    ),
                    TextButton(
                      onPressed: _cargando ? null : _cambiarModo,
                      child: Text(_registro
                          ? 'Ya tengo cuenta'
                          : 'Crear cuenta nueva'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

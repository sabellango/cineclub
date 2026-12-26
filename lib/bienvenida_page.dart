import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'config.dart';

/// Primera pantalla de un socio que aún no está en ningún club:
/// un solo campo para el código de invitación.
class BienvenidaPage extends StatefulWidget {
  const BienvenidaPage({super.key, required this.alEntrar});

  /// Se llama cuando ya se ha unido (o ha creado) un club.
  final VoidCallback alEntrar;

  @override
  State<BienvenidaPage> createState() => _BienvenidaPageState();
}

class _BienvenidaPageState extends State<BienvenidaPage> {
  final _codigo = TextEditingController();
  bool _trabajando = false;
  String? _error;

  @override
  void dispose() {
    _codigo.dispose();
    super.dispose();
  }

  Future<void> _unirse() async {
    final codigo = _codigo.text.trim();
    if (codigo.isEmpty) {
      setState(() => _error = 'Escribe el código que te han pasado');
      return;
    }
    setState(() {
      _trabajando = true;
      _error = null;
    });
    try {
      await supabase.rpc('unirse_a_club', params: {'p_codigo': codigo});
      widget.alEntrar();
    } on PostgrestException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (_) {
      if (mounted) setState(() => _error = 'No se pudo unir. Inténtalo otra vez.');
    } finally {
      if (mounted) setState(() => _trabajando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Icon(Icons.movie_filter_outlined,
                      size: 64, color: tema.colorScheme.primary),
                  const SizedBox(height: 16),
                  Text('¡Ya tienes cuenta!',
                      textAlign: TextAlign.center,
                      style: tema.textTheme.headlineMedium),
                  const SizedBox(height: 12),
                  const Text(
                    'Para entrar al cineclub necesitas el código de '
                    'invitación que te ha pasado el administrador.',
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 24),
                  TextField(
                    controller: _codigo,
                    autocorrect: false,
                    textInputAction: TextInputAction.done,
                    onSubmitted: (_) => _unirse(),
                    decoration: InputDecoration(
                      labelText: 'Código de invitación',
                      prefixIcon: const Icon(Icons.vpn_key_outlined),
                      errorText: _error,
                    ),
                  ),
                  const SizedBox(height: 16),
                  FilledButton(
                    onPressed: _trabajando ? null : _unirse,
                    child: _trabajando
                        ? const SizedBox(
                            height: 20,
                            width: 20,
                            child: CircularProgressIndicator(strokeWidth: 2))
                        : const Text('Unirme al club'),
                  ),
                  const SizedBox(height: 24),
                  TextButton(
                    onPressed: _trabajando ? null : () => supabase.auth.signOut(),
                    child: const Text('Cerrar sesión'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

import 'package:material_ui/material_ui.dart';

import 'bienvenida_page.dart';
import 'club_home_page.dart';
import 'clubs_page.dart';
import 'config.dart';
import 'onboarding_page.dart';

/// Decide qué ve un socio con sesión iniciada:
///  1. sin club            -> pantalla de bienvenida (código de invitación)
///  2. con club, sin carnet -> tutorial del carnet (una sola vez)
///  3. un solo club        -> directo al club
///  4. varios clubs        -> lista de clubs
class PuertaPerfil extends StatefulWidget {
  const PuertaPerfil({super.key});

  @override
  State<PuertaPerfil> createState() => _PuertaPerfilState();
}

class _PuertaPerfilState extends State<PuertaPerfil> {
  bool _cargando = true;
  String? _error;
  bool _onboardingPendiente = false;
  List<Map<String, dynamic>> _membresias = [];

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  void _recargar() {
    setState(() {
      _cargando = true;
      _error = null;
    });
    _cargar();
  }

  Future<void> _cargar() async {
    try {
      final uid = supabase.auth.currentUser!.id;
      final perfil = await supabase
          .from('profiles')
          .select('onboarding_completado')
          .eq('id', uid)
          .maybeSingle();
      final datos = await supabase
          .from('miembros')
          .select('rol, clubs(id, nombre, codigo_invitacion)')
          .eq('user_id', uid);
      if (!mounted) return;
      setState(() {
        _onboardingPendiente =
            perfil != null && perfil['onboarding_completado'] != true;
        _membresias = List<Map<String, dynamic>>.from(datos)
            .where((f) => f['clubs'] != null)
            .toList();
        _cargando = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = '$e';
        _cargando = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_cargando) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    if (_error != null) {
      return Scaffold(
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text('No se pudo cargar tu cuenta.'),
                const SizedBox(height: 8),
                Text(_error!, textAlign: TextAlign.center),
                const SizedBox(height: 16),
                FilledButton(
                    onPressed: _recargar, child: const Text('Reintentar')),
                TextButton(
                  onPressed: () => supabase.auth.signOut(),
                  child: const Text('Cerrar sesión'),
                ),
              ],
            ),
          ),
        ),
      );
    }

    // 1) Sin club: bienvenida con el código de invitación
    if (_membresias.isEmpty) {
      return BienvenidaPage(alEntrar: _recargar);
    }

    // 2) Con club pero sin carnet: tutorial una sola vez
    if (_onboardingPendiente) {
      return OnboardingPage(
        alTerminar: () {
          setState(() {
            _onboardingPendiente = false;
          });
        },
      );
    }

    // 3) Un solo club: directo dentro
    if (_membresias.length == 1) {
      final fila = _membresias.first;
      final club = fila['clubs'] as Map<String, dynamic>;
      return ClubHomePage(
        key: ValueKey(club['id']),
        club: club,
        esAdmin: fila['rol'] == 'admin',
      );
    }

    // 4) Varios clubs: lista
    return const ClubsPage();
  }
}

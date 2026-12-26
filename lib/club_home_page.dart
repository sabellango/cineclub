import 'package:material_ui/material_ui.dart';

import 'buscar_page.dart';
import 'carnet_page.dart';
import 'ciclo_page.dart';
import 'club_peliculas_page.dart';
import 'componentes.dart';
import 'inicio_page.dart';

/// Pantalla principal de un club: barra inferior con cinco secciones.
/// [esAdmin] se pasa a Inicio, que muestra el menú de administración.
class ClubHomePage extends StatefulWidget {
  final Map<String, dynamic> club;
  final bool esAdmin;

  const ClubHomePage({super.key, required this.club, this.esAdmin = false});

  @override
  State<ClubHomePage> createState() => _ClubHomePageState();
}

class _ClubHomePageState extends State<ClubHomePage> {
  static const _inicio = 0;
  static const _buscar = 1;
  static const _watchlist = 2;
  static const _ciclo = 3;
  static const _carnet = 4;

  int _i = _inicio;
  final _claves = List.generate(5, (_) => GlobalKey());

  String get _clubId => widget.club['id'] as String;

  void _ir(int i) {
    if (i != _i) setState(() => _i = i);
    // Al entrar en una pestaña (o pulsarla otra vez) se vuelven a pedir los datos
    final Object? estado = _claves[i].currentState;
    if (estado is Recargable) estado.recargar();
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      // Desde cualquier pestaña, "atrás" vuelve primero a Inicio
      canPop: _i == _inicio,
      onPopInvokedWithResult: (volvio, _) {
        if (!volvio) setState(() => _i = _inicio);
      },
      child: Scaffold(
        body: IndexedStack(
          index: _i,
          children: [
            InicioPage(
              key: _claves[_inicio],
              club: widget.club,
              alIr: _ir,
              esAdmin: widget.esAdmin,
            ),
            BuscarPage(key: _claves[_buscar], clubId: _clubId),
            ClubPeliculasPage(
              key: _claves[_watchlist],
              clubId: _clubId,
              alIr: _ir,
            ),
            CicloPage(key: _claves[_ciclo], clubId: _clubId, alIr: _ir),
            CarnetPage(
              key: _claves[_carnet],
              clubId: _clubId,
              clubNombre: widget.club['nombre'] as String,
            ),
          ],
        ),
        bottomNavigationBar: DecoratedBox(
          decoration: BoxDecoration(
            border: Border(top: BorderSide(color: Theme.of(context).colorScheme.outlineVariant)),
          ),
          child: NavigationBar(
            selectedIndex: _i,
            onDestinationSelected: _ir,
            destinations: const [
              NavigationDestination(
                icon: Icon(Icons.home_outlined),
                selectedIcon: Icon(Icons.home),
                label: 'Inicio',
              ),
              NavigationDestination(
                icon: Icon(Icons.search),
                selectedIcon: Icon(Icons.search),
                label: 'Buscar',
              ),
              NavigationDestination(
                icon: Icon(Icons.video_library_outlined),
                selectedIcon: Icon(Icons.video_library),
                label: 'Watchlist',
              ),
              NavigationDestination(
                icon: Icon(Icons.how_to_vote_outlined),
                selectedIcon: Icon(Icons.how_to_vote),
                label: 'Ciclos',
              ),
              NavigationDestination(
                icon: Icon(Icons.badge_outlined),
                selectedIcon: Icon(Icons.badge),
                label: 'Carnet',
              ),
            ],
          ),
        ),
      ),
    );
  }
}

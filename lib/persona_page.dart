import 'package:material_ui/material_ui.dart';

import 'cambio_propuesta.dart';
import 'club_service.dart';
import 'componentes.dart';
import 'explorar_page.dart';
import 'tmdb_service.dart';

/// Filmografía de una persona: lo que ha dirigido y en lo que ha actuado.
class PersonaPage extends StatefulWidget {
  final PersonaResumen persona;
  final String clubId;
  final CambioPropuesta? cambio;

  const PersonaPage({
    super.key,
    required this.persona,
    required this.clubId,
    this.cambio,
  });

  @override
  State<PersonaPage> createState() => _PersonaPageState();
}

class _PersonaPageState extends State<PersonaPage> {
  Filmografia? _films;
  String? _error;
  bool _verReparto = false;
  Map<int, String> _estados = {};

  @override
  void initState() {
    super.initState();
    _cargarEstados();
    _cargar();
  }

  Future<void> _cargarEstados() async {
    try {
      final e = await ClubService.estadosPorTmdb(widget.clubId);
      if (mounted) setState(() => _estados = e);
    } catch (_) {
      // Solo faltarían las etiquetas.
    }
  }

  Future<void> _cargar() async {
    setState(() => _error = null);
    try {
      final f = await TmdbService.filmografia(widget.persona.id);
      if (!mounted) return;
      setState(() {
        _films = f;
        _verReparto = f.direccion.isEmpty ||
            (widget.persona.oficio == 'Interpretación' && f.reparto.isNotEmpty);
      });
    } catch (e) {
      if (mounted) {
        setState(() => _error = '$e'.replaceFirst('Exception: ', ''));
      }
    }
  }

  Future<void> _abrir(PeliculaResumen p) async {
    final volver =
        await abrirPelicula(context, p.id, widget.clubId, widget.cambio);
    if (!mounted) return;
    if (volver) {
      Navigator.pop(context, true);
      return;
    }
    _cargarEstados();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(widget.persona.nombre)),
      body: _contenido(),
    );
  }

  Widget _contenido() {
    if (_error != null) {
      return ErrorVista(mensaje: _error!, alReintentar: _cargar);
    }
    final f = _films;
    if (f == null) return const Center(child: CircularProgressIndicator());
    final lista = _verReparto ? f.reparto : f.direccion;
    return CustomScrollView(
      slivers: [
        if (f.direccion.isNotEmpty && f.reparto.isNotEmpty)
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
            sliver: SliverToBoxAdapter(
              child: SegmentedButton<bool>(
                segments: const [
                  ButtonSegment(value: false, label: Text('Dirección')),
                  ButtonSegment(value: true, label: Text('Reparto')),
                ],
                selected: {_verReparto},
                onSelectionChanged: (s) =>
                    setState(() => _verReparto = s.first),
              ),
            ),
          ),
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
          sliver: SliverGrid.builder(
            gridDelegate: rejillaPosters,
            itemCount: lista.length,
            itemBuilder: (context, i) => TarjetaPelicula(
              pelicula: lista[i],
              estado: _estados[lista[i].id],
              alTocar: () => _abrir(lista[i]),
            ),
          ),
        ),
      ],
    );
  }
}

import 'package:material_ui/material_ui.dart';

import 'ciclo_service.dart';
import 'club_pelicula_page.dart';
import 'club_service.dart';
import 'componentes.dart';
import 'ficha_pelicula_page.dart';
import 'resena_service.dart';
import 'perfil_enlace.dart';
import 'tema.dart';
import 'watchlist_service.dart';

/// Mi watchlist: lo que he guardado o propuesto, con filtros.
/// (La clase conserva el nombre para no tener que tocar la barra inferior.)
class ClubPeliculasPage extends StatefulWidget {
  final String clubId;

  /// Cambia de pestaña en la barra inferior (1 = Buscar).
  final void Function(int)? alIr;

  const ClubPeliculasPage({super.key, required this.clubId, this.alIr});

  @override
  State<ClubPeliculasPage> createState() => _ClubPeliculasPageState();
}

class _ClubPeliculasPageState extends State<ClubPeliculasPage>
    implements Recargable {
  bool _cargando = true;
  String? _error;
  List<Map<String, dynamic>> _items = [];
  Map<int, ({double media, int n})> _notas = {};
  String _filtro = 'todas';

  @override
  void initState() {
    super.initState();
    recargar();
  }

  @override
  Future<void> recargar() async {
    try {
      final guardadas = await WatchlistService.listar();
      final delClub = await ClubService.listar(widget.clubId);
      final vistas = await WatchlistService.misVistas();
      final notas = await ResenaService.notasClub(widget.clubId);
      if (!mounted) return;
      final porTmdb = {
        for (final f in delClub) (f['tmdb_id'] as num).toInt(): f,
      };
      final items = guardadas.map((g) {
        final id = (g['tmdb_id'] as num).toInt();
        final club = porTmdb[id];
        final vista = vistas.contains(id) || club?['estado'] == 'vista';
        return <String, dynamic>{
          ...g,
          'club': club,
          'grupo': vista ? 'vista' : (club != null ? 'propuesta' : 'pendiente'),
        };
      }).toList();
      setState(() {
        _items = items;
        _notas = notas;
        _error = null;
        _cargando = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = CicloService.mensaje(e);
        _cargando = false;
      });
    }
  }

  Future<void> _retirar(Map<String, dynamic> f) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Retirar propuesta'),
        content: Text('¿Quieres retirar "${tituloDe(f)}" del club? Seguirá en tu watchlist.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Retirar'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await ClubService.retirar(f['id'] as String);
      await recargar();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('No se ha podido retirar: ${CicloService.mensaje(e)}')),
      );
    }
  }

  Future<void> _quitar(Map<String, dynamic> f) async {
    try {
      await WatchlistService.quitar((f['tmdb_id'] as num).toInt());
      await recargar();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('No se ha podido quitar: ${CicloService.mensaje(e)}')),
      );
    }
  }

  Future<void> _abrir(Map<String, dynamic> f) async {
    final club = f['club'] as Map<String, dynamic>?;
    if (club != null) {
      await abrirPeliculaClub(context, widget.clubId, club);
    } else {
      await Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => FichaPeliculaPage(
            tmdbId: (f['tmdb_id'] as num).toInt(),
            clubId: widget.clubId,
          ),
        ),
      );
    }
    if (mounted) recargar();
  }

  List<Map<String, dynamic>> get _visibles => _items
      .where((f) => _filtro == 'todas' || f['grupo'] == _filtro)
      .toList();

  int _cuenta(String grupo) => grupo == 'todas'
      ? _items.length
      : _items.where((f) => f['grupo'] == grupo).length;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Watchlist'),
        automaticallyImplyLeading: false,
      ),
      body: _cuerpo(),
    );
  }

  Widget _cuerpo() {
    if (_cargando) return const Center(child: CircularProgressIndicator());
    if (_error != null) {
      return ErrorVista(mensaje: _error!, alReintentar: recargar);
    }
    final visibles = _visibles;

    return Column(
      children: [
        SizedBox(
          height: 52,
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
            children: [
              for (final (id, nombre) in const [
                ('todas', 'Todas'),
                ('propuesta', 'Propuestas'),
                ('pendiente', 'Pendientes'),
                ('vista', 'Vistas'),
              ])
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ChoiceChip(
                    label: Text('$nombre (${_cuenta(id)})'),
                    selected: _filtro == id,
                    onSelected: (_) => setState(() => _filtro = id),
                  ),
                ),
            ],
          ),
        ),
        Expanded(
          child: RefreshIndicator(
            onRefresh: recargar,
            child: visibles.isEmpty
                ? ListView(
                    children: [
                      const SizedBox(height: 56),
                      _vacio(),
                    ],
                  )
                : ListView.separated(
                    padding: const EdgeInsets.only(bottom: 16),
                    itemCount: visibles.length,
                    separatorBuilder: (_, _) =>
                        const Divider(height: 1, indent: 16, endIndent: 16),
                    itemBuilder: (context, i) => _fila(visibles[i]),
                  ),
          ),
        ),
      ],
    );
  }

  Widget _vacio() {
    switch (_filtro) {
      case 'propuesta':
        return const Vacio(
          icono: Icons.playlist_add,
          titulo: 'No hay propuestas',
          texto: 'Las películas de tu lista propuestas al club aparecerán aquí.',
        );
      case 'pendiente':
        return const Vacio(
          icono: Icons.bookmark_border,
          titulo: 'Nada pendiente',
          texto: 'Guarda películas desde su ficha para tenerlas a mano.',
        );
      case 'vista':
        return const Vacio(
          icono: Icons.check_circle_outline,
          titulo: 'Todavía no has visto ninguna',
          texto: 'Las películas de tu lista que ya hayas visto aparecerán aquí.',
        );
      default:
        return Vacio(
          icono: Icons.video_library_outlined,
          titulo: 'Tu watchlist está vacía',
          texto: 'Busca una película y guárdala desde su ficha.',
          accion: widget.alIr == null
              ? null
              : FilledButton(
                  onPressed: () => widget.alIr!(1),
                  child: const Text('Buscar película'),
                ),
        );
    }
  }

  Widget _fila(Map<String, dynamic> f) {
    final t = Theme.of(context).textTheme;
    final club = f['club'] as Map<String, dynamic>?;
    final grupo = f['grupo'] as String;
    final motivo = club?['motivo'] as String?;
    final nota = _notas[(f['tmdb_id'] as num).toInt()];
    // Mi propuesta que aún no ha salido elegida: se puede retirar
    final retirable = club != null &&
        club['estado'] == 'propuesta' &&
        club['propuesta_por'] == CicloService.miId;

    return InkWell(
      onTap: () => _abrir(f),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(width: 62, child: Poster(ruta: posterDe(f))),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    tituloConAnio(f),
                    style: t.titleLarge?.copyWith(fontSize: 19),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  if (club != null) ...[
                    const SizedBox(height: 3),
                    AutorPropuesta(f: club, clubId: widget.clubId),
                  ],
                  if (motivo != null && motivo.isNotEmpty) ...[
                    const SizedBox(height: 6),
                    Text(
                      '“$motivo”',
                      style: t.bodyMedium,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                  if (grupo != 'pendiente') ...[
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        EtiquetaEstado(grupo),
                        if (nota != null) ...[
                          const SizedBox(width: 12),
                          Icon(Icons.star, size: 16, color: context.laton),
                          const SizedBox(width: 3),
                          Text(
                            nota.media.toStringAsFixed(1),
                            style: t.titleSmall?.copyWith(color: context.laton),
                          ),
                          const SizedBox(width: 4),
                          Text('(${nota.n})', style: t.bodySmall),
                        ],
                      ],
                    ),
                  ],
                ],
              ),
            ),
            if (retirable)
              IconButton(
                tooltip: 'Retirar mi propuesta',
                icon: const Icon(Icons.delete_outline),
                onPressed: () => _retirar(club),
              )
            else
              IconButton(
                tooltip: 'Quitar de mi watchlist',
                icon: const Icon(Icons.bookmark_remove_outlined),
                onPressed: () => _quitar(f),
              ),
          ],
        ),
      ),
    );
  }
}

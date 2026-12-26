import 'package:material_ui/material_ui.dart';

import 'ciclo_service.dart';
import 'club_pelicula_page.dart';
import 'club_service.dart';
import 'componentes.dart';
import 'resena_service.dart';
import 'perfil_enlace.dart';
import 'tema.dart';

/// Watchlist común del club, con filtro por estado.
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
      final items = await ClubService.listar(widget.clubId);
      final notas = await ResenaService.notasClub(widget.clubId);
      if (!mounted) return;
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
        content: Text('¿Quieres retirar "${tituloDe(f)}" de la lista?'),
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

  int _rango(String estado) => switch (estado) {
        'oficial' => 0,
        'propuesta' => 1,
        _ => 2,
      };

  List<Map<String, dynamic>> get _visibles {
    final lista = _items
        .where((f) => _filtro == 'todas' || f['estado'] == _filtro)
        .toList();
    lista.sort((a, b) {
      final r = _rango(a['estado'] as String)
          .compareTo(_rango(b['estado'] as String));
      if (r != 0) return r;
      if (a['estado'] == 'vista') {
        // Las vistas, de la más reciente a la más antigua
        return '${b['vista_en'] ?? ''}'.compareTo('${a['vista_en'] ?? ''}');
      }
      return '${a['creada_en']}'.compareTo('${b['creada_en']}');
    });
    return lista;
  }

  int _cuenta(String estado) => estado == 'todas'
      ? _items.length
      : _items.where((f) => f['estado'] == estado).length;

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
                ('oficial', 'Oficial'),
                ('propuesta', 'Propuestas'),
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
      case 'oficial':
        return const Vacio(
          icono: Icons.local_activity_outlined,
          titulo: 'Ninguna película elegida',
          texto: 'La ganadora de cada votación aparecerá aquí hasta que la veáis.',
        );
      case 'propuesta':
        return const Vacio(
          icono: Icons.playlist_add,
          titulo: 'No hay propuestas',
          texto: 'Las películas que propongan los socios aparecerán aquí.',
        );
      case 'vista':
        return const Vacio(
          icono: Icons.check_circle_outline,
          titulo: 'Todavía no habéis visto ninguna',
          texto: 'Cuando el admin marque una sesión como realizada, pasará aquí.',
        );
      default:
        return Vacio(
          icono: Icons.video_library_outlined,
          titulo: 'La watchlist está vacía',
          texto: 'Busca una película y propónla al club.',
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
    final estado = f['estado'] as String;
    final motivo = f['motivo'] as String?;
    final esMia = f['propuesta_por'] == CicloService.miId;
    final nota = _notas[(f['tmdb_id'] as num).toInt()];

    return InkWell(
      onTap: () async {
        await abrirPeliculaClub(context, widget.clubId, f);
        if (mounted) recargar();
      },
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
                  const SizedBox(height: 3),
                  AutorPropuesta(f: f, clubId: widget.clubId),
                  if (motivo != null && motivo.isNotEmpty) ...[
                    const SizedBox(height: 6),
                    Text(
                      '“$motivo”',
                      style: t.bodyMedium,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      EtiquetaEstado(estado),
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
              ),
            ),
            if (esMia && estado == 'propuesta')
              IconButton(
                tooltip: 'Retirar mi propuesta',
                icon: const Icon(Icons.delete_outline),
                onPressed: () => _retirar(f),
              ),
          ],
        ),
      ),
    );
  }
}

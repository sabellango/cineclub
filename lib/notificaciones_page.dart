import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'club_pelicula_page.dart';
import 'componentes.dart';
import 'notificaciones_service.dart';
import 'pelicula_enlace.dart';
import 'tema.dart';

/// Lista de notificaciones del club: me gusta y respuestas a tus reseñas.
/// Al abrirla se marcan como leídas; las nuevas se ven resaltadas.
class NotificacionesPage extends StatefulWidget {
  final String clubId;

  const NotificacionesPage({super.key, required this.clubId});

  @override
  State<NotificacionesPage> createState() => _NotificacionesPageState();
}

class _NotificacionesPageState extends State<NotificacionesPage> {
  bool _cargando = true;
  String? _error;
  List<Notificacion> _lista = [];

  /// ids que estaban sin leer al abrir (para resaltarlas en esta visita)
  Set<String> _nuevas = {};

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  Future<void> _cargar() async {
    try {
      final lista = await NotificacionesService.listar(widget.clubId);
      if (!mounted) return;
      setState(() {
        _lista = lista;
        _nuevas = {
          for (final n in lista)
            if (!n.leida) n.id,
        };
        _error = null;
        _cargando = false;
      });
      if (_nuevas.isNotEmpty) {
        await NotificacionesService.marcarTodas(widget.clubId);
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e is PostgrestException ? e.message : '$e';
        _cargando = false;
      });
    }
  }

  Future<void> _abrir(Notificacion n) async {
    try {
      final f = await Supabase.instance.client
          .from('club_peliculas')
          .select(
            'id, tmdb_id, estado, es_extra, motivo, propuesta_por, creada_en, '
            'ciclo_id, peliculas(titulo, anio, poster_path), '
            'profiles!propuesta_por(nombre)',
          )
          .eq('club_id', widget.clubId)
          .eq('tmdb_id', n.tmdbId)
          .limit(1)
          .maybeSingle();
      if (!mounted) return;
      if (f == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Esta película ya no está en el club')),
        );
        return;
      }
      await abrirPeliculaClub(context, widget.clubId, Map<String, dynamic>.from(f));
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('No se ha podido abrir: $e')),
      );
    }
  }

  Future<void> _borrar(Notificacion n) async {
    setState(() => _lista = [
          for (final x in _lista)
            if (x.id != n.id) x,
        ]);
    try {
      await NotificacionesService.borrar(n.id);
    } catch (_) {
      if (mounted) _cargar();
    }
  }

  static String _cuando(DateTime? d) {
    if (d == null) return '';
    final dif = DateTime.now().difference(d);
    if (dif.inMinutes < 1) return 'ahora';
    if (dif.inMinutes < 60) return 'hace ${dif.inMinutes} min';
    if (dif.inHours < 24) return 'hace ${dif.inHours} h';
    if (dif.inDays == 1) return 'ayer';
    if (dif.inDays < 7) return 'hace ${dif.inDays} días';
    return fechaCorta(d);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Notificaciones')),
      body: _cuerpo(),
    );
  }

  Widget _cuerpo() {
    if (_cargando) return const Center(child: CircularProgressIndicator());
    if (_error != null) {
      return ErrorVista(mensaje: _error!, alReintentar: _cargar);
    }
    if (_lista.isEmpty) {
      return RefreshIndicator(
        onRefresh: _cargar,
        child: ListView(
          children: const [
            SizedBox(height: 80),
            Vacio(
              icono: Icons.notifications_none,
              titulo: 'Todo al día',
              texto: 'Aquí verás cuándo alguien da me gusta a tus reseñas o '
                  'te responde.',
            ),
          ],
        ),
      );
    }
    return RefreshIndicator(
      onRefresh: _cargar,
      child: ListView.separated(
        padding: const EdgeInsets.only(bottom: 24),
        itemCount: _lista.length,
        separatorBuilder: (_, _) =>
            const Divider(height: 1, indent: 16, endIndent: 16),
        itemBuilder: (_, i) => _fila(_lista[i]),
      ),
    );
  }

  Widget _fila(Notificacion n) {
    final t = Theme.of(context).textTheme;
    final esq = Theme.of(context).colorScheme;
    final nueva = _nuevas.contains(n.id);
    final like = n.tipo == 'like';

    return Dismissible(
      key: ValueKey(n.id),
      direction: DismissDirection.endToStart,
      background: Container(
        color: esq.errorContainer,
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.only(right: 20),
        child: Icon(Icons.delete_outline, color: esq.onErrorContainer),
      ),
      onDismissed: (_) => _borrar(n),
      child: Material(
        color: nueva ? esq.primaryContainer.withValues(alpha: 0.35) : null,
        child: InkWell(
          onTap: () => _abrir(n),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: 44,
                  height: 44,
                  child: Stack(
                    clipBehavior: Clip.none,
                    children: [
                      AvatarSocio(n.actorNombre, radio: 20),
                      Positioned(
                        right: -4,
                        bottom: -4,
                        child: Container(
                          padding: const EdgeInsets.all(3),
                          decoration: BoxDecoration(
                            color: like ? esq.primary : context.laton,
                            shape: BoxShape.circle,
                            border: Border.all(color: esq.surface, width: 1.5),
                          ),
                          child: Icon(
                            like ? Icons.favorite : Icons.reply,
                            size: 11,
                            color: like ? esq.onPrimary : esq.onSecondary,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text.rich(
                        TextSpan(
                          style: t.bodyMedium,
                          children: [
                            TextSpan(
                              text: n.actorNombre,
                              style: const TextStyle(fontWeight: FontWeight.w700),
                            ),
                            TextSpan(text: ' ${n.accion}'),
                            if (n.titulo.isNotEmpty) ...[
                              const TextSpan(text: ' de '),
                              WidgetSpan(
                                alignment: PlaceholderAlignment.baseline,
                                baseline: TextBaseline.alphabetic,
                                child: TituloPeli(
                                  titulo: n.titulo,
                                  tmdbId: n.tmdbId,
                                  clubId: widget.clubId,
                                  style: t.bodyMedium?.copyWith(
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                      if (n.texto != null && n.texto!.isNotEmpty) ...[
                        const SizedBox(height: 4),
                        Text(
                          '“${n.texto}”',
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: t.bodySmall?.copyWith(
                            fontStyle: FontStyle.italic,
                          ),
                        ),
                      ],
                      const SizedBox(height: 4),
                      Text(_cuando(n.creada), style: t.bodySmall),
                    ],
                  ),
                ),
                if (n.posterPath != null) ...[
                  const SizedBox(width: 12),
                  SizedBox(
                    width: 40,
                    child: PeliLink(
                      tmdbId: n.tmdbId,
                      clubId: widget.clubId,
                      child: Poster(ruta: n.posterPath),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

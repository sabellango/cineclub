import 'package:material_ui/material_ui.dart';

import 'ciclo_service.dart';
import 'componentes.dart';
import 'ficha_pelicula_page.dart';
import 'resena_service.dart';
import 'tema.dart';

/// Abre la pantalla de una película del club a partir de una fila de
/// club_peliculas (con peliculas y profiles incluidos).
Future<void> abrirPeliculaClub(
  BuildContext context,
  String clubId,
  Map<String, dynamic> f,
) async {
  await Navigator.push(
    context,
    MaterialPageRoute(
      builder: (_) => ClubPeliculaPage(
        clubId: clubId,
        clubPeliculaId: f['id'] as String,
        tmdbId: (f['tmdb_id'] as num).toInt(),
        titulo: tituloDe(f),
        estado: f['estado'] as String,
        posterPath: posterDe(f),
        anio: anioDe(f),
        autor: autorDe(f),
        motivo: f['motivo'] as String?,
        cicloId: f['ciclo_id'] as String?,
      ),
    ),
  );
}

/// Una película dentro del club: quién la ha visto, la nota del club,
/// mi reseña y las del resto.
class ClubPeliculaPage extends StatefulWidget {
  final String clubId;
  final String clubPeliculaId;
  final int tmdbId;
  final String titulo;
  final String estado;
  final String? posterPath;
  final int? anio;
  final String? autor;
  final String? motivo;

  /// Ciclo al que pertenece (null en películas antiguas sin ciclo).
  final String? cicloId;

  const ClubPeliculaPage({
    super.key,
    required this.clubId,
    required this.clubPeliculaId,
    required this.tmdbId,
    required this.titulo,
    required this.estado,
    this.posterPath,
    this.anio,
    this.autor,
    this.motivo,
    this.cicloId,
  });

  @override
  State<ClubPeliculaPage> createState() => _ClubPeliculaPageState();
}

class _ClubPeliculaPageState extends State<ClubPeliculaPage> {
  bool _cargando = true;
  bool _trabajando = false;
  String? _error;
  bool _admin = false;
  bool _organizo = false;
  late String _estado = widget.estado;

  List<Map<String, dynamic>> _vis = [];
  List<Map<String, dynamic>> _res = [];

  // Formulario de mi reseña
  bool _formListo = false;
  int _nota = 0;
  bool _spoiler = false;
  final _comentario = TextEditingController();

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  @override
  void dispose() {
    _comentario.dispose();
    super.dispose();
  }

  Map<String, dynamic>? get _miResena {
    for (final r in _res) {
      if (r['user_id'] == ResenaService.miId) return r;
    }
    return null;
  }

  bool get _gestiona => _admin || _organizo;

  bool get _heVisto => _vis.any((v) => v['user_id'] == ResenaService.miId);

  Future<void> _cargar() async {
    try {
      final admin = await CicloService.esAdmin(widget.clubId);
      var organizo = false;
      if (widget.cicloId != null) {
        final c = await CicloService.ciclo(widget.cicloId!);
        organizo = c != null && c['organizador'] == CicloService.miId;
      }
      final vis = await ResenaService.visionados(widget.clubId, widget.tmdbId);
      final res = await ResenaService.resenas(widget.clubId, widget.tmdbId);
      if (!mounted) return;
      setState(() {
        _admin = admin;
        _organizo = organizo;
        _vis = vis;
        _res = res;
        _error = null;
        _cargando = false;
      });
      if (!_formListo) {
        final mia = _miResena;
        if (mia != null) {
          setState(() {
            _nota = (mia['nota'] as num).toInt();
            _spoiler = mia['spoiler'] == true;
            _comentario.text = (mia['comentario'] ?? '') as String;
          });
        }
        _formListo = true;
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = CicloService.mensaje(e);
        _cargando = false;
      });
    }
  }

  Future<void> _ejecutar(
    Future<void> Function() accion, {
    String? aviso,
  }) async {
    setState(() => _trabajando = true);
    try {
      await accion();
      await _cargar();
      if (aviso != null && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(aviso)),
        );
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(CicloService.mensaje(e))),
      );
    } finally {
      if (mounted) setState(() => _trabajando = false);
    }
  }

  Future<void> _confirmarSesion() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Sesión realizada'),
        content: const Text(
          'La película pasará a "vista" y se podrá abrir la siguiente '
          'votación del ciclo.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Confirmar'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    await _ejecutar(() async {
      final cerrado = await ResenaService.sesionRealizada(widget.clubPeliculaId);
      _estado = 'vista';
      if (cerrado && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Ciclo completado: ya se han visto todas'),
          ),
        );
      }
    });
  }

  Widget _seccion(String titulo) => Padding(
        padding: const EdgeInsets.only(top: 30, bottom: 12),
        child: Text(titulo, style: Theme.of(context).textTheme.titleLarge),
      );

  @override
  Widget build(BuildContext context) {
    return Scaffold(appBar: AppBar(), body: _cuerpo());
  }

  Widget _cuerpo() {
    if (_cargando) return const Center(child: CircularProgressIndicator());
    if (_error != null) {
      return ErrorVista(mensaje: _error!, alReintentar: _cargar);
    }

    final t = Theme.of(context).textTheme;
    final nombresVista = [
      for (final v in _vis)
        '${((v['profiles'] ?? {}) as Map<String, dynamic>)['nombre'] ?? '—'}',
    ];
    final media = _res.isEmpty
        ? null
        : _res.fold<num>(0, (a, r) => a + (r['nota'] as num)) / _res.length;
    final otras =
        _res.where((r) => r['user_id'] != ResenaService.miId).toList();
    final motivo = widget.motivo;

    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 40),
      children: [
        // --- Cabecera ---
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            DecoratedBox(
              decoration: BoxDecoration(
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.3),
                    blurRadius: 12,
                    offset: const Offset(0, 5),
                  ),
                ],
              ),
              child: SizedBox(
                width: 112,
                child: Poster(ruta: widget.posterPath, tamano: 'w342'),
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  EtiquetaEstado(_estado),
                  const SizedBox(height: 10),
                  Text(widget.titulo, style: t.headlineSmall),
                  if (widget.anio != null) ...[
                    const SizedBox(height: 4),
                    Text('${widget.anio}', style: t.bodyMedium),
                  ],
                  if (widget.autor != null) ...[
                    const SizedBox(height: 4),
                    Text('Propuesta de ${widget.autor}', style: t.bodySmall),
                  ],
                ],
              ),
            ),
          ],
        ),
        if (motivo != null && motivo.isNotEmpty) ...[
          const SizedBox(height: 16),
          Text('“$motivo”', style: t.bodyLarge),
        ],
        const SizedBox(height: 16),
        OutlinedButton.icon(
          icon: const Icon(Icons.play_circle_outline),
          label: const Text('Sinopsis y dónde verla'),
          onPressed: () => Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => FichaPeliculaPage(
                tmdbId: widget.tmdbId,
                clubId: widget.clubId,
              ),
            ),
          ),
        ),

        if (_estado == 'propuesta')
          Padding(
            padding: const EdgeInsets.only(top: 24),
            child: Text(
              'Podrás marcarla como vista y puntuarla cuando salga elegida '
              'en una votación.',
              style: t.bodyMedium?.copyWith(color: context.apagado),
            ),
          )
        else ...[
          // --- Quién la ha visto ---
          _seccion('Quién la ha visto'),
          if (nombresVista.isEmpty)
            Text(
              'Nadie la ha marcado como vista todavía.',
              style: t.bodyMedium?.copyWith(color: context.apagado),
            )
          else
            Wrap(
              spacing: 16,
              runSpacing: 12,
              children: [
                for (final n in nombresVista)
                  SizedBox(
                    width: 64,
                    child: Column(
                      children: [
                        AvatarSocio(n, radio: 20),
                        const SizedBox(height: 4),
                        Text(
                          n,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: t.labelSmall,
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          const SizedBox(height: 8),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('La he visto'),
            subtitle: const Text('Sumas puntos en tu carnet la primera vez.'),
            value: _heVisto,
            onChanged: _trabajando
                ? null
                : (v) => _ejecutar(
                      () => v
                          ? ResenaService.marcarVista(
                              widget.clubId, widget.tmdbId)
                          : ResenaService.quitarVista(widget.tmdbId),
                    ),
          ),

          // --- Nota del club ---
          _seccion('Nota del club'),
          if (media == null)
            Text(
              'Aún no hay puntuaciones.',
              style: t.bodyMedium?.copyWith(color: context.apagado),
            )
          else
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Text(
                  media.toStringAsFixed(1),
                  style: Tema.maquina(size: 44, color: context.laton),
                ),
                const SizedBox(width: 14),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Estrellas(media.toDouble(), tam: 20),
                    const SizedBox(height: 2),
                    Text(
                      '${_res.length} ${_res.length == 1 ? 'reseña' : 'reseñas'}',
                      style: t.bodySmall,
                    ),
                  ],
                ),
              ],
            ),

          // --- Mi reseña ---
          _seccion('Mi reseña'),
          SelectorEstrellas(
            valor: _nota,
            alCambiar: (v) => setState(() => _nota = v),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _comentario,
            maxLines: 4,
            maxLength: 500,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(
              hintText: 'Comentario (opcional)',
            ),
          ),
          CheckboxListTile(
            contentPadding: EdgeInsets.zero,
            controlAffinity: ListTileControlAffinity.leading,
            title: const Text('Contiene spoilers'),
            value: _spoiler,
            onChanged: (v) => setState(() => _spoiler = v ?? false),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: FilledButton(
                  onPressed: (_trabajando || _nota == 0)
                      ? null
                      : () => _ejecutar(
                            () => ResenaService.guardarResena(
                              clubId: widget.clubId,
                              tmdbId: widget.tmdbId,
                              nota: _nota,
                              comentario: _comentario.text,
                              spoiler: _spoiler,
                            ),
                            aviso: 'Reseña guardada',
                          ),
                  child: Text(
                    _miResena == null ? 'Publicar reseña' : 'Guardar cambios',
                  ),
                ),
              ),
              if (_miResena != null) ...[
                const SizedBox(width: 8),
                TextButton(
                  onPressed: _trabajando
                      ? null
                      : () => _ejecutar(() async {
                            await ResenaService.borrarResena(
                                _miResena!['id'] as String);
                            _nota = 0;
                            _spoiler = false;
                            _comentario.clear();
                          }),
                  child: const Text('Borrar'),
                ),
              ],
            ],
          ),
          if (_nota == 0)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                'Elige de 1 a 5 estrellas para publicar.',
                style: t.bodySmall,
              ),
            ),

          // --- Reseñas del club ---
          if (otras.isNotEmpty) ...[
            _seccion('Reseñas del club'),
            for (final r in otras) _TarjetaResena(r),
          ],
        ],

        // --- Organizador del ciclo o admin ---
        if (_gestiona && _estado == 'oficial') ...[
          const SizedBox(height: 32),
          const Divider(),
          const SizedBox(height: 20),
          OutlinedButton.icon(
            icon: const Icon(Icons.event_available),
            label: const Text('Marcar sesión realizada'),
            onPressed: _trabajando ? null : _confirmarSesion,
          ),
        ],
      ],
    );
  }
}

/// Reseña de otro socio. Si tiene spoilers, el comentario queda oculto.
class _TarjetaResena extends StatefulWidget {
  final Map<String, dynamic> r;

  const _TarjetaResena(this.r);

  @override
  State<_TarjetaResena> createState() => _TarjetaResenaState();
}

class _TarjetaResenaState extends State<_TarjetaResena> {
  bool _visible = false;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final r = widget.r;
    final autor =
        '${((r['profiles'] ?? {}) as Map<String, dynamic>)['nombre'] ?? '—'}';
    final nota = (r['nota'] as num).toDouble();
    final comentario = r['comentario'] as String?;
    final spoiler = r['spoiler'] == true;

    Widget? cuerpo;
    if (comentario != null && comentario.isNotEmpty) {
      cuerpo = (spoiler && !_visible)
          ? TextButton.icon(
              style: TextButton.styleFrom(
                padding: EdgeInsets.zero,
                minimumSize: const Size(0, 36),
              ),
              icon: const Icon(Icons.visibility_outlined, size: 18),
              label: const Text('Contiene spoilers. Toca para leerla'),
              onPressed: () => setState(() => _visible = true),
            )
          : Text(comentario, style: t.bodyMedium);
    }

    return Padding(
      padding: const EdgeInsets.only(bottom: 18),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AvatarSocio(autor),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        autor,
                        style: t.titleSmall,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Estrellas(nota, tam: 15),
                  ],
                ),
                if (cuerpo != null) ...[
                  const SizedBox(height: 4),
                  cuerpo,
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

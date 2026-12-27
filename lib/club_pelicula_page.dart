import 'package:material_ui/material_ui.dart';

import 'ciclo_service.dart';
import 'componentes.dart';
import 'ficha_pelicula_page.dart';
import 'perfil_enlace.dart';
import 'resena_service.dart';
import 'resena_social.dart';
import 'pelicula_enlace.dart';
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
        autorId: f['propuesta_por'] as String?,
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

  /// Id del socio que la propuso (para abrir su perfil).
  final String? autorId;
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
    this.autorId,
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

  /// ¿Estoy apuntado al ciclo de esta película?
  bool _apuntado = false;
  late String _estado = widget.estado;

  List<Map<String, dynamic>> _vis = [];
  List<Map<String, dynamic>> _res = [];

  // Me gusta y respuestas, por id de reseña
  Map<String, Set<String>> _likes = {};
  Map<String, List<RespuestaResena>> _resp = {};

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

  /// Marcar la sesión como realizada: cualquier apuntado al ciclo o el admin.
  bool get _puedeMarcarSesion => _admin || _apuntado;

  bool get _heVisto => _vis.any((v) => v['user_id'] == ResenaService.miId);

  Future<void> _cargar() async {
    try {
      final admin = await CicloService.esAdmin(widget.clubId);
      var apuntado = false;
      if (widget.cicloId != null) {
        final c = await CicloService.ciclo(widget.cicloId!);
        apuntado = c != null && CicloService.participo(c);
      }
      final vis = await ResenaService.visionados(widget.clubId, widget.tmdbId);
      final res = await ResenaService.resenas(widget.clubId, widget.tmdbId);
      // Me gusta y respuestas: si falla (p. ej. falta ejecutar el SQL), la
      // pantalla sigue funcionando sin ellos.
      var social = const SocialResenas();
      try {
        social = await ResenaSocialService.cargar(
          [for (final r in res) '${r['id']}'],
        );
      } catch (_) {}
      if (!mounted) return;
      setState(() {
        _likes = {
          for (final e in social.likes.entries) e.key: {...e.value},
        };
        _resp = {
          for (final e in social.respuestas.entries) e.key: List.of(e.value),
        };
        _admin = admin;
        _apuntado = apuntado;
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
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(aviso)));
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(CicloService.mensaje(e))));
    } finally {
      if (mounted) setState(() => _trabajando = false);
    }
  }

  Future<void> _confirmarSesion() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Marcar como vista'),
        content: const Text(
          'La película pasará a "Vista" y se podrá iniciar la siguiente '
          'votación del ciclo. Si era la última, el ciclo se cierra solo.',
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
      final cerrado = await ResenaService.sesionRealizada(
        widget.clubPeliculaId,
      );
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

  void _avisoSocial(Object e) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('No se ha podido: ${CicloService.mensaje(e)}')),
    );
  }

  /// Da o quita mi me gusta. Se ve al instante y se deshace si falla.
  Future<void> _toggleLike(String resenaId, bool dar) async {
    final yo = ResenaSocialService.miId;
    if (yo == null) return;
    final set = _likes.putIfAbsent(resenaId, () => <String>{});
    setState(() => dar ? set.add(yo) : set.remove(yo));
    try {
      if (dar) {
        await ResenaSocialService.darLike(resenaId);
      } else {
        await ResenaSocialService.quitarLike(resenaId);
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => dar ? set.remove(yo) : set.add(yo));
      _avisoSocial(e);
    }
  }

  Future<bool> _responder(String resenaId, String texto) async {
    try {
      final r = await ResenaSocialService.responder(resenaId, texto);
      if (!mounted) return true;
      setState(() => _resp.putIfAbsent(resenaId, () => []).add(r));
      return true;
    } catch (e) {
      _avisoSocial(e);
      return false;
    }
  }

  Future<void> _borrarRespuesta(RespuestaResena r) async {
    try {
      await ResenaSocialService.borrarRespuesta(r.id);
      if (!mounted) return;
      setState(() => _resp[r.resenaId]?.removeWhere((x) => x.id == r.id));
    } catch (e) {
      _avisoSocial(e);
    }
  }

  Widget _barraSocial(Map<String, dynamic> r, {required bool esMia}) {
    final id = '${r['id']}';
    final yo = ResenaSocialService.miId;
    return _BarraSocial(
      key: ValueKey('social-$id'),
      clubId: widget.clubId,
      esMia: esMia,
      likes: _likes[id] ?? const <String>{},
      respuestas: _resp[id] ?? const <RespuestaResena>[],
      yoDiLike: yo != null && (_likes[id]?.contains(yo) ?? false),
      alLike: (dar) => _toggleLike(id, dar),
      alResponder: (texto) => _responder(id, texto),
      alBorrar: _borrarRespuesta,
    );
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
    final idsVista = [for (final v in _vis) '${v['user_id']}'];
    final media = _res.isEmpty
        ? null
        : _res.fold<num>(0, (a, r) => a + (r['nota'] as num)) / _res.length;
    final otras = _res
        .where((r) => r['user_id'] != ResenaService.miId)
        .toList();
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
                child: PeliLink(
                  tmdbId: widget.tmdbId,
                  clubId: widget.clubId,
                  child: Poster(ruta: widget.posterPath, tamano: 'w342'),
                ),
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  EtiquetaEstado(_estado),
                  const SizedBox(height: 10),
                  TituloPeli(
                    titulo: widget.titulo,
                    tmdbId: widget.tmdbId,
                    clubId: widget.clubId,
                    style: t.headlineSmall,
                  ),
                  if (widget.anio != null) ...[
                    const SizedBox(height: 4),
                    Text('${widget.anio}', style: t.bodyMedium),
                  ],
                  if (widget.autor != null) ...[
                    const SizedBox(height: 4),
                    widget.autorId == null
                        ? Text('Propuesta de ${widget.autor}', style: t.bodySmall)
                        : SocioLink(
                            userId: widget.autorId!,
                            clubId: widget.clubId,
                            child: Text(
                              'Propuesta de ${widget.autor}',
                              style: t.bodySmall?.copyWith(
                                decoration: TextDecoration.underline,
                                decorationStyle: TextDecorationStyle.dotted,
                                decorationColor: context.apagado,
                              ),
                            ),
                          ),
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
                for (final (i, n) in nombresVista.indexed)
                  SizedBox(
                    width: 64,
                    child: SocioLink(
                      userId: idsVista[i],
                      clubId: widget.clubId,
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
                            widget.clubId,
                            widget.tmdbId,
                          )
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
            minLines: 4,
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
                            _miResena!['id'] as String,
                          );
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

          // --- Lo que dicen de mi reseña ---
          if (_miResena != null) ...[
            const SizedBox(height: 16),
            _barraSocial(_miResena!, esMia: true),
          ],

          // --- Reseñas del club ---
          if (otras.isNotEmpty) ...[
            _seccion('Reseñas del club'),
            for (final r in otras)
              _TarjetaResena(
                r,
                clubId: widget.clubId,
                social: _barraSocial(r, esMia: false),
              ),
          ],
        ],

        // --- Cualquier apuntado al ciclo (o el admin) ---
        if (_puedeMarcarSesion && _estado == 'oficial') ...[
          const SizedBox(height: 32),
          const Divider(),
          const SizedBox(height: 20),
          OutlinedButton.icon(
            icon: const Icon(Icons.event_available),
            label: const Text('Marcar como vista'),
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
  final String clubId;

  /// Me gusta y respuestas de esta reseña.
  final Widget social;

  const _TarjetaResena(this.r, {required this.clubId, required this.social});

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
          SocioLink(
            userId: '${r['user_id']}',
            clubId: widget.clubId,
            child: AvatarSocio(autor),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: SocioLink(
                        userId: '${r['user_id']}',
                        clubId: widget.clubId,
                        child: Text(
                          autor,
                          style: t.titleSmall,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Estrellas(nota, tam: 15),
                  ],
                ),
                if (cuerpo != null) ...[const SizedBox(height: 4), cuerpo],
                const SizedBox(height: 4),
                widget.social,
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Me gusta, botón de responder y respuestas de una reseña.
class _BarraSocial extends StatefulWidget {
  final String clubId;

  /// true en mi propia reseña: no puedo darme me gusta, solo ver los de otros.
  final bool esMia;
  final Set<String> likes;
  final List<RespuestaResena> respuestas;
  final bool yoDiLike;
  final void Function(bool dar) alLike;
  final Future<bool> Function(String texto) alResponder;
  final void Function(RespuestaResena r) alBorrar;

  const _BarraSocial({
    super.key,
    required this.clubId,
    required this.esMia,
    required this.likes,
    required this.respuestas,
    required this.yoDiLike,
    required this.alLike,
    required this.alResponder,
    required this.alBorrar,
  });

  @override
  State<_BarraSocial> createState() => _BarraSocialState();
}

class _BarraSocialState extends State<_BarraSocial> {
  bool _escribiendo = false;
  bool _enviando = false;
  final _ctrl = TextEditingController();

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  Future<void> _enviar() async {
    final texto = _ctrl.text.trim();
    if (texto.isEmpty || _enviando) return;
    setState(() => _enviando = true);
    final ok = await widget.alResponder(texto);
    if (!mounted) return;
    setState(() {
      _enviando = false;
      if (ok) {
        _ctrl.clear();
        _escribiendo = false;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final n = widget.likes.length;
    final rojo = Theme.of(context).colorScheme.primary;

    final contador = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(
          widget.yoDiLike ? Icons.favorite : Icons.favorite_border,
          size: 20,
          color: widget.yoDiLike ? rojo : context.apagado,
        ),
        if (n > 0) ...[
          const SizedBox(width: 5),
          Text('$n', style: t.labelLarge),
        ],
      ],
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            if (widget.esMia)
              // En mi reseña solo se ve cuántos me gusta tiene.
              (n > 0
                  ? Padding(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      child: contador,
                    )
                  : const SizedBox.shrink())
            else
              Semantics(
                button: true,
                label: widget.yoDiLike ? 'Quitar me gusta' : 'Me gusta',
                child: InkWell(
                  borderRadius: BorderRadius.circular(8),
                  onTap: () => widget.alLike(!widget.yoDiLike),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 4,
                      vertical: 8,
                    ),
                    child: contador,
                  ),
                ),
              ),
            const SizedBox(width: 10),
            TextButton.icon(
              style: TextButton.styleFrom(
                minimumSize: const Size(0, 36),
                padding: const EdgeInsets.symmetric(horizontal: 8),
                foregroundColor: context.apagado,
              ),
              icon: const Icon(Icons.reply, size: 18),
              label: Text(_escribiendo ? 'Cancelar' : 'Responder'),
              onPressed: () => setState(() => _escribiendo = !_escribiendo),
            ),
          ],
        ),
        if (widget.respuestas.isNotEmpty)
          Container(
            margin: const EdgeInsets.only(left: 2, bottom: 4),
            padding: const EdgeInsets.only(left: 12),
            decoration: BoxDecoration(
              border: Border(left: BorderSide(color: context.linea, width: 2)),
            ),
            child: Column(
              children: [for (final r in widget.respuestas) _fila(context, r)],
            ),
          ),
        if (_escribiendo)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: TextField(
                    controller: _ctrl,
                    autofocus: true,
                    minLines: 1,
                    maxLines: 4,
                    maxLength: 500,
                    textCapitalization: TextCapitalization.sentences,
                    decoration: const InputDecoration(
                      hintText: 'Escribe una respuesta',
                      counterText: '',
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                IconButton.filled(
                  tooltip: 'Enviar respuesta',
                  onPressed: _enviando ? null : _enviar,
                  icon: _enviando
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.send, size: 20),
                ),
              ],
            ),
          ),
      ],
    );
  }

  Widget _fila(BuildContext context, RespuestaResena r) {
    final t = Theme.of(context).textTheme;
    final mia = r.userId == ResenaSocialService.miId;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SocioLink(
            userId: r.userId,
            clubId: widget.clubId,
            child: AvatarSocio(r.nombre, radio: 12),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: SocioLink(
                        userId: r.userId,
                        clubId: widget.clubId,
                        child: Text(
                          r.nombre,
                          style: t.titleSmall,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ),
                    if (r.creada != null) ...[
                      const SizedBox(width: 8),
                      Text(fechaCorta(r.creada!), style: t.bodySmall),
                    ],
                  ],
                ),
                const SizedBox(height: 2),
                Text(r.texto, style: t.bodyMedium),
              ],
            ),
          ),
          if (mia)
            InkWell(
              borderRadius: BorderRadius.circular(12),
              onTap: () => widget.alBorrar(r),
              child: Padding(
                padding: const EdgeInsets.all(4),
                child: Icon(
                  Icons.delete_outline,
                  size: 18,
                  color: context.apagado,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

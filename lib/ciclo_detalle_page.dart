import 'package:material_ui/material_ui.dart';

import 'buscar_page.dart';
import 'cambio_propuesta.dart';
import 'ciclo_resumen.dart';
import 'ciclo_service.dart';
import 'club_pelicula_page.dart';
import 'componentes.dart';
import 'ficha_pelicula_page.dart';
import 'perfil_enlace.dart';
import 'pelicula_enlace.dart';
import 'tema.dart';

/// Un ciclo concreto. Está abierto (cualquier socio se apunta, propone y
/// vota) o completado (resumen de lo visto y comentado):
///
///   propuestas -> "Iniciar votación" cuando quedáis -> película elegida ->
///   "Marcar como vista" -> ... -> al verse la última, el ciclo se cierra solo.
class CicloDetallePage extends StatefulWidget {
  final String clubId;
  final String cicloId;

  /// Cambia de pestaña en la barra inferior (1 = Buscar).
  final void Function(int)? alIr;

  const CicloDetallePage({
    super.key,
    required this.clubId,
    required this.cicloId,
    this.alIr,
  });

  @override
  State<CicloDetallePage> createState() => _CicloDetallePageState();
}

class _CicloDetallePageState extends State<CicloDetallePage> {
  bool _cargando = true;
  bool _trabajando = false;
  String? _error;
  bool _admin = false;
  Map<String, dynamic>? _ciclo;
  List<Map<String, dynamic>> _films = [];
  Map<String, dynamic>? _ronda;
  Map<String, int> _mis = {};
  int _cupo = 0;
  ResumenCiclos _resumen = const ResumenCiclos({});

  @override
  void initState() {
    super.initState();
    recargar();
  }

  bool get _gestiona =>
      _ciclo != null && CicloService.puedeGestionar(_ciclo!, _admin);

  bool get _participo => _ciclo != null && CicloService.participo(_ciclo!);

  Future<void> recargar() async {
    try {
      final admin = await CicloService.esAdmin(widget.clubId);
      final ciclo = await CicloService.ciclo(widget.cicloId);
      if (ciclo == null) throw Exception('Este ciclo ya no existe');
      final films = await CicloService.peliculasCiclo(widget.cicloId);
      Map<String, dynamic>? ronda;
      var mis = <String, int>{};
      var cupo = 0;
      var resumen = const ResumenCiclos({});
      if (ciclo['estado'] != 'cerrado') {
        ronda = await CicloService.rondaAbierta(widget.cicloId);
        if (ronda != null) {
          mis = await CicloService.misVotos(ronda['id'] as String);
          cupo = await CicloService.cupo(ronda['id'] as String);
        }
      } else {
        resumen = await ResumenService.cargar(widget.clubId, films);
      }
      if (!mounted) return;
      setState(() {
        _admin = admin;
        _ciclo = ciclo;
        _films = films;
        _ronda = ronda;
        _mis = mis;
        _cupo = cupo;
        _resumen = resumen;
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

  /// Ejecuta una acción, muestra el error si falla y recarga la pantalla.
  Future<void> _ejecutar(Future<void> Function() accion) async {
    setState(() => _trabajando = true);
    try {
      await accion();
      await recargar();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(CicloService.mensaje(e))),
      );
    } finally {
      if (mounted) setState(() => _trabajando = false);
    }
  }

  Future<void> _confirmar({
    required String titulo,
    required String texto,
    required String boton,
    required Future<void> Function() accion,
  }) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(titulo),
        content: Text(texto),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(boton),
          ),
        ],
      ),
    );
    if (ok == true) await _ejecutar(accion);
  }

  void _abrirFicha(Map<String, dynamic> f) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => FichaPeliculaPage(
          tmdbId: (f['tmdb_id'] as num).toInt(),
          clubId: widget.clubId,
        ),
      ),
    );
  }

  Future<void> _abrirPeliculaClub(Map<String, dynamic> f) async {
    await abrirPeliculaClub(context, widget.clubId, f);
    if (mounted) recargar();
  }

  void _buscarPelicula() {
    Navigator.pop(context);
    widget.alIr?.call(1);
  }

  /// Menú de mi propuesta (solo si aún no se ha elegido ni visto).
  Widget? _menuMia(Map<String, dynamic> f) {
    if (f['propuesta_por'] != CicloService.miId || f['estado'] != 'propuesta') {
      return null;
    }
    return PopupMenuButton<String>(
      tooltip: 'Mi propuesta',
      onSelected: (_) => _cambiarMia(f),
      itemBuilder: (_) => const [
        PopupMenuItem(value: 'cambiar', child: Text('Cambiar película')),
      ],
    );
  }

  /// Abre el buscador para elegir la película que sustituye a la mía.
  Future<void> _cambiarMia(Map<String, dynamic> f) async {
    final hecho = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => BuscarPage(
          clubId: widget.clubId,
          cambio: CambioPropuesta(
            clubPeliculaId: f['id'] as String,
            cicloId: '${f['ciclo_id'] ?? widget.cicloId}',
            titulo: tituloDe(f),
          ),
        ),
      ),
    );
    if (hecho == true && mounted) recargar();
  }

  /// Diálogo para cambiar el nombre del ciclo.
  Future<void> _renombrar() async {
    final c = _ciclo!;
    final ctrl = TextEditingController(text: '${c['nombre'] ?? ''}');
    final nuevo = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Nombre del ciclo'),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          maxLength: 40,
          textCapitalization: TextCapitalization.sentences,
          decoration: InputDecoration(
            prefixText: 'Ciclo ${c['numero']} - ',
            helperText: 'Vacío = solo "Ciclo ${c['numero']}"',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, ctrl.text),
            child: const Text('Guardar'),
          ),
        ],
      ),
    );
    if (nuevo == null) return;
    await _ejecutar(() => CicloService.renombrar(c['id'] as String, nuevo));
  }

  /// Marca la película elegida como vista. Si era la última, el ciclo se
  /// cierra solo y la pantalla pasa a mostrar el resumen.
  Future<void> _marcarVista(Map<String, dynamic> f) async {
    await _confirmar(
      titulo: 'Marcar como vista',
      texto: 'Os da por vista «${tituloDe(f)}». Después cada uno puede '
          'puntuarla y comentarla desde su ficha.',
      boton: 'Marcar como vista',
      accion: () async {
        final cerrado = await CicloService.sesionRealizada(f['id'] as String);
        if (cerrado && mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('¡Ciclo completado!')),
          );
        }
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final cerrado = _ciclo?['estado'] == 'cerrado';
    return Scaffold(
      appBar: AppBar(
        title: Text(
          _ciclo == null ? 'Ciclo' : CicloService.titulo(_ciclo!),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        actions: [
          if (_ciclo != null && !cerrado && (_participo || _gestiona))
            IconButton(
              tooltip: 'Cambiar nombre',
              icon: const Icon(Icons.edit_outlined),
              onPressed: _trabajando ? null : _renombrar,
            ),
        ],
      ),
      body: _cuerpo(),
    );
  }

  Widget _cuerpo() {
    if (_cargando) return const Center(child: CircularProgressIndicator());
    if (_error != null) {
      return ErrorVista(mensaje: _error!, alReintentar: recargar);
    }
    final c = _ciclo!;

    // Ciclo completado: resumen de lo visto y comentado.
    if (c['estado'] == 'cerrado') {
      return RefreshIndicator(
        onRefresh: recargar,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
          children: _resumenCerrado(c),
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: recargar,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        children: [
          ..._cabecera(c),
          const SizedBox(height: 22),
          ..._cuerpoAbierto(c),
        ],
      ),
    );
  }

  // ------------------------------------------------------------------
  List<Widget> _cabecera(Map<String, dynamic> c) {
    final t = Theme.of(context).textTheme;
    final ps = CicloService.participantes(c);
    final org = (c['profiles'] as Map?)?['nombre'];
    return [
      if (org != null)
        Align(
          alignment: Alignment.centerLeft,
          child: SocioLink(
            userId: '${c['organizador']}',
            clubId: widget.clubId,
            child: Text(
              'Lo abrió $org',
              style: t.bodyMedium?.copyWith(
                color: context.apagado,
                decoration: TextDecoration.underline,
                decorationStyle: TextDecorationStyle.dotted,
                decorationColor: context.apagado,
              ),
            ),
          ),
        ),
      const SizedBox(height: 10),
      Wrap(
        spacing: 8,
        runSpacing: 8,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          for (final p in ps)
            SocioLink(
              userId: p.id,
              clubId: widget.clubId,
              child: Tooltip(message: p.nombre, child: AvatarSocio(p.nombre)),
            ),
          if (!_participo)
            ActionChip(
              avatar: const Icon(Icons.person_add_alt, size: 18),
              label: const Text('Apuntarme'),
              onPressed: _trabajando
                  ? null
                  : () => _ejecutar(
                        () => CicloService.unirse(c['id'] as String),
                      ),
            ),
        ],
      ),
      const SizedBox(height: 8),
      Text(
        _participo
            ? '${ps.length} apuntados · tú entre ellos'
            : '${ps.length} apuntados · aún no te has apuntado '
                '(también te apuntas solo al proponer o votar)',
        style: t.bodySmall,
      ),
    ];
  }

  // ------------------------------------------------------------------
  /// Resumen de un ciclo completado: pósters, cifras, destacados y, por
  /// película, notas y comentarios del club.
  List<Widget> _resumenCerrado(Map<String, dynamic> c) {
    final t = Theme.of(context).textTheme;
    final esq = Theme.of(context).colorScheme;
    final res = _resumen;
    final datos = DatosCiclo.de(_films, res);
    final vistas = datos.vistas;
    final ps = CicloService.participantes(c);
    final org = (c['profiles'] as Map?)?['nombre'];
    final creado = DateTime.tryParse('${c['creado_en'] ?? ''}')?.toLocal();
    final subtitulo = [
      if (org != null) 'Abierto por $org',
      if (creado != null) 'desde el ${fechaLarga(creado)}',
    ].join(' · ');

    final fav = datos.favorita;
    final masCom = datos.masComentada;
    // La más comentada solo se muestra si no es ya la favorita.
    final Map<String, dynamic>? extra =
        (masCom != null && (fav == null || masCom['id'] != fav['id']))
            ? masCom
            : null;

    return [
      // Cabecera
      Container(
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: context.linea),
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              esq.primaryContainer.withValues(alpha: 0.55),
              esq.surfaceContainerLow,
            ],
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.local_activity_outlined, size: 16, color: context.laton),
                const SizedBox(width: 6),
                Text(
                  'CICLO COMPLETADO',
                  style: t.labelSmall?.copyWith(
                    color: context.laton,
                    letterSpacing: 1.4,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(CicloService.titulo(c), style: t.headlineMedium),
            if (subtitulo.isNotEmpty) ...[
              const SizedBox(height: 4),
              Text(subtitulo, style: t.bodySmall),
            ],
            if (vistas.isNotEmpty) ...[
              const SizedBox(height: 16),
              SizedBox(
                height: 132,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: vistas.length,
                  separatorBuilder: (_, _) => const SizedBox(width: 10),
                  itemBuilder: (_, i) => GestureDetector(
                    onTap: () => _abrirPeliculaClub(vistas[i]),
                    child: Container(
                      width: 88,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(4),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.35),
                            blurRadius: 8,
                            offset: const Offset(0, 3),
                          ),
                        ],
                      ),
                      child: Poster(
                        ruta: posterDe(vistas[i]),
                        tamano: 'w342',
                      ),
                    ),
                  ),
                ),
              ),
            ],
            const SizedBox(height: 16),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final p in ps)
                  SocioLink(
                    userId: p.id,
                    clubId: widget.clubId,
                    child: Tooltip(
                      message: p.nombre,
                      child: AvatarSocio(p.nombre, radio: 15),
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
      const SizedBox(height: 14),

      // Cifras
      Row(
        children: [
          Expanded(
            child: _Dato(
              icono: Icons.movie_outlined,
              valor: '${vistas.length}',
              etiqueta: vistas.length == 1 ? 'Película vista' : 'Películas vistas',
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: _Dato(
              icono: Icons.star_outline,
              valor: datos.media == null ? '—' : formatoNota(datos.media!),
              etiqueta: 'Nota media',
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: _Dato(
              icono: Icons.chat_bubble_outline,
              valor: '${datos.numComentarios}',
              etiqueta: datos.numComentarios == 1 ? 'Comentario' : 'Comentarios',
            ),
          ),
        ],
      ),

      // Destacados
      if (fav != null || extra != null) ...[
        const SizedBox(height: 14),
        if (fav != null)
          _Destacado(
            etiqueta: 'LA FAVORITA DEL CICLO',
            icono: Icons.emoji_events_outlined,
            f: fav,
            alTocar: () => _abrirPeliculaClub(fav),
            detalle: Row(
              children: [
                Estrellas(datos.mediaFavorita ?? 0, tam: 15),
                const SizedBox(width: 8),
                Text(
                  '${formatoNota(datos.mediaFavorita ?? 0)} · '
                  '${datos.notasFavorita} ${datos.notasFavorita == 1 ? 'nota' : 'notas'}',
                  style: t.bodySmall,
                ),
              ],
            ),
          ),
        if (fav != null && extra != null) const SizedBox(height: 10),
        if (extra != null)
          _Destacado(
            etiqueta: 'LA MÁS COMENTADA',
            icono: Icons.forum_outlined,
            f: extra,
            alTocar: () => _abrirPeliculaClub(extra),
            detalle: Text(
              '${datos.comentariosMasComentada} '
              '${datos.comentariosMasComentada == 1 ? 'comentario' : 'comentarios'}',
              style: t.bodySmall,
            ),
          ),
      ],

      // Película a película
      const SizedBox(height: 26),
      Text('Lo visto y comentado', style: t.titleLarge),
      const SizedBox(height: 4),
      Text(
        'Toca una película para ver las notas y los comentarios del club.',
        style: t.bodySmall,
      ),
      if (!res.completo) ...[
        const SizedBox(height: 8),
        Text(
          'No se han podido cargar todas las notas y comentarios.',
          style: t.bodySmall?.copyWith(color: esq.error),
        ),
      ],
      const SizedBox(height: 12),
      if (vistas.isEmpty)
        Text(
          'Este ciclo no tiene películas vistas.',
          style: t.bodyMedium?.copyWith(color: context.apagado),
        ),
      for (final f in vistas)
        _TarjetaResumen(
          key: ValueKey('${f['id']}'),
          clubId: widget.clubId,
          f: f,
          r: res.de('${f['id']}'),
          nombres: res.nombres,
          alAbrir: () => _abrirPeliculaClub(f),
        ),
    ];
  }

  // ------------------------------------------------------------------
  /// Ciclo abierto: progreso, qué toca ahora (votar / ver la elegida),
  /// mi propuesta y las listas de pendientes y vistas.
  List<Widget> _cuerpoAbierto(Map<String, dynamic> c) {
    final t = Theme.of(context).textTheme;
    final pendientes = _films.where((f) => f['estado'] == 'propuesta').toList();
    final oficiales = _films.where((f) => f['estado'] == 'oficial').toList();
    final vistas = _films.where((f) => f['estado'] == 'vista').toList();
    final votando = _ronda != null;
    final yaPropuse = _films.any(
      (f) => f['propuesta_por'] == CicloService.miId && f['es_extra'] != true,
    );

    return [
      if (_films.isNotEmpty) ...[
        Text('Vistas: ${vistas.length} de ${_films.length}', style: t.bodyMedium),
        const SizedBox(height: 10),
        LinearProgressIndicator(
          value: vistas.length / _films.length,
          minHeight: 4,
        ),
        const SizedBox(height: 26),
      ],
      if (votando)
        ..._bloqueVotacion(c, pendientes)
      else if (oficiales.isNotEmpty)
        ..._bloqueElegida(oficiales)
      else
        ..._bloqueAbrir(c, pendientes),
      const SizedBox(height: 28),
      ..._miPropuesta(yaPropuse),
      if (!votando && pendientes.isNotEmpty) ...[
        const SizedBox(height: 28),
        Text('Propuestas por ver (${pendientes.length})', style: t.titleLarge),
        const SizedBox(height: 6),
        for (final f in pendientes)
          _FilaPelicula(
            clubId: widget.clubId,
            f: f,
            alTocar: () => _abrirFicha(f),
            derecha: _menuMia(f),
          ),
      ],
      if (vistas.isNotEmpty) ...[
        const SizedBox(height: 28),
        Text('Ya vistas', style: t.titleLarge),
        const SizedBox(height: 6),
        for (final f in vistas)
          _FilaPelicula(
            clubId: widget.clubId,
            f: f,
            alTocar: () => _abrirPeliculaClub(f),
            derecha: Icon(Icons.check_circle_outline, color: context.apagado),
          ),
      ],
    ];
  }

  /// Mi propuesta de este ciclo (una normal; más, canjeando en el carnet).
  List<Widget> _miPropuesta(bool yaPropuse) {
    final t = Theme.of(context).textTheme;
    if (yaPropuse) {
      return [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(Icons.check_circle, size: 20, color: context.laton),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                'Ya has hecho tu propuesta. Puedes cambiarla desde el menú ⋮ '
                'de tu película mientras no se haya elegido. Para añadir otra, '
                'canjea «Proponer una más» en tu carnet.',
                style: t.bodyMedium,
              ),
            ),
          ],
        ),
      ];
    }
    return [
      Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          border: Border.all(color: context.laton),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Todavía no has hecho tu propuesta.', style: t.titleSmall),
            const SizedBox(height: 4),
            Text(
              'Al proponer te apuntas a este ciclo.',
              style: t.bodySmall,
            ),
            if (widget.alIr != null) ...[
              const SizedBox(height: 12),
              FilledButton(
                onPressed: _buscarPelicula,
                child: const Text('Buscar película'),
              ),
            ],
          ],
        ),
      ),
    ];
  }

  List<Widget> _bloqueVotacion(
    Map<String, dynamic> c,
    List<Map<String, dynamic>> pendientes,
  ) {
    final t = Theme.of(context).textTheme;
    final usados = _mis.values.fold<int>(0, (a, b) => a + b);
    final restantes = _cupo - usados;
    final rondaId = _ronda!['id'] as String;
    final inicio = _ronda!['iniciada_por'] as String?;
    final quien = [
      for (final p in CicloService.participantes(c))
        if (p.id == inicio) p.nombre,
    ];
    final nombreInicio = quien.isEmpty ? null : quien.first;
    final puedeCerrar = inicio == CicloService.miId ||
        _admin ||
        (inicio == null && _gestiona);

    return [
      Text('Votación ${_ronda!['numero']}', style: t.titleLarge),
      if (nombreInicio != null) ...[
        const SizedBox(height: 2),
        Text('La inició $nombreInicio', style: t.bodySmall),
      ],
      const SizedBox(height: 12),
      Wrap(
        spacing: 6,
        runSpacing: 6,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          for (var i = 0; i < _cupo; i++)
            Icon(
              i < restantes
                  ? Icons.confirmation_number
                  : Icons.confirmation_number_outlined,
              color: context.laton,
              size: 28,
            ),
          const SizedBox(width: 6),
          Text('Te quedan $restantes de $_cupo votos', style: t.titleSmall),
        ],
      ),
      const SizedBox(height: 6),
      Text(
        'Puedes dar varios votos a la misma película. Un voto extra se '
        'canjea en tu carnet. Si votas, te apuntas al ciclo.',
        style: t.bodySmall,
      ),
      const SizedBox(height: 8),
      for (final f in pendientes)
        Builder(builder: (context) {
          final id = f['id'] as String;
          final mio = _mis[id] ?? 0;
          final menu = _menuMia(f);
          return _FilaPelicula(
            clubId: widget.clubId,
            f: f,
            alTocar: () => _abrirFicha(f),
            derecha: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                _ControlVotos(
                  valor: mio,
                  puedeBajar: !_trabajando && mio > 0,
                  puedeSubir: !_trabajando && restantes > 0,
                  alBajar: () => _ejecutar(
                    () => CicloService.votar(rondaId, id, mio - 1),
                  ),
                  alSubir: () => _ejecutar(
                    () => CicloService.votar(rondaId, id, mio + 1),
                  ),
                ),
                if (menu != null) menu,
              ],
            ),
          );
        }),
      const SizedBox(height: 20),
      if (puedeCerrar)
        FilledButton.icon(
          icon: const Icon(Icons.emoji_events_outlined),
          label: const Text('Cerrar votación y elegir'),
          onPressed: _trabajando
              ? null
              : () => _confirmar(
                    titulo: 'Cerrar la votación',
                    texto: 'Se cuentan los votos y la ganadora pasa a ser la '
                        'película elegida. Las demás siguen en este ciclo.',
                    boton: 'Cerrar y elegir',
                    accion: () => CicloService.cerrarRonda(rondaId),
                  ),
        )
      else
        Text(
          'La votación la cierra ${nombreInicio ?? 'quien la inició'}.',
          style: t.bodyMedium?.copyWith(color: context.apagado),
        ),
    ];
  }

  List<Widget> _bloqueElegida(List<Map<String, dynamic>> oficiales) {
    final t = Theme.of(context).textTheme;
    final f = oficiales.first;
    final puedeMarcar = _participo || _admin;
    return [
      Text('Película elegida', style: t.titleLarge),
      const SizedBox(height: 12),
      Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.surfaceContainerLow,
          border: Border.all(color: context.linea),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: 92,
              child: PeliLink(
                tmdbId: (f['tmdb_id'] as num).toInt(),
                clubId: widget.clubId,
                child: Poster(ruta: posterDe(f), tamano: 'w342'),
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  TituloPeli(
                    titulo: tituloDe(f),
                    tmdbId: (f['tmdb_id'] as num).toInt(),
                    clubId: widget.clubId,
                    style: t.headlineSmall,
                  ),
                  const SizedBox(height: 4),
                  _AutorLink(f: f, clubId: widget.clubId),
                  const SizedBox(height: 14),
                  if (puedeMarcar)
                    FilledButton.icon(
                      icon: const Icon(Icons.check),
                      label: const Text('Marcar como vista'),
                      onPressed: _trabajando ? null : () => _marcarVista(f),
                    ),
                  const SizedBox(height: 8),
                  OutlinedButton(
                    onPressed: () => _abrirPeliculaClub(f),
                    child: const Text('Abrir película'),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
      const SizedBox(height: 10),
      Text(
        puedeMarcar
            ? 'Cuando la veáis, márcala como vista. Después podréis puntuarla '
                'y abrir otra votación.'
            : 'Apúntate al ciclo para poder marcarla como vista.',
        style: t.bodySmall,
      ),
    ];
  }

  List<Widget> _bloqueAbrir(
    Map<String, dynamic> c,
    List<Map<String, dynamic>> pendientes,
  ) {
    final t = Theme.of(context).textTheme;
    final n = pendientes.length;
    return [
      Text('Cuando quedéis', style: t.titleLarge),
      const SizedBox(height: 8),
      if (n == 0)
        Text(
          'Aún no hay películas por ver. Cuando haya propuestas, cualquiera '
          'podrá iniciar la votación.',
          style: t.bodyMedium?.copyWith(color: context.apagado),
        )
      else ...[
        FilledButton.icon(
          icon: const Icon(Icons.how_to_vote),
          label: Text(n == 1 ? 'Elegir la última película' : 'Iniciar votación'),
          onPressed: _trabajando
              ? null
              : () => _ejecutar(
                    () => CicloService.abrirRonda(c['id'] as String),
                  ),
        ),
        const SizedBox(height: 8),
        Text(
          n == 1
              ? 'Solo queda una película: pasa directamente a ser la elegida.'
              : 'Se vota entre las $n películas por ver. Quien inicia la '
                  'votación es quien la cierra.',
          style: t.bodySmall,
        ),
      ],
    ];
  }
}

// ---------------------------------------------------------------------------
// Resumen de ciclo completado
// ---------------------------------------------------------------------------

/// Cifra grande con etiqueta (películas vistas, nota media, comentarios).
class _Dato extends StatelessWidget {
  final IconData icono;
  final String valor;
  final String etiqueta;

  const _Dato({
    required this.icono,
    required this.valor,
    required this.etiqueta,
  });

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 8),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: context.linea),
      ),
      child: Column(
        children: [
          Icon(icono, size: 18, color: context.laton),
          const SizedBox(height: 6),
          Text(valor, style: Tema.maquina(size: 26, color: context.laton)),
          const SizedBox(height: 2),
          Text(etiqueta, style: t.bodySmall, textAlign: TextAlign.center),
        ],
      ),
    );
  }
}

/// Película destacada del ciclo (favorita, más comentada).
class _Destacado extends StatelessWidget {
  final String etiqueta;
  final IconData icono;
  final Map<String, dynamic> f;
  final Widget detalle;
  final VoidCallback alTocar;

  const _Destacado({
    required this.etiqueta,
    required this.icono,
    required this.f,
    required this.detalle,
    required this.alTocar,
  });

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Material(
      color: Theme.of(context).colorScheme.surfaceContainerLow,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: context.laton.withValues(alpha: 0.6)),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: alTocar,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            children: [
              SizedBox(width: 46, child: Poster(ruta: posterDe(f))),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(icono, size: 14, color: context.laton),
                        const SizedBox(width: 5),
                        Text(
                          etiqueta,
                          style: t.labelSmall?.copyWith(
                            color: context.laton,
                            letterSpacing: 1.1,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      tituloConAnio(f),
                      style: t.titleMedium,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 4),
                    detalle,
                  ],
                ),
              ),
              Icon(Icons.chevron_right, color: context.apagado),
            ],
          ),
        ),
      ),
    );
  }
}

/// Película vista del ciclo: nota media y, al tocarla, quién la vio y los
/// comentarios del club (los spoilers se muestran tapados).
class _TarjetaResumen extends StatefulWidget {
  final String clubId;
  final Map<String, dynamic> f;
  final ResumenPelicula r;
  final Map<String, String> nombres;
  final VoidCallback alAbrir;

  const _TarjetaResumen({
    super.key,
    required this.clubId,
    required this.f,
    required this.r,
    required this.nombres,
    required this.alAbrir,
  });

  @override
  State<_TarjetaResumen> createState() => _TarjetaResumenState();
}

class _TarjetaResumenState extends State<_TarjetaResumen> {
  bool _abierta = false;
  final Set<String> _reveladas = {};

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final f = widget.f;
    final r = widget.r;
    final media = r.media;

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Material(
        color: Theme.of(context).colorScheme.surfaceContainerLow,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(color: context.linea),
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            InkWell(
              onTap: () => setState(() => _abierta = !_abierta),
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(
                      width: 56,
                      child: PeliLink(
                        tmdbId: (f['tmdb_id'] as num).toInt(),
                        clubId: widget.clubId,
                        child: Poster(ruta: posterDe(f)),
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          TituloPeli(
                            titulo: tituloConAnio(f),
                            tmdbId: (f['tmdb_id'] as num).toInt(),
                            clubId: widget.clubId,
                            style: t.titleMedium,
                            maxLines: 2,
                          ),
                          const SizedBox(height: 2),
                          _AutorLink(f: f, clubId: widget.clubId),
                          const SizedBox(height: 8),
                          if (media != null)
                            Row(
                              children: [
                                Estrellas(media, tam: 16),
                                const SizedBox(width: 8),
                                Text(
                                  '${formatoNota(media)} · '
                                  '${r.numNotas} ${r.numNotas == 1 ? 'nota' : 'notas'}',
                                  style: t.bodySmall,
                                ),
                              ],
                            )
                          else
                            Text('Sin notas todavía', style: t.bodySmall),
                          if (r.vistaPor.isNotEmpty) ...[
                            const SizedBox(height: 4),
                            Text(
                              'Vista por ${r.vistaPor.length} '
                              '${r.vistaPor.length == 1 ? 'socio' : 'socios'}'
                              '${r.comentarios.isEmpty ? '' : ' · ${r.comentarios.length} ${r.comentarios.length == 1 ? 'comentario' : 'comentarios'}'}',
                              style: t.bodySmall,
                            ),
                          ],
                        ],
                      ),
                    ),
                    AnimatedRotation(
                      turns: _abierta ? 0.5 : 0,
                      duration: const Duration(milliseconds: 200),
                      child: Icon(Icons.expand_more, color: context.apagado),
                    ),
                  ],
                ),
              ),
            ),
            AnimatedSize(
              duration: const Duration(milliseconds: 220),
              curve: Curves.easeOut,
              alignment: Alignment.topCenter,
              child: _abierta
                  ? _detalle(context)
                  : const SizedBox(width: double.infinity),
            ),
          ],
        ),
      ),
    );
  }

  Widget _detalle(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final r = widget.r;
    final comentarios = r.comentarios;
    final soloNota = [
      for (final x in r.resenas)
        if (x.texto == null && x.nota != null) x,
    ];
    final vistoPor = [
      for (final id in r.vistaPor) widget.nombres[id] ?? '?',
    ];

    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Divider(),
          const SizedBox(height: 10),
          if (vistoPor.isNotEmpty)
            Text('Han visto: ${vistoPor.join(', ')}', style: t.bodySmall),
          if (comentarios.isEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: Text(
                'Nadie ha dejado comentarios todavía.',
                style: t.bodyMedium?.copyWith(color: context.apagado),
              ),
            ),
          for (final x in comentarios) _comentario(context, x),
          if (soloNota.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Text(
                'También puntuaron: '
                '${soloNota.map((x) => '${x.nombre} ${x.nota}★').join(' · ')}',
                style: t.bodySmall,
              ),
            ),
          const SizedBox(height: 14),
          OutlinedButton.icon(
            icon: const Icon(Icons.movie_outlined, size: 18),
            label: const Text('Abrir película'),
            onPressed: widget.alAbrir,
          ),
        ],
      ),
    );
  }

  Widget _comentario(BuildContext context, ResenaCiclo x) {
    final t = Theme.of(context).textTheme;
    final tapado = x.spoiler && !_reveladas.contains(x.userId);
    return Padding(
      padding: const EdgeInsets.only(top: 14),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SocioLink(
            userId: x.userId,
            clubId: widget.clubId,
            child: AvatarSocio(x.nombre, radio: 14),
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
                        userId: x.userId,
                        clubId: widget.clubId,
                        child: Text(
                          x.nombre,
                          style: t.titleSmall,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ),
                    if (x.nota != null) ...[
                      const SizedBox(width: 8),
                      Estrellas(x.nota!.toDouble(), tam: 14),
                    ],
                  ],
                ),
                const SizedBox(height: 4),
                if (tapado)
                  InkWell(
                    borderRadius: BorderRadius.circular(8),
                    onTap: () => setState(() => _reveladas.add(x.userId)),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: context.linea),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.visibility_off_outlined,
                            size: 16,
                            color: context.apagado,
                          ),
                          const SizedBox(width: 8),
                          Text(
                            'Contiene spoilers · toca para mostrar',
                            style: t.bodySmall,
                          ),
                        ],
                      ),
                    ),
                  )
                else
                  Text(x.texto ?? '', style: t.bodyMedium),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Piezas
// ---------------------------------------------------------------------------

/// Fila de película: póster pequeño, título, autor y algo a la derecha.
class _FilaPelicula extends StatelessWidget {
  final String clubId;
  final Map<String, dynamic> f;
  final VoidCallback? alTocar;
  final Widget? derecha;

  const _FilaPelicula({
    required this.clubId,
    required this.f,
    this.alTocar,
    this.derecha,
  });

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return InkWell(
      onTap: alTocar,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Row(
          children: [
            SizedBox(width: 48, child: Poster(ruta: posterDe(f))),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    tituloConAnio(f),
                    style: t.titleMedium,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 2),
                  _AutorLink(f: f, clubId: clubId),
                ],
              ),
            ),
            if (derecha != null) ...[
              const SizedBox(width: 8),
              derecha!,
            ],
          ],
        ),
      ),
    );
  }
}

/// Botones para repartir votos: - n +
class _ControlVotos extends StatelessWidget {
  final int valor;
  final bool puedeBajar;
  final bool puedeSubir;
  final VoidCallback alBajar;
  final VoidCallback alSubir;

  const _ControlVotos({
    required this.valor,
    required this.puedeBajar,
    required this.puedeSubir,
    required this.alBajar,
    required this.alSubir,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        IconButton(
          tooltip: 'Quitar un voto',
          iconSize: 28,
          icon: const Icon(Icons.remove_circle_outline),
          onPressed: puedeBajar ? alBajar : null,
        ),
        SizedBox(
          width: 22,
          child: Text(
            '$valor',
            textAlign: TextAlign.center,
            style: Tema.maquina(
              size: 22,
              color: valor > 0 ? context.laton : context.apagado,
            ),
          ),
        ),
        IconButton(
          tooltip: 'Dar un voto',
          iconSize: 28,
          icon: const Icon(Icons.add_circle_outline),
          onPressed: puedeSubir ? alSubir : null,
        ),
      ],
    );
  }
}

/// "Propuesta de X": el nombre lleva al perfil del socio.
class _AutorLink extends StatelessWidget {
  final Map<String, dynamic> f;
  final String clubId;

  const _AutorLink({required this.f, required this.clubId});

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final id = f['propuesta_por'];
    final texto = 'Propuesta de ${autorDe(f)}';
    if (id == null) return Text(texto, style: t.bodySmall);
    return SocioLink(
      userId: '$id',
      clubId: clubId,
      child: Text(
        texto,
        style: t.bodySmall?.copyWith(
          decoration: TextDecoration.underline,
          decorationStyle: TextDecorationStyle.dotted,
          decorationColor: context.apagado,
        ),
      ),
    );
  }
}

import 'package:material_ui/material_ui.dart';

import 'ciclo_detalle_page.dart';
import 'ciclo_resumen.dart';
import 'ciclo_service.dart';
import 'componentes.dart';
import 'pelicula_enlace.dart';
import 'tema.dart';

/// Todos los ciclos del club: los abiertos (puede haber varios a la vez,
/// cualquier socio se apunta y propone) y los ya completados. Desde aquí se
/// crea uno nuevo.
class CicloPage extends StatefulWidget {
  final String clubId;

  /// Cambia de pestaña en la barra inferior (1 = Buscar).
  final void Function(int)? alIr;

  const CicloPage({super.key, required this.clubId, this.alIr});

  @override
  State<CicloPage> createState() => _CicloPageState();
}

class _CicloPageState extends State<CicloPage> implements Recargable {
  bool _cargando = true;
  String? _error;
  List<Map<String, dynamic>> _ciclos = [];
  Map<String, List<Map<String, dynamic>>> _films = {};
  ResumenCiclos _resumen = const ResumenCiclos({});

  @override
  void initState() {
    super.initState();
    recargar();
  }

  @override
  Future<void> recargar() async {
    try {
      final ciclos = await CicloService.ciclos(widget.clubId);
      final pelis = await CicloService.peliculasDeCiclos(widget.clubId);
      final films = <String, List<Map<String, dynamic>>>{};
      for (final f in pelis) {
        films.putIfAbsent('${f['ciclo_id']}', () => []).add(f);
      }
      if (!mounted) return;
      setState(() {
        _ciclos = ciclos;
        _films = films;
        _error = null;
        _cargando = false;
      });

      // Notas de los ciclos completados (no bloquea la lista).
      final cerradas = <Map<String, dynamic>>[
        for (final c in ciclos.where((c) => c['estado'] == 'cerrado'))
          ...(films['${c['id']}'] ?? const <Map<String, dynamic>>[]),
      ];
      final resumen = await ResumenService.cargar(widget.clubId, cerradas);
      if (!mounted) return;
      setState(() => _resumen = resumen);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = CicloService.mensaje(e);
        _cargando = false;
      });
    }
  }

  Future<void> _abrir(String cicloId) async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => CicloDetallePage(
          clubId: widget.clubId,
          cicloId: cicloId,
          alIr: widget.alIr,
        ),
      ),
    );
    if (mounted) recargar();
  }

  /// Crea un ciclo abierto. Solo se pide, si se quiere, un nombre: el resto
  /// de socios se apunta cuando quiera.
  Future<void> _nuevo() async {
    final ctrl = TextEditingController();
    final nombre = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Nuevo ciclo'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Quien quiera se apunta y propone su película. Puedes ponerle '
              'nombre ahora o más tarde.',
              style: Theme.of(ctx).textTheme.bodyMedium,
            ),
            const SizedBox(height: 14),
            TextField(
              controller: ctrl,
              autofocus: true,
              maxLength: 40,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(labelText: 'Nombre (opcional)'),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, ctrl.text),
            child: const Text('Crear ciclo'),
          ),
        ],
      ),
    );
    if (nombre == null || !mounted) return;
    try {
      final id = await CicloService.crearCiclo(widget.clubId);
      if (nombre.trim().isNotEmpty) {
        try {
          await CicloService.renombrar(id, nombre);
        } catch (_) {
          // El ciclo ya existe; el nombre se puede poner después.
        }
      }
      if (!mounted) return;
      await recargar();
      if (mounted) _abrir(id);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(CicloService.mensaje(e))),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Ciclos'),
        automaticallyImplyLeading: false,
        actions: [
          IconButton(
            tooltip: 'Nuevo ciclo',
            icon: const Icon(Icons.add),
            onPressed: _cargando ? null : _nuevo,
          ),
        ],
      ),
      body: _cuerpo(),
    );
  }

  Widget _titulo(TextTheme t, String texto, int n) {
    return Row(
      children: [
        Text(texto, style: t.titleLarge),
        const SizedBox(width: 10),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 2),
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.surfaceContainerHigh,
            borderRadius: BorderRadius.circular(10),
          ),
          child: Text('$n', style: t.labelMedium),
        ),
      ],
    );
  }

  Widget _cuerpo() {
    if (_cargando) return const Center(child: CircularProgressIndicator());
    if (_error != null) {
      return ErrorVista(mensaje: _error!, alReintentar: recargar);
    }
    final t = Theme.of(context).textTheme;
    if (_ciclos.isEmpty) {
      return Vacio(
        icono: Icons.theaters_outlined,
        titulo: 'Todavía no hay ningún ciclo',
        texto: 'Un ciclo agrupa las películas que proponéis. Quien quiera se '
            'apunta y propone la suya; cuando quedéis, votáis cuál ver. '
            'Se cierra solo al verlas todas.',
        accion: FilledButton.icon(
          icon: const Icon(Icons.add),
          label: const Text('Crear el primer ciclo'),
          onPressed: _nuevo,
        ),
      );
    }

    final activos = _ciclos.where((c) => c['estado'] != 'cerrado').toList();
    final cerrados = _ciclos.where((c) => c['estado'] == 'cerrado').toList();

    // Cifras globales de los ciclos completados.
    var vistasTotal = 0;
    var suma = 0;
    var notas = 0;
    // Una sola vez cada película, aunque se haya visto en dos ciclos.
    final todas = <int, Map<String, dynamic>>{};
    for (final c in cerrados) {
      final d = DatosCiclo.de(
        _films['${c['id']}'] ?? const <Map<String, dynamic>>[],
        _resumen,
      );
      vistasTotal += d.vistas.length;
      suma += d.sumaNotas;
      notas += d.numNotas;
      for (final f in d.vistas) {
        todas[(f['tmdb_id'] as num).toInt()] = f;
      }
    }

    // En cuántos ciclos participa cada socio (abiertos y completados).
    final participaciones = <String, int>{};
    for (final c in _ciclos) {
      for (final p in CicloService.participantes(c)) {
        participaciones.update(p.nombre, (n) => n + 1, ifAbsent: () => 1);
      }
    }
    final activosTop = participaciones.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));

    return RefreshIndicator(
      onRefresh: recargar,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        children: [
          if (cerrados.isNotEmpty) ...[
            _EstadisticasClub(
              clubId: widget.clubId,
              peliculas: todas.values.toList(),
              resumen: _resumen,
              socios: activosTop.take(3).toList(),
              completados: cerrados.length,
              vistas: vistasTotal,
              media: notas == 0 ? null : suma / notas,
            ),
            const SizedBox(height: 22),
          ],
          _titulo(t, 'Abiertos', activos.length),
          const SizedBox(height: 12),
          if (activos.isEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      'No hay ningún ciclo abierto.',
                      style: t.bodyMedium?.copyWith(color: context.apagado),
                    ),
                  ),
                  FilledButton.icon(
                    icon: const Icon(Icons.add),
                    label: const Text('Nuevo ciclo'),
                    onPressed: _nuevo,
                  ),
                ],
              ),
            ),
          for (final c in activos)
            _TarjetaActiva(
              clubId: widget.clubId,
              ciclo: c,
              films: _films['${c['id']}'] ?? const [],
              alTocar: () => _abrir(c['id'] as String),
            ),
          if (cerrados.isNotEmpty) ...[
            const SizedBox(height: 24),
            _titulo(t, 'Completados', cerrados.length),
            const SizedBox(height: 12),
            for (final c in cerrados)
              _TarjetaCompletada(
                clubId: widget.clubId,
                ciclo: c,
                films: _films['${c['id']}'] ?? const [],
                resumen: _resumen,
                alTocar: () => _abrir(c['id'] as String),
              ),
          ],
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Cifras del club
// ---------------------------------------------------------------------------

class _EstadisticasClub extends StatelessWidget {
  final String clubId;
  final List<Map<String, dynamic>> peliculas;
  final ResumenCiclos resumen;

  /// Los que más participan: nombre y número de ciclos.
  final List<MapEntry<String, int>> socios;
  final int completados;
  final int vistas;
  final double? media;

  const _EstadisticasClub({
    required this.clubId,
    required this.peliculas,
    required this.resumen,
    required this.socios,
    required this.completados,
    required this.vistas,
    required this.media,
  });

  @override
  Widget build(BuildContext context) {
    // Las tres mejor puntuadas; en empate, la que tiene más notas.
    final puntuadas = <(Map<String, dynamic>, double, int)>[];
    for (final f in peliculas) {
      final d = DatosCiclo.de([f], resumen);
      final m = d.media?.toDouble();
      if (m != null) puntuadas.add((f, m, d.numNotas));
    }
    puntuadas.sort((a, b) {
      final porNota = b.$2.compareTo(a.$2);
      return porNota != 0 ? porNota : b.$3.compareTo(a.$3);
    });
    final favoritas = puntuadas.take(3).toList();

    return Container(
      padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 8),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: context.linea),
      ),
      child: Column(
        children: [
          _cifras(context),
          Divider(height: 18, color: context.linea),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (favoritas.isNotEmpty)
                Expanded(
                  child: _bloque(context, 'Favoritas', [
                    for (final (f, nota, _) in favoritas) _pelicula(context, f, nota),
                  ]),
                ),
              Expanded(
                child: _bloque(context, 'Más participan', [
                  for (final s in socios) _socio(context, s.key, s.value),
                ]),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _bloque(BuildContext context, String titulo, List<Widget> elementos) {
    return Column(
      children: [
        Text(
          titulo,
          style: Theme.of(context)
              .textTheme
              .labelMedium
              ?.copyWith(color: context.apagado),
        ),
        const SizedBox(height: 6),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final e in elementos)
              Flexible(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 3),
                  child: SizedBox(width: 48, child: e),
                ),
              ),
          ],
        ),
      ],
    );
  }

  Widget _pelicula(
    BuildContext context,
    Map<String, dynamic> f,
    double nota,
  ) {
    return Column(
      children: [
        PeliLink(
          tmdbId: (f['tmdb_id'] as num).toInt(),
          clubId: clubId,
          child: Poster(ruta: posterDe(f)),
        ),
        const SizedBox(height: 3),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.star, size: 12, color: context.laton),
            const SizedBox(width: 2),
            Text(formatoNota(nota), style: Theme.of(context).textTheme.labelSmall),
          ],
        ),
      ],
    );
  }

  Widget _socio(BuildContext context, String nombre, int ciclos) {
    final t = Theme.of(context).textTheme;
    return Column(
      children: [
        AvatarSocio(nombre, radio: 20),
        const SizedBox(height: 4),
        Text(
          nombre,
          style: t.labelSmall,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        Text(
          ciclos == 1 ? '1 ciclo' : '$ciclos ciclos',
          style: t.bodySmall,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
      ],
    );
  }

  Widget _cifras(BuildContext context) {
    final t = Theme.of(context).textTheme;
    Widget cifra(String valor, String etiqueta) => Expanded(
          child: Column(
            children: [
              Text(valor, style: Tema.maquina(size: 24, color: context.laton)),
              Text(etiqueta, style: t.bodySmall, textAlign: TextAlign.center),
            ],
          ),
        );
    return Row(
      children: [
        cifra('$completados', completados == 1 ? 'Ciclo' : 'Ciclos'),
        cifra('$vistas', vistas == 1 ? 'Película' : 'Películas'),
        cifra(media == null ? '—' : formatoNota(media!), 'Nota media'),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// Tarjeta de un ciclo abierto (estilo entrada de cine)
// ---------------------------------------------------------------------------

class _TarjetaActiva extends StatelessWidget {
  final String clubId;
  final Map<String, dynamic> ciclo;
  final List<Map<String, dynamic>> films;
  final VoidCallback alTocar;

  const _TarjetaActiva({
    required this.clubId,
    required this.ciclo,
    required this.films,
    required this.alTocar,
  });

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final esq = Theme.of(context).colorScheme;
    final ps = CicloService.participantes(ciclo);
    final participo = CicloService.participo(ciclo);
    final org = (ciclo['profiles'] as Map?)?['nombre'];
    final vistas = films.where((f) => f['estado'] == 'vista').length;
    // Si ya hay una película elegida pendiente de ver, se avisa en la etiqueta.
    final hayElegida = films.any((f) => f['estado'] == 'oficial');
    final minis = films.take(5).toList();

    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Material(
        color: esq.surfaceContainerLow,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(color: context.linea),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: alTocar,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            CicloService.titulo(ciclo),
                            style: t.headlineSmall,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 9,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: hayElegida ? esq.secondaryContainer : null,
                            borderRadius: BorderRadius.circular(4),
                            border: Border.all(color: context.laton),
                          ),
                          child: Text(
                            hayElegida ? 'Toca ver' : 'Abierto',
                            style: t.labelSmall?.copyWith(
                              color: hayElegida
                                  ? esq.onSecondaryContainer
                                  : context.laton,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ],
                    ),
                    if (org != null) ...[
                      const SizedBox(height: 2),
                      Text('Iniciado por $org', style: t.bodySmall),
                    ],
                    const SizedBox(height: 14),
                    if (minis.isEmpty)
                      Container(
                        height: 64,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: context.linea),
                        ),
                        child: Text(
                          'Aún sin propuestas',
                          style: t.bodySmall,
                        ),
                      )
                    else
                      SizedBox(
                        height: 78,
                        child: ListView.separated(
                          scrollDirection: Axis.horizontal,
                          physics: const NeverScrollableScrollPhysics(),
                          itemCount: minis.length,
                          separatorBuilder: (_, _) => const SizedBox(width: 8),
                          itemBuilder: (_, i) => SizedBox(
                            width: 52,
                            child: PeliLink(
                              tmdbId: (minis[i]['tmdb_id'] as num).toInt(),
                              clubId: clubId,
                              child: Opacity(
                                opacity:
                                    minis[i]['estado'] == 'vista' ? 0.55 : 1,
                                child: Poster(ruta: posterDe(minis[i])),
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              // Perforación de la entrada
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: SizedBox(
                  height: 2,
                  width: double.infinity,
                  child: CustomPaint(painter: Perforacion(context.linea)),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        _Avatares(nombres: [for (final p in ps) p.nombre]),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                ps.length == 1
                                    ? '1 participante'
                                    : '${ps.length} participantes',
                                style: t.bodySmall,
                              ),
                              // Solo se marca si participas.
                              if (participo)
                                Row(
                                  children: [
                                    Icon(
                                      Icons.check_circle,
                                      size: 14,
                                      color: context.laton,
                                    ),
                                    const SizedBox(width: 4),
                                    Flexible(
                                      child: Text(
                                        'Participas',
                                        style: t.labelSmall?.copyWith(
                                          color: context.laton,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                            ],
                          ),
                        ),
                        if (films.isNotEmpty)
                          Text(
                            '$vistas/${films.length}',
                            style: Tema.maquina(size: 18, color: context.laton),
                          ),
                      ],
                    ),
                    if (films.isNotEmpty) ...[
                      const SizedBox(height: 10),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(3),
                        child: LinearProgressIndicator(
                          value: vistas / films.length,
                          minHeight: 5,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Tarjeta de un ciclo completado (archivo con collage de pósters y nota)
// ---------------------------------------------------------------------------

class _TarjetaCompletada extends StatelessWidget {
  final String clubId;
  final Map<String, dynamic> ciclo;
  final List<Map<String, dynamic>> films;
  final ResumenCiclos resumen;
  final VoidCallback alTocar;

  const _TarjetaCompletada({
    required this.clubId,
    required this.ciclo,
    required this.films,
    required this.resumen,
    required this.alTocar,
  });

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final ps = CicloService.participantes(ciclo);
    final d = DatosCiclo.de(films, resumen);
    final media = d.media;
    final fav = d.favorita;
    final n = d.vistas.length;

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Material(
        color: Theme.of(context).colorScheme.surfaceContainerLow,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(color: context.linea),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: alTocar,
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                _Collage(films: d.vistas),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              CicloService.titulo(ciclo),
                              style: t.headlineSmall,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          Icon(Icons.chevron_right, color: context.apagado),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Row(
                        children: [
                          Icon(
                            Icons.check_circle_outline,
                            size: 15,
                            color: context.apagado,
                          ),
                          const SizedBox(width: 5),
                          if (media != null) ...[
                            Icon(Icons.star, size: 16, color: context.laton),
                            const SizedBox(width: 3),
                            Text(
                              formatoNota(media),
                              style: t.titleSmall?.copyWith(color: context.laton),
                            ),
                            Text('  ·  ', style: t.bodySmall),
                          ],
                          Text(
                            n == 1 ? '1 película' : '$n películas',
                            style: t.bodySmall,
                          ),
                        ],
                      ),
                      if (fav != null) ...[
                        const SizedBox(height: 6),
                        Row(
                          children: [
                            Text('Favorita: ', style: t.bodySmall),
                            Flexible(
                              child: TituloPeli(
                                titulo: tituloDe(fav),
                                tmdbId: (fav['tmdb_id'] as num).toInt(),
                                clubId: clubId,
                                style: t.bodySmall,
                                maxLines: 1,
                              ),
                            ),
                          ],
                        ),
                      ],
                      const SizedBox(height: 10),
                      _Avatares(nombres: [for (final p in ps) p.nombre]),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Hasta tres pósters solapados con un ligero giro.
class _Collage extends StatelessWidget {
  final List<Map<String, dynamic>> films;

  const _Collage({required this.films});

  @override
  Widget build(BuildContext context) {
    final lista = films.take(3).toList();
    final cuenta = lista.isEmpty ? 1 : lista.length;
    const ancho = 56.0;
    const paso = 20.0;
    return SizedBox(
      width: ancho + (cuenta - 1) * paso + 6,
      height: 104,
      child: Stack(
        children: [
          for (var i = 0; i < cuenta; i++)
            Positioned(
              left: i * paso,
              top: i.isEven ? 10.0 : 2.0,
              child: Transform.rotate(
                angle: (i - (cuenta - 1) / 2) * 0.08,
                child: Container(
                  width: ancho,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(4),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.35),
                        blurRadius: 6,
                        offset: const Offset(0, 2),
                      ),
                    ],
                  ),
                  child: Poster(
                    ruta: lista.isEmpty ? null : posterDe(lista[i]),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Avatares solapados (máximo 5) con "+n" si hay más.
class _Avatares extends StatelessWidget {
  final List<String> nombres;

  const _Avatares({required this.nombres});

  @override
  Widget build(BuildContext context) {
    const radio = 14.0;
    const paso = 22.0;
    final visibles = nombres.take(5).toList();
    final extra = nombres.length - visibles.length;
    final fondo = Theme.of(context).colorScheme.surfaceContainerLow;
    final total = visibles.length + (extra > 0 ? 1 : 0);
    if (total == 0) return const SizedBox.shrink();
    return SizedBox(
      width: paso * (total - 1) + radio * 2 + 2,
      height: radio * 2 + 2,
      child: Stack(
        children: [
          for (var i = 0; i < visibles.length; i++)
            Positioned(
              left: i * paso,
              child: CircleAvatar(
                radius: radio + 1,
                backgroundColor: fondo,
                child: AvatarSocio(visibles[i], radio: radio),
              ),
            ),
          if (extra > 0)
            Positioned(
              left: visibles.length * paso,
              child: CircleAvatar(
                radius: radio + 1,
                backgroundColor: fondo,
                child: CircleAvatar(
                  radius: radio,
                  backgroundColor: Theme.of(context).colorScheme.surfaceContainerHigh,
                  child: Text('+$extra', style: Theme.of(context).textTheme.labelSmall),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

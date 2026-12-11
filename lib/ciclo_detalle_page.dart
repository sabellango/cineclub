import 'package:material_ui/material_ui.dart';

import 'ciclo_service.dart';
import 'club_pelicula_page.dart';
import 'componentes.dart';
import 'ficha_pelicula_page.dart';
import 'tema.dart';

/// Un ciclo concreto:
///   propuestas -> en marcha (votaciones hasta ver todas) -> completado
/// Lo gestiona su organizador (o el admin); los participantes proponen y
/// votan; el resto del club puede consultarlo.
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
      if (ciclo['estado'] == 'en_curso') {
        ronda = await CicloService.rondaAbierta(widget.cicloId);
        if (ronda != null) {
          mis = await CicloService.misVotos(ronda['id'] as String);
          cupo = await CicloService.cupo(ronda['id'] as String);
        }
      }
      if (!mounted) return;
      setState(() {
        _admin = admin;
        _ciclo = ciclo;
        _films = films;
        _ronda = ronda;
        _mis = mis;
        _cupo = cupo;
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

  /// Hoja para añadir socios que aún no participan en este ciclo.
  Future<void> _anadirParticipante() async {
    final c = _ciclo!;
    final ya = CicloService.participantes(c).map((p) => p.id).toSet();
    List<Map<String, dynamic>> miembros;
    try {
      miembros = await CicloService.miembros(widget.clubId);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(CicloService.mensaje(e))),
      );
      return;
    }
    final libres = miembros.where((m) => !ya.contains(m['user_id'])).toList();
    if (!mounted) return;
    if (libres.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Ya participan todos los socios')),
      );
      return;
    }
    final elegido = await showModalBottomSheet<String>(
      context: context,
      useSafeArea: true,
      builder: (ctx) => ListView(
        shrinkWrap: true,
        padding: const EdgeInsets.fromLTRB(8, 4, 8, 20),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
            child: Text(
              'Añadir al ciclo ${c['numero']}',
              style: Theme.of(ctx).textTheme.titleLarge,
            ),
          ),
          for (final m in libres)
            ListTile(
              leading: AvatarSocio(
                '${(m['profiles'] as Map?)?['nombre'] ?? '?'}',
              ),
              title: Text('${(m['profiles'] as Map?)?['nombre'] ?? '?'}'),
              onTap: () => Navigator.pop(ctx, m['user_id'] as String),
            ),
        ],
      ),
    );
    if (elegido == null) return;
    await _ejecutar(
      () => CicloService.anadirParticipante(c['id'] as String, elegido),
    );
  }

  @override
  Widget build(BuildContext context) {
    final n = _ciclo?['numero'];
    return Scaffold(
      appBar: AppBar(title: Text(n == null ? 'Ciclo' : 'Ciclo $n')),
      body: _cuerpo(),
    );
  }

  Widget _cuerpo() {
    if (_cargando) return const Center(child: CircularProgressIndicator());
    if (_error != null) {
      return ErrorVista(mensaje: _error!, alReintentar: recargar);
    }
    final c = _ciclo!;
    final estado = c['estado'];
    final fase = estado == 'cerrado' ? 3 : (estado == 'propuestas' ? 0 : 1);
    final List<Widget> cuerpo = switch (estado) {
      'propuestas' => _fasePropuestas(c),
      'en_curso' => _faseEnMarcha(c),
      _ => _faseCerrado(),
    };
    return RefreshIndicator(
      onRefresh: recargar,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        children: [
          _Fases(fase),
          const SizedBox(height: 22),
          ..._cabecera(c),
          const SizedBox(height: 22),
          ...cuerpo,
        ],
      ),
    );
  }

  // ------------------------------------------------------------------
  List<Widget> _cabecera(Map<String, dynamic> c) {
    final t = Theme.of(context).textTheme;
    final ps = CicloService.participantes(c);
    final org = (c['profiles'] as Map?)?['nombre'];
    final puedeAnadir = _gestiona && c['estado'] != 'cerrado';
    return [
      if (org != null)
        Text('Organiza $org', style: t.bodyMedium?.copyWith(color: context.apagado)),
      const SizedBox(height: 10),
      Wrap(
        spacing: 8,
        runSpacing: 8,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          for (final p in ps)
            Tooltip(message: p.nombre, child: AvatarSocio(p.nombre)),
          if (puedeAnadir)
            ActionChip(
              avatar: const Icon(Icons.person_add_alt, size: 18),
              label: const Text('Añadir'),
              onPressed: _trabajando ? null : _anadirParticipante,
            ),
        ],
      ),
      const SizedBox(height: 8),
      Text(
        _participo
            ? '${ps.length} participantes · tú entre ellos'
            : '${ps.length} participantes · tú no participas, solo consultas',
        style: t.bodySmall,
      ),
    ];
  }

  // ------------------------------------------------------------------
  List<Widget> _faseCerrado() {
    final t = Theme.of(context).textTheme;
    final vistas = _films.where((f) => f['estado'] == 'vista').toList();
    return [
      Text('Ciclo completado', style: t.headlineSmall),
      const SizedBox(height: 8),
      Text(
        'Se han visto todas las películas propuestas.',
        style: t.bodyMedium?.copyWith(color: context.apagado),
      ),
      const SizedBox(height: 22),
      if (vistas.isNotEmpty) Text('Películas vistas', style: t.titleLarge),
      for (final f in vistas)
        _FilaPelicula(
          f: f,
          alTocar: () => _abrirPeliculaClub(f),
          derecha: Icon(Icons.check_circle_outline, color: context.apagado),
        ),
    ];
  }

  // ------------------------------------------------------------------
  List<Widget> _fasePropuestas(Map<String, dynamic> c) {
    final t = Theme.of(context).textTheme;
    final yaPropuse = _films.any(
      (f) => f['propuesta_por'] == CicloService.miId && f['es_extra'] != true,
    );
    return [
      Text(
        'Cada participante propone una película. Cuando estén todas, '
        '${_gestiona ? 'empiezas' : 'el organizador empieza'} el ciclo y se '
        'votarán hasta verlas todas.',
        style: t.bodyMedium?.copyWith(color: context.apagado),
      ),
      const SizedBox(height: 18),
      if (!_participo)
        Text(
          'No participas en este ciclo. Si quieres entrar, pídeselo al '
          'organizador.',
          style: t.titleSmall,
        )
      else if (yaPropuse)
        Row(
          children: [
            Icon(Icons.check_circle, size: 20, color: context.laton),
            const SizedBox(width: 8),
            Text('Ya has hecho tu propuesta.', style: t.titleSmall),
          ],
        )
      else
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
      const SizedBox(height: 26),
      Text('Propuestas (${_films.length})', style: t.titleLarge),
      const SizedBox(height: 6),
      if (_films.isEmpty)
        Text(
          'Aún no hay ninguna.',
          style: t.bodyMedium?.copyWith(color: context.apagado),
        ),
      for (final f in _films)
        _FilaPelicula(f: f, alTocar: () => _abrirFicha(f)),
      const SizedBox(height: 20),
      if (_gestiona) ...[
        FilledButton.icon(
          icon: const Icon(Icons.play_arrow),
          label: const Text('Empezar ciclo'),
          onPressed: (_trabajando || _films.length < 2)
              ? null
              : () => _confirmar(
                    titulo: 'Empezar el ciclo',
                    texto: 'Se cierran las propuestas. Después solo se podrá '
                        'añadir una película canjeando "Proponer una más".',
                    boton: 'Empezar',
                    accion: () => CicloService.empezarCiclo(c['id'] as String),
                  ),
        ),
        if (_films.length < 2) ...[
          const SizedBox(height: 8),
          Text('Hacen falta al menos 2 propuestas.', style: t.bodySmall),
        ],
      ] else
        Text(
          'El organizador empezará el ciclo cuando estén las propuestas.',
          style: t.bodyMedium?.copyWith(color: context.apagado),
        ),
    ];
  }

  // ------------------------------------------------------------------
  List<Widget> _faseEnMarcha(Map<String, dynamic> c) {
    final t = Theme.of(context).textTheme;
    final pendientes = _films.where((f) => f['estado'] == 'propuesta').toList();
    final oficiales = _films.where((f) => f['estado'] == 'oficial').toList();
    final vistas = _films.where((f) => f['estado'] == 'vista').toList();
    final votando = _ronda != null;

    return [
      Text('Vistas: ${vistas.length} de ${_films.length}', style: t.bodyMedium),
      const SizedBox(height: 10),
      LinearProgressIndicator(
        value: _films.isEmpty ? 0 : vistas.length / _films.length,
        minHeight: 4,
      ),
      const SizedBox(height: 28),
      if (votando)
        ..._bloqueVotacion(pendientes)
      else if (oficiales.isNotEmpty)
        ..._bloqueElegida(oficiales)
      else
        ..._bloqueAbrir(c),
      if (!votando && pendientes.isNotEmpty) ...[
        const SizedBox(height: 30),
        Text('Pendientes de ver', style: t.titleLarge),
        const SizedBox(height: 6),
        for (final f in pendientes)
          _FilaPelicula(f: f, alTocar: () => _abrirFicha(f)),
      ],
      if (vistas.isNotEmpty) ...[
        const SizedBox(height: 30),
        Text('Ya vistas', style: t.titleLarge),
        const SizedBox(height: 6),
        for (final f in vistas)
          _FilaPelicula(
            f: f,
            alTocar: () => _abrirPeliculaClub(f),
            derecha: Icon(Icons.check_circle_outline, color: context.apagado),
          ),
      ],
    ];
  }

  List<Widget> _bloqueVotacion(List<Map<String, dynamic>> pendientes) {
    final t = Theme.of(context).textTheme;
    final usados = _mis.values.fold<int>(0, (a, b) => a + b);
    final restantes = _cupo - usados;
    final rondaId = _ronda!['id'] as String;

    return [
      Text('Votación ${_ronda!['numero']}', style: t.titleLarge),
      const SizedBox(height: 12),
      if (_participo) ...[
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
          'canjea en tu carnet.',
          style: t.bodySmall,
        ),
      ] else
        Text(
          'Solo votan los participantes del ciclo.',
          style: t.bodyMedium?.copyWith(color: context.apagado),
        ),
      const SizedBox(height: 8),
      for (final f in pendientes)
        Builder(builder: (context) {
          final id = f['id'] as String;
          final mio = _mis[id] ?? 0;
          return _FilaPelicula(
            f: f,
            alTocar: () => _abrirFicha(f),
            derecha: _participo
                ? _ControlVotos(
                    valor: mio,
                    puedeBajar: !_trabajando && mio > 0,
                    puedeSubir: !_trabajando && restantes > 0,
                    alBajar: () => _ejecutar(
                      () => CicloService.votar(rondaId, id, mio - 1),
                    ),
                    alSubir: () => _ejecutar(
                      () => CicloService.votar(rondaId, id, mio + 1),
                    ),
                  )
                : null,
          );
        }),
      if (_gestiona) ...[
        const SizedBox(height: 20),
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
        ),
      ],
    ];
  }

  List<Widget> _bloqueElegida(List<Map<String, dynamic>> oficiales) {
    final t = Theme.of(context).textTheme;
    final f = oficiales.first;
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
            SizedBox(width: 92, child: Poster(ruta: posterDe(f), tamano: 'w342')),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(tituloDe(f), style: t.headlineSmall),
                  const SizedBox(height: 4),
                  Text('Propuesta de ${autorDe(f)}', style: t.bodySmall),
                  const SizedBox(height: 14),
                  FilledButton(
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
        'Cuando la veáis, el organizador (o el admin) marca la sesión como '
        'realizada desde la película y se abre la siguiente votación.',
        style: t.bodySmall,
      ),
    ];
  }

  List<Widget> _bloqueAbrir(Map<String, dynamic> c) {
    final t = Theme.of(context).textTheme;
    return [
      Text('Toca elegir la siguiente', style: t.titleLarge),
      const SizedBox(height: 8),
      if (_gestiona)
        FilledButton.icon(
          icon: const Icon(Icons.how_to_vote),
          label: const Text('Abrir nueva votación'),
          onPressed: _trabajando
              ? null
              : () => _ejecutar(
                    () => CicloService.abrirRonda(c['id'] as String),
                  ),
        )
      else
        Text(
          'El organizador abrirá la siguiente votación.',
          style: t.bodyMedium?.copyWith(color: context.apagado),
        ),
    ];
  }
}

// ---------------------------------------------------------------------------
// Piezas
// ---------------------------------------------------------------------------

/// Indicador de las tres fases del ciclo. `actual` = 0, 1 o 2; 3 = todo hecho.
class _Fases extends StatelessWidget {
  final int actual;

  const _Fases(this.actual);

  static const _nombres = ['Propuestas', 'En marcha', 'Completado'];

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final t = Theme.of(context).textTheme;

    Widget nodo(int i) {
      final hecho = i < actual;
      final activo = i == actual;
      final relleno = hecho ? context.laton : (activo ? c.primary : Colors.transparent);
      final borde = hecho ? context.laton : (activo ? c.primary : context.linea);
      final tinta = hecho ? c.onSecondary : (activo ? c.onPrimary : context.apagado);
      return SizedBox(
        width: 84,
        child: Column(
          children: [
            Container(
              width: 28,
              height: 28,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: relleno,
                border: Border.all(color: borde, width: 1.5),
              ),
              child: hecho
                  ? Icon(Icons.check, size: 16, color: tinta)
                  : Text(
                      '${i + 1}',
                      style: TextStyle(
                        color: tinta,
                        fontWeight: FontWeight.w700,
                        fontSize: 13,
                      ),
                    ),
            ),
            const SizedBox(height: 6),
            Text(
              _nombres[i],
              textAlign: TextAlign.center,
              style: t.labelMedium?.copyWith(
                color: activo ? c.onSurface : context.apagado,
              ),
            ),
          ],
        ),
      );
    }

    Widget linea(int i) => Expanded(
          child: Padding(
            padding: const EdgeInsets.only(top: 13),
            child: Container(
              height: 2,
              color: i < actual ? context.laton : context.linea,
            ),
          ),
        );

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [nodo(0), linea(0), nodo(1), linea(1), nodo(2)],
    );
  }
}

/// Fila de película: póster pequeño, título, autor y algo a la derecha.
class _FilaPelicula extends StatelessWidget {
  final Map<String, dynamic> f;
  final VoidCallback? alTocar;
  final Widget? derecha;

  const _FilaPelicula({required this.f, this.alTocar, this.derecha});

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
                  Text('Propuesta de ${autorDe(f)}', style: t.bodySmall),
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

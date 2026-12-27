import 'dart:async';
import 'dart:ui' show ImageFilter;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'acerca_page.dart';
import 'ciclo_detalle_page.dart';
import 'ciclo_service.dart';
import 'club_pelicula_page.dart';
import 'club_service.dart';
import 'componentes.dart';
import 'puntos_service.dart';
import 'resena_service.dart';
import 'pelicula_enlace.dart';
import 'tema.dart';
import 'tmdb_service.dart' show urlImagen;
import 'clubs_page.dart';
import 'config.dart';
import 'notificaciones_page.dart';
import 'notificaciones_service.dart';
import 'perfil_enlace.dart';
import 'socios_page.dart';

/// Inicio del club: qué se está viendo, cómo va todo y qué se comenta.
class InicioPage extends StatefulWidget {
  final Map<String, dynamic> club;
  final bool esAdmin;

  /// Cambia de pestaña en la barra inferior (0 Inicio, 1 Buscar,
  /// 2 Watchlist, 3 Ciclos, 4 Carnet).
  final void Function(int) alIr;

  const InicioPage({
    super.key,
    required this.club,
    required this.alIr,
    this.esAdmin = false,
  });

  @override
  State<InicioPage> createState() => _InicioPageState();
}

class _InicioPageState extends State<InicioPage> implements Recargable {
  bool _cargando = true;
  String? _error;

  String? _nombre;
  int _saldo = 0;
  int _socios = 0;
  List<Map<String, dynamic>> _ciclos = [];
  List<Map<String, dynamic>> _films = [];
  List<Map<String, dynamic>> _resenas = [];
  Map<int, ({double media, int n})> _notas = {};

  /// ids de ciclos abiertos con una votación en marcha
  Set<String> _votando = {};

  final _carrusel = PageController(viewportFraction: 0.92);
  int _pagina = 0;

  StreamSubscription<Notificacion>? _subNotis;

  String get _clubId => widget.club['id'] as String;

  @override
  void initState() {
    super.initState();
    recargar();
    NotificacionesService.iniciar(_clubId);
    _subNotis = NotificacionesService.nuevas.listen(_avisarNueva);
  }

  @override
  void dispose() {
    _subNotis?.cancel();
    _carrusel.dispose();
    super.dispose();
  }

  @override
  Future<void> recargar() async {
    NotificacionesService.contar(_clubId);
    try {
      final r = await Future.wait<Object?>([
        PuntosService.miNombre(),
        PuntosService.saldo(_clubId),
        CicloService.miembros(_clubId),
        CicloService.ciclos(_clubId),
        ClubService.listar(_clubId),
        ResenaService.ultimasResenas(_clubId, limite: 5),
        ResenaService.notasClub(_clubId),
      ]);
      final ciclos = r[3] as List<Map<String, dynamic>>;

      // Votaciones en marcha en los ciclos abiertos (cualquier socio vota)
      final abiertos = ciclos.where((c) => c['estado'] != 'cerrado').toList();
      final votando = <String>{};
      final rondas = await Future.wait([
        for (final c in abiertos) CicloService.rondaAbierta(c['id'] as String),
      ]);
      for (var i = 0; i < abiertos.length; i++) {
        if (rondas[i] != null) votando.add(abiertos[i]['id'] as String);
      }

      if (!mounted) return;
      setState(() {
        _nombre = r[0] as String?;
        _saldo = r[1] as int;
        _socios = (r[2] as List).length;
        _ciclos = ciclos;
        _films = r[4] as List<Map<String, dynamic>>;
        _resenas = r[5] as List<Map<String, dynamic>>;
        _notas = r[6] as Map<int, ({double media, int n})>;
        _votando = votando;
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

  Future<void> _abrirPeli(Map<String, dynamic> f) async {
    await abrirPeliculaClub(context, _clubId, f);
    if (mounted) recargar();
  }

  /// Aviso en pantalla cuando llega una notificación con la app abierta.
  void _avisarNueva(Notificacion n) {
    if (!mounted) return;
    final mensajero = ScaffoldMessenger.of(context);
    mensajero.hideCurrentSnackBar();
    mensajero.showSnackBar(
      SnackBar(
        content: Text(n.resumen, maxLines: 2, overflow: TextOverflow.ellipsis),
        action: SnackBarAction(label: 'Ver', onPressed: _abrirNotificaciones),
      ),
    );
  }

  Future<void> _abrirNotificaciones() async {
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => NotificacionesPage(clubId: _clubId)),
    );
    NotificacionesService.contar(_clubId);
  }

  void _mostrarCreditos() {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => AcercaPage(clubNombre: widget.club['nombre'] as String),
      ),
    );
  }

  void _mostrarInvitacion() {
    final codigo = widget.club['codigo_invitacion'] as String;
    final mensajero = ScaffoldMessenger.of(context);
    showModalBottomSheet<void>(
      context: context,
      builder: (ctx) => Padding(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Invitar al club', style: Theme.of(ctx).textTheme.titleLarge),
            const SizedBox(height: 6),
            Text(
              'Compártelo con tus amigos para que se unan al club.',
              style: Theme.of(ctx).textTheme.bodyMedium
                  ?.copyWith(color: ctx.apagado),
            ),
            const SizedBox(height: 20),
            Container(
              padding: const EdgeInsets.fromLTRB(16, 6, 6, 6),
              decoration: BoxDecoration(
                border: Border.all(color: ctx.linea),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: SelectableText(
                      codigo,
                      style: Tema.maquina(size: 26, color: ctx.laton),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Copiar código',
                    icon: const Icon(Icons.copy),
                    onPressed: () async {
                      await Clipboard.setData(ClipboardData(text: codigo));
                      if (ctx.mounted) Navigator.pop(ctx);
                      mensajero.showSnackBar(
                        const SnackBar(content: Text('Código copiado')),
                      );
                    },
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.club['nombre'] as String),
        actions: [
          ValueListenableBuilder<int>(
            valueListenable: NotificacionesService.sinLeer,
            builder: (_, n, _) => IconButton(
              tooltip: n > 0
                  ? 'Notificaciones ($n sin leer)'
                  : 'Notificaciones',
              icon: Badge(
                isLabelVisible: n > 0,
                label: Text(n > 99 ? '99+' : '$n'),
                child: const Icon(Icons.notifications_outlined),
              ),
              onPressed: _abrirNotificaciones,
            ),
          ),
          IconButton(
            tooltip: 'Invitar al club',
            icon: const Icon(Icons.person_add_alt_1_outlined),
            onPressed: _mostrarInvitacion,
          ),
          IconButton(
            icon: const Icon(Icons.groups_outlined),
            tooltip: 'Socios',
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => SociosPage(clubId: _clubId)),
            ),
          ),
          PopupMenuButton<String>(
            tooltip: 'Más opciones',
            onSelected: (v) {
              if (v == 'clubs') {
                Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const ClubsPage()),
                );
              } else if (v == 'acerca') {
                _mostrarCreditos();
              } else if (v == 'salir') {
                NotificacionesService.detener();
                supabase.auth.signOut();
              }
            },
            itemBuilder: (_) => [
              if (widget.esAdmin)
                const PopupMenuItem(
                  value: 'clubs',
                  child: Text('Mis clubs / Crear club'),
                ),
              const PopupMenuItem(value: 'acerca', child: Text('Acerca de')),
              const PopupMenuItem(value: 'salir', child: Text('Cerrar sesión')),
            ],
          ),
        ],
      ),
      body: _cuerpo(),
    );
  }

  // ------------------------------------------------------------------
  // Datos derivados
  // ------------------------------------------------------------------
  List<Map<String, dynamic>> get _activos =>
      _ciclos.where((c) => c['estado'] != 'cerrado').toList()
        ..sort((a, b) => (a['numero'] as num).compareTo(b['numero'] as num));

  Map<String, dynamic>? _cicloDe(Map<String, dynamic> f) {
    for (final c in _ciclos) {
      if (c['id'] == f['ciclo_id']) return c;
    }
    return null;
  }

  List<Map<String, dynamic>> get _enCartelera =>
      _films.where((f) => f['estado'] == 'oficial').toList();

  List<Map<String, dynamic>> get _porVer =>
      _films.where((f) => f['estado'] == 'propuesta').toList();

  List<Map<String, dynamic>> get _vistas {
    final v = _films.where((f) => f['estado'] == 'vista').toList();
    v.sort(
      (a, b) => '${b['vista_en'] ?? b['creada_en']}'.compareTo(
        '${a['vista_en'] ?? a['creada_en']}',
      ),
    );
    return v;
  }

  double? get _notaClub {
    var suma = 0.0;
    var n = 0;
    for (final e in _notas.values) {
      suma += e.media * e.n;
      n += e.n;
    }
    return n == 0 ? null : suma / n;
  }

  Widget _cuerpo() {
    if (_cargando) return const Center(child: CircularProgressIndicator());
    if (_error != null) {
      return ErrorVista(mensaje: _error!, alReintentar: recargar);
    }
    final t = Theme.of(context).textTheme;
    final vacio = _films.isEmpty && _ciclos.isEmpty;
    final primerNombre = (_nombre ?? '').trim().split(' ').first;

    return RefreshIndicator(
      onRefresh: recargar,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(0, 4, 0, 28),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
            child: Text(
              primerNombre.isEmpty ? 'Bienvenido' : 'Hola, $primerNombre',
              style: Tema.titulo(size: 30),
            ),
          ),
          if (vacio)
            _comoFunciona()
          else ...[
            _cartelera(),
            const SizedBox(height: 22),
            _estadisticas(),
            if (_activos.isNotEmpty) ...[
              const SizedBox(height: 28),
              _tituloSeccion('Ciclos abiertos', 'Ver todos', 3),
              for (final c in _activos.take(3)) _filaCiclo(c),
            ],
            if (_porVer.isNotEmpty) ...[
              const SizedBox(height: 28),
              _tituloSeccion('Por ver', 'Ciclos', 3),
              const SizedBox(height: 10),
              _tira(_porVer.take(12).toList()),
            ],
            if (_vistas.isNotEmpty) ...[
              const SizedBox(height: 28),
              _tituloSeccion('Lo último que habéis visto', null, 0),
              const SizedBox(height: 4),
              for (final f in _vistas.take(4)) _filaVista(f),
            ],
            if (_resenas.isNotEmpty) ...[
              const SizedBox(height: 28),
              _tituloSeccion('Lo que se comenta', null, 0),
              const SizedBox(height: 4),
              for (final r in _resenas) _filaResena(r),
            ],
          ],
          const SizedBox(height: 28),
          _carnet(t),
        ],
      ),
    );
  }

  Widget _tituloSeccion(String titulo, String? enlace, int destino) {
    final t = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 8, 0),
      child: Row(
        children: [
          Expanded(child: Text(titulo, style: t.titleLarge)),
          if (enlace != null)
            TextButton(
              onPressed: () => widget.alIr(destino),
              child: Text(enlace),
            ),
        ],
      ),
    );
  }

  // ------------------------------------------------------------------
  // En cartelera: carrusel con las películas elegidas de cada ciclo
  // ------------------------------------------------------------------
  Widget _cartelera() {
    final films = _enCartelera;
    if (films.isEmpty) return _sinCartelera();
    return Column(
      children: [
        SizedBox(
          height: 218,
          child: PageView.builder(
            controller: _carrusel,
            itemCount: films.length,
            onPageChanged: (i) => setState(() => _pagina = i),
            itemBuilder: (_, i) => Padding(
              padding: const EdgeInsets.symmetric(horizontal: 5),
              child: _tarjetaCartelera(films[i]),
            ),
          ),
        ),
        if (films.length > 1) ...[
          const SizedBox(height: 10),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              for (var i = 0; i < films.length; i++)
                AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  margin: const EdgeInsets.symmetric(horizontal: 3),
                  width: i == _pagina ? 18 : 6,
                  height: 6,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(3),
                    color: i == _pagina ? context.laton : context.linea,
                  ),
                ),
            ],
          ),
        ],
      ],
    );
  }

  Widget _tarjetaCartelera(Map<String, dynamic> f) {
    final t = Theme.of(context).textTheme;
    final ciclo = _cicloDe(f);
    final motivo = f['motivo'] as String?;
    final fondo = urlImagen(posterDe(f), 'w342');
    const blanco = Color(0xFFF7EFE8);

    return ClipRRect(
      borderRadius: BorderRadius.circular(16),
      child: Stack(
        fit: StackFit.expand,
        children: [
          const ColoredBox(color: Color(0xFF1A1114)),
          if (fondo != null)
            ImageFiltered(
              imageFilter: ImageFilter.blur(sigmaX: 26, sigmaY: 26),
              child: Image.network(
                fondo,
                fit: BoxFit.cover,
                errorBuilder: (_, _, _) => const SizedBox.shrink(),
              ),
            ),
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  Colors.black.withValues(alpha: 0.45),
                  Colors.black.withValues(alpha: 0.80),
                ],
              ),
            ),
          ),
          Material(
            type: MaterialType.transparency,
            child: InkWell(
              onTap: () => _abrirPeli(f),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    DecoratedBox(
                      decoration: BoxDecoration(
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.5),
                            blurRadius: 16,
                            offset: const Offset(0, 6),
                          ),
                        ],
                      ),
                      child: SizedBox(
                        width: 100,
                        child: Poster(ruta: posterDe(f), tamano: 'w342'),
                      ),
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            ciclo == null
                                ? 'En cartelera'
                                : 'En cartelera · ${CicloService.titulo(ciclo)}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: t.labelMedium?.copyWith(
                              color: const Color(0xFFDDB65F),
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            tituloDe(f),
                            maxLines: 3,
                            overflow: TextOverflow.ellipsis,
                            style: Tema.titulo(size: 24, color: blanco),
                          ),
                          const SizedBox(height: 6),
                          AutorPropuesta(
                            f: f,
                            clubId: _clubId,
                            estilo: t.bodySmall?.copyWith(
                              color: blanco.withValues(alpha: 0.75),
                            ),
                          ),
                          if (motivo != null && motivo.isNotEmpty) ...[
                            const SizedBox(height: 8),
                            Text(
                              '“$motivo”',
                              maxLines: 3,
                              overflow: TextOverflow.ellipsis,
                              style: t.bodySmall?.copyWith(
                                color: blanco,
                                fontStyle: FontStyle.italic,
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
          ),
        ],
      ),
    );
  }

  /// Cuando no hay ninguna película elegida: qué está pasando en los ciclos.
  Widget _sinCartelera() {
    final t = Theme.of(context).textTheme;
    final activos = _activos;
    final String titulo;
    final String texto;
    final String boton;
    if (activos.isEmpty) {
      titulo = 'No hay ningún ciclo abierto';
      texto =
          'Crea uno: quien quiera se apunta y propone su película. Cuando '
          'quedéis, votáis cuál ver.';
      boton = 'Crear un ciclo';
    } else if (_votando.isNotEmpty) {
      titulo = 'Hay una votación abierta';
      texto = 'Reparte tus votos y decidid qué película toca ver.';
      boton = 'Ir a votar';
    } else {
      titulo = 'Nada en cartelera todavía';
      texto = 'Cuando quedéis, iniciad una votación en un ciclo y la elegida '
          'aparecerá aquí.';
      boton = 'Ver ciclos';
    }
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.surfaceContainerLow,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: context.linea),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(Icons.theaters_outlined, color: context.laton, size: 30),
            const SizedBox(height: 14),
            Text(titulo, style: t.headlineSmall),
            const SizedBox(height: 8),
            Text(texto, style: t.bodyMedium?.copyWith(color: context.apagado)),
            const SizedBox(height: 18),
            FilledButton(onPressed: () => widget.alIr(3), child: Text(boton)),
          ],
        ),
      ),
    );
  }

  // ------------------------------------------------------------------
  // Entrada de cine con tres cifras
  // ------------------------------------------------------------------
  Widget _estadisticas() {
    final nota = _notaClub;
    Widget celda(String valor, String etiqueta) => Expanded(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 14),
        child: Column(
          children: [
            Text(valor, style: Tema.maquina(size: 28, color: context.laton)),
            const SizedBox(height: 2),
            Text(
              etiqueta,
              style: Theme.of(context).textTheme.bodySmall,
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );

    Widget corte() => SizedBox(
      width: 1,
      height: 52,
      child: CustomPaint(painter: Perforacion(context.linea, vertical: true)),
    );

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.surfaceContainerLow,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: context.linea),
        ),
        child: Row(
          children: [
            celda('${_vistas.length}', 'Películas\nvistas'),
            corte(),
            celda(
              nota == null ? '—' : nota.toStringAsFixed(1),
              'Nota media\ndel club',
            ),
            corte(),
            celda('$_socios', _socios == 1 ? 'Socio' : 'Socios'),
          ],
        ),
      ),
    );
  }

  // ------------------------------------------------------------------
  // Ciclos abiertos
  // ------------------------------------------------------------------
  Widget _filaCiclo(Map<String, dynamic> c) {
    final t = Theme.of(context).textTheme;
    final id = c['id'] as String;
    final films = _films.where((f) => f['ciclo_id'] == id).toList();
    final vistas = films.where((f) => f['estado'] == 'vista').length;
    final participo = CicloService.participo(c);
    final votar = _votando.contains(id);
    final hayElegida = films.any((f) => f['estado'] == 'oficial');
    final subtitulo = votar
        ? 'Votación abierta'
        : hayElegida
        ? 'Toca ver la película elegida'
        : films.isEmpty
        ? 'Sin propuestas todavía'
        : 'Vistas $vistas de ${films.length}';

    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 20),
      leading: CircleAvatar(
        backgroundColor: Theme.of(context).colorScheme.surfaceContainerHigh,
        // La letra de máquina dibuja los números por encima del centro de
        // su línea: se bajan un poco para que queden centrados.
        child: Transform.translate(
          offset: const Offset(0, 2.4),
          child: Text(
            '${c['numero']}',
            textAlign: TextAlign.center,
            style: Tema.maquina(size: 16, color: context.laton, height: 1),
          ),
        ),
      ),
      title: Text(
        CicloService.titulo(c),
        style: t.titleMedium,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      subtitle: Text(
        participo ? subtitulo : '$subtitulo · Sin apuntarte',
        style: t.bodySmall,
      ),
      trailing: votar
          ? Icon(Icons.how_to_vote, color: context.laton)
          : const Icon(Icons.chevron_right),
      onTap: () => _abrirCiclo(id),
    );
  }

  Future<void> _abrirCiclo(String cicloId) async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => CicloDetallePage(
          clubId: _clubId,
          cicloId: cicloId,
          alIr: widget.alIr,
        ),
      ),
    );
    if (mounted) recargar();
  }

  // ------------------------------------------------------------------
  // Carrusel de pósters
  // ------------------------------------------------------------------
  Widget _tira(List<Map<String, dynamic>> films) {
    final t = Theme.of(context).textTheme;
    return SizedBox(
      height: 214,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 20),
        itemCount: films.length,
        separatorBuilder: (_, _) => const SizedBox(width: 12),
        itemBuilder: (_, i) {
          final f = films[i];
          return SizedBox(
            width: 104,
            child: InkWell(
              onTap: () => _abrirPeli(f),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Poster(ruta: posterDe(f), tamano: 'w342'),
                  const SizedBox(height: 6),
                  Text(
                    tituloDe(f),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: t.labelLarge,
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  // ------------------------------------------------------------------
  // Últimas vistas y reseñas
  // ------------------------------------------------------------------
  Widget _filaVista(Map<String, dynamic> f) {
    final t = Theme.of(context).textTheme;
    final nota = _notas[(f['tmdb_id'] as num).toInt()];
    final fecha = DateTime.tryParse('${f['vista_en'] ?? ''}');
    return InkWell(
      onTap: () => _abrirPeli(f),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
        child: Row(
          children: [
            SizedBox(width: 44, child: Poster(ruta: posterDe(f))),
            const SizedBox(width: 14),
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
                  const SizedBox(height: 4),
                  if (nota != null)
                    Row(
                      children: [
                        Estrellas(nota.media, tam: 16),
                        const SizedBox(width: 8),
                        Text(
                          '${nota.media.toStringAsFixed(1)} · ${nota.n}',
                          style: t.bodySmall,
                        ),
                      ],
                    )
                  else
                    Text('Sin reseñas todavía', style: t.bodySmall),
                ],
              ),
            ),
            if (fecha != null) Text(fechaCorta(fecha), style: t.bodySmall),
          ],
        ),
      ),
    );
  }

  Widget _filaResena(Map<String, dynamic> r) {
    final t = Theme.of(context).textTheme;
    final nombre = '${(r['profiles'] as Map?)?['nombre'] ?? '?'}';
    final titulo = '${(r['peliculas'] as Map?)?['titulo'] ?? ''}';
    final spoiler = r['spoiler'] == true;
    final comentario = '${r['comentario'] ?? ''}'.trim();
    final autorId = '${r['user_id']}';
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SocioLink(
            userId: autorId,
            clubId: _clubId,
            child: AvatarSocio(nombre, radio: 16),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  children: [
                    SocioLink(
                      userId: autorId,
                      clubId: _clubId,
                      child: Text(
                        nombre,
                        style: t.titleSmall?.copyWith(
                          decoration: TextDecoration.underline,
                          decorationStyle: TextDecorationStyle.dotted,
                          decorationColor: context.apagado,
                        ),
                      ),
                    ),
                    Text(' sobre ', style: t.titleSmall),
                    if (r['tmdb_id'] != null && titulo.isNotEmpty)
                      TituloPeli(
                        titulo: titulo,
                        tmdbId: (r['tmdb_id'] as num).toInt(),
                        clubId: _clubId,
                        style: t.titleSmall,
                      )
                    else
                      Text(titulo, style: t.titleSmall),
                  ],
                ),
                const SizedBox(height: 4),
                Estrellas((r['nota'] as num).toDouble(), tam: 15),
                if (comentario.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(
                    spoiler ? 'Comentario con spoilers' : comentario,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: t.bodyMedium?.copyWith(
                      color: spoiler ? context.apagado : null,
                      fontStyle: spoiler ? FontStyle.italic : null,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ------------------------------------------------------------------
  // Club recién creado
  // ------------------------------------------------------------------
  Widget _comoFunciona() {
    final t = Theme.of(context).textTheme;
    const pasos = [
      (
        'Abre un ciclo',
        'Quien quiera se apunta y propone una película.',
      ),
      (
        'Votad cuando quedéis',
        'Cualquiera inicia la votación; la más votada es la que toca ver.',
      ),
      (
        'Ved y puntuad',
        'Tras la sesión, reseñad con estrellas y ganad puntos. El ciclo se '
            'cierra solo al verlas todas.',
      ),
    ];
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.surfaceContainerLow,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: context.linea),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Así funciona el club', style: t.headlineSmall),
            const SizedBox(height: 16),
            for (var i = 0; i < pasos.length; i++)
              Padding(
                padding: const EdgeInsets.only(bottom: 14),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    CircleAvatar(
                      radius: 14,
                      backgroundColor: context.laton,
                      child: Text(
                        '${i + 1}',
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.onSecondary,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(pasos[i].$1, style: t.titleMedium),
                          Text(pasos[i].$2, style: t.bodySmall),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            const SizedBox(height: 4),
            FilledButton(
              onPressed: () => widget.alIr(3),
              child: const Text('Crear el primer ciclo'),
            ),
          ],
        ),
      ),
    );
  }

  // ------------------------------------------------------------------
  Widget _carnet(TextTheme t) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: InkWell(
        onTap: () => widget.alIr(4),
        borderRadius: BorderRadius.circular(12),
        child: Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            border: Border.all(color: context.linea),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Row(
            children: [
              Icon(Icons.badge_outlined, color: context.laton),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Tu carnet', style: t.titleMedium),
                    Text('Puntos, sellos y recompensas', style: t.bodySmall),
                  ],
                ),
              ),
              Text(
                '$_saldo',
                style: Tema.maquina(size: 30, color: context.laton),
              ),
              const SizedBox(width: 6),
              Text('Pts', style: t.bodySmall),
            ],
          ),
        ),
      ),
    );
  }
}

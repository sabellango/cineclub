import 'dart:ui';

import 'package:material_ui/material_ui.dart';

import 'cambio_propuesta.dart';
import 'club_service.dart';
import 'componentes.dart';
import 'ficha_pelicula_page.dart';
import 'tmdb_service.dart';

/// Abre la ficha. Devuelve true si se ha cambiado la propuesta y hay que
/// volver atrás.
Future<bool> abrirPelicula(
  BuildContext context,
  int tmdbId,
  String clubId,
  CambioPropuesta? cambio,
) async {
  final hecho = await Navigator.push<bool>(
    context,
    MaterialPageRoute(
      builder: (_) => FichaPeliculaPage(
        tmdbId: tmdbId,
        clubId: clubId,
        cambio: cambio,
      ),
    ),
  );
  return hecho == true && cambio != null;
}

Map<int, String> decadas() {
  final actual = DateTime.now().year ~/ 10 * 10;
  return {
    for (var d = actual; d >= 1950; d -= 10) d: 'Años $d',
    decadaClasicos: 'Antes de 1950',
  };
}

/// Abre el panel de opciones. Devuelve null si se cierra sin elegir.
Future<Set<int>?> elegirOpcion(
  BuildContext context,
  String titulo,
  Future<Map<int, String>> opciones,
  Set<int> marcadas, {
  bool varias = false,
  String? nota,
}) {
  FocusScope.of(context).unfocus();
  return showModalBottomSheet<Set<int>>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => _PanelFiltro(
      titulo: titulo,
      opciones: opciones,
      marcadas: marcadas,
      varias: varias,
      nota: nota,
    ),
  );
}

const rejillaPosters = SliverGridDelegateWithMaxCrossAxisExtent(
  maxCrossAxisExtent: 130,
  mainAxisSpacing: 16,
  crossAxisSpacing: 10,
  childAspectRatio: 0.5,
);

/// Rejilla de películas filtrable y ordenable.
class ExplorarPage extends StatefulWidget {
  final String clubId;
  final CambioPropuesta? cambio;
  final String titulo;
  final Filtros filtros;

  const ExplorarPage({
    super.key,
    required this.clubId,
    required this.titulo,
    required this.filtros,
    this.cambio,
  });

  @override
  State<ExplorarPage> createState() => _ExplorarPageState();
}

class _ExplorarPageState extends State<ExplorarPage> {
  int _turno = 0;
  bool _cargando = false;
  bool _cargandoMas = false;
  String? _error;
  List<PeliculaResumen> _resultados = [];
  int _pagina = 1;
  bool _hayMas = false;
  Map<int, String> _estados = {};

  int? _decada;
  Set<int> _generos = {};
  Duracion? _duracion;
  Set<int> _plataformas = {};
  Orden _orden = Orden.populares;

  Filtros get _filtros => Filtros(
        decada: _decada,
        generos: _generos,
        duracion: _duracion,
        plataformas: _plataformas,
        orden: _orden,
      );

  @override
  void initState() {
    super.initState();
    final f = widget.filtros;
    _decada = f.decada;
    _generos = f.generos;
    _duracion = f.duracion;
    _plataformas = f.plataformas;
    _orden = f.orden;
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
    final turno = ++_turno;
    setState(() {
      _cargando = true;
      _cargandoMas = false;
      _error = null;
    });
    try {
      final p = await TmdbService.descubrir(_filtros);
      if (!mounted || turno != _turno) return;
      setState(() {
        _resultados = p.peliculas;
        _pagina = p.pagina;
        _hayMas = p.hayMas;
        _cargando = false;
      });
    } catch (e) {
      if (!mounted || turno != _turno) return;
      setState(() {
        _error = '$e'.replaceFirst('Exception: ', '');
        _cargando = false;
      });
    }
  }

  Future<void> _verMas() async {
    final turno = _turno;
    setState(() => _cargandoMas = true);
    try {
      final p = await TmdbService.descubrir(_filtros, _pagina + 1);
      if (!mounted || turno != _turno) return;
      final yaEstan = {for (final x in _resultados) x.id};
      setState(() {
        _resultados = [
          ..._resultados,
          ...p.peliculas.where((x) => !yaEstan.contains(x.id)),
        ];
        _pagina = p.pagina;
        _hayMas = p.hayMas;
        _cargandoMas = false;
      });
    } catch (_) {
      if (!mounted || turno != _turno) return;
      setState(() => _cargandoMas = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('No se han podido cargar más películas.')),
      );
    }
  }

  Future<void> _elegirDecada() async {
    final r = await elegirOpcion(
      context,
      'Década',
      Future.value(decadas()),
      {?_decada},
    );
    if (r == null || !mounted) return;
    setState(() => _decada = r.isEmpty ? null : r.first);
    _cargar();
  }

  Future<void> _elegirGeneros() async {
    final r = await elegirOpcion(
      context,
      'Género',
      TmdbService.generos(),
      _generos,
      varias: true,
    );
    if (r == null || !mounted) return;
    setState(() => _generos = r);
    _cargar();
  }

  Future<void> _elegirDuracion() async {
    final r = await elegirOpcion(
      context,
      'Duración',
      Future.value({for (final d in Duracion.values) d.index: d.etiqueta}),
      {if (_duracion != null) _duracion!.index},
    );
    if (r == null || !mounted) return;
    setState(() => _duracion = r.isEmpty ? null : Duracion.values[r.first]);
    _cargar();
  }

  Future<void> _elegirPlataformas() async {
    final r = await elegirOpcion(
      context,
      'Plataforma',
      TmdbService.plataformas(),
      _plataformas,
      varias: true,
      nota: 'Solo incluidas en la suscripción. Datos de JustWatch.',
    );
    if (r == null || !mounted) return;
    setState(() => _plataformas = r);
    _cargar();
  }

  Future<void> _elegirOrden() async {
    final r = await elegirOpcion(
      context,
      'Ordenar por',
      Future.value({for (final o in Orden.values) o.index: o.etiqueta}),
      {_orden.index},
    );
    if (r == null || !mounted) return;
    // Tocar la opción marcada vuelve al orden por defecto.
    setState(() => _orden = r.isEmpty ? Orden.populares : Orden.values[r.first]);
    _cargar();
  }

  void _limpiar() {
    setState(() {
      _decada = null;
      _generos = {};
      _duracion = null;
      _plataformas = {};
      _orden = Orden.populares;
    });
    _cargar();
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
      appBar: AppBar(title: Text(widget.titulo)),
      body: Column(
        children: [
          _barraFiltros(),
          if (_cargando)
            const LinearProgressIndicator(minHeight: 2)
          else
            const SizedBox(height: 2),
          Expanded(child: _contenido()),
        ],
      ),
    );
  }

  Widget _barraFiltros() {
    Widget chip(String texto, bool activo, VoidCallback? alTocar) => Padding(
          padding: const EdgeInsets.only(right: 8),
          child: FilterChip(
            label: Text(texto),
            selected: activo,
            onSelected: alTocar == null ? null : (_) => alTocar(),
          ),
        );
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.fromLTRB(16, 0, 8, 6),
      child: Row(
        children: [
          chip(
            _orden == Orden.populares ? 'Ordenar' : _orden.etiqueta,
            _orden != Orden.populares,
            _elegirOrden,
          ),
          chip(
            _decada == null
                ? 'Década'
                : _decada == decadaClasicos
                    ? 'Antes de 1950'
                    : 'Años $_decada',
            _decada != null,
            _elegirDecada,
          ),
          chip(
            _generos.isEmpty ? 'Género' : 'Género (${_generos.length})',
            _generos.isNotEmpty,
            _elegirGeneros,
          ),
          chip(
            _duracion?.etiqueta ?? 'Duración',
            _duracion != null,
            _elegirDuracion,
          ),
          chip(
            _plataformas.isEmpty
                ? 'Plataforma'
                : 'Plataforma (${_plataformas.length})',
            _plataformas.isNotEmpty,
            _elegirPlataformas,
          ),
          if (!_filtros.vacios)
            TextButton(
              onPressed: _limpiar,
              child: const Text('Limpiar filtros'),
            ),
        ],
      ),
    );
  }

  Widget _contenido() {
    if (_error != null) {
      return ErrorVista(mensaje: _error!, alReintentar: _cargar);
    }
    if (_resultados.isEmpty) {
      if (_cargando) return const SizedBox();
      return ListView(
        children: const [
          SizedBox(height: 48),
          Vacio(
            icono: Icons.search_off,
            titulo: 'Sin resultados',
            texto: 'Prueba a quitar algún filtro.',
          ),
        ],
      );
    }
    return CustomScrollView(
      key: ValueKey(_turno),
      slivers: [
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
          sliver: SliverGrid.builder(
            gridDelegate: rejillaPosters,
            itemCount: _resultados.length,
            itemBuilder: (context, i) => TarjetaPelicula(
              pelicula: _resultados[i],
              estado: _estados[_resultados[i].id],
              alTocar: () => _abrir(_resultados[i]),
            ),
          ),
        ),
        if (_hayMas && !_cargando)
          SliverPadding(
            padding: const EdgeInsets.only(bottom: 24),
            sliver: SliverToBoxAdapter(
              child: Center(
                child: _cargandoMas
                    ? const CircularProgressIndicator()
                    : OutlinedButton(
                        onPressed: _verMas,
                        child: const Text('Ver más'),
                      ),
              ),
            ),
          ),
      ],
    );
  }
}

/// Panel inferior con las opciones de un filtro.
class _PanelFiltro extends StatefulWidget {
  final String titulo;
  final Future<Map<int, String>> opciones;
  final Set<int> marcadas;
  final bool varias;
  final String? nota;

  const _PanelFiltro({
    required this.titulo,
    required this.opciones,
    required this.marcadas,
    required this.varias,
    this.nota,
  });

  @override
  State<_PanelFiltro> createState() => _PanelFiltroState();
}

class _PanelFiltroState extends State<_PanelFiltro> {
  late final Set<int> _marcadas = {...widget.marcadas};

  void _tocar(int id, bool marcar) {
    if (!widget.varias) {
      Navigator.pop(context, <int>{if (marcar) id});
      return;
    }
    setState(() => marcar ? _marcadas.add(id) : _marcadas.remove(id));
  }

  /// Los géneros se ordenan de la A a la Z, sin contar tildes.
  List<MapEntry<int, String>> _ordenar(Map<int, String> opciones) {
    final lista = opciones.entries.toList();
    if (widget.titulo == 'Género') {
      String clave(String s) => s
          .toLowerCase()
          .replaceAll('á', 'a')
          .replaceAll('é', 'e')
          .replaceAll('í', 'i')
          .replaceAll('ó', 'o')
          .replaceAll('ú', 'u');
      lista.sort((a, b) => clave(a.value).compareTo(clave(b.value)));
    }
    return lista;
  }

  /// Las plataformas van como iconos en una sola fila deslizable.
  Widget _iconos(List<MapEntry<int, String>> lista) {
    final colores = Theme.of(context).colorScheme;
    final elegidas = [
      for (final o in lista)
        if (_marcadas.contains(o.key)) o.value,
    ];
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(
          height: 92,
          child: ScrollConfiguration(
            behavior: ScrollConfiguration.of(context).copyWith(
              dragDevices: PointerDeviceKind.values.toSet(),
              scrollbars: false,
            ),
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
              itemCount: lista.length,
              separatorBuilder: (_, _) => const SizedBox(width: 10),
              itemBuilder: (context, i) {
                final o = lista[i];
                final marcada = _marcadas.contains(o.key);
                final logo = urlImagen(
                  TmdbService.logosPlataformas[o.key],
                  'w92',
                );
                return Tooltip(
                  message: o.value,
                  child: InkWell(
                    onTap: () => _tocar(o.key, !marcada),
                    borderRadius: BorderRadius.circular(16),
                    child: Container(
                      width: 64,
                      height: 64,
                      padding: const EdgeInsets.all(3),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(
                          width: 3,
                          color: marcada ? colores.primary : Colors.transparent,
                        ),
                      ),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(10),
                        child: logo == null
                            ? Center(child: Text(o.value.substring(0, 1)))
                            : Image.network(logo, fit: BoxFit.cover),
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
          child: Text(
            elegidas.isEmpty ? 'Desliza para ver más' : elegidas.join(', '),
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ),
      ],
    );
  }

  Widget _opcion(MapEntry<int, String> o) {
    final colores = Theme.of(context).colorScheme;
    final marcada = _marcadas.contains(o.key);
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 20),
      title: Text(o.value),
      selected: marcada,
      selectedTileColor: colores.primary.withValues(alpha: 0.10),
      trailing: widget.varias
          ? Icon(
              marcada ? Icons.check_box : Icons.check_box_outline_blank,
              color: marcada ? colores.primary : null,
            )
          : marcada
              ? Icon(Icons.check, color: colores.primary)
              : null,
      onTap: () => _tocar(o.key, !marcada),
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.of(context).size.height * 0.7,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // El título y el botón quedan fijos; solo se desliza la lista.
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(widget.titulo, style: t.titleLarge),
                  if (widget.nota != null)
                    Text(widget.nota!, style: t.bodySmall),
                ],
              ),
            ),
            const Divider(height: 1),
            Flexible(
              child: FutureBuilder<Map<int, String>>(
                future: widget.opciones,
                builder: (context, s) {
                  if (s.hasError) {
                    return const Padding(
                      padding: EdgeInsets.all(20),
                      child: Text(
                        'No se han podido cargar las opciones. Cierra y '
                        'vuelve a intentarlo.',
                      ),
                    );
                  }
                  if (!s.hasData) {
                    return const Padding(
                      padding: EdgeInsets.all(24),
                      child: Center(
                        heightFactor: 1,
                        child: CircularProgressIndicator(),
                      ),
                    );
                  }
                  final lista = _ordenar(s.data!);
                  if (widget.titulo == 'Plataforma') return _iconos(lista);
                  return ListView.builder(
                    shrinkWrap: true,
                    itemCount: lista.length,
                    itemBuilder: (context, i) => _opcion(lista[i]),
                  );
                },
              ),
            ),
            if (widget.varias)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                child: FilledButton(
                  onPressed: () => Navigator.pop(context, _marcadas),
                  child: const Text('Aplicar'),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class TarjetaPelicula extends StatelessWidget {
  final PeliculaResumen pelicula;
  final String? estado;
  final VoidCallback alTocar;

  const TarjetaPelicula({
    super.key,
    required this.pelicula,
    required this.estado,
    required this.alTocar,
  });

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return InkWell(
      onTap: alTocar,
      borderRadius: BorderRadius.circular(6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: Stack(
              fit: StackFit.expand,
              children: [
                Poster(ruta: pelicula.posterPath, tamano: 'w342'),
                if (estado != null)
                  Positioned(
                    left: 6,
                    top: 6,
                    child: EtiquetaEstado(estado!, sobreImagen: true),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          // El texto ocupa siempre lo mismo (dos líneas de título y el año)
          // para que todos los carteles midan igual.
          Stack(
            children: [
              Opacity(
                opacity: 0,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text('\n', maxLines: 2, style: t.titleSmall),
                    Text(' ', style: t.bodySmall),
                  ],
                ),
              ),
              Positioned.fill(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Flexible(
                      child: Text(
                        pelicula.titulo,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: t.titleSmall,
                      ),
                    ),
                    if (pelicula.anio != null)
                      Text('${pelicula.anio}', style: t.bodySmall),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

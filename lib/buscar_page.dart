import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'cambio_propuesta.dart';
import 'carrusel_peliculas.dart';
import 'club_service.dart';
import 'componentes.dart';
import 'explorar_page.dart';
import 'persona_page.dart';
import 'tmdb_service.dart';

const _claveRecientes = 'busquedas_recientes';

/// Opciones del filtro de década.
const _decadasFiltro = <int, String>{
  2020: '2020s',
  2010: '2010s',
  2000: '2000s',
  1990: '1990s',
  1980: '1980s',
  1970: '1970s',
  1960: '1960s',
  1950: '1950s',
  decadaClasicos: 'Clásicos',
};

/// Desplegables que se pueden abrir bajo los botones de filtro.
enum _Panel { decada, genero, plataforma, duracion }

/// Buscador al estilo Letterboxd: filtros y categorías para explorar y, al
/// escribir, resultados en lista de películas o de personas.
class BuscarPage extends StatefulWidget {
  final String clubId;

  /// Si viene, el buscador sirve para elegir la película que sustituye a esa
  /// propuesta y se abre como pantalla aparte (con flecha de volver).
  final CambioPropuesta? cambio;

  const BuscarPage({super.key, required this.clubId, this.cambio});

  @override
  State<BuscarPage> createState() => _BuscarPageState();
}

class _BuscarPageState extends State<BuscarPage> implements Recargable {
  final _controller = TextEditingController();
  Timer? _espera;
  int _turno = 0;
  bool _personas = false;
  bool _cargando = false;
  bool _cargandoMas = false;
  String? _error;
  List<PeliculaResumen> _films = [];
  List<PersonaResumen> _gente = [];
  int _pagina = 1;
  bool _hayMas = false;
  List<String> _recientes = [];
  Map<int, String> _estados = {};

  // Filtros elegidos y sus resultados.
  _Panel? _panel;
  Future<Map<int, String>>? _opciones;
  final Set<int> _decadas = {};
  final Set<int> _generos = {};
  final Set<Duracion> _duraciones = {};
  final Set<int> _plataformas = {};
  Orden _orden = Orden.populares;
  List<PeliculaResumen> _filtradas = [];
  int _turnoFiltro = 0;
  int _paginaFiltro = 1;
  bool _hayMasFiltro = false;
  bool _cargandoFiltro = false;
  String? _errorFiltro;

  /// Se guardan para no volver a pedirlas cada vez que se muestra la portada.
  final Map<Orden, Future<List<PeliculaResumen>>> _destacadas = {};

  String get _texto => _controller.text.trim();

  bool get _hayFiltros =>
      _decadas.isNotEmpty ||
      _generos.isNotEmpty ||
      _duraciones.isNotEmpty ||
      _plataformas.isNotEmpty;

  Filtros get _filtros => Filtros(
        decadasElegidas: {..._decadas},
        generos: {..._generos},
        duraciones: {..._duraciones},
        plataformas: {..._plataformas},
        orden: _orden,
      );

  @override
  void initState() {
    super.initState();
    recargar();
    _leerRecientes();
  }

  @override
  void dispose() {
    _espera?.cancel();
    _controller.dispose();
    super.dispose();
  }

  /// Vuelve a pedir qué películas están ya en el club.
  @override
  Future<void> recargar() async {
    try {
      final e = await ClubService.estadosPorTmdb(widget.clubId);
      if (mounted) setState(() => _estados = e);
    } catch (_) {
      // Sin esto la búsqueda funciona igual; solo faltan las etiquetas.
    }
  }

  Future<void> _leerRecientes() async {
    try {
      final p = await SharedPreferences.getInstance();
      final r = p.getStringList(_claveRecientes) ?? [];
      if (mounted) setState(() => _recientes = r);
    } catch (_) {
      // Sin almacenamiento no hay recientes.
    }
  }

  Future<void> _guardarRecientes(List<String> lista) async {
    setState(() => _recientes = lista);
    try {
      final p = await SharedPreferences.getInstance();
      await p.setStringList(_claveRecientes, lista);
    } catch (_) {}
  }

  void _recordar() {
    final t = _texto;
    if (t.length < 2) return;
    _guardarRecientes(
      [t, ..._recientes.where((x) => x != t)].take(8).toList(),
    );
  }

  void _alEscribir(String _) {
    _espera?.cancel();
    // Invalida lo que esté en camino y quita los resultados anteriores.
    _turno++;
    setState(() {
      _films = [];
      _gente = [];
      _hayMas = false;
      _error = null;
      _cargando = _texto.length >= 2;
      _cargandoMas = false;
    });
    _espera = Timer(const Duration(milliseconds: 450), _buscar);
  }

  Future<void> _buscar() async {
    _espera?.cancel();
    final turno = ++_turno;
    final texto = _texto;
    setState(() {
      _error = null;
      _cargando = texto.length >= 2;
      _cargandoMas = false;
    });
    if (texto.length < 2) return;
    try {
      if (_personas) {
        final g = await TmdbService.buscarPersonas(texto);
        if (!mounted || turno != _turno) return;
        setState(() {
          _gente = g;
          _hayMas = false;
          _cargando = false;
        });
      } else {
        final p = await TmdbService.buscarPagina(texto);
        if (!mounted || turno != _turno) return;
        setState(() {
          _films = p.peliculas;
          _pagina = p.pagina;
          _hayMas = p.hayMas;
          _cargando = false;
        });
      }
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
      final p = await TmdbService.buscarPagina(_texto, _pagina + 1);
      if (!mounted || turno != _turno) return;
      setState(() {
        _films = [..._films, ...p.peliculas];
        _pagina = p.pagina;
        _hayMas = p.hayMas;
        _cargandoMas = false;
      });
    } catch (_) {
      if (!mounted || turno != _turno) return;
      setState(() => _cargandoMas = false);
    }
  }

  /// Pide las películas de los filtros. Con [mas], añade la página siguiente.
  Future<void> _cargarFiltradas({bool mas = false}) async {
    final turno = ++_turnoFiltro;
    setState(() {
      _errorFiltro = null;
      _cargandoFiltro = true;
      if (!mas) {
        _filtradas = [];
        _hayMasFiltro = false;
      }
    });
    try {
      final p = await TmdbService.descubrir(
        _filtros,
        mas ? _paginaFiltro + 1 : 1,
      );
      if (!mounted || turno != _turnoFiltro) return;
      setState(() {
        _filtradas = [..._filtradas, ...p.peliculas];
        _paginaFiltro = p.pagina;
        _hayMasFiltro = p.hayMas;
        _cargandoFiltro = false;
      });
    } catch (e) {
      if (!mounted || turno != _turnoFiltro) return;
      setState(() {
        // Si falla "Ver más", se conserva lo que ya había.
        if (!mas) _errorFiltro = '$e'.replaceFirst('Exception: ', '');
        _cargandoFiltro = false;
      });
    }
  }

  void _filtrar() {
    if (_hayFiltros) {
      _cargarFiltradas();
      return;
    }
    // Sin filtros se vuelve a la portada.
    _turnoFiltro++;
    setState(() {
      _orden = Orden.populares;
      _filtradas = [];
      _hayMasFiltro = false;
      _cargandoFiltro = false;
      _errorFiltro = null;
    });
  }

  void _quitarFiltros() {
    _decadas.clear();
    _generos.clear();
    _duraciones.clear();
    _plataformas.clear();
    _panel = null;
    _filtrar();
  }

  /// Abre el desplegable de un botón, o lo cierra si ya estaba abierto.
  void _alternar(_Panel panel) {
    FocusScope.of(context).unfocus();
    setState(() {
      if (_panel == panel) {
        _panel = null;
        return;
      }
      _panel = panel;
      _opciones = switch (panel) {
        _Panel.decada => Future.value(
            {for (final d in _decadasFiltro.entries) d.key: d.value},
          ),
        _Panel.genero => TmdbService.generos(),
        _Panel.plataforma => TmdbService.plataformas(),
        _Panel.duracion => Future.value(
            {for (final d in Duracion.values) d.index: d.etiqueta},
          ),
      };
    });
  }

  bool _elegida(_Panel panel, int id) => switch (panel) {
        _Panel.decada => _decadas.contains(id),
        _Panel.genero => _generos.contains(id),
        _Panel.plataforma => _plataformas.contains(id),
        _Panel.duracion => _duraciones.contains(Duracion.values[id]),
      };

  /// Marca o desmarca una opción. Se pueden elegir varias, así que el
  /// desplegable sigue abierto.
  void _elegir(_Panel panel, int id) {
    switch (panel) {
      case _Panel.decada:
        if (!_decadas.remove(id)) _decadas.add(id);
      case _Panel.genero:
        if (!_generos.remove(id)) _generos.add(id);
      case _Panel.plataforma:
        if (!_plataformas.remove(id)) _plataformas.add(id);
      case _Panel.duracion:
        final d = Duracion.values[id];
        if (!_duraciones.remove(d)) _duraciones.add(d);
    }
    _filtrar();
  }

  /// Abre una pantalla hija; si allí se cambia la propuesta, vuelve al ciclo.
  Future<void> _seguir(Future<bool?> pantalla) async {
    final volver = await pantalla;
    if (!mounted) return;
    if (volver == true && widget.cambio != null) {
      Navigator.pop(context, true);
      return;
    }
    recargar();
  }

  void _abrirFilm(PeliculaResumen p) {
    _recordar();
    _seguir(abrirPelicula(context, p.id, widget.clubId, widget.cambio));
  }

  void _abrirPersona(PersonaResumen p) {
    _recordar();
    _seguir(Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => PersonaPage(
          persona: p,
          clubId: widget.clubId,
          cambio: widget.cambio,
        ),
      ),
    ));
  }

  void _explorar(String titulo, Filtros filtros) {
    FocusScope.of(context).unfocus();
    _seguir(Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => ExplorarPage(
          clubId: widget.clubId,
          cambio: widget.cambio,
          titulo: titulo,
          filtros: filtros,
        ),
      ),
    ));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.cambio == null ? 'Buscar' : 'Cambiar propuesta'),
        automaticallyImplyLeading: widget.cambio != null,
      ),
      body: Column(
        children: [
          if (widget.cambio != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 6),
              child: Text(
                'Elige la película que sustituirá a '
                '«${widget.cambio!.titulo}».',
                style: Theme.of(context).textTheme.bodyMedium,
              ),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
            child: TextField(
              controller: _controller,
              onChanged: _alEscribir,
              onSubmitted: (_) {
                _recordar();
                _buscar();
              },
              textInputAction: TextInputAction.search,
              decoration: InputDecoration(
                hintText: 'Películas, directores, actores...',
                prefixIcon: const Icon(Icons.search),
                suffixIcon: _controller.text.isEmpty
                    ? null
                    : IconButton(
                        tooltip: 'Borrar',
                        icon: const Icon(Icons.close),
                        onPressed: () {
                          _controller.clear();
                          _alEscribir('');
                        },
                      ),
              ),
            ),
          ),
          if (_texto.length >= 2)
            SegmentedButton<bool>(
              segments: const [
                ButtonSegment(value: false, label: Text('Películas')),
                ButtonSegment(value: true, label: Text('Personas')),
              ],
              selected: {_personas},
              onSelectionChanged: (s) {
                setState(() {
                  _personas = s.first;
                  _films = [];
                  _gente = [];
                  _hayMas = false;
                });
                _buscar();
              },
            ),
          const SizedBox(height: 6),
          if (_cargando)
            const LinearProgressIndicator(minHeight: 2)
          else
            const SizedBox(height: 2),
          Expanded(child: _texto.length < 2 ? _explorador() : _lista()),
        ],
      ),
    );
  }

  /// Botones, desplegable y, debajo, la portada o las películas filtradas.
  Widget _explorador() {
    return Column(
      children: [
        _barraFiltros(),
        if (_panel != null) _desplegable(_panel!),
        Expanded(child: _hayFiltros ? _resultados() : _portada()),
      ],
    );
  }

  Widget _barraFiltros() {
    final t = Theme.of(context).textTheme;
    final colores = Theme.of(context).colorScheme;

    Widget filtro(
      _Panel panel,
      IconData icono,
      String texto, {
      required bool activo,
    }) {
      final abierto = _panel == panel;
      return Expanded(
        child: InkWell(
          onTap: () => _alternar(panel),
          child: Container(
            color: abierto ? colores.primary.withValues(alpha: 0.10) : null,
            padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 2),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: activo
                        ? colores.primary
                        : colores.primary.withValues(alpha: 0.14),
                  ),
                  child: Icon(
                    icono,
                    size: 20,
                    color: activo ? colores.onPrimary : colores.primary,
                  ),
                ),
                const SizedBox(height: 6),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(texto, style: t.labelMedium),
                ),
              ],
            ),
          ),
        ),
      );
    }

    String conCuenta(String texto, int n) => n == 0 ? texto : '$texto ($n)';

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 4),
      child: Material(
        color: colores.onSurface.withValues(alpha: 0.05),
        borderRadius: BorderRadius.circular(16),
        clipBehavior: Clip.antiAlias,
        child: Row(
          children: [
            filtro(
              _Panel.decada,
              Icons.calendar_today_outlined,
              _decadas.length == 1
                  ? _decadasFiltro[_decadas.first]!
                  : conCuenta('Década', _decadas.length),
              activo: _decadas.isNotEmpty,
            ),
            filtro(
              _Panel.genero,
              Icons.theater_comedy_outlined,
              conCuenta('Género', _generos.length),
              activo: _generos.isNotEmpty,
            ),
            filtro(
              _Panel.plataforma,
              Icons.tv,
              conCuenta('Plataforma', _plataformas.length),
              activo: _plataformas.isNotEmpty,
            ),
            filtro(
              _Panel.duracion,
              Icons.schedule,
              _duraciones.length == 1
                  ? _duraciones.first.nombre
                  : conCuenta('Duración', _duraciones.length),
              activo: _duraciones.isNotEmpty,
            ),
          ],
        ),
      ),
    );
  }

  Widget _desplegable(_Panel panel) {
    final colores = Theme.of(context).colorScheme;
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 4),
      padding: const EdgeInsets.all(8),
      constraints: const BoxConstraints(maxHeight: 220),
      decoration: BoxDecoration(
        color: colores.onSurface.withValues(alpha: 0.05),
        borderRadius: BorderRadius.circular(16),
      ),
      child: FutureBuilder<Map<int, String>>(
        key: ValueKey(panel),
        future: _opciones,
        builder: (context, s) {
          if (s.hasError) {
            return const Padding(
              padding: EdgeInsets.all(12),
              child: Text(
                'No se han podido cargar las opciones. '
                'Cierra el desplegable y vuelve a abrirlo.',
              ),
            );
          }
          final opciones = s.data;
          if (s.connectionState != ConnectionState.done || opciones == null) {
            return const LinearProgressIndicator(minHeight: 2);
          }
          if (panel == _Panel.plataforma) return _logos(opciones);
          if (panel == _Panel.duracion) return _tarjetasDuracion();
          if (panel == _Panel.decada) return _tarjetasDecada();
          return SingleChildScrollView(
            child: LayoutBuilder(
              builder: (context, medidas) {
                // Rejilla de casillas iguales, para localizarlas de un vistazo.
                final ancho = (medidas.maxWidth - 6) / 2;
                return Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final o in opciones.entries)
                      SizedBox(
                        width: ancho.floorToDouble(),
                        child: _casilla(panel, o.key, o.value),
                      ),
                  ],
                );
              },
            ),
          );
        },
      ),
    );
  }

  Widget _casilla(_Panel panel, int id, String texto) {
    final colores = Theme.of(context).colorScheme;
    final marcada = _elegida(panel, id);
    return Material(
      color: marcada
          ? colores.primary
          : colores.onSurface.withValues(alpha: 0.06),
      borderRadius: BorderRadius.circular(10),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => _elegir(panel, id),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 6),
          child: Text(
            texto,
            textAlign: TextAlign.center,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.labelLarge?.copyWith(
                  color: marcada ? colores.onPrimary : null,
                ),
          ),
        ),
      ),
    );
  }

  /// Tres tarjetas en línea, de menor a mayor: nombre y tiempo en horas.
  Widget _tarjetasDuracion() {
    return Row(
      children: [
        for (final d in Duracion.values)
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 3),
              child: _tarjeta(
                d.nombre,
                detalle: d.etiqueta,
                marcada: _duraciones.contains(d),
                alTocar: () => _elegir(_Panel.duracion, d.index),
              ),
            ),
          ),
      ],
    );
  }

  /// Rejilla de tres por tres, de la década más reciente a los clásicos.
  Widget _tarjetasDecada() {
    return SingleChildScrollView(
      child: LayoutBuilder(
        builder: (context, medidas) {
          final ancho = ((medidas.maxWidth - 12) / 3).floorToDouble();
          return Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final d in _decadasFiltro.entries)
                SizedBox(
                  width: ancho,
                  child: _tarjeta(
                    d.value,
                    marcada: _decadas.contains(d.key),
                    alTocar: () => _elegir(_Panel.decada, d.key),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }

  /// Casilla con un nombre y, si se indica, lo que abarca debajo.
  Widget _tarjeta(
    String titulo, {
    String? detalle,
    required bool marcada,
    required VoidCallback alTocar,
  }) {
    final t = Theme.of(context).textTheme;
    final colores = Theme.of(context).colorScheme;
    final color = marcada ? colores.onPrimary : null;
    return Material(
      color: marcada
          ? colores.primary
          : colores.onSurface.withValues(alpha: 0.06),
      borderRadius: BorderRadius.circular(12),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: alTocar,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  titulo,
                  style: t.titleSmall?.copyWith(color: color),
                ),
              ),
              if (detalle != null)
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child:
                      Text(detalle, style: t.bodySmall?.copyWith(color: color)),
                ),
            ],
          ),
        ),
      ),
    );
  }

  /// Plataformas como iconos en una sola línea deslizable.
  Widget _logos(Map<int, String> opciones) {
    final colores = Theme.of(context).colorScheme;
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final o in opciones.entries)
            Padding(
              padding: const EdgeInsets.only(right: 6),
              child: Tooltip(
                message: o.value,
                child: InkWell(
                  onTap: () => _elegir(_Panel.plataforma, o.key),
                  borderRadius: BorderRadius.circular(12),
                  child: Container(
                    width: 52,
                    height: 52,
                    padding: const EdgeInsets.all(3),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        width: 2,
                        color: _plataformas.contains(o.key)
                            ? colores.primary
                            : Colors.transparent,
                      ),
                    ),
                    child: _logo(o.key, o.value),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _logo(int id, String nombre) {
    final url = urlImagen(TmdbService.logosPlataformas[id], 'w92');
    if (url == null) {
      return Center(child: Text(nombre.substring(0, 1)));
    }
    return ClipRRect(
      borderRadius: BorderRadius.circular(8),
      child: Image.network(url, fit: BoxFit.cover),
    );
  }

  Widget _resultados() {
    if (_errorFiltro != null) {
      return ErrorVista(
        mensaje: _errorFiltro!,
        alReintentar: _cargarFiltradas,
      );
    }
    return CustomScrollView(
      // Al cambiar los filtros, la lista vuelve arriba.
      key: ValueKey(
        '$_decadas $_generos $_duraciones $_plataformas ${_orden.name}',
      ),
      slivers: [
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: Row(
              children: [
                TextButton.icon(
                  onPressed: _quitarFiltros,
                  icon: const Icon(Icons.close, size: 18),
                  label: const Text('Quitar filtros'),
                ),
                const Spacer(),
                PopupMenuButton<Orden>(
                  tooltip: 'Ordenar',
                  initialValue: _orden,
                  onSelected: (o) {
                    _orden = o;
                    _filtrar();
                  },
                  itemBuilder: (_) => [
                    for (final o in Orden.values)
                      PopupMenuItem(value: o, child: Text(o.etiqueta)),
                  ],
                  child: Padding(
                    padding: const EdgeInsets.all(8),
                    child: Row(
                      children: [
                        const Icon(Icons.swap_vert, size: 18),
                        const SizedBox(width: 4),
                        Text(_orden.etiqueta),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
          sliver: SliverGrid.builder(
            gridDelegate: rejillaPosters,
            itemCount: _filtradas.length,
            itemBuilder: (context, i) => TarjetaPelicula(
              pelicula: _filtradas[i],
              estado: _estados[_filtradas[i].id],
              alTocar: () => _abrirFilm(_filtradas[i]),
            ),
          ),
        ),
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
            child: Center(
              child: _cargandoFiltro
                  ? const CircularProgressIndicator()
                  : _hayMasFiltro
                      ? OutlinedButton(
                          onPressed: () => _cargarFiltradas(mas: true),
                          child: const Text('Ver más'),
                        )
                      : _filtradas.isEmpty
                          ? const Vacio(
                              icono: Icons.search_off,
                              titulo: 'Sin resultados',
                              texto: 'Prueba a quitar algún filtro.',
                            )
                          : const SizedBox(),
            ),
          ),
        ),
      ],
    );
  }

  Widget _portada() {
    final t = Theme.of(context).textTheme;
    return ListView(
      padding: const EdgeInsets.only(bottom: 16),
      children: [
        _carrusel('Más populares', Orden.populares),
        _carrusel('Mejor valoradas', Orden.valoradas),
        _carrusel('Estrenos recientes', Orden.recientes),
        if (_recientes.isNotEmpty) ...[
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 4),
            child: Text('Búsquedas recientes', style: t.titleMedium),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final r in _recientes)
                  InputChip(
                    label: Text(r),
                    onPressed: () {
                      _controller.text = r;
                      _buscar();
                    },
                    onDeleted: () => _guardarRecientes(
                      _recientes.where((x) => x != r).toList(),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ],
    );
  }

  Widget _carrusel(String titulo, Orden orden) {
    final filtros = Filtros(orden: orden);
    return CarruselPeliculas(
      key: ValueKey(orden),
      titulo: titulo,
      peliculas: _destacadas.putIfAbsent(
        orden,
        () => TmdbService.descubrir(filtros).then((p) => p.peliculas),
      ),
      estados: _estados,
      alAbrir: _abrirFilm,
      alVerTodas: () => _explorar(titulo, filtros),
      alReintentar: () => setState(() {
        _destacadas.remove(orden);
      }),
    );
  }

  Widget _lista() {
    if (_error != null) {
      return ErrorVista(mensaje: _error!, alReintentar: _buscar);
    }
    final total = _personas ? _gente.length : _films.length;
    if (total == 0) {
      if (_cargando) return const SizedBox();
      return ListView(
        children: const [
          SizedBox(height: 48),
          Vacio(
            icono: Icons.search_off,
            titulo: 'Sin resultados',
            texto: 'Prueba con otro nombre o con el título original.',
          ),
        ],
      );
    }
    return ListView.separated(
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      padding: const EdgeInsets.only(bottom: 24),
      itemCount: total + (_hayMas ? 1 : 0),
      separatorBuilder: (_, _) => const Divider(height: 1),
      itemBuilder: (context, i) {
        if (i == total) {
          return Padding(
            padding: const EdgeInsets.all(12),
            child: Center(
              child: _cargandoMas
                  ? const CircularProgressIndicator()
                  : OutlinedButton(
                      onPressed: _verMas,
                      child: const Text('Ver más'),
                    ),
            ),
          );
        }
        return _personas ? _filaPersona(_gente[i]) : _filaFilm(_films[i]);
      },
    );
  }

  Widget _filaFilm(PeliculaResumen p) {
    final t = Theme.of(context).textTheme;
    final estado = _estados[p.id];
    return InkWell(
      onTap: () => _abrirFilm(p),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        child: Row(
          children: [
            SizedBox(
              width: 56,
              height: 84,
              child: Poster(ruta: p.posterPath, tamano: 'w185'),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(p.titulo, style: t.titleSmall),
                  if (p.anio != null) Text('${p.anio}', style: t.bodySmall),
                  if (p.tituloOriginal != null && p.tituloOriginal != p.titulo)
                    Text(p.tituloOriginal!, style: t.bodySmall),
                  if (estado != null) ...[
                    const SizedBox(height: 4),
                    EtiquetaEstado(estado, sobreImagen: false),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _filaPersona(PersonaResumen p) {
    final foto = urlImagen(p.fotoPath, 'w185');
    return ListTile(
      leading: CircleAvatar(
        backgroundImage: foto == null ? null : NetworkImage(foto),
        child: foto == null ? const Icon(Icons.person) : null,
      ),
      title: Text(p.nombre),
      subtitle: p.oficio == null ? null : Text(p.oficio!),
      onTap: () => _abrirPersona(p),
    );
  }
}

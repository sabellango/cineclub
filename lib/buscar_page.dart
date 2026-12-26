import 'dart:async';

import 'package:material_ui/material_ui.dart';

import 'cambio_propuesta.dart';
import 'club_service.dart';
import 'componentes.dart';
import 'ficha_pelicula_page.dart';
import 'tmdb_service.dart';

/// Buscador de películas: cuadrícula de pósters. Las que ya están en el club
/// llevan su estado encima.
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
  bool _cargando = false;
  String? _error;
  List<PeliculaResumen>? _resultados;
  Map<int, String> _estados = {};

  @override
  void initState() {
    super.initState();
    recargar();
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

  void _alEscribir(String _) {
    _espera?.cancel();
    setState(() {}); // para mostrar u ocultar el botón de borrar
    _espera = Timer(const Duration(milliseconds: 450), _buscar);
  }

  Future<void> _buscar() async {
    _espera?.cancel();
    final texto = _controller.text.trim();
    if (texto.length < 2) {
      _turno++;
      setState(() {
        _resultados = null;
        _error = null;
        _cargando = false;
      });
      return;
    }
    final turno = ++_turno;
    setState(() {
      _cargando = true;
      _error = null;
    });
    try {
      final r = await TmdbService.buscar(texto);
      if (!mounted || turno != _turno) return;
      setState(() {
        _resultados = r;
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

  Future<void> _abrir(PeliculaResumen p) async {
    final hecho = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => FichaPeliculaPage(
          tmdbId: p.id,
          clubId: widget.clubId,
          cambio: widget.cambio,
        ),
      ),
    );
    if (!mounted) return;
    if (hecho == true && widget.cambio != null) {
      Navigator.pop(context, true); // vuelve al ciclo
      return;
    }
    recargar();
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
            Container(
              width: double.infinity,
              margin: const EdgeInsets.fromLTRB(16, 4, 16, 6),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                border: Border.all(
                  color: Theme.of(context).colorScheme.primary,
                ),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                'Elige la película que sustituirá a '
                '«${widget.cambio!.titulo}».',
                style: Theme.of(context).textTheme.bodyMedium,
              ),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
            child: TextField(
              controller: _controller,
              onChanged: _alEscribir,
              onSubmitted: (_) => _buscar(),
              textInputAction: TextInputAction.search,
              decoration: InputDecoration(
                hintText: 'Título de la película',
                prefixIcon: const Icon(Icons.search),
                suffixIcon: _controller.text.isEmpty
                    ? null
                    : IconButton(
                        tooltip: 'Borrar',
                        icon: const Icon(Icons.close),
                        onPressed: () {
                          _controller.clear();
                          _buscar();
                        },
                      ),
              ),
            ),
          ),
          if (_cargando)
            const LinearProgressIndicator(minHeight: 2)
          else
            const SizedBox(height: 2),
          Expanded(child: _contenido()),
        ],
      ),
    );
  }

  Widget _contenido() {
    if (_error != null) {
      return ErrorVista(mensaje: _error!, alReintentar: _buscar);
    }
    final r = _resultados;
    if (r == null) {
      return ListView(
        children: const [
          SizedBox(height: 48),
          Vacio(
            icono: Icons.movie_filter_outlined,
            titulo: 'Busca una película',
            texto: 'Escribe un título para ver dónde verla y proponerla al club.',
          ),
          AtribucionTmdb(),
        ],
      );
    }
    if (r.isEmpty) {
      return ListView(
        children: const [
          SizedBox(height: 48),
          Vacio(
            icono: Icons.search_off,
            titulo: 'Sin resultados',
            texto: 'Prueba con otro título o con el título original.',
          ),
        ],
      );
    }
    return CustomScrollView(
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      slivers: [
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
          sliver: SliverGrid.builder(
            gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
              maxCrossAxisExtent: 180,
              mainAxisSpacing: 18,
              crossAxisSpacing: 14,
              childAspectRatio: 0.54,
            ),
            itemCount: r.length,
            itemBuilder: (context, i) => _Tarjeta(
              pelicula: r[i],
              estado: _estados[r[i].id],
              alTocar: () => _abrir(r[i]),
            ),
          ),
        ),
        const SliverToBoxAdapter(child: AtribucionTmdb()),
      ],
    );
  }
}

class _Tarjeta extends StatelessWidget {
  final PeliculaResumen pelicula;
  final String? estado;
  final VoidCallback alTocar;

  const _Tarjeta({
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
          Text(
            pelicula.titulo,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: t.titleSmall,
          ),
          if (pelicula.anio != null) Text('${pelicula.anio}', style: t.bodySmall),
        ],
      ),
    );
  }
}

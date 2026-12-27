import 'dart:ui' show ImageFilter;

import 'package:material_ui/material_ui.dart';

import 'boton_proponer.dart';
import 'cambio_propuesta.dart';
import 'club_service.dart';
import 'componentes.dart';
import 'tema.dart';
import 'tmdb_service.dart';
import 'watchlist_service.dart';

/// Ficha de una película: cartel, sinopsis, dónde verla y proponerla al club.
class FichaPeliculaPage extends StatefulWidget {
  final int tmdbId;
  final String clubId;

  /// Si viene, el botón sustituye esa propuesta propia por esta película y la
  /// pantalla se cierra devolviendo true cuando se ha cambiado.
  final CambioPropuesta? cambio;

  const FichaPeliculaPage({
    super.key,
    required this.tmdbId,
    required this.clubId,
    this.cambio,
  });

  @override
  State<FichaPeliculaPage> createState() => _FichaPeliculaPageState();
}

class _FichaPeliculaPageState extends State<FichaPeliculaPage> {
  late Future<PeliculaDetalle> _detalle = TmdbService.detalle(widget.tmdbId);
  late final Future<Disponibilidad> _disponibilidad =
      TmdbService.disponibilidad(widget.tmdbId);

  /// Estado de la película en el club (null = todavía no está).
  String? _estado;

  /// Si está en mi watchlist (null = todavía no se sabe).
  bool? _guardada;

  @override
  void initState() {
    super.initState();
    _cargarEstado();
  }

  Future<void> _cargarEstado() async {
    try {
      final e = await ClubService.estadoEnClub(widget.clubId, widget.tmdbId);
      if (mounted) setState(() => _estado = e);
    } catch (_) {
      // Si falla, simplemente se ofrece el botón de proponer.
    }
    try {
      final g = await WatchlistService.contiene(widget.tmdbId);
      if (mounted) setState(() => _guardada = g);
    } catch (_) {
      // Si falla, no se muestra el botón de la watchlist.
    }
  }

  Future<void> _alternarWatchlist(PeliculaDetalle p) async {
    final estaba = _guardada!;
    setState(() => _guardada = null);
    try {
      if (estaba) {
        await WatchlistService.quitar(widget.tmdbId);
      } else {
        await WatchlistService.guardar(widget.tmdbId, p);
      }
      if (mounted) setState(() => _guardada = !estaba);
    } catch (_) {
      if (!mounted) return;
      setState(() => _guardada = estaba);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('No se ha podido actualizar tu watchlist')),
      );
    }
  }

  String _duracion(int m) {
    final h = m ~/ 60;
    final r = m % 60;
    if (h == 0) return '$r min';
    return r == 0 ? '$h h' : '$h h $r min';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(),
      body: FutureBuilder<PeliculaDetalle>(
        future: _detalle,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError) {
            return ErrorVista(
              mensaje: '${snapshot.error}'.replaceFirst('Exception: ', ''),
              alReintentar: () => setState(
                () => _detalle = TmdbService.detalle(widget.tmdbId),
              ),
            );
          }
          return _contenido(context, snapshot.data!);
        },
      ),
    );
  }

  Widget _contenido(BuildContext context, PeliculaDetalle p) {
    final t = Theme.of(context).textTheme;
    final fondo = Theme.of(context).colorScheme.surface;
    final fondoCartel = urlImagen(p.posterPath, 'w185');

    return ListView(
      padding: const EdgeInsets.only(bottom: 32),
      children: [
        // --- Cabecera: cartel sobre su propio reflejo desenfocado ---
        SizedBox(
          height: 310,
          child: Stack(
            fit: StackFit.expand,
            children: [
              if (fondoCartel != null)
                ClipRect(
                  child: ImageFiltered(
                    imageFilter: ImageFilter.blur(sigmaX: 28, sigmaY: 28),
                    child: Image.network(
                      fondoCartel,
                      fit: BoxFit.cover,
                      errorBuilder: (_, _, _) => const SizedBox.shrink(),
                    ),
                  ),
                ),
              DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [fondo.withValues(alpha: 0.5), fondo],
                  ),
                ),
              ),
              Center(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.45),
                        blurRadius: 24,
                        offset: const Offset(0, 10),
                      ),
                    ],
                  ),
                  child: SizedBox(
                    width: 156,
                    child: Poster(ruta: p.posterPath, tamano: 'w342'),
                  ),
                ),
              ),
            ],
          ),
        ),

        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SizedBox(height: 8),
              Text(p.titulo, style: t.headlineMedium),
              if (p.tituloOriginal != null && p.tituloOriginal != p.titulo) ...[
                const SizedBox(height: 4),
                Text(
                  p.tituloOriginal!,
                  style: t.bodyMedium?.copyWith(color: context.apagado),
                ),
              ],
              const SizedBox(height: 12),
              Wrap(
                spacing: 18,
                runSpacing: 6,
                children: [
                  if (p.anio != null) Text('${p.anio}', style: t.titleSmall),
                  if (p.duracionMin != null && p.duracionMin! > 0)
                    Text(_duracion(p.duracionMin!), style: t.titleSmall),
                ],
              ),
              if (p.generos.isNotEmpty) ...[
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final g in p.generos)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          border: Border.all(color: context.linea),
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: Text(g, style: t.labelMedium),
                      ),
                  ],
                ),
              ],
              const SizedBox(height: 22),

              // --- Acción principal ---
              if (_estado == null)
                BotonProponer(
                  clubId: widget.clubId,
                  tmdbId: widget.tmdbId,
                  titulo: p.titulo,
                  tituloOriginal: p.tituloOriginal,
                  anio: p.anio,
                  posterPath: p.posterPath,
                  sinopsis: p.sinopsis,
                  duracionMin: p.duracionMin,
                  generos: p.generos,
                  cambio: widget.cambio,
                  alProponer: widget.cambio != null
                      ? () => Navigator.pop(context, true)
                      : _cargarEstado,
                )
              else
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    border: Border.all(color: context.linea),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Row(
                    children: [
                      EtiquetaEstado(_estado!),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          _estado == 'vista'
                              ? 'El club ya la ha visto.'
                              : 'Ya está propuesta en el club.',
                          style: t.bodyMedium,
                        ),
                      ),
                    ],
                  ),
                ),

              // --- Mi watchlist ---
              if (_guardada != null && widget.cambio == null) ...[
                const SizedBox(height: 12),
                // Mismo ancho, alto, forma y letra que "Proponer al club"
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      textStyle: Theme.of(
                        context,
                      ).filledButtonTheme.style?.textStyle?.resolve({}),
                    ),
                    onPressed: () => _alternarWatchlist(p),
                    icon: Icon(
                      _guardada! ? Icons.bookmark : Icons.bookmark_border,
                    ),
                    label: Text(
                      _guardada!
                          ? 'Quitar de mi watchlist'
                          : 'Guardar en mi watchlist',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ),
              ],

              // --- Sinopsis ---
              const SizedBox(height: 28),
              Text('Sinopsis', style: t.titleLarge),
              const SizedBox(height: 8),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 620),
                child: Text(
                  p.sinopsis.isEmpty ? 'Sin sinopsis en español.' : p.sinopsis,
                  style: t.bodyLarge,
                ),
              ),

              // --- Dónde verla ---
              const SizedBox(height: 28),
              Text('Dónde verla en España', style: t.titleLarge),
              const SizedBox(height: 12),
              FutureBuilder<Disponibilidad>(
                future: _disponibilidad,
                builder: (context, snap) {
                  if (snap.connectionState != ConnectionState.done) {
                    return const Padding(
                      padding: EdgeInsets.all(8),
                      child: CircularProgressIndicator(),
                    );
                  }
                  if (snap.hasError) {
                    return Text(
                      'No se han podido cargar las plataformas.',
                      style: t.bodyMedium?.copyWith(color: context.apagado),
                    );
                  }
                  final d = snap.data!;
                  if (d.vacia) {
                    return Text(
                      'No hay datos de plataformas para esta película en España.',
                      style: t.bodyMedium?.copyWith(color: context.apagado),
                    );
                  }
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _Grupo(titulo: 'Suscripción', proveedores: d.suscripcion),
                      _Grupo(titulo: 'Alquiler', proveedores: d.alquiler),
                      _Grupo(titulo: 'Compra', proveedores: d.compra),
                    ],
                  );
                },
              ),
              const SizedBox(height: 24),
              Text(
                'Datos de disponibilidad: JustWatch.',
                style: t.bodySmall,
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _Grupo extends StatelessWidget {
  final String titulo;
  final List<Proveedor> proveedores;

  const _Grupo({required this.titulo, required this.proveedores});

  @override
  Widget build(BuildContext context) {
    if (proveedores.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(titulo, style: Theme.of(context).textTheme.labelLarge),
          const SizedBox(height: 8),
          Wrap(
            spacing: 12,
            runSpacing: 12,
            children: [for (final p in proveedores) _Plataforma(p)],
          ),
        ],
      ),
    );
  }
}

class _Plataforma extends StatelessWidget {
  final Proveedor proveedor;

  const _Plataforma(this.proveedor);

  @override
  Widget build(BuildContext context) {
    final logo = urlImagen(proveedor.logoPath, 'w92');
    return SizedBox(
      width: 68,
      child: Column(
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(10),
            child: SizedBox(
              width: 48,
              height: 48,
              child: logo == null
                  ? ColoredBox(
                      color: Theme.of(context).colorScheme.surfaceContainerHigh,
                      child: Icon(Icons.play_circle_outline, color: context.apagado),
                    )
                  : Image.network(
                      logo,
                      fit: BoxFit.cover,
                      errorBuilder: (_, _, _) => const SizedBox.shrink(),
                    ),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            proveedor.nombre,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.labelSmall,
          ),
        ],
      ),
    );
  }
}

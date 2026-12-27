import 'dart:ui';

import 'package:material_ui/material_ui.dart';

import 'explorar_page.dart';
import 'tmdb_service.dart';

const _ancho = 112.0;
const _alto = 224.0;

/// Fila de pósters que se desliza con el dedo.
class CarruselPeliculas extends StatelessWidget {
  final String titulo;
  final Future<List<PeliculaResumen>> peliculas;
  final Map<int, String> estados;
  final void Function(PeliculaResumen) alAbrir;
  final VoidCallback alVerTodas;
  final VoidCallback alReintentar;

  const CarruselPeliculas({
    super.key,
    required this.titulo,
    required this.peliculas,
    required this.estados,
    required this.alAbrir,
    required this.alVerTodas,
    required this.alReintentar,
  });

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Aire y una línea fina separan cada categoría de la anterior.
        const Padding(
          padding: EdgeInsets.fromLTRB(16, 20, 16, 0),
          child: Divider(height: 1),
        ),
        // Toda la cabecera abre la lista completa.
        InkWell(
          onTap: alVerTodas,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 18, 12, 16),
            child: Row(
              children: [
                Container(
                  width: 4,
                  height: 22,
                  margin: const EdgeInsets.only(right: 10),
                  decoration: BoxDecoration(
                    color: tema.colorScheme.primary,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                Expanded(
                  child: Text(titulo, style: tema.textTheme.titleLarge),
                ),
                Text(
                  'Ver todas',
                  style: tema.textTheme.labelLarge?.copyWith(
                    color: tema.colorScheme.primary,
                  ),
                ),
                Icon(
                  Icons.chevron_right,
                  size: 20,
                  color: tema.colorScheme.primary,
                ),
              ],
            ),
          ),
        ),
        SizedBox(height: _alto, child: _fila(context)),
      ],
    );
  }

  Widget _fila(BuildContext context) {
    return FutureBuilder<List<PeliculaResumen>>(
      future: peliculas,
      builder: (context, s) {
        if (s.connectionState != ConnectionState.done) {
          return const Center(child: CircularProgressIndicator());
        }
        if (s.hasError) {
          return Center(
            child: TextButton.icon(
              onPressed: alReintentar,
              icon: const Icon(Icons.refresh),
              label: const Text('Reintentar'),
            ),
          );
        }
        final lista = s.data!;
        if (lista.isEmpty) {
          return const Center(child: Text('Sin películas por ahora.'));
        }
        return ScrollConfiguration(
          // Para poder arrastrar también con el ratón en el navegador.
          behavior: ScrollConfiguration.of(context).copyWith(
            dragDevices: PointerDeviceKind.values.toSet(),
            scrollbars: false,
          ),
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            itemCount: lista.length,
            separatorBuilder: (_, _) => const SizedBox(width: 12),
            itemBuilder: (context, i) => SizedBox(
              width: _ancho,
              child: TarjetaPelicula(
                pelicula: lista[i],
                estado: estados[lista[i].id],
                alTocar: () => alAbrir(lista[i]),
              ),
            ),
          ),
        );
      },
    );
  }
}

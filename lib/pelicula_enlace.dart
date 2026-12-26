import 'package:material_ui/material_ui.dart';

import 'ficha_pelicula_page.dart';
import 'tema.dart';

/// Abre la ficha de una película (sinopsis y dónde verla).
Future<void> abrirFichaPelicula(
  BuildContext context, {
  required String clubId,
  required int tmdbId,
}) async {
  await Navigator.push(
    context,
    MaterialPageRoute(
      builder: (_) => FichaPeliculaPage(tmdbId: tmdbId, clubId: clubId),
    ),
  );
}

/// Hace tocable un cartel o un título para abrir la ficha de la película.
///
///   PeliLink(tmdbId: id, clubId: clubId, child: Poster(ruta: ruta))
class PeliLink extends StatelessWidget {
  final int tmdbId;
  final String clubId;
  final Widget child;

  const PeliLink({
    super.key,
    required this.tmdbId,
    required this.clubId,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(6),
      onTap: () => abrirFichaPelicula(context, clubId: clubId, tmdbId: tmdbId),
      child: child,
    );
  }
}

/// Título de película tocable (subrayado con puntos, como los nombres de los
/// socios).
class TituloPeli extends StatelessWidget {
  final String titulo;
  final int tmdbId;
  final String clubId;
  final TextStyle? style;
  final int? maxLines;

  const TituloPeli({
    super.key,
    required this.titulo,
    required this.tmdbId,
    required this.clubId,
    this.style,
    this.maxLines,
  });

  @override
  Widget build(BuildContext context) {
    final base = style ?? Theme.of(context).textTheme.bodyMedium;
    return PeliLink(
      tmdbId: tmdbId,
      clubId: clubId,
      child: Text(
        titulo,
        maxLines: maxLines,
        overflow: maxLines == null ? null : TextOverflow.ellipsis,
        style: base?.copyWith(
          decoration: TextDecoration.underline,
          decorationStyle: TextDecorationStyle.dotted,
          decorationColor: context.apagado,
        ),
      ),
    );
  }
}

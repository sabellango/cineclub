/// Propuesta propia que se está sustituyendo por otra película.
/// Se pasa de ciclo_detalle_page -> buscar_page -> ficha_pelicula_page ->
/// boton_proponer.
class CambioPropuesta {
  final String clubPeliculaId;
  final String cicloId;
  final String titulo;

  const CambioPropuesta({
    required this.clubPeliculaId,
    required this.cicloId,
    required this.titulo,
  });
}

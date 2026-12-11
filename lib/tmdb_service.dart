import 'dart:convert';

import 'package:http/http.dart' as http;

// El token de TMDB (API Read Access Token) NO se escribe en el código.
// Se pasa al ejecutar la app:
//   flutter run -d chrome --dart-define=TMDB_TOKEN=tu_token
const tmdbToken = String.fromEnvironment('TMDB_TOKEN');

const _base = 'https://api.themoviedb.org/3';
const _imagenes = 'https://image.tmdb.org/t/p';

/// Región para la disponibilidad en plataformas de streaming.
const regionStreaming = 'ES';

/// URL completa de una imagen de TMDB. [tam] puede ser w92, w185, w342, w500...
String? urlImagen(String? ruta, String tam) =>
    ruta == null ? null : '$_imagenes/$tam$ruta';

int? _anio(dynamic fecha) {
  if (fecha is String && fecha.length >= 4) {
    return int.tryParse(fecha.substring(0, 4));
  }
  return null;
}

/// Película tal y como sale en los resultados de búsqueda.
class PeliculaResumen {
  final int id;
  final String titulo;
  final String? posterPath;
  final int? anio;

  PeliculaResumen({
    required this.id,
    required this.titulo,
    this.posterPath,
    this.anio,
  });

  factory PeliculaResumen.desde(Map<String, dynamic> j) => PeliculaResumen(
        id: j['id'] as int,
        titulo: (j['title'] ?? '') as String,
        posterPath: j['poster_path'] as String?,
        anio: _anio(j['release_date']),
      );
}

/// Ficha completa de una película.
class PeliculaDetalle {
  final int id;
  final String titulo;
  final String? tituloOriginal;
  final int? anio;
  final String? posterPath;
  final String sinopsis;
  final int? duracionMin;
  final List<String> generos;

  PeliculaDetalle({
    required this.id,
    required this.titulo,
    this.tituloOriginal,
    this.anio,
    this.posterPath,
    required this.sinopsis,
    this.duracionMin,
    required this.generos,
  });

  factory PeliculaDetalle.desde(Map<String, dynamic> j) => PeliculaDetalle(
        id: j['id'] as int,
        titulo: (j['title'] ?? '') as String,
        tituloOriginal: j['original_title'] as String?,
        anio: _anio(j['release_date']),
        posterPath: j['poster_path'] as String?,
        sinopsis: (j['overview'] ?? '') as String,
        duracionMin: j['runtime'] as int?,
        generos: ((j['genres'] ?? []) as List)
            .map((g) => (g as Map<String, dynamic>)['name'] as String)
            .toList(),
      );
}

class Proveedor {
  final String nombre;
  final String? logoPath;

  Proveedor(this.nombre, this.logoPath);

  factory Proveedor.desde(Map<String, dynamic> j) =>
      Proveedor(j['provider_name'] as String, j['logo_path'] as String?);
}

/// Dónde se puede ver una película en la región configurada.
class Disponibilidad {
  final List<Proveedor> suscripcion;
  final List<Proveedor> alquiler;
  final List<Proveedor> compra;
  final String? enlace;

  Disponibilidad({
    required this.suscripcion,
    required this.alquiler,
    required this.compra,
    this.enlace,
  });

  bool get vacia => suscripcion.isEmpty && alquiler.isEmpty && compra.isEmpty;
}

class TmdbService {
  static Future<Map<String, dynamic>> _get(
    String ruta, [
    Map<String, String>? params,
  ]) async {
    if (tmdbToken.isEmpty) {
      throw Exception(
        'Falta el token de TMDB. Ejecuta la app con '
        '--dart-define=TMDB_TOKEN=tu_token',
      );
    }
    final uri = Uri.parse('$_base$ruta').replace(queryParameters: params);
    final res = await http.get(uri, headers: {
      'Authorization': 'Bearer $tmdbToken',
      'accept': 'application/json',
    });
    if (res.statusCode != 200) {
      throw Exception('TMDB respondió con el código ${res.statusCode}');
    }
    return jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>;
  }

  static Future<List<PeliculaResumen>> buscar(String texto) async {
    final json = await _get('/search/movie', {
      'query': texto,
      'language': 'es-ES',
      'include_adult': 'false',
    });
    return ((json['results'] ?? []) as List)
        .map((e) => PeliculaResumen.desde(e as Map<String, dynamic>))
        .toList();
  }

  static Future<PeliculaDetalle> detalle(int id) async {
    final json = await _get('/movie/$id', {'language': 'es-ES'});
    return PeliculaDetalle.desde(json);
  }

  static List<Proveedor> _lista(dynamic l) => ((l ?? []) as List)
      .map((e) => Proveedor.desde(e as Map<String, dynamic>))
      .toList();

  static Future<Disponibilidad> disponibilidad(int id) async {
    final json = await _get('/movie/$id/watch/providers');
    final resultados = (json['results'] ?? {}) as Map<String, dynamic>;
    final region = resultados[regionStreaming] as Map<String, dynamic>?;
    if (region == null) {
      return Disponibilidad(suscripcion: [], alquiler: [], compra: []);
    }
    return Disponibilidad(
      suscripcion: _lista(region['flatrate']),
      alquiler: _lista(region['rent']),
      compra: _lista(region['buy']),
      enlace: region['link'] as String?,
    );
  }
}

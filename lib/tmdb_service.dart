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
  final String? tituloOriginal;

  PeliculaResumen({
    required this.id,
    required this.titulo,
    this.posterPath,
    this.anio,
    this.tituloOriginal,
  });

  factory PeliculaResumen.desde(Map<String, dynamic> j) => PeliculaResumen(
        id: j['id'] as int,
        titulo: (j['title'] ?? '') as String,
        posterPath: j['poster_path'] as String?,
        anio: _anio(j['release_date']),
        tituloOriginal: j['original_title'] as String?,
      );
}

/// Una página de resultados.
class PaginaPeliculas {
  final List<PeliculaResumen> peliculas;
  final int pagina;
  final int totalPaginas;

  PaginaPeliculas(this.peliculas, this.pagina, this.totalPaginas);

  bool get hayMas => pagina < totalPaginas;
}

/// Franjas de duración que se pueden elegir en el buscador.
enum Duracion {
  corta('Corta', 'Menos de 1 h 30', 40, 89),
  media('Normal', 'De 1 h 30 a 2 h', 90, 120),
  larga('Larga', 'Más de 2 h', 121, null);

  final String nombre;
  final String etiqueta;
  final int desde;
  final int? hasta;

  const Duracion(this.nombre, this.etiqueta, this.desde, this.hasta);
}

/// Formas de ordenar al explorar. [minVotos] evita que encabecen la lista
/// películas que casi nadie ha puntuado.
enum Orden {
  populares('Más populares', 'popularity.desc', 0),
  valoradas('Mejor valoradas', 'vote_average.desc', 300),
  recientes('Más recientes', 'primary_release_date.desc', 20),
  antiguas('Más antiguas', 'primary_release_date.asc', 20);

  final String etiqueta;
  final String parametro;
  final int minVotos;

  const Orden(this.etiqueta, this.parametro, this.minVotos);
}

/// Década que agrupa todo lo estrenado antes de 1950.
const decadaClasicos = 0;

/// Filtros del buscador.
class Filtros {
  /// Primer año de la década (1980, 1990...) o [decadaClasicos].
  final int? decada;

  /// Varias décadas a la vez. Se suman a [decada].
  final Set<int> decadasElegidas;
  final Set<int> generos;
  final Duracion? duracion;

  /// Varias franjas a la vez. Se suman a [duracion].
  final Set<Duracion> duraciones;
  final Set<int> plataformas;
  final Orden orden;

  const Filtros({
    this.decada,
    this.decadasElegidas = const {},
    this.generos = const {},
    this.duracion,
    this.duraciones = const {},
    this.plataformas = const {},
    this.orden = Orden.populares,
  });

  bool get vacios =>
      decada == null &&
      decadasElegidas.isEmpty &&
      generos.isEmpty &&
      duracion == null &&
      duraciones.isEmpty &&
      plataformas.isEmpty &&
      orden == Orden.populares;
}

/// Persona (dirección, reparto...) en los resultados de búsqueda.
class PersonaResumen {
  final int id;
  final String nombre;
  final String? fotoPath;
  final String? oficio;

  PersonaResumen(this.id, this.nombre, this.fotoPath, this.oficio);

  factory PersonaResumen.desde(Map<String, dynamic> j) => PersonaResumen(
        j['id'] as int,
        (j['name'] ?? '') as String,
        j['profile_path'] as String?,
        switch (j['known_for_department']) {
          'Directing' => 'Dirección',
          'Acting' => 'Interpretación',
          'Writing' => 'Guion',
          _ => null,
        },
      );
}

/// Películas de una persona, separadas por su papel.
class Filmografia {
  final List<PeliculaResumen> direccion;
  final List<PeliculaResumen> reparto;

  Filmografia(this.direccion, this.reparto);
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

  static PaginaPeliculas _pagina(Map<String, dynamic> json) => PaginaPeliculas(
        ((json['results'] ?? []) as List)
            .map((e) => PeliculaResumen.desde(e as Map<String, dynamic>))
            .toList(),
        (json['page'] ?? 1) as int,
        (json['total_pages'] ?? 1) as int,
      );

  static Future<PaginaPeliculas> buscarPagina(
    String texto, [
    int pagina = 1,
  ]) async {
    return _pagina(await _get('/search/movie', {
      'query': texto,
      'language': 'es-ES',
      'include_adult': 'false',
      'page': '$pagina',
    }));
  }

  static Future<List<PeliculaResumen>> buscar(String texto) async =>
      (await buscarPagina(texto)).peliculas;

  /// Busca personas (dirección, reparto...) por nombre.
  static Future<List<PersonaResumen>> buscarPersonas(String texto) async {
    final json = await _get('/search/person', {
      'query': texto,
      'language': 'es-ES',
      'include_adult': 'false',
    });
    return ((json['results'] ?? []) as List)
        .map((e) => PersonaResumen.desde(e as Map<String, dynamic>))
        .toList();
  }

  /// Películas que ha dirigido y en las que ha actuado, de más a menos nueva.
  static Future<Filmografia> filmografia(int personaId) async {
    final json = await _get('/person/$personaId/movie_credits', {
      'language': 'es-ES',
    });

    List<Map<String, dynamic>> creditos(String clave) =>
        ((json[clave] ?? []) as List).cast<Map<String, dynamic>>();

    String fecha(Map<String, dynamic> c) =>
        (c['release_date'] ?? '') as String;

    List<PeliculaResumen> ordenar(Iterable<Map<String, dynamic>> lista) {
      // Una película puede salir repetida si tiene varios papeles en ella.
      final unicas = {for (final c in lista) c['id'] as int: c}.values.toList()
        ..sort((a, b) => fecha(b).compareTo(fecha(a)));
      return unicas.map(PeliculaResumen.desde).toList();
    }

    return Filmografia(
      ordenar(creditos('crew').where((c) => c['job'] == 'Director')),
      ordenar(creditos('cast')),
    );
  }

  /// Explora el catálogo con los filtros y el orden elegidos.
  static Future<PaginaPeliculas> descubrir(Filtros f, [int pagina = 1]) async {
    final params = <String, String>{
      'language': 'es-ES',
      'include_adult': 'false',
      'sort_by': f.orden.parametro,
      'vote_count.gte': '${f.orden.minVotos}',
      'page': '$pagina',
    };
    if (f.generos.isNotEmpty) {
      params['with_genres'] = f.generos.join('|'); // cualquiera de ellos
    }
    if (f.plataformas.isNotEmpty) {
      params['watch_region'] = regionStreaming;
      params['with_watch_providers'] = f.plataformas.join('|');
      params['with_watch_monetization_types'] = 'flatrate';
    }

    // TMDB solo admite un intervalo de fechas y otro de duración por consulta:
    // las opciones seguidas se unen y las separadas se piden por separado.
    final anios = {...f.decadasElegidas, ?f.decada}.toList()..sort();
    final periodos = <(int, int)>[]; // primera y última década de cada tramo
    for (final d in anios) {
      final sigue = periodos.isNotEmpty &&
          d ==
              (periodos.last.$2 == decadaClasicos
                  ? 1950
                  : periodos.last.$2 + 10);
      if (sigue) {
        periodos.last = (periodos.last.$1, d);
      } else {
        periodos.add((d, d));
      }
    }
    final ahora = DateTime.now();
    final hoy = ahora.toIso8601String().substring(0, 10);
    final fechas = <Map<String, String>>[
      // Sin estrenos futuros.
      if (periodos.isEmpty) {'primary_release_date.lte': hoy},
      for (final (desde, hasta) in periodos)
        {
          if (desde != decadaClasicos)
            'primary_release_date.gte': '$desde-01-01',
          'primary_release_date.lte': hasta == decadaClasicos
              ? '1949-12-31'
              : hasta + 9 < ahora.year
                  ? '${hasta + 9}-12-31'
                  : hoy,
        },
    ];

    final elegidas = {...f.duraciones, ?f.duracion};
    final tramos = <(int, int?)>[];
    for (final d in Duracion.values.where(elegidas.contains)) {
      if (tramos.isNotEmpty && tramos.last.$2 == d.desde - 1) {
        tramos.last = (tramos.last.$1, d.hasta);
      } else {
        tramos.add((d.desde, d.hasta));
      }
    }
    final minutos = <Map<String, String>>[
      if (tramos.isEmpty) {},
      for (final (desde, hasta) in tramos)
        {
          'with_runtime.gte': '$desde',
          if (hasta != null) 'with_runtime.lte': '$hasta',
        },
    ];

    final respuestas = await Future.wait([
      for (final periodo in fechas)
        for (final duracion in minutos)
          _get('/discover/movie', {...params, ...periodo, ...duracion}),
    ]);
    if (respuestas.length == 1) return _pagina(respuestas.first);

    // Junta las listas respetando el orden elegido.
    num valor(Map<String, dynamic> j, String clave) => (j[clave] ?? 0) as num;
    String fecha(Map<String, dynamic> j) =>
        (j['release_date'] ?? '') as String;
    final juntas = [
      for (final r in respuestas)
        ...((r['results'] ?? []) as List).cast<Map<String, dynamic>>(),
    ]..sort((a, b) => switch (f.orden) {
          Orden.populares =>
            valor(b, 'popularity').compareTo(valor(a, 'popularity')),
          Orden.valoradas =>
            valor(b, 'vote_average').compareTo(valor(a, 'vote_average')),
          Orden.recientes => fecha(b).compareTo(fecha(a)),
          Orden.antiguas => fecha(a).compareTo(fecha(b)),
        });
    return _pagina({
      'results': juntas,
      'page': pagina,
      'total_pages': respuestas
          .map((r) => (r['total_pages'] ?? 1) as int)
          .reduce((a, b) => a > b ? a : b),
    });
  }

  static Map<int, String>? _generos;
  static Map<int, String>? _plataformas;

  /// Géneros de cine: id y nombre.
  static Future<Map<int, String>> generos() async {
    if (_generos != null) return _generos!;
    final json = await _get('/genre/movie/list', {'language': 'es-ES'});
    return _generos = {
      for (final g in (json['genres'] ?? []) as List)
        (g as Map<String, dynamic>)['id'] as int: g['name'] as String,
    };
  }

  /// Logo de cada plataforma, por id. Se rellena al pedir [plataformas].
  static final Map<int, String> logosPlataformas = {};

  /// Plataformas de suscripción que se ofrecen en el filtro, en este orden.
  /// Para añadir otra, basta con poner aquí cómo empieza su nombre en TMDB.
  static final _principales = [
    r'Netflix',
    r'Amazon Prime Video',
    r'(HBO )?Max\b',
    r'Disney ?(\+|Plus)',
    r'Movistar Plus',
    r'Apple TV',
    r'Filmin\b',
    r'SkyShowtime',
    r'MUBI',
    r'Atres ?Player',
    r'Crunchyroll',
  ].map((p) => RegExp('^$p', caseSensitive: false)).toList();

  /// Variantes que no son la opción principal: tiendas de alquiler, planes
  /// con anuncios y canales contratados dentro de otra plataforma.
  static final _variantes = RegExp(r'Store|with Ads|Channel');

  /// Una sola opción por plataforma: id y nombre.
  static Future<Map<int, String>> plataformas() async {
    if (_plataformas != null) return _plataformas!;
    final json = await _get('/watch/providers/movie', {
      'language': 'es-ES',
      'watch_region': regionStreaming,
    });
    String nombre(Map<String, dynamic> p) => p['provider_name'] as String;
    final lista = ((json['results'] ?? []) as List)
        .cast<Map<String, dynamic>>()
        .where((p) => !_variantes.hasMatch(nombre(p)))
        .toList();
    final elegidas = <int, String>{};
    for (final marca in _principales) {
      // De cada marca, la del nombre más corto es la opción básica.
      final de = lista.where((p) => marca.hasMatch(nombre(p))).toList()
        ..sort((a, b) => nombre(a).length.compareTo(nombre(b).length));
      if (de.isEmpty) continue;
      final id = de.first['provider_id'] as int;
      elegidas[id] = nombre(de.first);
      final logo = de.first['logo_path'] as String?;
      if (logo != null) logosPlataformas[id] = logo;
    }
    return _plataformas = elegidas;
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

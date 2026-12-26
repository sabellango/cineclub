import 'package:supabase_flutter/supabase_flutter.dart';

/// Datos de solo lectura para el resumen de los ciclos completados:
/// notas, comentarios y quién vio cada película.

/// 3.8 -> "3,8"
String formatoNota(double v) => v.toStringAsFixed(1).replaceAll('.', ',');

/// Reseña de un socio sobre una película del club.
class ResenaCiclo {
  final String userId;
  final String nombre;
  final int? nota;
  final String? texto;
  final bool spoiler;

  const ResenaCiclo({
    required this.userId,
    required this.nombre,
    this.nota,
    this.texto,
    this.spoiler = false,
  });
}

/// Notas, comentarios y visionados de una película (club_peliculas.id).
class ResumenPelicula {
  final List<ResenaCiclo> resenas;
  final Set<String> vistaPor;

  const ResumenPelicula({this.resenas = const [], this.vistaPor = const {}});

  List<int> get _notas => [
        for (final r in resenas)
          if (r.nota != null) r.nota!,
      ];

  int get numNotas => _notas.length;

  int get sumaNotas => _notas.fold(0, (a, b) => a + b);

  double? get media => numNotas == 0 ? null : sumaNotas / numNotas;

  /// Reseñas que traen texto.
  List<ResenaCiclo> get comentarios => [
        for (final r in resenas)
          if (r.texto != null) r,
      ];
}

/// Resumen de un conjunto de películas, indexado por club_peliculas.id.
class ResumenCiclos {
  final Map<String, ResumenPelicula> porPelicula;

  /// user_id -> nombre de los socios del club.
  final Map<String, String> nombres;

  /// false si alguna consulta falló (se muestra un aviso).
  final bool completo;

  const ResumenCiclos(
    this.porPelicula, {
    this.nombres = const {},
    this.completo = true,
  });

  ResumenPelicula de(String clubPeliculaId) =>
      porPelicula[clubPeliculaId] ?? const ResumenPelicula();
}

/// Cifras de un ciclo calculadas a partir de sus películas vistas.
class DatosCiclo {
  final List<Map<String, dynamic>> vistas;
  final int total;
  final int sumaNotas;
  final int numNotas;
  final int numComentarios;
  final Map<String, dynamic>? favorita;
  final double? mediaFavorita;
  final int notasFavorita;
  final Map<String, dynamic>? masComentada;
  final int comentariosMasComentada;

  const DatosCiclo._({
    required this.vistas,
    required this.total,
    required this.sumaNotas,
    required this.numNotas,
    required this.numComentarios,
    required this.favorita,
    required this.mediaFavorita,
    required this.notasFavorita,
    required this.masComentada,
    required this.comentariosMasComentada,
  });

  double? get media => numNotas == 0 ? null : sumaNotas / numNotas;

  factory DatosCiclo.de(
    List<Map<String, dynamic>> films,
    ResumenCiclos res,
  ) {
    final vistas = [
      for (final f in films)
        if (f['estado'] == 'vista') f,
    ];
    var suma = 0;
    var n = 0;
    var com = 0;
    Map<String, dynamic>? fav;
    double? favMedia;
    var favN = 0;
    Map<String, dynamic>? masCom;
    var comMax = 0;

    for (final f in vistas) {
      final r = res.de('${f['id']}');
      suma += r.sumaNotas;
      n += r.numNotas;
      com += r.comentarios.length;
      final m = r.media;
      if (m != null &&
          (favMedia == null ||
              m > favMedia ||
              (m == favMedia && r.numNotas > favN))) {
        fav = f;
        favMedia = m;
        favN = r.numNotas;
      }
      if (r.comentarios.length > comMax) {
        masCom = f;
        comMax = r.comentarios.length;
      }
    }

    return DatosCiclo._(
      vistas: vistas,
      total: films.length,
      sumaNotas: suma,
      numNotas: n,
      numComentarios: com,
      favorita: fav,
      mediaFavorita: favMedia,
      notasFavorita: favN,
      masComentada: masCom,
      comentariosMasComentada: comMax,
    );
  }
}

/// Lee reseñas y visionados del club. Nunca lanza: si algo falla devuelve lo
/// que haya y marca `completo: false`.
///
/// Las reseñas y los visionados se guardan por club y película de TMDB
/// (no por club_peliculas.id), así que se leen por tmdb_id y se reparten
/// entre las filas de club_peliculas que correspondan.
class ResumenService {
  static SupabaseClient get _db => Supabase.instance.client;

  /// [films] = filas de club_peliculas (necesitan 'id' y 'tmdb_id').
  static Future<ResumenCiclos> cargar(
    String clubId,
    List<Map<String, dynamic>> films,
  ) async {
    final tmdbIds = <int>{
      for (final f in films)
        if (f['tmdb_id'] != null) (f['tmdb_id'] as num).toInt(),
    }.toList();
    if (tmdbIds.isEmpty) return const ResumenCiclos({});
    var completo = true;

    final nombres = <String, String>{};
    try {
      final m = await _db
          .from('miembros')
          .select('user_id, profiles(nombre)')
          .eq('club_id', clubId);
      for (final x in m) {
        nombres['${x['user_id']}'] =
            '${(x['profiles'] as Map?)?['nombre'] ?? '?'}';
      }
    } catch (_) {}

    var resenas = <Map<String, dynamic>>[];
    var visionados = <Map<String, dynamic>>[];
    try {
      final data = await _db
          .from('resenas')
          .select('user_id, tmdb_id, nota, comentario, spoiler')
          .eq('club_id', clubId)
          .inFilter('tmdb_id', tmdbIds)
          .order('creada_en');
      resenas = List<Map<String, dynamic>>.from(data);
    } catch (_) {
      completo = false;
    }
    try {
      final data = await _db
          .from('visionados')
          .select('user_id, tmdb_id')
          .eq('club_id', clubId)
          .inFilter('tmdb_id', tmdbIds);
      visionados = List<Map<String, dynamic>>.from(data);
    } catch (_) {
      completo = false;
    }

    final resenasTmdb = <int, List<ResenaCiclo>>{};
    for (final r in resenas) {
      final uid = '${r['user_id']}';
      final texto = (r['comentario'] as String?)?.trim();
      resenasTmdb.putIfAbsent((r['tmdb_id'] as num).toInt(), () => []).add(
            ResenaCiclo(
              userId: uid,
              nombre: nombres[uid] ?? '?',
              nota: (r['nota'] as num?)?.toInt(),
              texto: (texto == null || texto.isEmpty) ? null : texto,
              spoiler: r['spoiler'] == true,
            ),
          );
    }

    final vistoTmdb = <int, Set<String>>{};
    for (final v in visionados) {
      vistoTmdb
          .putIfAbsent((v['tmdb_id'] as num).toInt(), () => <String>{})
          .add('${v['user_id']}');
    }

    final porPelicula = <String, ResumenPelicula>{};
    for (final f in films) {
      final tmdb = (f['tmdb_id'] as num?)?.toInt();
      if (tmdb == null) continue;
      porPelicula['${f['id']}'] = ResumenPelicula(
        resenas: resenasTmdb[tmdb] ?? const <ResenaCiclo>[],
        vistaPor: vistoTmdb[tmdb] ?? const <String>{},
      );
    }

    return ResumenCiclos(porPelicula, nombres: nombres, completo: completo);
  }
}

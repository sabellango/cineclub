import 'package:supabase_flutter/supabase_flutter.dart';

/// Acceso a Supabase para la watchlist común del club.
class ClubService {
  static SupabaseClient get _db => Supabase.instance.client;

  /// Guarda la película en la caché `peliculas` (si ya estaba, no hace nada).
  static Future<void> _guardarPelicula({
    required int tmdbId,
    required String titulo,
    String? tituloOriginal,
    int? anio,
    String? posterPath,
    String? sinopsis,
    int? duracionMin,
    List<String>? generos,
  }) async {
    // ignoreDuplicates => ON CONFLICT DO NOTHING (no necesita permiso de UPDATE)
    await _db.from('peliculas').upsert(
      {
        'tmdb_id': tmdbId,
        'titulo': titulo,
        'titulo_original': tituloOriginal,
        'anio': anio,
        'poster_path': posterPath,
        'sinopsis': sinopsis,
        'duracion_min': duracionMin,
        'generos': generos,
      },
      onConflict: 'tmdb_id',
      ignoreDuplicates: true,
    );
  }

  /// Propone una película al club.
  /// 1) Guarda la película en la caché `peliculas` (si ya estaba, no hace nada).
  /// 2) Llama a proponer_pelicula() para el ciclo elegido, que aplica las
  ///    reglas (1 propuesta por socio y ciclo, más las que se canjeen).
  /// Lanza un Exception con mensaje legible si no se puede proponer.
  static Future<void> proponerPelicula({
    required String clubId,
    required String cicloId,
    required int tmdbId,
    required String titulo,
    String? tituloOriginal,
    int? anio,
    String? posterPath,
    String? sinopsis,
    int? duracionMin,
    List<String>? generos,
    String? motivo,
  }) async {
    await _guardarPelicula(
      tmdbId: tmdbId,
      titulo: titulo,
      tituloOriginal: tituloOriginal,
      anio: anio,
      posterPath: posterPath,
      sinopsis: sinopsis,
      duracionMin: duracionMin,
      generos: generos,
    );

    try {
      await _db.rpc('proponer_pelicula', params: {
        'p_club': clubId,
        'p_tmdb': tmdbId,
        'p_motivo': motivo,
        'p_ciclo': cicloId,
      });
    } on PostgrestException catch (e) {
      throw Exception(e.message);
    }
  }

  /// Sustituye la película de una propuesta propia (mientras siga en estado
  /// 'propuesta'). Los votos que tuviera se borran y vuelven a quien los dio.
  static Future<void> cambiarPropuesta({
    required String clubPeliculaId,
    required int tmdbId,
    required String titulo,
    String? tituloOriginal,
    int? anio,
    String? posterPath,
    String? sinopsis,
    int? duracionMin,
    List<String>? generos,
    String? motivo,
  }) async {
    await _guardarPelicula(
      tmdbId: tmdbId,
      titulo: titulo,
      tituloOriginal: tituloOriginal,
      anio: anio,
      posterPath: posterPath,
      sinopsis: sinopsis,
      duracionMin: duracionMin,
      generos: generos,
    );

    try {
      await _db.rpc('cambiar_propuesta', params: {
        'p_club_pelicula': clubPeliculaId,
        'p_tmdb': tmdbId,
        'p_motivo': motivo,
      });
    } on PostgrestException catch (e) {
      throw Exception(e.message);
    }
  }

  /// Lista de películas del club (propuestas, oficiales y vistas).
  static Future<List<Map<String, dynamic>>> listar(String clubId) async {
    final data = await _db
        .from('club_peliculas')
        .select(
          'id, tmdb_id, estado, motivo, creada_en, vista_en, propuesta_por, '
          'ciclo_id, '
          'peliculas(titulo, anio, poster_path), '
          'profiles!propuesta_por(nombre)',
        )
        .eq('club_id', clubId)
        .order('creada_en');
    return List<Map<String, dynamic>>.from(data);
  }

  /// Estado de cada película que ya está en el club: tmdb_id -> estado.
  static Future<Map<int, String>> estadosPorTmdb(String clubId) async {
    final data = await _db
        .from('club_peliculas')
        .select('tmdb_id, estado')
        .eq('club_id', clubId);
    return {
      for (final r in data)
        (r['tmdb_id'] as num).toInt(): r['estado'] as String,
    };
  }

  /// Estado de una película en el club (null si todavía no está).
  static Future<String?> estadoEnClub(String clubId, int tmdbId) async {
    final r = await _db
        .from('club_peliculas')
        .select('estado')
        .eq('club_id', clubId)
        .eq('tmdb_id', tmdbId)
        .maybeSingle();
    return r?['estado'] as String?;
  }

  /// Retira una propuesta (RLS: solo la tuya y mientras el ciclo recoge
  /// propuestas; el admin puede retirar cualquiera).
  static Future<void> retirar(String clubPeliculaId) async {
    await _db.from('club_peliculas').delete().eq('id', clubPeliculaId);
  }
}

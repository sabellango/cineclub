import 'package:supabase_flutter/supabase_flutter.dart';

/// Visionados, reseñas y sesiones de las películas del club.
class ResenaService {
  static SupabaseClient get _db => Supabase.instance.client;

  static String? get miId => _db.auth.currentUser?.id;

  static String _hoy() => DateTime.now().toIso8601String().substring(0, 10);

  /// Socios del club que han marcado la película como vista.
  static Future<List<Map<String, dynamic>>> visionados(
    String clubId,
    int tmdbId,
  ) async {
    final data = await _db
        .from('visionados')
        .select('user_id, visto_en, profiles(nombre)')
        .eq('club_id', clubId)
        .eq('tmdb_id', tmdbId);
    return List<Map<String, dynamic>>.from(data);
  }

  /// Reseñas de la película en este club.
  static Future<List<Map<String, dynamic>>> resenas(
    String clubId,
    int tmdbId,
  ) async {
    final data = await _db
        .from('resenas')
        .select('id, user_id, nota, comentario, spoiler, creada_en, '
            'profiles!user_id(nombre)')
        .eq('club_id', clubId)
        .eq('tmdb_id', tmdbId)
        .order('creada_en');
    return List<Map<String, dynamic>>.from(data);
  }

  /// Nota media y número de reseñas de cada película del club.
  static Future<Map<int, ({double media, int n})>> notasClub(
    String clubId,
  ) async {
    final data = await _db
        .from('resenas')
        .select('tmdb_id, nota')
        .eq('club_id', clubId);
    final suma = <int, int>{};
    final cuenta = <int, int>{};
    for (final r in data) {
      final id = (r['tmdb_id'] as num).toInt();
      suma[id] = (suma[id] ?? 0) + (r['nota'] as num).toInt();
      cuenta[id] = (cuenta[id] ?? 0) + 1;
    }
    return {
      for (final e in cuenta.entries)
        e.key: (media: suma[e.key]! / e.value, n: e.value),
    };
  }

  /// Últimas reseñas del club (para la pantalla de inicio).
  static Future<List<Map<String, dynamic>>> ultimasResenas(
    String clubId, {
    int limite = 6,
  }) async {
    final data = await _db
        .from('resenas')
        .select('id, user_id, nota, comentario, spoiler, creada_en, tmdb_id, '
            'profiles!user_id(nombre), peliculas(titulo, poster_path)')
        .eq('club_id', clubId)
        .order('creada_en', ascending: false)
        .limit(limite);
    return List<Map<String, dynamic>>.from(data);
  }

  /// Marca la película como vista por mí (si ya lo estaba, no cambia nada).
  static Future<void> marcarVista(String clubId, int tmdbId) async {
    final uid = miId;
    if (uid == null) throw Exception('Sesión no iniciada');
    await _db.from('visionados').upsert(
      {
        'user_id': uid,
        'tmdb_id': tmdbId,
        'club_id': clubId,
        'visto_en': _hoy(),
      },
      onConflict: 'user_id,tmdb_id',
      ignoreDuplicates: true,
    );
  }

  static Future<void> quitarVista(int tmdbId) async {
    final uid = miId;
    if (uid == null) throw Exception('Sesión no iniciada');
    await _db
        .from('visionados')
        .delete()
        .eq('user_id', uid)
        .eq('tmdb_id', tmdbId);
  }

  /// Crea o actualiza mi reseña. Reseñar implica haberla visto.
  static Future<void> guardarResena({
    required String clubId,
    required int tmdbId,
    required int nota,
    String? comentario,
    bool spoiler = false,
  }) async {
    final uid = miId;
    if (uid == null) throw Exception('Sesión no iniciada');
    final texto = comentario?.trim() ?? '';
    await _db.from('resenas').upsert(
      {
        'user_id': uid,
        'tmdb_id': tmdbId,
        'club_id': clubId,
        'nota': nota,
        'comentario': texto.isEmpty ? null : texto,
        'spoiler': spoiler,
      },
      onConflict: 'user_id,tmdb_id,club_id',
    );
    await marcarVista(clubId, tmdbId);
  }

  static Future<void> borrarResena(String resenaId) async {
    await _db.from('resenas').delete().eq('id', resenaId);
  }

  /// Organizador del ciclo o admin: da la sesión por realizada. Devuelve true si con ella se
  /// completa el ciclo.
  static Future<bool> sesionRealizada(String clubPeliculaId) async {
    final r = await _db.rpc('sesion_realizada', params: {
      'p_club_pelicula': clubPeliculaId,
    });
    return r == true;
  }
}

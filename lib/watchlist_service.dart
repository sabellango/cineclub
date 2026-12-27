import 'package:supabase_flutter/supabase_flutter.dart';

import 'tmdb_service.dart';

/// La watchlist personal de cada socio (tabla watchlist).
class WatchlistService {
  static SupabaseClient get _db => Supabase.instance.client;
  static String get _yo => _db.auth.currentUser!.id;

  /// Mis películas, de la última guardada a la más antigua.
  static Future<List<Map<String, dynamic>>> listar() async {
    final filas = await _db
        .from('watchlist')
        .select('tmdb_id, creada_en, peliculas(titulo, anio, poster_path)')
        .eq('user_id', _yo)
        .order('creada_en', ascending: false);
    return List<Map<String, dynamic>>.from(filas);
  }

  /// Películas que he marcado como vistas.
  static Future<Set<int>> misVistas() async {
    final filas = await _db
        .from('visionados')
        .select('tmdb_id')
        .eq('user_id', _yo);
    return {for (final f in filas) (f['tmdb_id'] as num).toInt()};
  }

  static Future<bool> contiene(int tmdbId) async {
    final fila = await _db
        .from('watchlist')
        .select('tmdb_id')
        .eq('user_id', _yo)
        .eq('tmdb_id', tmdbId)
        .maybeSingle();
    return fila != null;
  }

  static Future<void> guardar(int tmdbId, PeliculaDetalle p) async {
    // La película tiene que existir en el catálogo antes de guardarla
    await _db.from('peliculas').upsert(
      {
        'tmdb_id': tmdbId,
        'titulo': p.titulo,
        'titulo_original': p.tituloOriginal,
        'anio': p.anio,
        'poster_path': p.posterPath,
        'sinopsis': p.sinopsis,
        'duracion_min': p.duracionMin,
        'generos': p.generos,
      },
      onConflict: 'tmdb_id',
      ignoreDuplicates: true,
    );
    await _db.from('watchlist').upsert(
      {'user_id': _yo, 'tmdb_id': tmdbId},
      onConflict: 'user_id,tmdb_id',
      ignoreDuplicates: true,
    );
  }

  static Future<void> quitar(int tmdbId) async {
    await _db.from('watchlist').delete().eq('user_id', _yo).eq('tmdb_id', tmdbId);
  }
}

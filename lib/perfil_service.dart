import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class Favorita {
  final int tmdbId;
  final String titulo;
  final String? posterPath;
  final String? anio;
  Favorita({required this.tmdbId, required this.titulo, this.posterPath, this.anio});

  String? get posterUrl =>
      posterPath == null ? null : 'https://image.tmdb.org/t/p/w342$posterPath';
}

class PerfilService {
  final _db = Supabase.instance.client;
  static const _tmdbToken = String.fromEnvironment('TMDB_TOKEN');

  String get miId => _db.auth.currentUser!.id;

  Future<Map<String, dynamic>> cargarPerfil(String userId) async {
    final r = await _db.from('profiles').select().eq('id', userId).single();
    return Map<String, dynamic>.from(r);
  }

  static String nombreDe(Map<String, dynamic> p) => (p['nombre'] ?? 'Socio').toString();

  /// Número de socio (por orden de entrada), fecha de alta y rol de [userId] en el club.
  Future<({int numero, DateTime? desde, String rol})> ficha(
      String clubId, String userId) async {
    final data = await _db
        .from('miembros')
        .select('user_id, rol, unido_en')
        .eq('club_id', clubId)
        .order('unido_en');
    final lista = List<Map<String, dynamic>>.from(data);
    final i = lista.indexWhere((m) => m['user_id'] == userId);
    if (i < 0) return (numero: 0, desde: null, rol: 'socio');
    final m = lista[i];
    return (
      numero: i + 1,
      desde: DateTime.tryParse('${m['unido_en']}')?.toLocal(),
      rol: '${m['rol']}',
    );
  }

  /// Sellos de [userId] en el club: películas que marcó como vistas en él.
  Future<List<Map<String, dynamic>>> sellos(String clubId, String userId) async {
    final data = await _db
        .from('visionados')
        .select('tmdb_id, visto_en, peliculas(titulo, anio)')
        .eq('club_id', clubId)
        .eq('user_id', userId)
        .order('visto_en', ascending: false);
    return List<Map<String, dynamic>>.from(data);
  }

  Future<void> guardarTextos({String? bio, String? lema}) async {
    await _db.from('profiles').update({'bio': bio, 'lema': lema}).eq('id', miId);
  }

  /// Sube la foto (recortada a cuadrado visualmente con BoxFit.cover) y devuelve la URL.
  Future<String?> cambiarFoto(ImageSource fuente) async {
    final img = await ImagePicker()
        .pickImage(source: fuente, maxWidth: 700, maxHeight: 700, imageQuality: 85);
    if (img == null) return null;
    final bytes = await img.readAsBytes();
    final ruta = '$miId/avatar.jpg';
    await _db.storage.from('avatares').uploadBinary(
          ruta,
          bytes,
          fileOptions: const FileOptions(upsert: true, contentType: 'image/jpeg'),
        );
    final url = _db.storage.from('avatares').getPublicUrl(ruta);
    final conVersion = '$url?v=${DateTime.now().millisecondsSinceEpoch}';
    await _db.from('profiles').update({'avatar_url': conVersion}).eq('id', miId);
    return conVersion;
  }

  Future<List<Favorita?>> favoritas(String userId) async {
    final rows = await _db.from('perfil_favoritas').select().eq('user_id', userId);
    final lista = List<Favorita?>.filled(5, null);
    for (final r in rows) {
      final pos = (r['posicion'] as int) - 1;
      if (pos < 0 || pos > 4) continue;
      lista[pos] = Favorita(
        tmdbId: r['tmdb_id'] as int,
        titulo: r['titulo'] as String,
        posterPath: r['poster_path'] as String?,
        anio: r['anio'] as String?,
      );
    }
    return lista;
  }

  Future<void> guardarFavorita(int posicion, Favorita f) async {
    await _db.from('perfil_favoritas').upsert({
      'user_id': miId,
      'posicion': posicion + 1,
      'tmdb_id': f.tmdbId,
      'titulo': f.titulo,
      'poster_path': f.posterPath,
      'anio': f.anio,
    });
  }

  Future<void> quitarFavorita(int posicion) async {
    await _db
        .from('perfil_favoritas')
        .delete()
        .eq('user_id', miId)
        .eq('posicion', posicion + 1);
  }

  Future<List<Favorita>> buscarPeliculas(String texto) async {
    if (texto.trim().isEmpty) return [];
    final uri = Uri.https('api.themoviedb.org', '/3/search/movie', {
      'query': texto,
      'language': 'es-ES',
      'include_adult': 'false',
    });
    final r = await http.get(uri, headers: {
      'Authorization': 'Bearer $_tmdbToken',
      'accept': 'application/json',
    });
    if (r.statusCode != 200) return [];
    final data = jsonDecode(r.body) as Map<String, dynamic>;
    return (data['results'] as List).take(12).map((m) {
      final fecha = (m['release_date'] ?? '') as String;
      return Favorita(
        tmdbId: m['id'] as int,
        titulo: (m['title'] ?? '') as String,
        posterPath: m['poster_path'] as String?,
        anio: fecha.length >= 4 ? fecha.substring(0, 4) : null,
      );
    }).toList();
  }

  /// Películas vistas por el socio (tabla visionados -> peliculas por tmdb_id),
  /// de la más reciente a la más antigua.
  Future<List<Favorita>> vistas(String userId) async {
    final rows = await _db
        .from('visionados')
        .select('visto_en, peliculas(tmdb_id,titulo,anio,poster_path)')
        .eq('user_id', userId)
        .order('visto_en', ascending: false, nullsFirst: false);
    final out = <Favorita>[];
    for (final r in rows) {
      final p = r['peliculas'];
      if (p == null) continue;
      out.add(Favorita(
        tmdbId: p['tmdb_id'] as int,
        titulo: p['titulo'] as String,
        posterPath: p['poster_path'] as String?,
        anio: p['anio']?.toString(),
      ));
    }
    return out;
  }
}

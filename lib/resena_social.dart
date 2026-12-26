import 'package:supabase_flutter/supabase_flutter.dart';

/// Respuesta de un socio a una reseña.
class RespuestaResena {
  final String id;
  final String resenaId;
  final String userId;
  final String nombre;
  final String texto;
  final DateTime? creada;

  const RespuestaResena({
    required this.id,
    required this.resenaId,
    required this.userId,
    required this.nombre,
    required this.texto,
    this.creada,
  });

  factory RespuestaResena.desde(Map<String, dynamic> m) => RespuestaResena(
        id: '${m['id']}',
        resenaId: '${m['resena_id']}',
        userId: '${m['user_id']}',
        nombre: '${(m['profiles'] as Map?)?['nombre'] ?? '?'}',
        texto: '${m['texto'] ?? ''}',
        creada: DateTime.tryParse('${m['creada_en'] ?? ''}')?.toLocal(),
      );
}

/// Me gusta y respuestas de un conjunto de reseñas, por id de reseña.
class SocialResenas {
  /// resena_id -> ids de los socios que le han dado me gusta
  final Map<String, Set<String>> likes;

  /// resena_id -> respuestas, de la más antigua a la más reciente
  final Map<String, List<RespuestaResena>> respuestas;

  const SocialResenas({this.likes = const {}, this.respuestas = const {}});
}

/// Me gusta y respuestas en las reseñas (tablas resena_likes y
/// resena_respuestas, ver 14_resenas_social.sql).
class ResenaSocialService {
  static SupabaseClient get _db => Supabase.instance.client;

  static String? get miId => _db.auth.currentUser?.id;

  static const _colsRespuesta =
      'id, resena_id, user_id, texto, creada_en, profiles(nombre)';

  static Future<SocialResenas> cargar(List<String> resenaIds) async {
    if (resenaIds.isEmpty) return const SocialResenas();

    final lk = await _db
        .from('resena_likes')
        .select('resena_id, user_id')
        .inFilter('resena_id', resenaIds);
    final rs = await _db
        .from('resena_respuestas')
        .select(_colsRespuesta)
        .inFilter('resena_id', resenaIds)
        .order('creada_en');

    final likes = <String, Set<String>>{};
    for (final l in lk) {
      likes
          .putIfAbsent('${l['resena_id']}', () => <String>{})
          .add('${l['user_id']}');
    }
    final respuestas = <String, List<RespuestaResena>>{};
    for (final r in rs) {
      final x = RespuestaResena.desde(Map<String, dynamic>.from(r));
      respuestas.putIfAbsent(x.resenaId, () => []).add(x);
    }
    return SocialResenas(likes: likes, respuestas: respuestas);
  }

  static Future<void> darLike(String resenaId) async {
    final uid = miId;
    if (uid == null) throw Exception('Sesión no iniciada');
    await _db.from('resena_likes').upsert(
      {'resena_id': resenaId, 'user_id': uid},
      onConflict: 'resena_id,user_id',
      ignoreDuplicates: true,
    );
  }

  static Future<void> quitarLike(String resenaId) async {
    final uid = miId;
    if (uid == null) throw Exception('Sesión no iniciada');
    await _db
        .from('resena_likes')
        .delete()
        .eq('resena_id', resenaId)
        .eq('user_id', uid);
  }

  /// Publica una respuesta y la devuelve ya con el nombre del autor.
  static Future<RespuestaResena> responder(
    String resenaId,
    String texto,
  ) async {
    final uid = miId;
    if (uid == null) throw Exception('Sesión no iniciada');
    final fila = await _db
        .from('resena_respuestas')
        .insert({'resena_id': resenaId, 'user_id': uid, 'texto': texto.trim()})
        .select(_colsRespuesta)
        .single();
    return RespuestaResena.desde(Map<String, dynamic>.from(fila));
  }

  static Future<void> borrarRespuesta(String respuestaId) async {
    await _db.from('resena_respuestas').delete().eq('id', respuestaId);
  }
}

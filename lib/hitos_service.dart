import 'package:supabase_flutter/supabase_flutter.dart';

/// Propuestas extra guardadas (premio de la casilla 15 de la cartilla).
class HitosService {
  static SupabaseClient get _db => Supabase.instance.client;

  static String? get _uid => _db.auth.currentUser?.id;

  /// Cuántas propuestas extra guardadas tengo sin usar en el club.
  static Future<int> propuestasExtraGuardadas(String clubId) async {
    final uid = _uid;
    if (uid == null) return 0;
    final data = await _db
        .from('propuestas_extra')
        .select('id')
        .eq('club_id', clubId)
        .eq('user_id', uid)
        .isFilter('usado_en', null);
    return (data as List).length;
  }

  /// Ciclos abiertos donde puedo usar una (participo y aún no tengo ahí
  /// otra propuesta extra).
  static Future<List<({String id, int numero})>> ciclosParaUsar(
    String clubId,
  ) async {
    final r = await _db
        .rpc('ciclos_propuesta_guardada', params: {'p_club': clubId});
    return [
      for (final f in (r as List))
        (
          id: '${(f as Map)['out_ciclo']}',
          numero: (f['out_numero'] as num).toInt(),
        ),
    ];
  }

  static Future<void> usarPropuestaExtra(String clubId, String cicloId) async {
    await _db.rpc('usar_propuesta_extra', params: {
      'p_club': clubId,
      'p_ciclo': cicloId,
    });
  }
}

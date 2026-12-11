import 'package:supabase_flutter/supabase_flutter.dart';

/// Carnet de socio: saldo, historial, sellos y recompensas.
class PuntosService {
  static SupabaseClient get _db => Supabase.instance.client;

  static String? get _uid => _db.auth.currentUser?.id;

  static Future<String?> miNombre() async {
    final uid = _uid;
    if (uid == null) return null;
    final r = await _db
        .from('profiles')
        .select('nombre')
        .eq('id', uid)
        .maybeSingle();
    return r?['nombre'] as String?;
  }

  /// Datos del carnet: número de socio (por orden de entrada al club),
  /// fecha de alta y rol.
  static Future<({int numero, DateTime? desde, String rol})> miFicha(
    String clubId,
  ) async {
    final data = await _db
        .from('miembros')
        .select('user_id, rol, unido_en')
        .eq('club_id', clubId)
        .order('unido_en');
    final lista = List<Map<String, dynamic>>.from(data);
    final i = lista.indexWhere((m) => m['user_id'] == _uid);
    if (i < 0) return (numero: 0, desde: null, rol: 'socio');
    final m = lista[i];
    return (
      numero: i + 1,
      desde: DateTime.tryParse('${m['unido_en']}')?.toLocal(),
      rol: '${m['rol']}',
    );
  }

  /// Películas del club que he marcado como vistas (una por sello).
  static Future<List<Map<String, dynamic>>> misSellos(String clubId) async {
    final uid = _uid;
    if (uid == null) return [];
    final data = await _db
        .from('visionados')
        .select('tmdb_id, visto_en, peliculas(titulo, anio)')
        .eq('club_id', clubId)
        .eq('user_id', uid)
        .order('visto_en', ascending: false);
    return List<Map<String, dynamic>>.from(data);
  }

  /// Mi saldo de puntos en el club (0 si aún no tengo movimientos).
  static Future<int> saldo(String clubId) async {
    final uid = _uid;
    if (uid == null) return 0;
    final r = await _db
        .from('saldo_puntos')
        .select('puntos')
        .eq('club_id', clubId)
        .eq('user_id', uid)
        .maybeSingle();
    return (r?['puntos'] as num?)?.toInt() ?? 0;
  }

  /// Mis últimos movimientos de puntos.
  static Future<List<Map<String, dynamic>>> movimientos(String clubId) async {
    final uid = _uid;
    if (uid == null) return [];
    final data = await _db
        .from('movimientos_puntos')
        .select('tipo, puntos, creado_en')
        .eq('club_id', clubId)
        .eq('user_id', uid)
        .order('creado_en', ascending: false)
        .limit(30);
    return List<Map<String, dynamic>>.from(data);
  }

  static Future<List<Map<String, dynamic>>> recompensas() async {
    final data = await _db
        .from('recompensas')
        .select('codigo, nombre, descripcion, coste, efecto')
        .eq('activa', true)
        .order('coste');
    return List<Map<String, dynamic>>.from(data);
  }

  /// Ciclos en los que ahora mismo puedo canjear esa recompensa.
  static Future<List<({String id, int numero})>> ciclosParaCanje(
    String clubId,
    String codigo,
  ) async {
    final r = await _db.rpc('ciclos_canje', params: {
      'p_club': clubId,
      'p_codigo': codigo,
    });
    return [
      for (final f in (r as List))
        (
          id: '${(f as Map)['out_ciclo']}',
          numero: (f['out_numero'] as num).toInt(),
        ),
    ];
  }

  static Future<void> canjear(
    String clubId,
    String codigo,
    String cicloId,
  ) async {
    await _db.rpc('canjear_recompensa', params: {
      'p_club': clubId,
      'p_codigo': codigo,
      'p_ciclo': cicloId,
    });
  }
}

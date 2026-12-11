import 'package:supabase_flutter/supabase_flutter.dart';

/// Acceso a Supabase para los ciclos, las rondas de votación y los votos.
class CicloService {
  static SupabaseClient get _db => Supabase.instance.client;

  static String? get miId => _db.auth.currentUser?.id;

  /// Texto legible de un error (los `raise exception` de SQL llegan en .message)
  static String mensaje(Object e) => e is PostgrestException
      ? e.message
      : e.toString().replaceFirst('Exception: ', '');

  static Future<bool> esAdmin(String clubId) async {
    final uid = miId;
    if (uid == null) return false;
    final r = await _db
        .from('miembros')
        .select('rol')
        .eq('club_id', clubId)
        .eq('user_id', uid)
        .maybeSingle();
    return r?['rol'] == 'admin';
  }

  /// Todos los ciclos del club con organizador y participantes,
  /// los más recientes primero.
  static Future<List<Map<String, dynamic>>> ciclos(String clubId) async {
    final data = await _db
        .from('ciclos')
        .select(
          'id, numero, estado, organizador, creado_en, '
          'profiles!organizador(nombre), '
          'ciclo_participantes(user_id, profiles(nombre))',
        )
        .eq('club_id', clubId)
        .order('numero', ascending: false);
    return List<Map<String, dynamic>>.from(data);
  }

  /// Un ciclo concreto (mismo formato que en [ciclos]).
  static Future<Map<String, dynamic>?> ciclo(String cicloId) async {
    return await _db
        .from('ciclos')
        .select(
          'id, club_id, numero, estado, organizador, creado_en, '
          'profiles!organizador(nombre), '
          'ciclo_participantes(user_id, profiles(nombre))',
        )
        .eq('id', cicloId)
        .maybeSingle();
  }

  /// Socios del club (para elegir participantes): user_id, nombre.
  static Future<List<Map<String, dynamic>>> miembros(String clubId) async {
    final data = await _db
        .from('miembros')
        .select('user_id, rol, profiles(nombre)')
        .eq('club_id', clubId)
        .order('unido_en');
    return List<Map<String, dynamic>>.from(data);
  }

  /// Todas las películas de todos los ciclos del club con su ciclo_id.
  /// Sirve para pintar miniaturas y progreso en la lista de ciclos.
  static Future<List<Map<String, dynamic>>> peliculasDeCiclos(
    String clubId,
  ) async {
    final data = await _db
        .from('club_peliculas')
        .select(
          'id, tmdb_id, estado, ciclo_id, propuesta_por, '
          'peliculas(titulo, anio, poster_path)',
        )
        .eq('club_id', clubId)
        .not('ciclo_id', 'is', null)
        .order('creada_en');
    return List<Map<String, dynamic>>.from(data);
  }

  /// ¿Puedo gestionar este ciclo? (organizador o admin del club)
  static bool puedeGestionar(Map<String, dynamic> ciclo, bool admin) =>
      admin || ciclo['organizador'] == miId;

  /// ¿Participo en este ciclo?
  static bool participo(Map<String, dynamic> ciclo) {
    final uid = miId;
    final ps = (ciclo['ciclo_participantes'] as List?) ?? const [];
    return ps.any((p) => (p as Map)['user_id'] == uid);
  }

  /// Nombres de los participantes de un ciclo.
  static List<({String id, String nombre})> participantes(
    Map<String, dynamic> ciclo,
  ) {
    final ps = (ciclo['ciclo_participantes'] as List?) ?? const [];
    return [
      for (final p in ps)
        (
          id: '${(p as Map)['user_id']}',
          nombre: '${(p['profiles'] as Map?)?['nombre'] ?? '?'}',
        ),
    ];
  }

  /// Ciclos abiertos (propuestas o en marcha) en los que participo.
  static Future<List<Map<String, dynamic>>> ciclosActivosMios(
    String clubId,
  ) async {
    final todos = await ciclos(clubId);
    return todos
        .where((c) => c['estado'] != 'cerrado' && participo(c))
        .toList()
      ..sort((a, b) => (a['numero'] as num).compareTo(b['numero'] as num));
  }

  /// Todas las películas de un ciclo (propuestas, elegidas y vistas).
  static Future<List<Map<String, dynamic>>> peliculasCiclo(
    String cicloId,
  ) async {
    final data = await _db
        .from('club_peliculas')
        .select(
          'id, tmdb_id, estado, es_extra, motivo, propuesta_por, creada_en, '
          'ciclo_id, peliculas(titulo, anio, poster_path), '
          'profiles!propuesta_por(nombre)',
        )
        .eq('ciclo_id', cicloId)
        .order('creada_en');
    return List<Map<String, dynamic>>.from(data);
  }

  /// Ronda de votación abierta del ciclo (null si no hay ninguna).
  static Future<Map<String, dynamic>?> rondaAbierta(String cicloId) async {
    return await _db
        .from('rondas')
        .select('id, numero')
        .eq('ciclo_id', cicloId)
        .eq('estado', 'abierta')
        .maybeSingle();
  }

  /// Mis votos en una ronda: id de club_pelicula -> nº de votos.
  static Future<Map<String, int>> misVotos(String rondaId) async {
    final uid = miId;
    if (uid == null) return {};
    final data = await _db
        .from('votos')
        .select('club_pelicula_id, peso')
        .eq('ronda_id', rondaId)
        .eq('user_id', uid);
    return {
      for (final v in data)
        v['club_pelicula_id'] as String: (v['peso'] as num).toInt(),
    };
  }

  /// Cuántos votos puedo repartir en esta ronda (2 + votos extra canjeados).
  static Future<int> cupo(String rondaId) async {
    final r = await _db.rpc('cupo_votos', params: {
      'p_ronda': rondaId,
      'p_user': miId,
    });
    return (r as num).toInt();
  }

  /// Crea un ciclo y devuelve su id. [participantes] = ids de los socios
  /// que lo juegan (tú entras siempre).
  static Future<String> crearCiclo(
    String clubId,
    List<String> participantes,
  ) async {
    final r = await _db.rpc('crear_ciclo', params: {
      'p_club': clubId,
      'p_participantes': participantes,
    });
    return '$r';
  }

  static Future<void> anadirParticipante(String cicloId, String userId) async {
    await _db.rpc('anadir_participante', params: {
      'p_ciclo': cicloId,
      'p_user': userId,
    });
  }

  /// Da por cerradas las propuestas y pone el ciclo en marcha.
  static Future<void> empezarCiclo(String cicloId) async {
    await _db.rpc('empezar_ciclo', params: {'p_ciclo': cicloId});
  }

  static Future<void> abrirRonda(String cicloId) async {
    await _db.rpc('abrir_ronda', params: {'p_ciclo': cicloId});
  }

  /// Fija cuántos votos das a una película (0 = quitarlos).
  static Future<void> votar(
    String rondaId,
    String clubPeliculaId,
    int peso,
  ) async {
    await _db.rpc('votar', params: {
      'p_ronda': rondaId,
      'p_club_pelicula': clubPeliculaId,
      'p_peso': peso,
    });
  }

  static Future<void> cerrarRonda(String rondaId) async {
    await _db.rpc('cerrar_ronda', params: {'p_ronda': rondaId});
  }
}

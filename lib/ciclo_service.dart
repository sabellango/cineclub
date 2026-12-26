import 'package:supabase_flutter/supabase_flutter.dart';

/// Acceso a Supabase para los ciclos, las rondas de votación y los votos.
///
/// Los ciclos no tienen fases: están abiertos (cualquier socio se apunta,
/// propone y vota) o cerrados (se vio la última película).
class CicloService {
  static SupabaseClient get _db => Supabase.instance.client;

  static String? get miId => _db.auth.currentUser?.id;

  /// Texto legible de un error (los `raise exception` de SQL llegan en .message)
  static String mensaje(Object e) => e is PostgrestException
      ? e.message
      : e.toString().replaceFirst('Exception: ', '');

  /// Nombre a mostrar de un ciclo: "Ciclo N - nombre" si tiene nombre
  /// personalizado, o solo "Ciclo N". En la base de datos solo se guarda
  /// la parte del nombre.
  static String titulo(Map<String, dynamic> ciclo) {
    final n = '${ciclo['nombre'] ?? ''}'.trim();
    final base = 'Ciclo ${ciclo['numero']}';
    return n.isEmpty ? base : '$base - $n';
  }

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
          'id, numero, nombre, estado, organizador, creado_en, '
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
          'id, club_id, numero, nombre, estado, organizador, creado_en, '
          'profiles!organizador(nombre), '
          'ciclo_participantes(user_id, profiles(nombre))',
        )
        .eq('id', cicloId)
        .maybeSingle();
  }

  /// Socios del club: user_id, nombre.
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

  /// ¿Estoy apuntado a este ciclo?
  static bool participo(Map<String, dynamic> ciclo) {
    final uid = miId;
    final ps = (ciclo['ciclo_participantes'] as List?) ?? const [];
    return ps.any((p) => (p as Map)['user_id'] == uid);
  }

  /// Nombres de los apuntados a un ciclo.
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

  /// Ciclos abiertos del club (cualquiera puede apuntarse y proponer),
  /// del más antiguo al más reciente.
  static Future<List<Map<String, dynamic>>> ciclosAbiertos(
    String clubId,
  ) async {
    final todos = await ciclos(clubId);
    return todos.where((c) => c['estado'] != 'cerrado').toList()
      ..sort((a, b) => (a['numero'] as num).compareTo(b['numero'] as num));
  }

  /// Nombre antiguo, por compatibilidad con otras pantallas: ahora devuelve
  /// todos los ciclos abiertos, porque al proponer uno se apunta solo.
  static Future<List<Map<String, dynamic>>> ciclosActivosMios(
    String clubId,
  ) => ciclosAbiertos(clubId);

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
  /// Incluye `iniciada_por`: quien la abrió es quien puede cerrarla.
  static Future<Map<String, dynamic>?> rondaAbierta(String cicloId) async {
    return await _db
        .from('rondas')
        .select('id, numero, iniciada_por')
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

  /// Crea un ciclo abierto y devuelve su id. Solo entras tú; el resto de
  /// socios se apunta cuando quiera (o al proponer / votar).
  static Future<String> crearCiclo(String clubId) async {
    final r = await _db.rpc('crear_ciclo', params: {'p_club': clubId});
    return '$r';
  }

  /// Apuntarme a un ciclo abierto.
  static Future<void> unirse(String cicloId) async {
    await _db.rpc('unirse_ciclo', params: {'p_ciclo': cicloId});
  }

  /// Cambia el nombre del ciclo. Vacío = vuelve a "Ciclo N".
  static Future<void> renombrar(String cicloId, String nombre) async {
    await _db.rpc('renombrar_ciclo', params: {
      'p_ciclo': cicloId,
      'p_nombre': nombre,
    });
  }

  /// Inicia una votación entre las películas pendientes del ciclo.
  /// Quien la inicia es quien puede cerrarla.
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

  /// Marca la película elegida como vista. Devuelve true si con ella se ha
  /// completado el ciclo (se cierra solo al verse la última).
  static Future<bool> sesionRealizada(String clubPeliculaId) async {
    final r = await _db.rpc('sesion_realizada', params: {
      'p_club_pelicula': clubPeliculaId,
    });
    return r == true;
  }
}

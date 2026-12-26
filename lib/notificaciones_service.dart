import 'dart:async';

import 'package:flutter/foundation.dart' show ValueNotifier;
import 'package:supabase_flutter/supabase_flutter.dart';

/// Una notificación: me gusta o respuesta en una reseña.
class Notificacion {
  final String id;
  final String tipo; // like | respuesta | hilo
  final String actorId;
  final String actorNombre;
  final String resenaId;
  final int tmdbId;
  final String? texto;
  final bool leida;
  final DateTime? creada;
  final String titulo;
  final String? posterPath;

  const Notificacion({
    required this.id,
    required this.tipo,
    required this.actorId,
    required this.actorNombre,
    required this.resenaId,
    required this.tmdbId,
    this.texto,
    this.leida = false,
    this.creada,
    this.titulo = '',
    this.posterPath,
  });

  /// "ha dado me gusta a tu reseña"
  String get accion => switch (tipo) {
        'like' => 'ha dado me gusta a tu reseña',
        'respuesta' => 'ha respondido a tu reseña',
        _ => 'también ha respondido en una reseña que comentaste',
      };

  /// Texto corto para el aviso en pantalla.
  String get resumen {
    final peli = titulo.isEmpty ? '' : ' de $titulo';
    return switch (tipo) {
      'like' => '$actorNombre ha dado me gusta a tu reseña$peli',
      'respuesta' => '$actorNombre ha respondido a tu reseña$peli',
      _ => '$actorNombre también ha respondido en una reseña$peli',
    };
  }
}

/// Notificaciones del usuario en un club (tabla notificaciones, ver
/// 15_notificaciones.sql). Mantiene el contador de sin leer y avisa en vivo
/// de las nuevas mientras la app está abierta.
class NotificacionesService {
  static SupabaseClient get _db => Supabase.instance.client;

  static String? get _miId => _db.auth.currentUser?.id;

  /// Notificaciones sin leer (para la insignia de la campana).
  static final sinLeer = ValueNotifier<int>(0);

  /// Notificaciones nuevas que llegan con la app abierta.
  static final _nuevas = StreamController<Notificacion>.broadcast();
  static Stream<Notificacion> get nuevas => _nuevas.stream;

  static RealtimeChannel? _canal;
  static String? _clubActivo;
  static String? _usuarioActivo;

  static const _cols = 'id, tipo, actor_id, resena_id, tmdb_id, club_id, '
      'texto, leida, creada_en, profiles!actor_id(nombre)';

  /// Cuenta las sin leer y se suscribe a las nuevas. Se puede llamar varias
  /// veces: no duplica la suscripción.
  static Future<void> iniciar(String clubId) async {
    final uid = _miId;
    if (uid == null) return;
    await contar(clubId);

    if (_canal != null && _clubActivo == clubId && _usuarioActivo == uid) {
      return;
    }
    await detener();
    _clubActivo = clubId;
    _usuarioActivo = uid;

    try {
      _canal = _db
          .channel('notificaciones-$uid')
          .onPostgresChanges(
            event: PostgresChangeEvent.insert,
            schema: 'public',
            table: 'notificaciones',
            filter: PostgresChangeFilter(
              type: PostgresChangeFilterType.eq,
              column: 'user_id',
              value: uid,
            ),
            callback: (payload) => _alLlegar(payload.newRecord),
          )
          .subscribe();
    } catch (_) {
      // Sin tiempo real, el contador se actualiza al abrir la app.
    }
  }

  static Future<void> detener() async {
    final c = _canal;
    _canal = null;
    _clubActivo = null;
    _usuarioActivo = null;
    sinLeer.value = 0;
    if (c != null) {
      try {
        await _db.removeChannel(c);
      } catch (_) {}
    }
  }

  static Future<void> _alLlegar(Map<String, dynamic> fila) async {
    if ('${fila['club_id']}' != _clubActivo) return;
    try {
      final lista = await _enriquecer([
        Map<String, dynamic>.from(
          await _db.from('notificaciones').select(_cols).eq('id', fila['id']).single(),
        ),
      ]);
      sinLeer.value = sinLeer.value + 1;
      _nuevas.add(lista.first);
    } catch (_) {
      await contar(_clubActivo!);
    }
  }

  /// Vuelve a contar las sin leer.
  static Future<void> contar(String clubId) async {
    final uid = _miId;
    if (uid == null) return;
    try {
      final data = await _db
          .from('notificaciones')
          .select('id')
          .eq('user_id', uid)
          .eq('club_id', clubId)
          .eq('leida', false)
          .limit(100);
      sinLeer.value = (data as List).length;
    } catch (_) {}
  }

  /// Las más recientes primero.
  static Future<List<Notificacion>> listar(
    String clubId, {
    int limite = 60,
  }) async {
    final uid = _miId;
    if (uid == null) return [];
    final data = await _db
        .from('notificaciones')
        .select(_cols)
        .eq('user_id', uid)
        .eq('club_id', clubId)
        .order('creada_en', ascending: false)
        .limit(limite);
    return _enriquecer(List<Map<String, dynamic>>.from(data));
  }

  /// Añade título y cartel de cada película (si falla, se muestran sin ellos).
  static Future<List<Notificacion>> _enriquecer(
    List<Map<String, dynamic>> filas,
  ) async {
    final ids = {
      for (final f in filas) (f['tmdb_id'] as num).toInt(),
    }.toList();
    final pelis = <int, Map<String, dynamic>>{};
    if (ids.isNotEmpty) {
      try {
        final p = await _db
            .from('peliculas')
            .select('tmdb_id, titulo, poster_path')
            .inFilter('tmdb_id', ids);
        for (final x in p) {
          pelis[(x['tmdb_id'] as num).toInt()] = Map<String, dynamic>.from(x);
        }
      } catch (_) {}
    }
    return [
      for (final f in filas)
        Notificacion(
          id: '${f['id']}',
          tipo: '${f['tipo']}',
          actorId: '${f['actor_id']}',
          actorNombre: '${(f['profiles'] as Map?)?['nombre'] ?? '?'}',
          resenaId: '${f['resena_id']}',
          tmdbId: (f['tmdb_id'] as num).toInt(),
          texto: f['texto'] as String?,
          leida: f['leida'] == true,
          creada: DateTime.tryParse('${f['creada_en'] ?? ''}')?.toLocal(),
          titulo: '${pelis[(f['tmdb_id'] as num).toInt()]?['titulo'] ?? ''}',
          posterPath:
              pelis[(f['tmdb_id'] as num).toInt()]?['poster_path'] as String?,
        ),
    ];
  }

  static Future<void> marcarTodas(String clubId) async {
    final uid = _miId;
    if (uid == null) return;
    try {
      await _db
          .from('notificaciones')
          .update({'leida': true})
          .eq('user_id', uid)
          .eq('club_id', clubId)
          .eq('leida', false);
      sinLeer.value = 0;
    } catch (_) {}
  }

  static Future<void> borrar(String id) async {
    await _db.from('notificaciones').delete().eq('id', id);
  }
}

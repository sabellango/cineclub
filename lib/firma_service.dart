import 'package:supabase_flutter/supabase_flutter.dart';

import 'firma_vista.dart';

/// Firma guardada de un socio. [datos] puede existir aunque [modo] sea
/// 'nombre' (se conserva el dibujo por si vuelve a elegir 'mano').
/// [fuente] es la tipografía elegida para el modo 'nombre'.
class FirmaConfig {
  final String modo; // 'nombre' | 'mano'
  final FirmaDatos? datos;
  final String fuente;

  const FirmaConfig({this.modo = 'nombre', this.datos, this.fuente = 'mueller'});
}

class FirmaService {
  final _db = Supabase.instance.client;

  /// Lee la firma de un socio. Si aún no existen las columnas (no se han
  /// ejecutado 10_firma.sql y 11_firma_fuente.sql) o falla la lectura,
  /// devuelve la firma con nombre y la tipografía por defecto.
  Future<FirmaConfig> cargar(String userId) async {
    try {
      final r = await _db
          .from('profiles')
          .select('firma_modo, firma_trazos, firma_fuente')
          .eq('id', userId)
          .maybeSingle();
      if (r == null) return const FirmaConfig();
      final datos = FirmaDatos.desdeJson(r['firma_trazos']);
      final modo = (r['firma_modo'] == 'mano' && datos != null) ? 'mano' : 'nombre';
      return FirmaConfig(
        modo: modo,
        datos: datos,
        fuente: firmaFuentePorId(r['firma_fuente'] as String?).id,
      );
    } catch (_) {
      return const FirmaConfig();
    }
  }

  /// Guarda la firma del usuario actual. En modo 'nombre' [datos] puede ir null.
  Future<void> guardar({
    required String modo,
    FirmaDatos? datos,
    required String fuente,
  }) async {
    await _db.rpc('guardar_firma', params: {
      'p_modo': modo,
      'p_trazos': datos?.aJson(),
      'p_fuente': fuente,
    });
  }
}

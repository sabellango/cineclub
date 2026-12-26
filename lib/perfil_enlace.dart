import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'componentes.dart';
import 'perfil_page.dart';

/// Abrir el perfil de un socio desde cualquier pantalla.
///
/// Uso: envuelve un avatar o un nombre con [SocioLink]:
///   SocioLink(userId: id, clubId: clubId, child: AvatarSocio(nombre))
/// o llama a [abrirPerfil] desde un onTap propio.

final Map<String, String> _nombresClub = {};

/// Nombre del club (PerfilPage lo muestra en el carnet). Se guarda en
/// memoria para no volver a pedirlo.
Future<String> _nombreClub(String clubId) async {
  final guardado = _nombresClub[clubId];
  if (guardado != null) return guardado;
  try {
    final r = await Supabase.instance.client
        .from('clubs')
        .select('nombre')
        .eq('id', clubId)
        .maybeSingle();
    final nombre = '${r?['nombre'] ?? ''}';
    _nombresClub[clubId] = nombre;
    return nombre;
  } catch (_) {
    return '';
  }
}

Future<void> abrirPerfil(
  BuildContext context, {
  required String userId,
  required String clubId,
  String? clubNombre,
}) async {
  final nombre = clubNombre ?? await _nombreClub(clubId);
  if (!context.mounted) return;
  await Navigator.push(
    context,
    MaterialPageRoute(
      builder: (_) => PerfilPage(
        userId: userId,
        clubId: clubId,
        clubNombre: nombre,
      ),
    ),
  );
}

/// Hace tocable un avatar o un nombre para visitar el perfil del socio.
class SocioLink extends StatelessWidget {
  final String userId;
  final String clubId;
  final String? clubNombre;
  final Widget child;

  const SocioLink({
    super.key,
    required this.userId,
    required this.clubId,
    required this.child,
    this.clubNombre,
  });

  @override
  Widget build(BuildContext context) {
    if (userId.isEmpty || userId == 'null') return child;
    return InkWell(
      borderRadius: BorderRadius.circular(20),
      onTap: () => abrirPerfil(
        context,
        userId: userId,
        clubId: clubId,
        clubNombre: clubNombre,
      ),
      child: child,
    );
  }
}

/// "Propuesta de X" con el nombre tocable (lleva al perfil del socio).
/// [f] es una fila de club_peliculas con propuesta_por y profiles.
class AutorPropuesta extends StatelessWidget {
  final Map<String, dynamic> f;
  final String clubId;

  /// Estilo del texto; por defecto bodySmall.
  final TextStyle? estilo;

  const AutorPropuesta({
    super.key,
    required this.f,
    required this.clubId,
    this.estilo,
  });

  @override
  Widget build(BuildContext context) {
    final base = estilo ?? Theme.of(context).textTheme.bodySmall;
    final texto = 'Propuesta de ${autorDe(f)}';
    final id = f['propuesta_por'];
    if (id == null) return Text(texto, style: base);
    return SocioLink(
      userId: '$id',
      clubId: clubId,
      child: Text(
        texto,
        style: base?.copyWith(
          decoration: TextDecoration.underline,
          decorationStyle: TextDecorationStyle.dotted,
          decorationColor: base?.color,
        ),
      ),
    );
  }
}

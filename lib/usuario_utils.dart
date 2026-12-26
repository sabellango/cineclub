import 'package:supabase_flutter/supabase_flutter.dart';

final _reUsuario = RegExp(r'^[a-z0-9_]{3,20}$');

/// Quita espacios y la @ inicial y pasa a minúsculas.
String normalizarUsuario(String s) =>
    s.trim().toLowerCase().replaceFirst(RegExp(r'^@'), '');

/// Validador para TextFormField. Devuelve null si es correcto.
String? validarUsuario(String? v) {
  final u = normalizarUsuario(v ?? '');
  if (u.isEmpty) return 'Elige un nombre de usuario';
  if (!_reUsuario.hasMatch(u)) {
    return 'De 3 a 20 caracteres: letras sin tildes, números o _';
  }
  return null;
}

/// Pregunta a Supabase si el usuario está libre.
Future<bool> usuarioDisponible(String usuario) async {
  final r = await Supabase.instance.client
      .rpc('username_disponible', params: {'p_username': usuario});
  return r == true;
}

import 'package:supabase_flutter/supabase_flutter.dart';

// Rellena estos dos valores con los de tu proyecto de Supabase.
// La publishable key es pública por diseño (la seguridad la dan las políticas RLS).
// NUNCA pongas aquí la secret key ni la service_role.
const supabaseUrl = 'https://njugritbxehwqufkqsxs.supabase.co';
const supabaseKey = 'sb_publishable_wCjl_yluy1n-3JqSNu4c-Q_Zkk1ntH7';

// Atajo para usar el cliente de Supabase en cualquier pantalla.
SupabaseClient get supabase => Supabase.instance.client;

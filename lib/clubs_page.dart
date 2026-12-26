import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'club_home_page.dart';
import 'config.dart';

class ClubsPage extends StatefulWidget {
  const ClubsPage({super.key});

  @override
  State<ClubsPage> createState() => _ClubsPageState();
}

class _ClubsPageState extends State<ClubsPage> {
  late Future<List<Map<String, dynamic>>> _clubs = _cargar();

  /// Clubs a los que pertenece el usuario actual.
  Future<List<Map<String, dynamic>>> _cargar() async {
    final uid = supabase.auth.currentUser!.id;
    final datos = await supabase
        .from('miembros')
        .select('rol, clubs(id, nombre, codigo_invitacion)')
        .eq('user_id', uid);
    return List<Map<String, dynamic>>.from(datos);
  }

  void _refrescar() {
    setState(() => _clubs = _cargar());
  }

  void _aviso(String mensaje) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(mensaje)));
  }

  Future<String?> _pedirTexto(String titulo, String etiqueta) {
    final controller = TextEditingController();
    return showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(titulo),
        content: TextField(
          controller: controller,
          autofocus: true,
          decoration: InputDecoration(labelText: etiqueta),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, controller.text.trim()),
            child: const Text('Aceptar'),
          ),
        ],
      ),
    );
  }

  Future<void> _crearClub() async {
    final nombre = await _pedirTexto('Crear club', 'Nombre del club');
    if (nombre == null || nombre.isEmpty) return;
    try {
      await supabase.rpc('crear_club', params: {'p_nombre': nombre});
      _refrescar();
    } on PostgrestException catch (e) {
      _aviso(e.message);
    }
  }

  Future<void> _unirseAClub() async {
    final codigo = await _pedirTexto('Unirme a un club', 'Código de invitación');
    if (codigo == null || codigo.isEmpty) return;
    try {
      await supabase.rpc('unirse_a_club', params: {'p_codigo': codigo});
      _refrescar();
    } on PostgrestException catch (e) {
      _aviso(e.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Mis clubs'),
        actions: [
          IconButton(
            tooltip: 'Cerrar sesión',
            icon: const Icon(Icons.logout),
            onPressed: () => supabase.auth.signOut(),
          ),
        ],
      ),
      body: FutureBuilder<List<Map<String, dynamic>>>(
        future: _clubs,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError) {
            return Center(child: Text('Error: ${snapshot.error}'));
          }
          final filas = snapshot.data ?? [];
          if (filas.isEmpty) {
            return const Center(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: Text(
                  'Todavía no perteneces a ningún club.\n'
                  'Crea uno o únete con un código de invitación.',
                  textAlign: TextAlign.center,
                ),
              ),
            );
          }
          return ListView.builder(
            itemCount: filas.length,
            itemBuilder: (context, i) {
              final club = filas[i]['clubs'] as Map<String, dynamic>;
              final esAdmin = filas[i]['rol'] == 'admin';
              return ListTile(
                leading: const Icon(Icons.movie_outlined),
                title: Text(club['nombre'] as String),
                subtitle: Text(esAdmin ? 'Administrador' : 'Socio'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => ClubHomePage(club: club, esAdmin: esAdmin)),
                ),
              );
            },
          );
        },
      ),
      floatingActionButton: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          FloatingActionButton.extended(
            heroTag: 'unirse',
            onPressed: _unirseAClub,
            icon: const Icon(Icons.vpn_key_outlined),
            label: const Text('Unirme con código'),
          ),
          const SizedBox(height: 12),
          FloatingActionButton.extended(
            heroTag: 'crear',
            onPressed: _crearClub,
            icon: const Icon(Icons.add),
            label: const Text('Crear club'),
          ),
        ],
      ),
    );
  }
}

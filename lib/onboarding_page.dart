import 'dart:typed_data';

import 'package:google_fonts/google_fonts.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'usuario_utils.dart';

/// Tutorial de primer acceso: guía al socio para rellenar su carnet.
/// [alTerminar] se llama al completarlo o al pulsar "Rellenar más tarde".
class OnboardingPage extends StatefulWidget {
  const OnboardingPage({super.key, required this.alTerminar});

  final VoidCallback alTerminar;

  @override
  State<OnboardingPage> createState() => _OnboardingPageState();
}

class _OnboardingPageState extends State<OnboardingPage> {
  bool _pedirUsuario = true;
  int get _pasos => _pedirUsuario ? 5 : 4;
  List<String> get _ids => [
    'bienvenida',
    if (_pedirUsuario) 'usuario',
    'datos',
    'foto',
    'resumen',
  ];

  final _db = Supabase.instance.client;
  final _pc = PageController();
  final _usuario = TextEditingController();
  final _nombre = TextEditingController();
  final _lema = TextEditingController();

  int _paso = 0;
  bool _cargado = false;
  bool _trabajando = false;
  String? _usuarioGuardado; // el que ya está en la base de datos
  String? _usuarioError;
  String? _nombreError;
  String? _avatarUrl; // foto que ya tenía
  Uint8List? _foto; // foto nueva elegida

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  @override
  void dispose() {
    _pc.dispose();
    _usuario.dispose();
    _nombre.dispose();
    _lema.dispose();
    super.dispose();
  }

  Future<void> _cargar() async {
    try {
      final uid = _db.auth.currentUser!.id;
      final p = await _db
          .from('profiles')
          .select('username, nombre_carnet, lema, avatar_url')
          .eq('id', uid)
          .maybeSingle();
      if (p != null) {
        _usuarioGuardado = p['username'] as String?;
        _usuario.text = _usuarioGuardado ?? '';
        _nombre.text = (p['nombre_carnet'] as String?) ?? '';
        _lema.text = (p['lema'] as String?) ?? '';
        _avatarUrl = p['avatar_url'] as String?;
        _pedirUsuario = _usuarioGuardado == null;
      }
    } catch (_) {}
    if (mounted) setState(() => _cargado = true);
  }

  void _ir(int paso) {
    setState(() => _paso = paso);
    _pc.animateToPage(
      paso,
      duration: const Duration(milliseconds: 250),
      curve: Curves.easeOut,
    );
  }

  Future<void> _siguiente() async {
    final id = _ids[_paso];
    if (id == 'usuario' && !await _validarUsuario()) return;
    if (id == 'datos' && !_validarNombre()) return;
    if (_paso < _pasos - 1) {
      _ir(_paso + 1);
    } else {
      await _terminar();
    }
  }

  Future<bool> _validarUsuario() async {
    final error = validarUsuario(_usuario.text);
    if (error != null) {
      setState(() => _usuarioError = error);
      return false;
    }
    final u = normalizarUsuario(_usuario.text);
    if (u == _usuarioGuardado) {
      setState(() => _usuarioError = null);
      return true;
    }
    setState(() {
      _trabajando = true;
      _usuarioError = null;
    });
    try {
      if (!await usuarioDisponible(u)) {
        setState(() => _usuarioError = 'Ese usuario ya está cogido');
        return false;
      }
      await _db.rpc('establecer_username', params: {'p_username': u});
      _usuarioGuardado = u;
      _usuario.text = u;
      return true;
    } catch (_) {
      setState(() => _usuarioError = 'No se pudo guardar. Prueba otra vez.');
      return false;
    } finally {
      if (mounted) setState(() => _trabajando = false);
    }
  }

  bool _validarNombre() {
    if (_nombre.text.trim().isEmpty) {
      setState(() => _nombreError = 'Pon el nombre que saldrá en tu carnet');
      return false;
    }
    setState(() => _nombreError = null);
    return true;
  }

  Future<void> _elegirFoto() async {
    final x = await ImagePicker().pickImage(
      source: ImageSource.gallery,
      maxWidth: 800,
      imageQuality: 85,
    );
    if (x == null) return;
    final bytes = await x.readAsBytes();
    if (mounted) setState(() => _foto = bytes);
  }

  Future<void> _terminar() async {
    setState(() => _trabajando = true);
    String paso = 'subir la foto';
    try {
      String? url;
      if (_foto != null) {
        final uid = _db.auth.currentUser!.id;
        final ruta = '$uid/avatar.jpg';
        await _db.storage
            .from('avatares')
            .uploadBinary(
              ruta,
              _foto!,
              fileOptions: const FileOptions(
                upsert: true,
                contentType: 'image/jpeg',
              ),
            );
        final base = _db.storage.from('avatares').getPublicUrl(ruta);
        url = '$base?t=${DateTime.now().millisecondsSinceEpoch}';
      }
      paso = 'guardar los datos';
      await _db.rpc(
        'guardar_onboarding',
        params: {
          'p_nombre': _nombre.text,
          'p_lema': _lema.text,
          'p_avatar_url': url,
        },
      );
      widget.alTerminar();
    } catch (e) {
      debugPrint('Onboarding, fallo al $paso: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            duration: const Duration(seconds: 10),
            content: Text('Fallo al $paso: $e'),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _trabajando = false);
    }
  }

  Future<void> _omitir() async {
    try {
      await _db.rpc('omitir_onboarding');
      widget.alTerminar();
    } catch (e) {
      debugPrint('Onboarding, fallo al omitir: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            duration: const Duration(seconds: 10),
            content: Text('Fallo al omitir: $e'),
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!_cargado) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    final ultimo = _paso == _pasos - 1;
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(
                onPressed: _trabajando ? null : _omitir,
                child: const Text('Rellenar más tarde'),
              ),
            ),
            Expanded(
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 460),
                  child: PageView(
                    controller: _pc,
                    physics: const NeverScrollableScrollPhysics(),
                    children: [
                      _pagina(
                        icono: Icons.badge_outlined,
                        titulo: '¡Bienvenido al cineclub!',
                        texto:
                            'Vas a tener tu propio carnet de socio. '
                            'Cada película que veas con el grupo te dará un '
                            'sello, y con los sellos y los puntos irás '
                            'desbloqueando premios y subiendo de rango. '
                            'Vamos a rellenarlo en un minuto.',
                      ),
                      if (_pedirUsuario)
                        _pagina(
                          icono: Icons.alternate_email,
                          titulo: 'Tu nombre de usuario',
                          texto:
                              'Es tu seña en el club y con él puedes entrar '
                              'sin escribir el correo.',
                          hijo: TextField(
                            controller: _usuario,
                            autocorrect: false,
                            decoration: InputDecoration(
                              labelText: 'Usuario',
                              prefixText: '@',
                              errorText: _usuarioError,
                            ),
                            onSubmitted: (_) => _siguiente(),
                          ),
                        ),
                      _pagina(
                        icono: Icons.edit_outlined,
                        titulo: 'Tus datos del carnet',
                        texto:
                            'El nombre saldrá en el panel amarillo. El estado '
                            'es opcional: una frase corta que aparecerá en tu '
                            'carnet, por ejemplo lo que estás viendo o tu '
                            'peli favorita.',
                        hijo: Column(
                          children: [
                            TextField(
                              controller: _nombre,
                              textCapitalization: TextCapitalization.words,
                              decoration: InputDecoration(
                                labelText: 'Nombre en el carnet',
                                errorText: _nombreError,
                              ),
                            ),
                            const SizedBox(height: 12),
                            TextField(
                              controller: _lema,
                              maxLength: 40,
                              decoration: const InputDecoration(
                                labelText: 'Estado (opcional)',
                              ),
                            ),
                          ],
                        ),
                      ),
                      _pagina(
                        icono: Icons.photo_camera_outlined,
                        titulo: 'Tu foto de socio',
                        texto:
                            'Se pega en la esquina del carnet. '
                            'Puedes cambiarla cuando quieras desde tu perfil.',
                        hijo: Column(
                          children: [
                            _FotoCuadrada(
                              bytes: _foto,
                              url: _avatarUrl,
                              lado: 140,
                            ),
                            const SizedBox(height: 12),
                            OutlinedButton.icon(
                              onPressed: _elegirFoto,
                              icon: const Icon(Icons.image_outlined),
                              label: Text(
                                _foto == null && _avatarUrl == null
                                    ? 'Elegir foto'
                                    : 'Cambiar foto',
                              ),
                            ),
                          ],
                        ),
                      ),
                      _pagina(
                        icono: Icons.verified_outlined,
                        titulo: '¡Así queda tu carnet!',
                        texto:
                            'Lo podrás completar con tus películas '
                            'favoritas desde el perfil, y cambiar cualquier '
                            'dato del carnet con el botón de editar.',
                        hijo: _VistaPrevia(
                          nombre: _nombre.text.trim(),
                          usuario: _usuario.text.trim(),
                          lema: _lema.text.trim(),
                          foto: _foto,
                          url: _avatarUrl,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 8, 24, 20),
              child: Column(
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: List.generate(
                      _pasos,
                      (i) => Container(
                        margin: const EdgeInsets.symmetric(horizontal: 3),
                        width: i == _paso ? 18 : 8,
                        height: 8,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(4),
                          color: i == _paso
                              ? Theme.of(context).colorScheme.primary
                              : Theme.of(context).colorScheme.outlineVariant,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      if (_paso > 0)
                        TextButton(
                          onPressed: _trabajando ? null : () => _ir(_paso - 1),
                          child: const Text('Atrás'),
                        ),
                      const Spacer(),
                      FilledButton(
                        onPressed: _trabajando ? null : _siguiente,
                        child: _trabajando
                            ? const SizedBox(
                                height: 18,
                                width: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : Text(
                                ultimo
                                    ? 'Entrar al cineclub'
                                    : (_paso == 0 ? 'Empezar' : 'Siguiente'),
                              ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _pagina({
    required IconData icono,
    required String titulo,
    required String texto,
    Widget? hijo,
  }) {
    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 8),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(icono, size: 56, color: Theme.of(context).colorScheme.primary),
          const SizedBox(height: 16),
          Text(
            titulo,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.headlineSmall,
          ),
          const SizedBox(height: 12),
          Text(texto, textAlign: TextAlign.center),
          if (hijo != null) ...[const SizedBox(height: 24), hijo],
        ],
      ),
    );
  }
}

class _FotoCuadrada extends StatelessWidget {
  const _FotoCuadrada({this.bytes, this.url, required this.lado});

  final Uint8List? bytes;
  final String? url;
  final double lado;

  @override
  Widget build(BuildContext context) {
    Widget hijo;
    if (bytes != null) {
      hijo = Image.memory(bytes!, fit: BoxFit.cover);
    } else if (url != null && url!.isNotEmpty) {
      hijo = Image.network(url!, fit: BoxFit.cover);
    } else {
      hijo = const Center(child: Icon(Icons.person, size: 48));
    }
    return Container(
      width: lado,
      height: lado,
      decoration: BoxDecoration(
        border: Border.all(color: Colors.black54, width: 2),
        color: Colors.black12,
      ),
      child: hijo,
    );
  }
}

/// Mini carnet con el estilo vintage (foto a la izquierda, panel amarillo).
class _VistaPrevia extends StatelessWidget {
  const _VistaPrevia({
    required this.nombre,
    required this.usuario,
    required this.lema,
    this.foto,
    this.url,
  });

  final String nombre;
  final String usuario;
  final String lema;
  final Uint8List? foto;
  final String? url;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFFF3E9D2),
        border: Border.all(color: Colors.black87, width: 2),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _FotoCuadrada(bytes: foto, url: url, lado: 96),
          const SizedBox(width: 12),
          Expanded(
            child: Container(
              padding: const EdgeInsets.all(10),
              color: const Color(0xFFF2C94C),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    nombre.isEmpty ? 'Tu nombre' : nombre,
                    style: GoogleFonts.yellowtail(
                      fontSize: 26,
                      color: Colors.black87,
                    ),
                  ),
                  if (usuario.isNotEmpty)
                    Text(
                      '@${normalizarUsuario(usuario)}',
                      style: GoogleFonts.oswald(
                        fontSize: 13,
                        color: Colors.black87,
                      ),
                    ),
                  if (lema.isNotEmpty) ...[
                    const SizedBox(height: 6),
                    Text(
                      lema,
                      style: GoogleFonts.oswald(
                        fontSize: 12,
                        fontStyle: FontStyle.italic,
                        color: Colors.black87,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

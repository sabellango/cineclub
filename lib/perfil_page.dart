import 'dart:async';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

import 'carnet_papel.dart';
import 'ficha_pelicula_page.dart';
import 'perfil_service.dart';
import 'puntos_service.dart';
import 'puntos_sheet.dart';
import 'firma_service.dart';
import 'firma_sheet.dart';
import 'editar_carnet_sheet.dart';

/// Perfil de un socio: su carnet (foto cuadrada, datos y sellos), descripción,
/// 5 favoritas y películas vistas. Si es el tuyo, puedes editarlo todo.
class PerfilPage extends StatefulWidget {
  final String userId;
  final String clubId;
  final String clubNombre;

  /// true cuando va como pestaña de la barra inferior (sin flecha de volver).
  final bool embebido;

  const PerfilPage({
    super.key,
    required this.userId,
    required this.clubId,
    required this.clubNombre,
    this.embebido = false,
  });

  @override
  State<PerfilPage> createState() => PerfilPageState();
}

class PerfilPageState extends State<PerfilPage> {
  final _svc = PerfilService();
  Map<String, dynamic>? _perfil;
  List<Favorita?> _favs = List.filled(5, null);
  List<Favorita> _vistas = [];
  List<Map<String, dynamic>> _sellos = [];
  ({int numero, DateTime? desde, String rol}) _ficha = (
    numero: 0,
    desde: null,
    rol: 'socio',
  );
  int? _saldo;
  FirmaConfig _firma = const FirmaConfig();
  bool _cargando = true;

  /// true mientras el dueño del perfil está cambiando sus favoritas (lápiz).
  bool _editandoFavs = false;

  bool get _soyYo => widget.userId == _svc.miId;

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  Future<void> recargar() => _cargar();

  void _abrirPuntos() {
    mostrarPuntos(context, clubId: widget.clubId, alCambiar: _cargar);
  }

  Future<void> _cargar() async {
    try {
      final perfil = await _svc.cargarPerfil(widget.userId);
      final favs = await _svc.favoritas(widget.userId);
      final vistas = await _svc.vistas(widget.userId);
      final ficha = await _svc.ficha(widget.clubId, widget.userId);
      final sellos = await _svc.sellos(widget.clubId, widget.userId);
      // Los puntos solo se muestran en tu propio perfil
      final saldo = _soyYo ? await PuntosService.saldo(widget.clubId) : null;
      final firma = await FirmaService().cargar(widget.userId);
      if (!mounted) return;
      setState(() {
        _perfil = perfil;
        _favs = favs;
        _vistas = vistas;
        _ficha = ficha;
        _sellos = sellos;
        _saldo = saldo;
        _firma = firma;
        _cargando = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _cargando = false);
      _aviso('No se pudo cargar el perfil: $e');
    }
  }

  void _aviso(String t) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t)));

  Future<void> _editarFirma() async {
    final guardada = await mostrarFirmaSheet(
      context,
      nombre: PerfilService.nombreDe(_perfil!),
      modoInicial: _firma.modo,
      datosIniciales: _firma.datos,
      fuenteInicial: _firma.fuente,
    );
    if (guardada) await _cargar();
  }

  Future<void> _cambiarFoto() async {
    ImageSource? fuente = ImageSource.gallery;
    if (!kIsWeb) {
      fuente = await showModalBottomSheet<ImageSource>(
        context: context,
        builder: (_) => SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                leading: const Icon(Icons.photo_camera),
                title: const Text('Hacer una foto'),
                onTap: () => Navigator.pop(context, ImageSource.camera),
              ),
              ListTile(
                leading: const Icon(Icons.photo_library),
                title: const Text('Elegir de la galería'),
                onTap: () => Navigator.pop(context, ImageSource.gallery),
              ),
            ],
          ),
        ),
      );
    }
    if (fuente == null) return;
    try {
      final url = await _svc.cambiarFoto(fuente);
      if (url != null && mounted) {
        setState(() => _perfil = {...?_perfil, 'avatar_url': url});
      }
    } catch (e) {
      if (!mounted) return;
      _aviso('No se pudo subir la foto: $e');
    }
  }

  Future<void> _editarCarnet() async {
    final guardado = await mostrarEditarCarnet(
      context,
      nombre: PerfilService.nombreDe(_perfil!),
      estado: (_perfil?['lema'] ?? '').toString(),
      alCambiarFoto: _cambiarFoto,
      alCambiarFirma: _editarFirma,
    );
    if (guardado) await _cargar();
  }

  Future<void> _elegirFavorita(int pos) async {
    final f = await showModalBottomSheet<Favorita>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _BuscadorPeliculas(svc: _svc),
    );
    if (f == null) return;
    try {
      await _svc.guardarFavorita(pos, f);
      if (!mounted) return;
      setState(() => _favs[pos] = f);
    } catch (e) {
      if (!mounted) return;
      _aviso('No se pudo guardar: $e');
    }
  }

  Future<void> _quitarFavorita(int pos) async {
    try {
      await _svc.quitarFavorita(pos);
      if (!mounted) return;
      setState(() => _favs[pos] = null);
    } catch (e) {
      if (!mounted) return;
      _aviso('No se pudo quitar: $e');
    }
  }

  /// Cambia una favorita de hueco. Si el destino tiene otra, se intercambian.
  Future<void> _moverFavorita(int de, int a) async {
    if (de == a) return;
    final origen = _favs[de];
    final destino = _favs[a];
    if (origen == null) return;

    // Se ve el cambio al instante y luego se guarda
    setState(() {
      _favs[a] = origen;
      _favs[de] = destino;
    });

    try {
      // Primero se liberan los dos huecos, para no chocar con posibles
      // restricciones de la tabla (una misma película dos veces, etc.)
      await _svc.quitarFavorita(de);
      if (destino != null) await _svc.quitarFavorita(a);
      await _svc.guardarFavorita(a, origen);
      if (destino != null) await _svc.guardarFavorita(de, destino);
    } catch (e) {
      if (!mounted) return;
      _aviso('No se pudo cambiar el orden: $e');
      await _cargar(); // vuelve a lo que hay realmente guardado
    }
  }

  /// Abre la ficha de la película.
  void _abrirFicha(Favorita f) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) =>
            FichaPeliculaPage(clubId: widget.clubId, tmdbId: f.tmdbId),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: !widget.embebido,
        title: Text(_soyYo ? 'Mi perfil' : 'Perfil'),
        actions: [
          if (_soyYo && _perfil != null)
            IconButton(
              tooltip: 'Editar carnet',
              icon: const Icon(Icons.edit_outlined),
              onPressed: _editarCarnet,
            ),
        ],
      ),
      body: _cargando
          ? const Center(child: CircularProgressIndicator())
          : _perfil == null
          ? const Center(child: Text('Perfil no disponible'))
          : RefreshIndicator(
              onRefresh: _cargar,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
                children: [
                  CarnetPapel(
                    clubNombre: widget.clubNombre,
                    nombre: PerfilService.nombreDe(_perfil!),
                    numero: _ficha.numero,
                    desde: _ficha.desde,
                    rol: _ficha.rol,
                    avatarUrl: _perfil!['avatar_url'] as String?,
                    lema: _perfil!['lema'] as String?,
                    saldo: _saldo,
                    sellos: _sellos,
                    esMio: _soyYo,
                    alTocarPuntos: _soyYo ? _abrirPuntos : null,
                    firmaModo: _firma.modo,
                    firmaDatos: _firma.datos,
                    firmaFuente: _firma.fuente,
                  ),
                  const SizedBox(height: 28),
                  _seccionFavoritas(t),
                  const SizedBox(height: 28),
                  Text(
                    'Películas vistas (${_vistas.length})',
                    style: t.titleLarge,
                  ),
                  const SizedBox(height: 12),
                  _vistas.isEmpty
                      ? Text(
                          'Aún no hay películas vistas.',
                          style: t.bodyMedium,
                        )
                      : _rejillaVistas(),
                ],
              ),
            ),
    );
  }

  // ───────────────────────── Favoritas ─────────────────────────

  Widget _seccionFavoritas(TextTheme t) {
    final hayFavs = _favs.any((f) => f != null);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Text(
              _soyYo ? 'Mis favoritas' : 'Sus favoritas',
              style: t.titleLarge,
            ),
            if (_soyYo) ...[
              const SizedBox(width: 4),
              IconButton(
                tooltip: _editandoFavs ? 'Terminar' : 'Cambiar favoritas',
                visualDensity: VisualDensity.compact,
                icon: Icon(_editandoFavs ? Icons.check : Icons.edit_outlined),
                onPressed: () => setState(() => _editandoFavs = !_editandoFavs),
              ),
            ],
          ],
        ),
        const SizedBox(height: 12),
        if (!_soyYo && !hayFavs)
          Text('Aún no ha elegido favoritas.', style: t.bodyMedium)
        else
          _filaFavoritas(),
        if (_soyYo)
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Text(
              _editandoFavs
                  ? 'Arrastra una película para cambiarla de sitio, tócala para sustituirla o toca la ✕ para quitarla.'
                  : 'Toca una película para ver su ficha.',
              style: t.bodySmall,
            ),
          ),
      ],
    );
  }

  Widget _filaFavoritas() {
    // Tú ves siempre los 5 huecos; los demás, solo las que hay (sin huecos).
    final items = <({int pos, Favorita? f})>[];
    for (var i = 0; i < 5; i++) {
      if (_soyYo || _favs[i] != null) items.add((pos: i, f: _favs[i]));
    }

    // La principal es la del centro. A los visitantes, con menos de 5, se les
    // resalta la central de las que hay (solo si es un número impar, >= 3).
    final int principalIdx = _soyYo
        ? 2
        : (items.length >= 3 && items.length.isOdd ? items.length ~/ 2 : -1);

    return LayoutBuilder(
      builder: (context, c) {
        const gap = 8.0;
        // Ancho calculado siempre para 5 huecos, así todas miden lo mismo
        // se muestren 3, 4 o 5.
        final ancho = (c.maxWidth - gap * 4) / 5;
        final hijos = <Widget>[];
        for (var k = 0; k < items.length; k++) {
          if (k > 0) hijos.add(const SizedBox(width: gap));
          final principal = k == principalIdx;
          hijos.add(
            SizedBox(
              width: ancho,
              child: _tarjetaFavorita(items[k].pos, items[k].f, principal),
            ),
          );
        }
        return Row(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.center,
          children: hijos,
        );
      },
    );
  }

  Widget _tarjetaFavorita(int pos, Favorita? f, bool principal) {
    final cs = Theme.of(context).colorScheme;
    final radio = BorderRadius.circular(principal ? 8 : 6);
    final editando = _soyYo && _editandoFavs;

    final poster = ClipRRect(
      borderRadius: radio,
      child: AspectRatio(
        aspectRatio: 2 / 3,
        child: f?.posterUrl != null
            ? Image.network(f!.posterUrl!, fit: BoxFit.cover)
            : Container(
                color: cs.surfaceContainerHighest,
                alignment: Alignment.center,
                padding: const EdgeInsets.all(2),
                child: f != null
                    ? Text(
                        f.titulo,
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.labelSmall,
                      )
                    : Icon(
                        _soyYo ? Icons.add : Icons.movie_outlined,
                        color: cs.onSurfaceVariant,
                      ),
              ),
      ),
    );

    final tarjeta = GestureDetector(
      onTap: () {
        if (_soyYo && (editando || f == null)) {
          _elegirFavorita(pos);
        } else if (f != null) {
          _abrirFicha(f);
        }
      },
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Container(
            decoration: BoxDecoration(
              borderRadius: radio,
              boxShadow: principal
                  ? [
                      BoxShadow(
                        color: cs.primary.withValues(alpha: 0.35),
                        blurRadius: 14,
                        spreadRadius: 1,
                      ),
                    ]
                  : null,
            ),
            // El borde va por encima para no cambiar el tamaño del póster.
            foregroundDecoration: principal
                ? BoxDecoration(
                    borderRadius: radio,
                    border: Border.all(color: cs.primary, width: 2.5),
                  )
                : null,
            child: poster,
          ),
          if (principal && f != null)
            Positioned(
              top: 4,
              left: 4,
              child: Container(
                padding: const EdgeInsets.all(3),
                decoration: BoxDecoration(
                  color: cs.primary,
                  shape: BoxShape.circle,
                ),
                child: Icon(Icons.star, size: 14, color: cs.onPrimary),
              ),
            ),
          if (editando && f != null)
            Positioned(
              top: -6,
              right: -6,
              child: GestureDetector(
                onTap: () => _quitarFavorita(pos),
                child: Container(
                  padding: const EdgeInsets.all(4),
                  decoration: BoxDecoration(
                    color: cs.errorContainer,
                    shape: BoxShape.circle,
                    border: Border.all(color: cs.surface, width: 1.5),
                  ),
                  child: Icon(
                    Icons.close,
                    size: 14,
                    color: cs.onErrorContainer,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
    if (!editando) return tarjeta;

    // Modo edición: se puede arrastrar una película a otro hueco
    return LayoutBuilder(
      builder: (context, c) {
        return DragTarget<int>(
          onWillAcceptWithDetails: (d) => d.data != pos,
          onAcceptWithDetails: (d) => _moverFavorita(d.data, pos),
          builder: (context, candidatos, _) {
            final contenido = AnimatedScale(
              scale: candidatos.isNotEmpty ? 1.1 : 1.0,
              duration: const Duration(milliseconds: 120),
              child: tarjeta,
            );
            if (f == null) return contenido; // un hueco vacío solo recibe
            return Draggable<int>(
              data: pos,
              affinity: Axis.horizontal, // no estorba al scroll vertical
              feedback: Material(
                color: Colors.transparent,
                child: SizedBox(
                  width: c.maxWidth,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      borderRadius: radio,
                      boxShadow: const [
                        BoxShadow(color: Colors.black45, blurRadius: 10),
                      ],
                    ),
                    child: poster,
                  ),
                ),
              ),
              childWhenDragging: Opacity(opacity: 0.25, child: contenido),
              child: contenido,
            );
          },
        );
      },
    );
  }

  // ───────────────────────── Vistas ─────────────────────────

  Widget _rejillaVistas() {
    final cs = Theme.of(context).colorScheme;
    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      itemCount: _vistas.length,
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 4,
        mainAxisSpacing: 8,
        crossAxisSpacing: 8,
        childAspectRatio: 2 / 3,
      ),
      itemBuilder: (_, i) {
        final v = _vistas[i];
        return GestureDetector(
          onTap: () => _abrirFicha(v),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: v.posterUrl != null
                ? Image.network(v.posterUrl!, fit: BoxFit.cover)
                : Container(
                    color: cs.surfaceContainerHighest,
                    alignment: Alignment.center,
                    padding: const EdgeInsets.all(2),
                    child: Text(
                      v.titulo,
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.labelSmall,
                    ),
                  ),
          ),
        );
      },
    );
  }
}

class _BuscadorPeliculas extends StatefulWidget {
  final PerfilService svc;
  const _BuscadorPeliculas({required this.svc});
  @override
  State<_BuscadorPeliculas> createState() => _BuscadorPeliculasState();
}

class _BuscadorPeliculasState extends State<_BuscadorPeliculas> {
  List<Favorita> _res = [];
  bool _buscando = false;
  Timer? _espera;
  int _consulta = 0; // para descartar respuestas antiguas

  @override
  void dispose() {
    _espera?.cancel();
    super.dispose();
  }

  /// Búsqueda en vivo: espera un momento tras la última tecla para no
  /// lanzar una petición por cada letra.
  void _alEscribir(String q) {
    _espera?.cancel();
    if (q.trim().length < 2) {
      _consulta++;
      setState(() {
        _res = [];
        _buscando = false;
      });
      return;
    }
    _espera = Timer(const Duration(milliseconds: 350), () => _buscar(q));
  }

  Future<void> _buscar(String q) async {
    final mia = ++_consulta;
    setState(() => _buscando = true);
    final r = await widget.svc.buscarPeliculas(q);
    if (!mounted || mia != _consulta) return; // llegó otra búsqueda después
    setState(() {
      _res = r;
      _buscando = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).viewInsets.bottom,
        left: 16,
        right: 16,
        top: 16,
      ),
      child: SizedBox(
        height: MediaQuery.of(context).size.height * 0.7,
        child: Column(
          children: [
            TextField(
              autofocus: true,
              textInputAction: TextInputAction.search,
              onChanged: _alEscribir,
              onSubmitted: _buscar,
              decoration: const InputDecoration(
                prefixIcon: Icon(Icons.search),
                hintText: 'Busca una película favorita',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 8),
            if (_buscando) const LinearProgressIndicator(),
            Expanded(
              child: ListView.builder(
                itemCount: _res.length,
                itemBuilder: (_, i) {
                  final f = _res[i];
                  return ListTile(
                    leading: f.posterUrl == null
                        ? const SizedBox(
                            width: 40,
                            child: Icon(Icons.movie_outlined),
                          )
                        : Image.network(
                            f.posterUrl!,
                            width: 40,
                            fit: BoxFit.cover,
                          ),
                    title: Text(f.titulo),
                    subtitle: Text(f.anio ?? ''),
                    onTap: () => Navigator.pop(context, f),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

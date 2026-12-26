import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'perfil_page.dart';
import 'tema.dart';
import 'tmdb_service.dart' show urlImagen;

/// Un integrante del club, con lo justo para pintar su tarjeta.
class Socio {
  final String id;
  final String nombre;
  final String? usuario;
  final String? estado;
  final String? avatarUrl;
  final bool esAdmin;
  final int vistas;
  final int resenas;
  final double? notaMedia;

  /// Rutas de póster de sus películas favoritas (máx. 3).
  final List<String> favoritas;

  const Socio({
    required this.id,
    required this.nombre,
    this.usuario,
    this.estado,
    this.avatarUrl,
    this.esAdmin = false,
    this.vistas = 0,
    this.resenas = 0,
    this.notaMedia,
    this.favoritas = const [],
  });
}

class SociosService {
  final _db = Supabase.instance.client;

  // Nombre de la tabla de miembros: se prueba cada uno hasta que uno responda.
  // Si en tu 01_mvp.sql se llama distinto, cámbialo aquí.
  static const _tablasMiembros = ['club_miembros', 'miembros'];

  Future<List<Map<String, dynamic>>> _miembros(String clubId) async {
    Object? ultimoError;
    for (final tabla in _tablasMiembros) {
      try {
        final r = await _db.from(tabla).select().eq('club_id', clubId);
        return List<Map<String, dynamic>>.from(r);
      } catch (e) {
        ultimoError = e;
      }
    }
    throw ultimoError ?? 'No se pudo leer la lista de socios';
  }

  bool _esAdmin(Map<String, dynamic> fila) {
    final rol = '${fila['rol'] ?? fila['role'] ?? ''}'.toLowerCase();
    return rol == 'admin' ||
        rol == 'administrador' ||
        rol == 'owner' ||
        fila['es_admin'] == true;
  }

  Future<String> nombreClub(String clubId) async {
    try {
      final r = await _db
          .from('clubs')
          .select('nombre')
          .eq('id', clubId)
          .maybeSingle();
      return (r?['nombre'] as String?) ?? 'Cineclub';
    } catch (_) {
      return 'Cineclub';
    }
  }

  /// Películas vistas por socio.
  Future<Map<String, int>> _vistas(String clubId) async {
    final vistas = <String, int>{};
    try {
      final v = await _db
          .from('visionados')
          .select('user_id')
          .eq('club_id', clubId);
      for (final fila in List<Map<String, dynamic>>.from(v)) {
        final u = '${fila['user_id']}';
        vistas[u] = (vistas[u] ?? 0) + 1;
      }
    } catch (_) {}
    return vistas;
  }

  /// Número de reseñas y suma de notas por socio.
  Future<Map<String, ({int n, double suma})>> _resenas(String clubId) async {
    final mapa = <String, ({int n, double suma})>{};
    try {
      final r = await _db
          .from('resenas')
          .select('user_id, nota')
          .eq('club_id', clubId);
      for (final fila in List<Map<String, dynamic>>.from(r)) {
        final u = '${fila['user_id']}';
        final nota = (fila['nota'] as num?)?.toDouble() ?? 0;
        final actual = mapa[u] ?? (n: 0, suma: 0.0);
        mapa[u] = (n: actual.n + 1, suma: actual.suma + nota);
      }
    } catch (_) {}
    return mapa;
  }

  /// Pósters de las favoritas de cada socio (en orden, máx. 3).
  Future<Map<String, List<String>>> _favoritas(List<String> ids) async {
    final mapa = <String, List<Map<String, dynamic>>>{};
    try {
      final r = await _db
          .from('perfil_favoritas')
          .select()
          .inFilter('user_id', ids);
      for (final fila in List<Map<String, dynamic>>.from(r)) {
        mapa.putIfAbsent('${fila['user_id']}', () => []).add(fila);
      }
    } catch (_) {}

    num orden(Map<String, dynamic> f) =>
        (f['posicion'] ?? f['orden'] ?? f['pos'] ?? 0) as num;
    String? poster(Map<String, dynamic> f) {
      final p = f['poster_path'] ?? f['poster'] ?? f['ruta_poster'];
      final s = (p as String?)?.trim();
      return (s == null || s.isEmpty) ? null : s;
    }

    return {
      for (final e in mapa.entries)
        e.key: ([...e.value]..sort((a, b) => orden(a).compareTo(orden(b))))
            .map(poster)
            .whereType<String>()
            .take(3)
            .toList(),
    };
  }

  Future<List<Socio>> listar(String clubId) async {
    final miembros = await _miembros(clubId);
    final ids = miembros.map((m) => '${m['user_id']}').toSet().toList();
    if (ids.isEmpty) return [];

    final perfiles = await _db
        .from('profiles')
        .select('id, nombre, nombre_carnet, username, lema, avatar_url')
        .inFilter('id', ids);
    final porId = {
      for (final p in List<Map<String, dynamic>>.from(perfiles))
        '${p['id']}': p,
    };

    final extras = await Future.wait<Object>([
      _vistas(clubId),
      _resenas(clubId),
      _favoritas(ids),
    ]);
    final vistas = extras[0] as Map<String, int>;
    final resenas = extras[1] as Map<String, ({int n, double suma})>;
    final favoritas = extras[2] as Map<String, List<String>>;

    String? limpio(dynamic v) {
      final s = (v as String?)?.trim();
      return (s == null || s.isEmpty) ? null : s;
    }

    final socios = <Socio>[];
    for (final m in miembros) {
      final id = '${m['user_id']}';
      final p = porId[id] ?? const <String, dynamic>{};
      final nombre = limpio(p['nombre_carnet']) ??
          limpio(p['nombre']) ??
          limpio(p['username']) ??
          'Socio';
      final r = resenas[id];
      socios.add(Socio(
        id: id,
        nombre: nombre,
        usuario: limpio(p['username']),
        estado: limpio(p['lema']),
        avatarUrl: limpio(p['avatar_url']),
        esAdmin: _esAdmin(m),
        vistas: vistas[id] ?? 0,
        resenas: r?.n ?? 0,
        notaMedia: (r == null || r.n == 0) ? null : r.suma / r.n,
        favoritas: favoritas[id] ?? const [],
      ));
    }

    // Admin primero, luego por nombre.
    socios.sort((a, b) {
      if (a.esAdmin != b.esAdmin) return a.esAdmin ? -1 : 1;
      return a.nombre.toLowerCase().compareTo(b.nombre.toLowerCase());
    });
    return socios;
  }
}

const _rangos = ['Cinéfilo', 'Crítico', 'Director', 'Productor', 'Leyenda'];

/// Rango según cartillas completadas (20 películas por cartilla).
String _rangoDe(int vistas) {
  final nivel = (vistas ~/ 20).clamp(0, _rangos.length - 1);
  return _rangos[nivel];
}

class SociosPage extends StatefulWidget {
  final String clubId;
  const SociosPage({super.key, required this.clubId});

  @override
  State<SociosPage> createState() => _SociosPageState();
}

class _SociosPageState extends State<SociosPage> {
  final _servicio = SociosService();
  late Future<List<Socio>> _futuro;

  @override
  void initState() {
    super.initState();
    _futuro = _servicio.listar(widget.clubId);
  }

  Future<void> _recargar() async {
    final f = _servicio.listar(widget.clubId);
    setState(() => _futuro = f);
    await f;
  }

  Future<void> _abrir(Socio s) async {
    final nombreClub = await _servicio.nombreClub(widget.clubId);
    if (!mounted) return;
    await Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => PerfilPage(
        userId: s.id,
        clubId: widget.clubId,
        clubNombre: nombreClub,
      ),
    ));
  }

  @override
  Widget build(BuildContext context) {
    final yo = Supabase.instance.client.auth.currentUser?.id;
    return Scaffold(
      appBar: AppBar(title: const Text('Socios')),
      body: FutureBuilder<List<Socio>>(
        future: _futuro,
        builder: (context, snap) {
          if (snap.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snap.hasError) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Text('No se pudo cargar la lista de socios.'),
                    const SizedBox(height: 8),
                    Text('${snap.error}',
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.bodySmall),
                    const SizedBox(height: 12),
                    FilledButton(
                        onPressed: _recargar, child: const Text('Reintentar')),
                  ],
                ),
              ),
            );
          }
          final socios = snap.data ?? [];
          if (socios.isEmpty) {
            return const Center(child: Text('Todavía no hay socios.'));
          }
          return RefreshIndicator(
            onRefresh: _recargar,
            child: Align(
              alignment: Alignment.topCenter,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 1000),
                child: GridView.builder(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                  // Tarjetas de tamaño fijo: en pantallas grandes caben más
                  // columnas en lugar de hacerse más grandes.
                  gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                    maxCrossAxisExtent: 220,
                    mainAxisExtent: 352,
                    mainAxisSpacing: 12,
                    crossAxisSpacing: 12,
                  ),
                  itemCount: socios.length,
                  itemBuilder: (context, i) => _TarjetaSocio(
                    socio: socios[i],
                    esYo: socios[i].id == yo,
                    alTocar: () => _abrir(socios[i]),
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

class _TarjetaSocio extends StatelessWidget {
  final Socio socio;
  final bool esYo;
  final VoidCallback alTocar;

  const _TarjetaSocio({
    required this.socio,
    required this.esYo,
    required this.alTocar,
  });

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final colores = tema.colorScheme;

    return Card(
      clipBehavior: Clip.antiAlias,
      margin: EdgeInsets.zero,
      child: InkWell(
        onTap: alTocar,
        child: Column(
          children: [
            _cabecera(context, colores, tema),
            Padding(
              padding: const EdgeInsets.fromLTRB(10, 8, 10, 0),
              child: Column(
                children: [
                  Text(
                    socio.nombre,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: tema.textTheme.titleMedium,
                  ),
                  if (socio.usuario != null)
                    Text(
                      '@${socio.usuario}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: tema.textTheme.bodySmall
                          ?.copyWith(color: colores.onSurfaceVariant),
                    ),
                  const SizedBox(height: 6),
                  SizedBox(
                    height: 34,
                    child: Text(
                      socio.estado ?? '',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.center,
                      style: tema.textTheme.bodySmall
                          ?.copyWith(fontStyle: FontStyle.italic),
                    ),
                  ),
                ],
              ),
            ),
            const Spacer(),
            _estadisticas(context),
            const SizedBox(height: 10),
            _favoritas(context),
            const SizedBox(height: 12),
          ],
        ),
      ),
    );
  }

  /// Banda de color con la foto asomando por debajo y las etiquetas en las
  /// esquinas (no afectan al tamaño de la tarjeta).
  Widget _cabecera(BuildContext context, ColorScheme colores, ThemeData tema) {
    return SizedBox(
      height: 104,
      child: Stack(
        alignment: Alignment.topCenter,
        children: [
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            height: 66,
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [
                    context.laton.withValues(alpha: socio.esAdmin ? 0.55 : 0.35),
                    colores.surfaceContainerHighest,
                  ],
                ),
              ),
            ),
          ),
          Positioned(
            top: 8,
            left: 8,
            child: Text(
              _rangoDe(socio.vistas).toUpperCase(),
              style: tema.textTheme.labelSmall?.copyWith(
                letterSpacing: 1,
                fontWeight: FontWeight.w700,
                color: colores.onSurface.withValues(alpha: 0.7),
              ),
            ),
          ),
          Positioned(
            top: 6,
            right: 6,
            child: Row(
              children: [
                if (socio.esAdmin) _Etiqueta('Admin', colores.primary),
                if (esYo) ...[
                  if (socio.esAdmin) const SizedBox(width: 4),
                  _Etiqueta('Tú', colores.secondary),
                ],
              ],
            ),
          ),
          Positioned(
            top: 28,
            child: Container(
              padding: const EdgeInsets.all(3),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: colores.surface,
              ),
              child: CircleAvatar(
                radius: 33,
                backgroundColor: colores.surfaceContainerHighest,
                backgroundImage: socio.avatarUrl != null
                    ? NetworkImage(socio.avatarUrl!)
                    : null,
                child: socio.avatarUrl == null
                    ? Text(
                        socio.nombre.characters.first.toUpperCase(),
                        style: tema.textTheme.headlineSmall,
                      )
                    : null,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _estadisticas(BuildContext context) {
    final t = Theme.of(context).textTheme;
    Widget celda(String valor, String etiqueta) => Expanded(
          child: Column(
            children: [
              Text(valor, style: Tema.maquina(size: 18, color: context.laton)),
              Text(
                etiqueta,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: t.labelSmall?.copyWith(color: context.apagado),
              ),
            ],
          ),
        );

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 10),
      padding: const EdgeInsets.symmetric(vertical: 8),
      decoration: BoxDecoration(
        border: Border.symmetric(
          horizontal: BorderSide(color: context.linea),
        ),
      ),
      child: Row(
        children: [
          celda('${socio.vistas}', 'vistas'),
          celda('${socio.resenas}', 'reseñas'),
          celda(
            socio.notaMedia == null
                ? '—'
                : socio.notaMedia!.toStringAsFixed(1),
            'nota media',
          ),
        ],
      ),
    );
  }

  /// Tira con los posters de sus películas favoritas.
  Widget _favoritas(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final posters = socio.favoritas
        .map((p) => urlImagen(p, 'w185'))
        .whereType<String>()
        .toList();

    return SizedBox(
      height: 62,
      child: posters.isEmpty
          ? Center(
              child: Text(
                'Aún sin favoritas',
                style: t.labelSmall?.copyWith(
                  color: context.apagado,
                  fontStyle: FontStyle.italic,
                ),
              ),
            )
          : Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                for (final url in posters)
                  Container(
                    margin: const EdgeInsets.symmetric(horizontal: 3),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(4),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.25),
                          blurRadius: 4,
                          offset: const Offset(0, 2),
                        ),
                      ],
                    ),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(4),
                      child: Image.network(
                        url,
                        width: 42,
                        height: 62,
                        fit: BoxFit.cover,
                        errorBuilder: (_, _, _) =>
                            const SizedBox(width: 42, height: 62),
                      ),
                    ),
                  ),
              ],
            ),
    );
  }
}

class _Etiqueta extends StatelessWidget {
  final String texto;
  final Color color;
  const _Etiqueta(this.texto, this.color);

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.18),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        texto,
        style: Theme.of(context)
            .textTheme
            .labelSmall
            ?.copyWith(color: color, fontWeight: FontWeight.w600),
      ),
    );
  }
}
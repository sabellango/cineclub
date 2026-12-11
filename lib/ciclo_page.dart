import 'package:material_ui/material_ui.dart';

import 'ciclo_detalle_page.dart';
import 'ciclo_service.dart';
import 'componentes.dart';
import 'tema.dart';

/// Todos los ciclos del club: los que están en marcha (puede haber varios a
/// la vez) y los ya completados. Desde aquí se crea uno nuevo eligiendo
/// quién participa.
class CicloPage extends StatefulWidget {
  final String clubId;

  /// Cambia de pestaña en la barra inferior (1 = Buscar).
  final void Function(int)? alIr;

  const CicloPage({super.key, required this.clubId, this.alIr});

  @override
  State<CicloPage> createState() => _CicloPageState();
}

class _CicloPageState extends State<CicloPage> implements Recargable {
  bool _cargando = true;
  String? _error;
  List<Map<String, dynamic>> _ciclos = [];
  Map<String, List<Map<String, dynamic>>> _films = {};

  @override
  void initState() {
    super.initState();
    recargar();
  }

  @override
  Future<void> recargar() async {
    try {
      final ciclos = await CicloService.ciclos(widget.clubId);
      final pelis = await CicloService.peliculasDeCiclos(widget.clubId);
      final films = <String, List<Map<String, dynamic>>>{};
      for (final f in pelis) {
        films.putIfAbsent('${f['ciclo_id']}', () => []).add(f);
      }
      if (!mounted) return;
      setState(() {
        _ciclos = ciclos;
        _films = films;
        _error = null;
        _cargando = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = CicloService.mensaje(e);
        _cargando = false;
      });
    }
  }

  Future<void> _abrir(String cicloId) async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => CicloDetallePage(
          clubId: widget.clubId,
          cicloId: cicloId,
          alIr: widget.alIr,
        ),
      ),
    );
    if (mounted) recargar();
  }

  Future<void> _nuevo() async {
    final id = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => _HojaNuevoCiclo(clubId: widget.clubId),
    );
    if (id == null || !mounted) return;
    await recargar();
    if (mounted) _abrir(id);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Ciclos'),
        automaticallyImplyLeading: false,
        actions: [
          IconButton(
            tooltip: 'Nuevo ciclo',
            icon: const Icon(Icons.add),
            onPressed: _cargando ? null : _nuevo,
          ),
        ],
      ),
      body: _cuerpo(),
    );
  }

  Widget _cuerpo() {
    if (_cargando) return const Center(child: CircularProgressIndicator());
    if (_error != null) {
      return ErrorVista(mensaje: _error!, alReintentar: recargar);
    }
    final t = Theme.of(context).textTheme;
    if (_ciclos.isEmpty) {
      return Vacio(
        icono: Icons.theaters_outlined,
        titulo: 'Todavía no hay ningún ciclo',
        texto: 'Un ciclo agrupa las películas que proponen sus participantes. '
            'Se votan una a una hasta verlas todas. Puede haber varios a la '
            'vez, cada uno con su gente.',
        accion: FilledButton.icon(
          icon: const Icon(Icons.add),
          label: const Text('Crear el primer ciclo'),
          onPressed: _nuevo,
        ),
      );
    }

    final activos = _ciclos.where((c) => c['estado'] != 'cerrado').toList();
    final cerrados = _ciclos.where((c) => c['estado'] == 'cerrado').toList();

    return RefreshIndicator(
      onRefresh: recargar,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        children: [
          Text('En marcha', style: t.titleLarge),
          const SizedBox(height: 10),
          if (activos.isEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      'No hay ningún ciclo abierto.',
                      style: t.bodyMedium?.copyWith(color: context.apagado),
                    ),
                  ),
                  FilledButton.icon(
                    icon: const Icon(Icons.add),
                    label: const Text('Nuevo ciclo'),
                    onPressed: _nuevo,
                  ),
                ],
              ),
            ),
          for (final c in activos)
            _TarjetaCiclo(
              ciclo: c,
              films: _films['${c['id']}'] ?? const [],
              alTocar: () => _abrir(c['id'] as String),
            ),
          if (cerrados.isNotEmpty) ...[
            const SizedBox(height: 22),
            Text('Completados', style: t.titleLarge),
            const SizedBox(height: 10),
            for (final c in cerrados)
              _TarjetaCiclo(
                ciclo: c,
                films: _films['${c['id']}'] ?? const [],
                alTocar: () => _abrir(c['id'] as String),
              ),
          ],
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Tarjeta de un ciclo
// ---------------------------------------------------------------------------

class _TarjetaCiclo extends StatelessWidget {
  final Map<String, dynamic> ciclo;
  final List<Map<String, dynamic>> films;
  final VoidCallback alTocar;

  const _TarjetaCiclo({
    required this.ciclo,
    required this.films,
    required this.alTocar,
  });

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final estado = '${ciclo['estado']}';
    final ps = CicloService.participantes(ciclo);
    final participo = CicloService.participo(ciclo);
    final org = (ciclo['profiles'] as Map?)?['nombre'];
    final vistas = films.where((f) => f['estado'] == 'vista').length;
    final texto = switch (estado) {
      'propuestas' => 'Recogiendo propuestas',
      'en_curso' => 'En marcha',
      _ => 'Completado',
    };
    final minis = films.take(6).toList();

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Material(
        color: Theme.of(context).colorScheme.surfaceContainerLow,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(color: context.linea),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: alTocar,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Text('Ciclo ${ciclo['numero']}', style: t.headlineSmall),
                    const Spacer(),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(4),
                        border: Border.all(
                          color: estado == 'cerrado'
                              ? context.linea
                              : context.laton,
                        ),
                      ),
                      child: Text(
                        texto,
                        style: t.labelSmall?.copyWith(
                          color: estado == 'cerrado'
                              ? context.apagado
                              : context.laton,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ),
                if (org != null) ...[
                  const SizedBox(height: 2),
                  Text('Organiza $org', style: t.bodySmall),
                ],
                const SizedBox(height: 12),
                Row(
                  children: [
                    _Avatares(nombres: [for (final p in ps) p.nombre]),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        participo
                            ? '${ps.length} participantes · participas'
                            : '${ps.length} participantes · no participas',
                        style: t.bodySmall,
                      ),
                    ),
                  ],
                ),
                if (minis.isNotEmpty) ...[
                  const SizedBox(height: 14),
                  SizedBox(
                    height: 66,
                    child: ListView.separated(
                      scrollDirection: Axis.horizontal,
                      physics: const NeverScrollableScrollPhysics(),
                      itemCount: minis.length,
                      separatorBuilder: (_, _) => const SizedBox(width: 6),
                      itemBuilder: (_, i) => SizedBox(
                        width: 44,
                        child: Poster(ruta: posterDe(minis[i])),
                      ),
                    ),
                  ),
                ],
                const SizedBox(height: 12),
                if (films.isEmpty)
                  Text(
                    'Aún sin propuestas',
                    style: t.bodySmall?.copyWith(color: context.apagado),
                  )
                else ...[
                  Text(
                    'Vistas $vistas de ${films.length}',
                    style: t.bodySmall,
                  ),
                  const SizedBox(height: 6),
                  LinearProgressIndicator(
                    value: vistas / films.length,
                    minHeight: 4,
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Avatares solapados (máximo 5) con "+n" si hay más.
class _Avatares extends StatelessWidget {
  final List<String> nombres;

  const _Avatares({required this.nombres});

  @override
  Widget build(BuildContext context) {
    const radio = 14.0;
    const paso = 22.0;
    final visibles = nombres.take(5).toList();
    final extra = nombres.length - visibles.length;
    final fondo = Theme.of(context).colorScheme.surfaceContainerLow;
    final total = visibles.length + (extra > 0 ? 1 : 0);
    return SizedBox(
      width: paso * (total - 1) + radio * 2 + 2,
      height: radio * 2 + 2,
      child: Stack(
        children: [
          for (var i = 0; i < visibles.length; i++)
            Positioned(
              left: i * paso,
              child: CircleAvatar(
                radius: radio + 1,
                backgroundColor: fondo,
                child: AvatarSocio(visibles[i], radio: radio),
              ),
            ),
          if (extra > 0)
            Positioned(
              left: visibles.length * paso,
              child: CircleAvatar(
                radius: radio + 1,
                backgroundColor: fondo,
                child: CircleAvatar(
                  radius: radio,
                  backgroundColor: Theme.of(context).colorScheme.surfaceContainerHigh,
                  child: Text('+$extra', style: Theme.of(context).textTheme.labelSmall),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Hoja para crear un ciclo
// ---------------------------------------------------------------------------

class _HojaNuevoCiclo extends StatefulWidget {
  final String clubId;

  const _HojaNuevoCiclo({required this.clubId});

  @override
  State<_HojaNuevoCiclo> createState() => _HojaNuevoCicloState();
}

class _HojaNuevoCicloState extends State<_HojaNuevoCiclo> {
  List<Map<String, dynamic>>? _miembros;
  final Set<String> _sel = {};
  bool _creando = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  Future<void> _cargar() async {
    try {
      final m = await CicloService.miembros(widget.clubId);
      if (!mounted) return;
      setState(() {
        _miembros = m;
        _sel.addAll([for (final x in m) x['user_id'] as String]);
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _miembros = [];
        _error = CicloService.mensaje(e);
      });
    }
  }

  Future<void> _crear() async {
    setState(() {
      _creando = true;
      _error = null;
    });
    try {
      final id = await CicloService.crearCiclo(widget.clubId, _sel.toList());
      if (mounted) Navigator.pop(context, id);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _creando = false;
        _error = CicloService.mensaje(e);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final miembros = _miembros;
    final yo = CicloService.miId;

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Nuevo ciclo', style: t.headlineSmall),
          const SizedBox(height: 6),
          Text(
            'Elige quién lo juega. Cada participante propondrá una película. '
            'Tú serás el organizador. Puedes tener varios ciclos a la vez, '
            'por ejemplo para quien no pueda venir a una sesión.',
            style: t.bodyMedium?.copyWith(color: context.apagado),
          ),
          const SizedBox(height: 12),
          if (miembros == null)
            const Padding(
              padding: EdgeInsets.all(24),
              child: Center(child: CircularProgressIndicator()),
            )
          else
            for (final m in miembros)
              Builder(builder: (context) {
                final id = m['user_id'] as String;
                final nombre = '${(m['profiles'] as Map?)?['nombre'] ?? '?'}';
                final soyYo = id == yo;
                final marcado = _sel.contains(id) || soyYo;
                return ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: AvatarSocio(nombre),
                  title: Text(soyYo ? '$nombre (tú)' : nombre),
                  trailing: Icon(
                    marcado ? Icons.check_circle : Icons.circle_outlined,
                    color: marcado ? context.laton : context.apagado,
                  ),
                  onTap: soyYo
                      ? null
                      : () => setState(() {
                            if (!_sel.remove(id)) _sel.add(id);
                          }),
                );
              }),
          if (_error != null) ...[
            const SizedBox(height: 4),
            Text(
              _error!,
              style: t.bodyMedium?.copyWith(
                color: Theme.of(context).colorScheme.error,
              ),
            ),
          ],
          const SizedBox(height: 14),
          FilledButton(
            onPressed: (_creando || miembros == null) ? null : _crear,
            child: _creando
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : Text('Crear ciclo con ${_sel.length} participantes'),
          ),
        ],
      ),
    );
  }
}

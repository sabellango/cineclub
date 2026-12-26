import 'package:material_ui/material_ui.dart';

import 'ciclo_service.dart';
import 'componentes.dart';
import 'hitos_service.dart';
import 'puntos_service.dart';
import 'tema.dart';

/// Abre la ventana de puntos: saldo, lo que falta para la siguiente recompensa,
/// recompensas canjeables e historial. [alCambiar] se llama tras canjear algo
/// (para que el carnet actualice el saldo).
Future<void> mostrarPuntos(
  BuildContext context, {
  required String clubId,
  VoidCallback? alCambiar,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (_) => DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.88,
      minChildSize: 0.5,
      maxChildSize: 0.95,
      builder: (_, scroll) =>
          PuntosSheet(clubId: clubId, controlador: scroll, alCambiar: alCambiar),
    ),
  );
}

class PuntosSheet extends StatefulWidget {
  final String clubId;
  final ScrollController controlador;
  final VoidCallback? alCambiar;

  const PuntosSheet({
    super.key,
    required this.clubId,
    required this.controlador,
    this.alCambiar,
  });

  @override
  State<PuntosSheet> createState() => _PuntosSheetState();
}

class _PuntosSheetState extends State<PuntosSheet> {
  bool _cargando = true;
  bool _trabajando = false;
  String? _error;
  int _saldo = 0;
  int _extras = 0; // propuestas extra guardadas sin usar
  List<Map<String, dynamic>> _movs = [];
  List<Map<String, dynamic>> _recs = [];

  /// id de ciclo -> nombre a mostrar (personalizado o "Ciclo N")
  Map<String, String> _titulos = {};

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  /// Nombre de un ciclo que viene de las funciones de canje (id + número).
  String _tit(({String id, int numero}) c) =>
      _titulos[c.id] ?? 'Ciclo ${c.numero}';

  Future<void> _cargar() async {
    try {
      final saldo = await PuntosService.saldo(widget.clubId);
      final movs = await PuntosService.movimientos(widget.clubId);
      final recs = await PuntosService.recompensas();
      final extras = await HitosService.propuestasExtraGuardadas(widget.clubId);
      final ciclos = await CicloService.ciclos(widget.clubId);
      if (!mounted) return;
      setState(() {
        _saldo = saldo;
        _extras = extras;
        _movs = movs;
        _recs = recs;
        _titulos = {
          for (final c in ciclos) c['id'] as String: CicloService.titulo(c),
        };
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

  Future<void> _canjear(Map<String, dynamic> r) async {
    final codigo = r['codigo'] as String;
    List<({String id, int numero})> ciclos;
    try {
      ciclos = await PuntosService.ciclosParaCanje(widget.clubId, codigo);
    } catch (e) {
      if (!mounted) return;
      _aviso(CicloService.mensaje(e));
      return;
    }
    if (!mounted) return;

    if (ciclos.isEmpty) {
      _aviso(switch (r['efecto']) {
        'propuesta_extra' =>
          'Necesitas participar en un ciclo abierto que no tenga ya una '
              'propuesta extra tuya.',
        _ => 'Solo se puede canjear mientras hay una votación abierta en un '
            'ciclo en el que participes.',
      });
      return;
    }

    String? cicloId;
    if (ciclos.length == 1) {
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text('Canjear "${r['nombre']}"'),
          content: Text(
            'Se aplicará a «${_tit(ciclos.first)}» y se descontarán '
            '${r['coste']} puntos de tu saldo.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Canjear'),
            ),
          ],
        ),
      );
      if (ok == true) cicloId = ciclos.first.id;
    } else {
      cicloId = await showDialog<String>(
        context: context,
        builder: (ctx) => SimpleDialog(
          title: Text('¿En qué ciclo usas "${r['nombre']}"?'),
          children: [
            for (final c in ciclos)
              SimpleDialogOption(
                onPressed: () => Navigator.pop(ctx, c.id),
                child: Text('${_tit(c)}  ·  ${r['coste']} puntos'),
              ),
          ],
        ),
      );
    }
    if (cicloId == null) return;

    setState(() => _trabajando = true);
    try {
      await PuntosService.canjear(widget.clubId, codigo, cicloId);
      await _cargar();
      widget.alCambiar?.call();
      if (!mounted) return;
      _aviso('Canjeado: ${r['nombre']}');
    } catch (e) {
      if (!mounted) return;
      _aviso(CicloService.mensaje(e));
    } finally {
      if (mounted) setState(() => _trabajando = false);
    }
  }

  Future<void> _usarPropuestaExtra() async {
    List<({String id, int numero})> ciclos;
    try {
      ciclos = await HitosService.ciclosParaUsar(widget.clubId);
    } catch (e) {
      if (!mounted) return;
      _aviso(CicloService.mensaje(e));
      return;
    }
    if (!mounted) return;

    if (ciclos.isEmpty) {
      _aviso('Necesitas participar en un ciclo abierto que no tenga ya una '
          'propuesta extra tuya.');
      return;
    }

    String? cicloId;
    if (ciclos.length == 1) {
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Usar una propuesta extra'),
          content: Text(
            'Podrás añadir una película más a «${_tit(ciclos.first)}».',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Usar'),
            ),
          ],
        ),
      );
      if (ok == true) cicloId = ciclos.first.id;
    } else {
      cicloId = await showDialog<String>(
        context: context,
        builder: (ctx) => SimpleDialog(
          title: const Text('¿En qué ciclo usas la propuesta extra?'),
          children: [
            for (final c in ciclos)
              SimpleDialogOption(
                onPressed: () => Navigator.pop(ctx, c.id),
                child: Text(_tit(c)),
              ),
          ],
        ),
      );
    }
    if (cicloId == null) return;

    setState(() => _trabajando = true);
    try {
      await HitosService.usarPropuestaExtra(widget.clubId, cicloId);
      await _cargar();
      widget.alCambiar?.call();
      if (!mounted) return;
      _aviso('Hecho: ya puedes proponer una película más en ese ciclo');
    } catch (e) {
      if (!mounted) return;
      _aviso(CicloService.mensaje(e));
    } finally {
      if (mounted) setState(() => _trabajando = false);
    }
  }

  void _aviso(String texto) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(texto)));
  }

  String _etiqueta(String tipo) => switch (tipo) {
        'visionado' => 'Película vista',
        'resena' => 'Reseña con estrellas',
        'resena_comentario' => 'Comentario en la reseña',
        'voto' => 'Voto en una votación',
        'canje' => 'Recompensa canjeada',
        _ => 'Ajuste',
      };

  @override
  Widget build(BuildContext context) {
    if (_cargando) return const Center(child: CircularProgressIndicator());
    if (_error != null) {
      return ErrorVista(mensaje: _error!, alReintentar: _cargar);
    }
    final t = Theme.of(context).textTheme;
    final cs = Theme.of(context).colorScheme;

    return ListView(
      controller: widget.controlador,
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 32),
      children: [
        Text('Tus puntos', style: t.titleLarge),
        const SizedBox(height: 8),
        Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Text('$_saldo', style: Tema.maquina(size: 56, color: cs.onSurface)),
            const SizedBox(width: 10),
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Text('puntos', style: Tema.maquina(size: 16, color: cs.onSurface)),
            ),
          ],
        ),
        const SizedBox(height: 12),
        _siguiente(),
        const SizedBox(height: 4),
        Text(
          'Ganas puntos por participar: marcar películas como vistas, '
          'puntuarlas, comentarlas y votar.',
          style: t.bodySmall,
        ),

        // --- Votos extra guardados (premio de la cartilla) ---
        if (_extras > 0) ...[
          const SizedBox(height: 24),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              border: Border.all(color: context.laton),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Row(
              children: [
                Icon(Icons.playlist_add, color: context.laton),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _extras == 1
                            ? 'Tienes 1 propuesta extra guardada'
                            : 'Tienes $_extras propuestas extra guardadas',
                        style: t.titleSmall,
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'Úsala en un ciclo para añadir una película más '
                        '(máximo una extra por ciclo). Se gana al llegar a '
                        '15 películas en una cartilla.',
                        style: t.bodySmall,
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                FilledButton(
                  onPressed: _trabajando ? null : _usarPropuestaExtra,
                  child: const Text('Usar'),
                ),
              ],
            ),
          ),
        ],

        // --- Recompensas ---
        const SizedBox(height: 28),
        Text('Recompensas', style: t.titleLarge),
        const SizedBox(height: 12),
        for (final r in _recs)
          _Cupon(
            r: r,
            saldo: _saldo,
            ocupado: _trabajando,
            alCanjear: () => _canjear(r),
          ),

        // --- Historial ---
        const SizedBox(height: 24),
        Text('Historial', style: t.titleLarge),
        const SizedBox(height: 8),
        if (_movs.isEmpty)
          Text(
            'Todavía no tienes movimientos.',
            style: t.bodyMedium?.copyWith(color: context.apagado),
          ),
        for (final m in _movs) _filaMovimiento(m),
      ],
    );
  }

  Widget _filaMovimiento(Map<String, dynamic> m) {
    final t = Theme.of(context).textTheme;
    final puntos = (m['puntos'] as num).toInt();
    final fecha = DateTime.tryParse('${m['creado_en']}')?.toLocal();
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        children: [
          SizedBox(
            width: 56,
            child: Text(
              fecha == null ? '' : fechaCorta(fecha),
              style: t.bodySmall,
            ),
          ),
          Expanded(child: Text(_etiqueta(m['tipo'] as String), style: t.bodyMedium)),
          Text(
            puntos > 0 ? '+$puntos' : '$puntos',
            style: Tema.maquina(
              size: 17,
              color: puntos > 0
                  ? Theme.of(context).colorScheme.onSurface
                  : Theme.of(context).colorScheme.primary,
            ),
          ),
        ],
      ),
    );
  }

  /// Cuánto falta para la próxima recompensa.
  Widget _siguiente() {
    final t = Theme.of(context).textTheme;
    if (_recs.isEmpty) return const SizedBox.shrink();
    Map<String, dynamic>? proxima;
    for (final r in _recs) {
      if ((r['coste'] as num) > _saldo) {
        proxima = r;
        break;
      }
    }
    if (proxima == null) {
      return Text('Ya puedes canjear cualquier recompensa.', style: t.titleSmall);
    }
    final coste = (proxima['coste'] as num).toInt();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Te faltan ${coste - _saldo} puntos para «${proxima['nombre']}»',
          style: t.titleSmall,
        ),
        const SizedBox(height: 8),
        LinearProgressIndicator(value: _saldo / coste, minHeight: 4),
      ],
    );
  }
}

/// Recompensa en forma de cupón: texto a la izquierda, perforación y precio.
class _Cupon extends StatelessWidget {
  final Map<String, dynamic> r;
  final int saldo;
  final bool ocupado;
  final VoidCallback alCanjear;

  const _Cupon({
    required this.r,
    required this.saldo,
    required this.ocupado,
    required this.alCanjear,
  });

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final coste = (r['coste'] as num).toInt();
    final puede = saldo >= coste;

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        border: Border.all(color: context.linea),
        borderRadius: BorderRadius.circular(8),
      ),
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text('${r['nombre']}', style: t.titleLarge?.copyWith(fontSize: 19)),
                    const SizedBox(height: 6),
                    Text('${r['descripcion'] ?? ''}', style: t.bodySmall),
                  ],
                ),
              ),
            ),
            SizedBox(
              width: 1,
              child: CustomPaint(painter: Perforacion(context.linea, vertical: true)),
            ),
            SizedBox(
              width: 116,
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      '$coste',
                      style: Tema.maquina(size: 28, color: context.laton),
                    ),
                    Text('puntos', style: t.bodySmall),
                    const SizedBox(height: 8),
                    SizedBox(
                      width: double.infinity,
                      child: FilledButton(
                        style: FilledButton.styleFrom(
                          minimumSize: const Size(0, 40),
                        ),
                        onPressed: (puede && !ocupado) ? alCanjear : null,
                        child: const Text('Canjear'),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

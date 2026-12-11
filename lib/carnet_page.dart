import 'package:material_ui/material_ui.dart';

import 'ciclo_service.dart';
import 'componentes.dart';
import 'puntos_service.dart';
import 'tema.dart';

/// Carnet de socio: un carnet de papel con perforación y sellos, y debajo
/// las recompensas canjeables y el historial de puntos.
class CarnetPage extends StatefulWidget {
  final String clubId;
  final String clubNombre;

  const CarnetPage({
    super.key,
    required this.clubId,
    required this.clubNombre,
  });

  @override
  State<CarnetPage> createState() => _CarnetPageState();
}

class _CarnetPageState extends State<CarnetPage> implements Recargable {
  bool _cargando = true;
  bool _trabajando = false;
  String? _error;
  String _nombre = '';
  int _numero = 0;
  DateTime? _desde;
  String _rol = 'socio';
  int _saldo = 0;
  List<Map<String, dynamic>> _movs = [];
  List<Map<String, dynamic>> _recs = [];
  List<Map<String, dynamic>> _sellos = [];

  @override
  void initState() {
    super.initState();
    recargar();
  }

  @override
  Future<void> recargar() async {
    try {
      final nombre = await PuntosService.miNombre();
      final ficha = await PuntosService.miFicha(widget.clubId);
      final saldo = await PuntosService.saldo(widget.clubId);
      final movs = await PuntosService.movimientos(widget.clubId);
      final recs = await PuntosService.recompensas();
      final sellos = await PuntosService.misSellos(widget.clubId);
      if (!mounted) return;
      setState(() {
        _nombre = nombre ?? '';
        _numero = ficha.numero;
        _desde = ficha.desde;
        _rol = ficha.rol;
        _saldo = saldo;
        _movs = movs;
        _recs = recs;
        _sellos = sellos;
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
            'Se aplicará al ciclo ${ciclos.first.numero} y se descontarán '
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
                child: Text('Ciclo ${c.numero}  ·  ${r['coste']} puntos'),
              ),
          ],
        ),
      );
    }
    if (cicloId == null) return;

    setState(() => _trabajando = true);
    try {
      await PuntosService.canjear(widget.clubId, codigo, cicloId);
      await recargar();
      if (!mounted) return;
      _aviso('Canjeado: ${r['nombre']}');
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
    return Scaffold(
      appBar: AppBar(
        title: const Text('Carnet'),
        automaticallyImplyLeading: false,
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

    return RefreshIndicator(
      onRefresh: recargar,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        children: [
          _carnet(),
          const SizedBox(height: 20),
          _siguiente(),
          const SizedBox(height: 4),
          Text(
            'Ganas puntos por participar: marcar películas como vistas, '
            'puntuarlas, comentarlas y votar.',
            style: t.bodySmall,
          ),

          // --- Recompensas ---
          const SizedBox(height: 32),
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
          const SizedBox(height: 28),
          Text('Historial', style: t.titleLarge),
          const SizedBox(height: 8),
          if (_movs.isEmpty)
            Text(
              'Todavía no tienes movimientos.',
              style: t.bodyMedium?.copyWith(color: context.apagado),
            ),
          for (final m in _movs) _filaMovimiento(m),
        ],
      ),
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

  // ------------------------------------------------------------------
  // El carnet de papel: dos mitades unidas por una perforación
  // ------------------------------------------------------------------
  Widget _carnet() {
    final numero = _numero.toString().padLeft(3, '0');
    final tinta = Paleta.tinta;

    return Column(
      children: [
        _Papel(
          muescaAbajo: true,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(24, 22, 24, 22),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Text(
                        'Carnet de socio',
                        style: Tema.titulo(
                          size: 24,
                          color: tinta,
                          peso: FontWeight.w700,
                        ),
                      ),
                    ),
                    Transform.rotate(
                      angle: -0.09,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          border: Border.all(color: Paleta.sello, width: 1.8),
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: Text(
                          'Nº $numero',
                          style: Tema.maquina(size: 17, color: Paleta.sello),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 22),
                Text(widget.clubNombre, style: Tema.maquina(size: 14)),
                const SizedBox(height: 4),
                Text(
                  _nombre,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: Tema.titulo(size: 32, color: tinta),
                ),
                const SizedBox(height: 14),
                if (_desde != null)
                  Text(
                    'Socio desde el ${fechaLarga(_desde!)}',
                    style: Tema.maquina(size: 13),
                  ),
                if (_rol == 'admin') ...[
                  const SizedBox(height: 2),
                  Text('Cargo: admin', style: Tema.maquina(size: 13)),
                ],
              ],
            ),
          ),
        ),
        _Papel(
          muescaArriba: true,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 18),
                child: SizedBox(
                  height: 1,
                  child: CustomPaint(
                    painter: Perforacion(tinta.withValues(alpha: 0.45)),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 18, 24, 24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text('$_saldo', style: Tema.maquina(size: 56)),
                        const SizedBox(width: 10),
                        Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: Text('puntos', style: Tema.maquina(size: 16)),
                        ),
                      ],
                    ),
                    const SizedBox(height: 18),
                    _bloqueSellos(),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _bloqueSellos() {
    if (_sellos.isEmpty) {
      return Text(
        'Aún no tienes sellos. Marca una película como vista y se '
        'estampará aquí.',
        style: Tema.maquina(size: 13, height: 1.4),
      );
    }
    const maximo = 12;
    final mostrar = _sellos.take(maximo).toList();
    final n = _sellos.length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Has visto $n ${n == 1 ? 'película' : 'películas'} con el club',
          style: Tema.maquina(size: 13),
        ),
        const SizedBox(height: 14),
        Wrap(
          spacing: 10,
          runSpacing: 12,
          children: [
            for (final s in mostrar)
              _Sello(
                titulo:
                    '${((s['peliculas'] ?? {}) as Map<String, dynamic>)['titulo'] ?? ''}',
                anio: (((s['peliculas'] ?? {}) as Map<String, dynamic>)['anio']
                        as num?)
                    ?.toInt(),
                semilla: (s['tmdb_id'] as num).toInt(),
              ),
          ],
        ),
        if (n > maximo) ...[
          const SizedBox(height: 10),
          Text('y ${n - maximo} más', style: Tema.maquina(size: 13)),
        ],
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// Piezas del carnet
// ---------------------------------------------------------------------------

/// Mitad de papel con muescas semicirculares en las esquinas indicadas.
class _Papel extends StatelessWidget {
  final Widget child;
  final bool muescaArriba;
  final bool muescaAbajo;

  const _Papel({
    required this.child,
    this.muescaArriba = false,
    this.muescaAbajo = false,
  });

  @override
  Widget build(BuildContext context) {
    return PhysicalShape(
      clipper: _RecorteTicket(muescaArriba: muescaArriba, muescaAbajo: muescaAbajo),
      color: Paleta.papel,
      elevation: 5,
      shadowColor: Colors.black,
      clipBehavior: Clip.antiAlias,
      child: DecoratedBox(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Paleta.papel, Paleta.papel2],
          ),
        ),
        child: child,
      ),
    );
  }
}

class _RecorteTicket extends CustomClipper<Path> {
  final bool muescaArriba;
  final bool muescaAbajo;

  const _RecorteTicket({required this.muescaArriba, required this.muescaAbajo});

  static const _radioMuesca = 11.0;

  @override
  Path getClip(Size size) {
    final papel = Path()
      ..addRRect(
        RRect.fromRectAndRadius(Offset.zero & size, const Radius.circular(6)),
      );
    final cortes = Path();
    if (muescaArriba) {
      cortes.addOval(Rect.fromCircle(center: Offset.zero, radius: _radioMuesca));
      cortes.addOval(
        Rect.fromCircle(center: Offset(size.width, 0), radius: _radioMuesca),
      );
    }
    if (muescaAbajo) {
      cortes.addOval(
        Rect.fromCircle(center: Offset(0, size.height), radius: _radioMuesca),
      );
      cortes.addOval(
        Rect.fromCircle(
          center: Offset(size.width, size.height),
          radius: _radioMuesca,
        ),
      );
    }
    return Path.combine(PathOperation.difference, papel, cortes);
  }

  @override
  bool shouldReclip(_RecorteTicket old) =>
      old.muescaArriba != muescaArriba || old.muescaAbajo != muescaAbajo;
}

/// Sello de tinta roja con el título de una película vista.
class _Sello extends StatelessWidget {
  final String titulo;
  final int? anio;
  final int semilla;

  const _Sello({required this.titulo, required this.anio, required this.semilla});

  @override
  Widget build(BuildContext context) {
    // Cada sello queda un poco torcido, como estampado a mano
    final angulo = ((semilla % 7) - 3) * 0.05;
    return Transform.rotate(
      angle: angulo,
      child: Container(
        width: 82,
        height: 82,
        padding: const EdgeInsets.all(4),
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          border: Border.all(
            color: Paleta.sello.withValues(alpha: 0.8),
            width: 2,
          ),
        ),
        child: Container(
          alignment: Alignment.center,
          padding: const EdgeInsets.symmetric(horizontal: 6),
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(
              color: Paleta.sello.withValues(alpha: 0.55),
              width: 1,
            ),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                titulo,
                textAlign: TextAlign.center,
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
                style: Tema.maquina(size: 9.5, color: Paleta.sello, height: 1.1),
              ),
              if (anio != null)
                Text(
                  '$anio',
                  style: Tema.maquina(size: 9, color: Paleta.sello),
                ),
            ],
          ),
        ),
      ),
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

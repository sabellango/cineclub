import 'package:material_ui/material_ui.dart';

import 'firma_service.dart';
import 'firma_vista.dart';
import 'tema.dart';

const _amarillo = Color(0xFFF0CB6A);
const _azulTinta = Color(0xFF23439B);

/// Abre la ventana para elegir y guardar la firma del carnet.
/// Devuelve true si se ha guardado algo (para que quien la llama recargue).
Future<bool> mostrarFirmaSheet(
  BuildContext context, {
  required String nombre,
  required String modoInicial,
  FirmaDatos? datosIniciales,
  String fuenteInicial = 'mueller',
}) async {
  final r = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    enableDrag: false, // para que arrastrar al dibujar no cierre la ventana
    builder: (_) => _FirmaSheet(
      nombre: nombre,
      modoInicial: modoInicial,
      datosIniciales: datosIniciales,
      fuenteInicial: fuenteInicial,
    ),
  );
  return r == true;
}

class _FirmaSheet extends StatefulWidget {
  final String nombre;
  final String modoInicial;
  final FirmaDatos? datosIniciales;
  final String fuenteInicial;

  const _FirmaSheet({
    required this.nombre,
    required this.modoInicial,
    required this.datosIniciales,
    required this.fuenteInicial,
  });

  @override
  State<_FirmaSheet> createState() => _FirmaSheetState();
}

class _FirmaSheetState extends State<_FirmaSheet> {
  late String _modo = widget.modoInicial == 'mano' ? 'mano' : 'nombre';
  late FirmaDatos? _guardada = widget.datosIniciales;
  late String _fuente = firmaFuentePorId(widget.fuenteInicial).id;

  /// Trazos nuevos en píxeles de la pizarra.
  final List<List<Offset>> _trazos = [];
  List<Offset>? _actual;
  bool _guardando = false;

  bool get _dibujando => _trazos.isNotEmpty || _actual != null;

  bool get _puedeGuardar =>
      !_guardando && (_modo == 'nombre' || _trazos.isNotEmpty || _guardada != null);

  void _aviso(String t) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t)));
  }

  Future<void> _guardar() async {
    FirmaDatos? datos;
    if (_modo == 'mano') {
      if (_trazos.isNotEmpty) {
        datos = FirmaDatos.desdePixeles(_trazos);
        if (datos == null) {
          _aviso('Esa firma es muy pequeña, prueba otra vez.');
          return;
        }
      } else {
        datos = _guardada;
      }
      if (datos == null) {
        _aviso('Dibuja tu firma primero.');
        return;
      }
    }
    setState(() => _guardando = true);
    try {
      await FirmaService().guardar(modo: _modo, datos: datos, fuente: _fuente);
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) {
        setState(() => _guardando = false);
        _aviso('No se pudo guardar la firma: $e');
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context).textTheme;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Tu firma', style: tema.titleLarge),
            const SizedBox(height: 4),
            Text('Aparece en el panel amarillo de tu carnet.', style: tema.bodySmall),
            const SizedBox(height: 14),
            SegmentedButton<String>(
              segments: const [
                ButtonSegment(
                  value: 'nombre',
                  icon: Icon(Icons.text_fields),
                  label: Text('Mi nombre'),
                ),
                ButtonSegment(
                  value: 'mano',
                  icon: Icon(Icons.draw),
                  label: Text('A mano'),
                ),
              ],
              selected: {_modo},
              onSelectionChanged: (s) => setState(() => _modo = s.first),
            ),
            const SizedBox(height: 14),
            _pizarra(),
            const SizedBox(height: 8),
            if (_modo == 'mano')
              SizedBox(
                height: 40,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    TextButton.icon(
                      onPressed: _trazos.isEmpty
                          ? null
                          : () => setState(_trazos.removeLast),
                      icon: const Icon(Icons.undo, size: 18),
                      label: const Text('Deshacer'),
                    ),
                    TextButton.icon(
                      onPressed: (_dibujando || _guardada != null)
                          ? () => setState(() {
                                _trazos.clear();
                                _actual = null;
                                _guardada = null;
                              })
                          : null,
                      icon: const Icon(Icons.delete_outline, size: 18),
                      label: const Text('Borrar'),
                    ),
                  ],
                ),
              )
            else
              _selectorFuentes(),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: _guardando ? null : () => Navigator.pop(context, false),
                    child: const Text('Cancelar'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: FilledButton(
                    onPressed: _puedeGuardar ? _guardar : null,
                    child: _guardando
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Text('Guardar'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  /// Fila deslizable con tu nombre escrito en cada tipografía.
  Widget _selectorFuentes() {
    final texto = widget.nombre.trim().isEmpty ? 'Tu firma' : widget.nombre;
    return SizedBox(
      height: 68,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: firmaFuentes.length,
        separatorBuilder: (_, _) => const SizedBox(width: 8),
        itemBuilder: (_, i) {
          final f = firmaFuentes[i];
          final elegida = f.id == _fuente;
          return GestureDetector(
            onTap: () => setState(() => _fuente = f.id),
            child: Container(
              width: 132,
              padding: const EdgeInsets.fromLTRB(8, 4, 8, 4),
              decoration: BoxDecoration(
                color: _amarillo.withValues(alpha: 0.5),
                borderRadius: BorderRadius.circular(6),
                border: Border.all(
                  color: elegida ? _azulTinta : Paleta.tinta.withValues(alpha: 0.25),
                  width: elegida ? 2 : 1,
                ),
              ),
              child: Column(
                children: [
                  Expanded(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        texto,
                        maxLines: 1,
                        style: f.estilo(f.tam, _azulTinta),
                      ),
                    ),
                  ),
                  Text(
                    f.nombre,
                    style: TextStyle(
                      fontSize: 10,
                      color: Paleta.tinta.withValues(alpha: 0.75),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _pizarra() {
    return AspectRatio(
      aspectRatio: 3,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(6),
        child: Container(
          decoration: BoxDecoration(
            color: _amarillo,
            border: Border.all(color: Paleta.tinta.withValues(alpha: 0.6), width: 1.2),
            borderRadius: BorderRadius.circular(6),
          ),
          child: LayoutBuilder(
            builder: (context, c) {
              final size = Size(c.maxWidth, c.maxHeight);
              final hueco = EdgeInsets.fromLTRB(12, 6, 12, size.height * 0.28);

              Offset limitar(Offset o) => Offset(
                    o.dx.clamp(0.0, size.width).toDouble(),
                    o.dy.clamp(0.0, size.height).toDouble(),
                  );

              return Stack(
                children: [
                  const Positioned.fill(child: CustomPaint(painter: _LineaBase())),
                  if (_modo == 'nombre')
                    Positioned.fill(
                      child: Padding(
                        padding: hueco,
                        child: FirmaVista(nombre: widget.nombre, fuente: _fuente),
                      ),
                    )
                  else ...[
                    if (!_dibujando && _guardada != null)
                      Positioned.fill(
                        child: Padding(
                          padding: hueco,
                          child: FirmaVista(
                            nombre: widget.nombre,
                            modo: 'mano',
                            datos: _guardada,
                          ),
                        ),
                      ),
                    if (!_dibujando && _guardada == null)
                      Center(
                        child: Text(
                          'Dibuja tu firma aquí con el dedo',
                          style: TextStyle(
                            color: Paleta.tinta.withValues(alpha: 0.5),
                            fontSize: 14,
                          ),
                        ),
                      ),
                    if (_dibujando)
                      Positioned.fill(
                        child: CustomPaint(
                          painter: _PizarraPainter([
                            ..._trazos,
                            if (_actual != null) _actual!,
                          ]),
                        ),
                      ),
                    Positioned.fill(
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onPanStart: (d) =>
                            setState(() => _actual = [limitar(d.localPosition)]),
                        onPanUpdate: (d) {
                          final a = _actual;
                          if (a == null) return;
                          final p = limitar(d.localPosition);
                          if ((p - a.last).distance >= 1.5) {
                            setState(() => a.add(p));
                          }
                        },
                        onPanEnd: (_) => _cerrarTrazo(),
                        onPanCancel: _cerrarTrazo,
                      ),
                    ),
                  ],
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  void _cerrarTrazo() {
    setState(() {
      final a = _actual;
      if (a != null && a.length > 1) _trazos.add(a);
      _actual = null;
    });
  }
}

/// Raya de firma de la pizarra (a un 72 % de la altura).
class _LineaBase extends CustomPainter {
  const _LineaBase();

  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = Paleta.tinta.withValues(alpha: 0.55)
      ..strokeWidth = 1;
    final y = size.height * 0.72;
    for (var x = 12.0; x < size.width - 12; x += 4) {
      canvas.drawLine(Offset(x, y), Offset(x + 1.6, y), p);
    }
  }

  @override
  bool shouldRepaint(_LineaBase old) => false;
}

/// Trazos en vivo mientras se dibuja.
class _PizarraPainter extends CustomPainter {
  final List<List<Offset>> trazos;

  _PizarraPainter(this.trazos);

  @override
  void paint(Canvas canvas, Size size) {
    final pincel = Paint()
      ..color = _azulTinta.withValues(alpha: 0.9)
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..strokeWidth = 2.0;
    for (final t in trazos) {
      if (t.isEmpty) continue;
      canvas.drawPath(trazoAPath(t), pincel);
    }
  }

  @override
  bool shouldRepaint(_PizarraPainter old) => true;
}

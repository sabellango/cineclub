import 'dart:math' as math;

import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';

// ===========================================================================
// Firma del carnet
//  · modo 'nombre': el nombre del socio en letra de firma.
//  · modo 'mano':   los trazos que dibujó el socio con el dedo.
// Los trazos se guardan normalizados (vectoriales), así se ven nítidos a
// cualquier tamaño y con la tinta del carnet.
// ===========================================================================

/// Firma dibujada: trazos recortados a su caja y escalados para que la caja
/// mida como máximo 1 de alto (y hasta 6 de ancho).
class FirmaDatos {
  final double ancho;
  final double alto;
  final List<List<Offset>> trazos;

  const FirmaDatos({
    required this.ancho,
    required this.alto,
    required this.trazos,
  });

  /// Normaliza trazos en píxeles cualesquiera. Devuelve null si no hay nada
  /// que parezca una firma (vacío o un puntito suelto).
  static FirmaDatos? desdePixeles(List<List<Offset>> trazos) {
    final validos = trazos.where((t) => t.isNotEmpty).toList();
    if (validos.isEmpty) return null;

    var minX = double.infinity, minY = double.infinity;
    var maxX = -double.infinity, maxY = -double.infinity;
    for (final t in validos) {
      for (final p in t) {
        minX = math.min(minX, p.dx);
        minY = math.min(minY, p.dy);
        maxX = math.max(maxX, p.dx);
        maxY = math.max(maxY, p.dy);
      }
    }
    final w0 = maxX - minX;
    final h0 = maxY - minY;
    final base = math.max(h0, w0 / 6);
    if (base < 8) return null;

    final k = 1 / base;
    return FirmaDatos(
      ancho: w0 * k,
      alto: h0 * k,
      trazos: [
        for (final t in validos)
          [for (final p in t) Offset((p.dx - minX) * k, (p.dy - minY) * k)],
      ],
    );
  }

  Map<String, dynamic> aJson() => {
        'ancho': _r(ancho),
        'alto': _r(alto),
        'trazos': [
          for (final t in trazos)
            [
              for (final p in t) [_r(p.dx), _r(p.dy)],
            ],
        ],
      };

  static FirmaDatos? desdeJson(dynamic j) {
    try {
      if (j is! Map) return null;
      final trazos = <List<Offset>>[];
      for (final t in (j['trazos'] as List)) {
        final pts = <Offset>[];
        for (final p in (t as List)) {
          pts.add(Offset((p[0] as num).toDouble(), (p[1] as num).toDouble()));
        }
        if (pts.isNotEmpty) trazos.add(pts);
      }
      if (trazos.isEmpty) return null;
      return FirmaDatos(
        ancho: (j['ancho'] as num).toDouble(),
        alto: (j['alto'] as num).toDouble(),
        trazos: trazos,
      );
    } catch (_) {
      return null;
    }
  }

  static double _r(double v) => (v * 1000).roundToDouble() / 1000;
}

/// Convierte un trazo en una curva suave (sirve también para un puntito).
Path trazoAPath(List<Offset> p) {
  final path = Path()..moveTo(p.first.dx, p.first.dy);
  if (p.length == 1) {
    path.lineTo(p.first.dx + 0.01, p.first.dy);
    return path;
  }
  for (var i = 1; i < p.length - 1; i++) {
    final m = Offset((p[i].dx + p[i + 1].dx) / 2, (p[i].dy + p[i + 1].dy) / 2);
    path.quadraticBezierTo(p[i].dx, p[i].dy, m.dx, m.dy);
  }
  path.lineTo(p.last.dx, p.last.dy);
  return path;
}

/// Tipografía de firma elegible. [tam] es el tamaño base: cada letra mide
/// distinto, y luego el texto se encoge solo si el nombre no cabe.
class FirmaFuente {
  final String id;
  final String nombre;
  final double tam;
  final TextStyle Function(double size, Color color) estilo;

  FirmaFuente(this.id, this.nombre, this.tam, this.estilo);
}

/// Tipografías disponibles. La primera es la de por defecto. Para añadir una,
/// copia una línea con un id nuevo (el id es lo que se guarda en Supabase).
final List<FirmaFuente> firmaFuentes = [
  FirmaFuente('mueller', 'Rápida', 46,
      (s, c) => GoogleFonts.herrVonMuellerhoff(fontSize: s, color: c, height: 1.0)),
  FirmaFuente('delafield', 'Elegante', 46,
      (s, c) => GoogleFonts.mrsSaintDelafield(fontSize: s, color: c, height: 1.0)),
  FirmaFuente('great_vibes', 'Caligráfica', 36,
      (s, c) => GoogleFonts.greatVibes(fontSize: s, color: c, height: 1.0)),
  FirmaFuente('mr_dafoe', 'Rotulador', 34,
      (s, c) => GoogleFonts.mrDafoe(fontSize: s, color: c, height: 1.0)),
  FirmaFuente('nothing', 'Bolígrafo', 32,
      (s, c) => GoogleFonts.nothingYouCouldDo(fontSize: s, color: c, height: 1.0)),
  FirmaFuente('zeyada', 'Informal', 38,
      (s, c) => GoogleFonts.zeyada(fontSize: s, color: c, height: 1.0)),
  FirmaFuente('caveat', 'Natural', 34,
      (s, c) => GoogleFonts.caveat(fontSize: s, color: c, height: 1.0)),
  FirmaFuente('homemade', 'Redonda', 26,
      (s, c) => GoogleFonts.homemadeApple(fontSize: s, color: c, height: 1.0)),
];

/// Devuelve la tipografía con ese id (o la de por defecto si no existe).
FirmaFuente firmaFuentePorId(String? id) =>
    firmaFuentes.firstWhere((f) => f.id == id, orElse: () => firmaFuentes.first);

/// Pinta la firma según el modo. Rellena el espacio que le den y la apoya
/// abajo (sobre la raya de firma).
class FirmaVista extends StatelessWidget {
  final String nombre;
  final String modo; // 'nombre' | 'mano'
  final FirmaDatos? datos;
  final String fuente; // id de FirmaFuente, solo en modo 'nombre'
  final Color color;

  const FirmaVista({
    super.key,
    required this.nombre,
    this.modo = 'nombre',
    this.datos,
    this.fuente = 'mueller',
    this.color = const Color(0xFF23439B),
  });

  @override
  Widget build(BuildContext context) {
    if (modo == 'mano' && datos != null) {
      return SizedBox.expand(
        child: CustomPaint(
          painter: FirmaTrazosPainter(datos!, color.withValues(alpha: 0.9)),
        ),
      );
    }
    final f = firmaFuentePorId(fuente);
    // Giro suave sobre el centro de abajo: así el nombre no se levanta por un
    // extremo y no llega a la línea de la fecha.
    return Transform.rotate(
      angle: -0.03,
      alignment: Alignment.bottomCenter,
      child: FittedBox(
        fit: BoxFit.scaleDown,
        alignment: Alignment.bottomCenter,
        child: Text(
          nombre,
          maxLines: 1,
          style: f.estilo(f.tam, color.withValues(alpha: 0.9)),
        ),
      ),
    );
  }
}

class FirmaTrazosPainter extends CustomPainter {
  final FirmaDatos datos;
  final Color color;

  FirmaTrazosPainter(this.datos, this.color);

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final w = math.max(datos.ancho, 1e-6);
    final h = math.max(datos.alto, 1e-6);
    final s = math.min(size.width / w, size.height / h);
    final dx = (size.width - datos.ancho * s) / 2;
    final dy = size.height - datos.alto * s; // apoyada en la raya

    final pincel = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..strokeWidth = (s * 0.026).clamp(1.0, 1.8).toDouble();

    for (final t in datos.trazos) {
      final pts = [for (final p in t) Offset(dx + p.dx * s, dy + p.dy * s)];
      canvas.drawPath(trazoAPath(pts), pincel);
    }
  }

  @override
  bool shouldRepaint(FirmaTrazosPainter old) =>
      old.datos != datos || old.color != color;
}

import 'package:material_ui/material_ui.dart';

import 'tema.dart';
import 'tmdb_service.dart' show urlImagen;

/// Las pantallas de la barra inferior implementan esto para volver a cargar
/// sus datos cada vez que el usuario regresa a ellas.
abstract interface class Recargable {
  Future<void> recargar();
}

// ---------------------------------------------------------------------------
// Fechas y datos de una fila de club_peliculas
// ---------------------------------------------------------------------------

const _meses = [
  'enero', 'febrero', 'marzo', 'abril', 'mayo', 'junio', 'julio', 'agosto',
  'septiembre', 'octubre', 'noviembre', 'diciembre',
];

String fechaLarga(DateTime d) => '${d.day} de ${_meses[d.month - 1]} de ${d.year}';

String fechaCorta(DateTime d) => '${d.day} ${_meses[d.month - 1].substring(0, 3)}';

Map<String, dynamic> _peli(Map<String, dynamic> f) =>
    (f['peliculas'] ?? {}) as Map<String, dynamic>;

String tituloDe(Map<String, dynamic> f) => '${_peli(f)['titulo'] ?? ''}';

int? anioDe(Map<String, dynamic> f) => (_peli(f)['anio'] as num?)?.toInt();

String? posterDe(Map<String, dynamic> f) => _peli(f)['poster_path'] as String?;

String autorDe(Map<String, dynamic> f) =>
    '${((f['profiles'] ?? {}) as Map<String, dynamic>)['nombre'] ?? '—'}';

String tituloConAnio(Map<String, dynamic> f) {
  final a = anioDe(f);
  return a == null ? tituloDe(f) : '${tituloDe(f)} ($a)';
}

// ---------------------------------------------------------------------------
// Póster
// ---------------------------------------------------------------------------

/// Cartel de película con proporción 2:3 y esquinas casi rectas.
/// Si se coloca dentro de un Expanded, se adapta al hueco.
class Poster extends StatelessWidget {
  final String? ruta;
  final String tamano;
  final double radio;

  const Poster({
    super.key,
    required this.ruta,
    this.tamano = 'w185',
    this.radio = 4,
  });

  @override
  Widget build(BuildContext context) {
    final url = urlImagen(ruta, tamano);
    final fondo = Theme.of(context).colorScheme.surfaceContainerHigh;
    return AspectRatio(
      aspectRatio: 2 / 3,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(radio),
        child: ColoredBox(
          color: fondo,
          child: url == null
              ? const _SinCartel()
              : Image.network(
                  url,
                  fit: BoxFit.cover,
                  errorBuilder: (_, _, _) => const _SinCartel(),
                ),
        ),
      ),
    );
  }
}

class _SinCartel extends StatelessWidget {
  const _SinCartel();

  @override
  Widget build(BuildContext context) => Center(
        child: Icon(Icons.movie_outlined, color: context.apagado, size: 28),
      );
}

// ---------------------------------------------------------------------------
// Etiqueta de estado: propuesta / oficial / vista
// ---------------------------------------------------------------------------

class EtiquetaEstado extends StatelessWidget {
  final String estado;
  final bool sobreImagen;

  const EtiquetaEstado(this.estado, {super.key, this.sobreImagen = false});

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final String texto;
    final IconData? icono;
    Color fondo;
    final Color borde;
    final Color tinta;

    switch (estado) {
      case 'oficial':
        texto = 'Oficial';
        icono = Icons.local_activity;
        fondo = c.primary;
        borde = c.primary;
        tinta = c.onPrimary;
      case 'vista':
        texto = 'Vista';
        icono = Icons.check;
        fondo = Colors.transparent;
        borde = context.linea;
        tinta = c.onSurfaceVariant;
      default:
        texto = 'Propuesta';
        icono = null;
        fondo = Colors.transparent;
        borde = context.laton;
        tinta = context.laton;
    }
    if (sobreImagen && fondo == Colors.transparent) {
      fondo = c.surface.withValues(alpha: 0.88);
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: fondo,
        borderRadius: BorderRadius.circular(4),
        border: Border.all(color: borde),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icono != null) ...[
            Icon(icono, size: 12, color: tinta),
            const SizedBox(width: 4),
          ],
          Text(
            texto,
            style: Theme.of(context)
                .textTheme
                .labelSmall
                ?.copyWith(color: tinta, fontWeight: FontWeight.w700),
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Pantallas vacías y errores
// ---------------------------------------------------------------------------

class Vacio extends StatelessWidget {
  final IconData icono;
  final String titulo;
  final String? texto;
  final Widget? accion;

  const Vacio({
    super.key,
    required this.icono,
    required this.titulo,
    this.texto,
    this.accion,
  });

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icono, size: 44, color: context.apagado),
            const SizedBox(height: 16),
            Text(titulo, style: t.titleLarge, textAlign: TextAlign.center),
            if (texto != null) ...[
              const SizedBox(height: 8),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 360),
                child: Text(
                  texto!,
                  style: t.bodyMedium?.copyWith(color: context.apagado),
                  textAlign: TextAlign.center,
                ),
              ),
            ],
            if (accion != null) ...[
              const SizedBox(height: 20),
              accion!,
            ],
          ],
        ),
      ),
    );
  }
}

class ErrorVista extends StatelessWidget {
  final String mensaje;
  final VoidCallback alReintentar;

  const ErrorVista({
    super.key,
    required this.mensaje,
    required this.alReintentar,
  });

  @override
  Widget build(BuildContext context) => Vacio(
        icono: Icons.cloud_off_outlined,
        titulo: 'No se ha podido cargar',
        texto: mensaje,
        accion: OutlinedButton(
          onPressed: alReintentar,
          child: const Text('Reintentar'),
        ),
      );
}

class AtribucionTmdb extends StatelessWidget {
  const AtribucionTmdb({super.key});

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 20, horizontal: 16),
        child: Text(
          'Esta aplicación usa la API de TMDB pero no está avalada ni '
          'certificada por TMDB.',
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.bodySmall,
        ),
      );
}

// ---------------------------------------------------------------------------
// Estrellas
// ---------------------------------------------------------------------------

/// Muestra una nota (admite medias estrellas).
class Estrellas extends StatelessWidget {
  final double valor;
  final double tam;

  const Estrellas(this.valor, {super.key, this.tam = 18});

  @override
  Widget build(BuildContext context) {
    final color = context.laton;
    return Semantics(
      label: '${valor.toStringAsFixed(1)} de 5 estrellas',
      child: ExcludeSemantics(
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (var i = 1; i <= 5; i++)
              Icon(
                valor >= i
                    ? Icons.star
                    : (valor >= i - 0.5 ? Icons.star_half : Icons.star_border),
                size: tam,
                color: color,
              ),
          ],
        ),
      ),
    );
  }
}

/// Selector de 1 a 5 estrellas.
class SelectorEstrellas extends StatelessWidget {
  final int valor;
  final ValueChanged<int> alCambiar;

  const SelectorEstrellas({
    super.key,
    required this.valor,
    required this.alCambiar,
  });

  @override
  Widget build(BuildContext context) {
    final color = context.laton;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 1; i <= 5; i++)
          IconButton(
            iconSize: 36,
            padding: const EdgeInsets.all(6),
            constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
            tooltip: '$i ${i == 1 ? 'estrella' : 'estrellas'}',
            icon: Icon(i <= valor ? Icons.star : Icons.star_border, color: color),
            onPressed: () => alCambiar(i),
          ),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// Avatar con la inicial del socio
// ---------------------------------------------------------------------------

class AvatarSocio extends StatelessWidget {
  final String nombre;
  final double radio;

  const AvatarSocio(this.nombre, {super.key, this.radio = 18});

  static const _colores = [
    Color(0xFFB3263A),
    Color(0xFF8A6512),
    Color(0xFF2F6F73),
    Color(0xFF5B4B8A),
    Color(0xFF3F7A4D),
  ];

  @override
  Widget build(BuildContext context) {
    final limpio = nombre.trim();
    final inicial =
        limpio.isEmpty ? '?' : String.fromCharCode(limpio.runes.first).toUpperCase();
    final i = nombre.codeUnits.fold<int>(0, (a, b) => a + b) % _colores.length;
    return CircleAvatar(
      radius: radio,
      backgroundColor: _colores[i],
      child: Text(
        inicial,
        style: TextStyle(
          color: Colors.white,
          fontWeight: FontWeight.w700,
          fontSize: radio * 0.9,
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Línea de puntos (perforación de las entradas y del carnet)
// ---------------------------------------------------------------------------

class Perforacion extends CustomPainter {
  final Color color;
  final bool vertical;

  const Perforacion(this.color, {this.vertical = false});

  @override
  void paint(Canvas canvas, Size size) {
    final pincel = Paint()
      ..color = color
      ..strokeWidth = 1.4
      ..strokeCap = StrokeCap.round;
    const raya = 5.0;
    const hueco = 5.0;
    final largo = vertical ? size.height : size.width;
    for (var d = 0.0; d < largo; d += raya + hueco) {
      final fin = d + raya > largo ? largo : d + raya;
      canvas.drawLine(
        vertical ? Offset(0, d) : Offset(d, 0),
        vertical ? Offset(0, fin) : Offset(fin, 0),
        pincel,
      );
    }
  }

  @override
  bool shouldRepaint(Perforacion old) =>
      old.color != color || old.vertical != vertical;
}

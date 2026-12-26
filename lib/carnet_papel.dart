import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import 'componentes.dart';
import 'tema.dart';
import 'firma_vista.dart';

// ===========================================================================
// Carnet de socio estilo cine-club vintage + cartilla de sellos
//
//  · Arriba: carnet apaisado (foto, nº de socio, nombre, fecha, firma).
//  · Centro: fila de puntos (pulsable) cuando [saldo] != null.
//  · Abajo: cartilla de 2 filas x 10 casillas. Cada película vista = un sello.
//    Cada 5 casillas hay una casilla especial (★). Al llenarse las 20 aparece
//    una cartilla nueva; con las flechas se vuelve a las anteriores.
// ===========================================================================

/// Premio de cada casilla especial (posición dentro de la cartilla).
/// Los puntos deben coincidir con conceder_hito() en 08_hitos.sql.
const Map<int, String> premiosHito = {
  5: 'Premio: +10 puntos.',
  10: 'Premio: +20 puntos.',
  15: 'Premio: 1 propuesta extra guardada, para añadir una película más al ciclo que quieras.',
  20: 'Premio: cartilla completa, subes de rango con marco e insignia nuevos.',
};

/// Colores del estilo vintage (ajústalos aquí para cambiar el look).
class _V {
  static const crema = Color(0xFFF1E6CB);
  static const verde = Color(0xFF3A9A8B);
  static const amarillo = Color(0xFFF0CB6A);
  static const azulTinta = Color(0xFF23439B);
  static const fotoMarco = Color(0xFFFBF7EC);
}

class CarnetPapel extends StatelessWidget {
  final String clubNombre;
  final String nombre;
  final int numero;
  final DateTime? desde;
  final String rol;
  final String? avatarUrl;
  final String? lema;
  final String firmaFuente;

  /// 'nombre' (nombre en letra de firma) o 'mano' (dibujada).
  final String firmaModo;
  final FirmaDatos? firmaDatos;

  /// Si se pasa, tocar la firma abre la ventana para cambiarla (solo en el carnet propio).
  final VoidCallback? alTocarFirma;

  /// Null = no se muestran los puntos (p. ej. al ver el perfil de otro socio).
  final int? saldo;

  /// Cada elemento: {'tmdb_id': int, 'peliculas': {'titulo': String, 'anio': int?}}
  /// Orden: de la más reciente a la más antigua (como devuelve el servicio).
  final List<Map<String, dynamic>> sellos;

  /// Qué se desbloquea en cada casilla especial. Clave = posición dentro de la
  /// cartilla (5, 10, 15 o 20); valor = texto del premio. Vacío = solo la marca.
  final Map<int, String> premios;

  final bool esMio;
  final VoidCallback? alTocarFoto;

  /// Si se pasa, la fila de puntos es pulsable (abre la ventana de puntos).
  final VoidCallback? alTocarPuntos;

  const CarnetPapel({
    super.key,
    required this.clubNombre,
    required this.nombre,
    required this.numero,
    required this.desde,
    required this.rol,
    required this.sellos,
    this.avatarUrl,
    this.lema,
    this.saldo,
    this.premios = premiosHito,
    this.esMio = true,
    this.alTocarFoto,
    this.alTocarPuntos,
    this.firmaModo = 'nombre',
    this.firmaDatos,
    this.alTocarFirma,
    this.firmaFuente = 'mueller',
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _CarnetVintage(
          clubNombre: clubNombre,
          nombre: nombre,
          numero: numero,
          desde: desde,
          rol: rol,
          avatarUrl: avatarUrl,
          lema: lema,
          esMio: esMio,
          alTocarFoto: alTocarFoto,
          nivel: sellos.length ~/ 20, // cartillas completadas
          firmaModo: firmaModo,
          firmaDatos: firmaDatos,
          alTocarFirma: alTocarFirma,
          firmaFuente: firmaFuente,
        ),
        const SizedBox(height: 14),
        _ReversoCarnet(
          saldo: saldo,
          alTocarPuntos: alTocarPuntos,
          child: _CartillaSellos(
            sellos: sellos,
            premios: premios,
            esMio: esMio,
          ),
        ),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// Carnet apaisado
// ---------------------------------------------------------------------------

class _CarnetVintage extends StatelessWidget {
  final String clubNombre;
  final String nombre;
  final int numero;
  final DateTime? desde;
  final String rol;
  final String? avatarUrl;
  final String? lema;
  final bool esMio;
  final VoidCallback? alTocarFoto;
  final String firmaModo;
  final FirmaDatos? firmaDatos;
  final VoidCallback? alTocarFirma;
  final String firmaFuente;

  /// Cartillas completadas = nivel de rango (marco de la foto e insignia).
  final int nivel;

  const _CarnetVintage({
    required this.clubNombre,
    required this.nombre,
    required this.numero,
    required this.desde,
    required this.rol,
    required this.avatarUrl,
    required this.lema,
    required this.esMio,
    required this.alTocarFoto,
    required this.nivel,
    required this.firmaModo,
    required this.firmaDatos,
    required this.alTocarFirma,
    required this.firmaFuente,
  });

  // Se diseña en un lienzo fijo y se escala al ancho disponible.
  static const _w = 600.0;
  static const _h = 348.0;

  /// Proporción ancho/alto de la foto (0.8 = vertical; pon 1.0 para cuadrada).
  static const _ratioFoto = 0.8;

  TextStyle _maq(double size, {Color? color, FontWeight? peso}) => Tema.maquina(
    size: size,
    color: color ?? Paleta.tinta,
  ).copyWith(fontWeight: peso);

  @override
  Widget build(BuildContext context) {
    final sinEscala = MediaQuery.of(context)
        .copyWith(textScaler: TextScaler.noScaling);
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(8),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.5),
            blurRadius: 12,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(8),
        child: AspectRatio(
          aspectRatio: _w / _h,
          child: MediaQuery(
            data: sinEscala,
            child: FittedBox(
              fit: BoxFit.contain,
              child: SizedBox(width: _w, height: _h, child: _lienzo(context)),
            ),
          ),
        ),
      ),
    );
  }

  Widget _lienzo(BuildContext context) {
    final tinta = Paleta.tinta;
    final num3 = numero.toString().padLeft(3, '0');
    final textoBorde = _maq(11, color: tinta.withValues(alpha: 0.65));
    final etiquetaRol = rol == 'admin' ? 'ADMIN' : 'SOCIO';
    final fecha = desde == null ? '' : fechaLarga(desde!);

    Widget borde(String t) => FittedBox(
      fit: BoxFit.scaleDown,
      child: Text(t, style: textoBorde),
    );

    return Stack(
      children: [
        const Positioned.fill(child: ColoredBox(color: _V.crema)),

        // --- Textos del borde (como en los carnets de la época) ---
        Positioned(
          left: 24,
          right: 24,
          top: 0,
          height: 24,
          child: Center(
            child: borde('de la federación de cine-clubs entre amigos'),
          ),
        ),
        Positioned(
          left: 24,
          right: 24,
          bottom: 0,
          height: 24,
          child: RotatedBox(
            quarterTurns: 2,
            child: Center(
              child: borde('de la federación de cine-clubs entre amigos'),
            ),
          ),
        ),
        Positioned(
          left: 0,
          top: 24,
          bottom: 24,
          width: 24,
          child: RotatedBox(
            quarterTurns: 3,
            child: Center(child: borde('cine-club "$clubNombre", miembro')),
          ),
        ),
        Positioned(
          right: 0,
          top: 24,
          bottom: 24,
          width: 24,
          child: RotatedBox(
            quarterTurns: 1,
            child: Center(child: borde('cine-club "$clubNombre", miembro')),
          ),
        ),

        // --- Zona verde (título y pie) ---
        const Positioned(
          left: 196,
          right: 24,
          top: 24,
          bottom: 24,
          child: ColoredBox(color: _V.verde),
        ),
        Positioned(
          left: 204,
          right: 32,
          top: 26,
          height: 54,
          child: Center(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                'Cine-Club "$clubNombre"',
                style: Tema.titulo(
                  size: 34,
                  color: Colors.white,
                  peso: FontWeight.w800,
                ).copyWith(fontStyle: FontStyle.italic),
              ),
            ),
          ),
        ),
        Positioned(
          left: 204,
          right: 32,
          top: 276,
          height: 46,
          child: Center(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                'CARNET CINECLUBISTA',
                style: Tema.titulo(
                  size: 24,
                  color: tinta,
                  peso: FontWeight.w800,
                ).copyWith(letterSpacing: 1.2),
              ),
            ),
          ),
        ),

        // --- Panel amarillo con los datos ---
        Positioned(
          left: 204,
          top: 82,
          width: 326,
          height: 188,
          child: Container(
            decoration: BoxDecoration(
              color: _V.amarillo,
              border: Border(
                top: BorderSide(color: tinta, width: 1.5),
                bottom: BorderSide(color: tinta, width: 1.5),
              ),
            ),
            child: CustomPaint(
              painter: _Patron(
                texto: '«${clubNombre.toUpperCase()}»',
                color: tinta.withValues(alpha: 0.09),
              ),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(14, 8, 14, 6),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _renglon(Text(nombre, maxLines: 1, style: _maq(24)), tinta),
                    _renglon(
                      Text(
                        (lema ?? '').isEmpty ? '' : '“$lema”',
                        maxLines: 1,
                        style: _maq(17).copyWith(fontStyle: FontStyle.italic),
                      ),
                      tinta,
                    ),
                    _renglon(
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.baseline,
                        textBaseline: TextBaseline.alphabetic,
                        children: [
                          Text('Alta: ', style: _maq(20)),
                          Text(fecha, style: _maq(20)),
                        ],
                      ),
                      tinta,
                    ),
                    Expanded(
                      child: _FirmaPanel(
                        nombre: nombre,
                        modo: firmaModo,
                        datos: firmaDatos,
                        tinta: tinta,
                        alTocar: alTocarFirma,
                        fuente: firmaFuente,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),

        // --- Pastilla vertical (como la de la ciudad) ---
        Positioned(
          left: 538,
          top: 96,
          width: 30,
          height: 164,
          child: Container(
            decoration: BoxDecoration(
              color: _V.crema,
              borderRadius: BorderRadius.circular(15),
              border: Border.all(
                color: tinta.withValues(alpha: 0.6),
                width: 1.4,
              ),
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                for (final c in etiquetaRol.split(''))
                  Text(
                    c,
                    style: Tema.titulo(
                      size: 17,
                      color: tinta,
                      peso: FontWeight.w900,
                    ),
                  ),
              ],
            ),
          ),
        ),

        // --- SOCIO NUM. ---
        Positioned(
          left: 24,
          top: 24,
          width: 164,
          height: 76,
          child: Container(
            decoration: BoxDecoration(
              color: _V.amarillo,
              border: Border.all(color: tinta, width: 1.2),
            ),
            child: Column(
              children: [
                SizedBox(
                  height: 30,
                  child: Center(
                    child: Text(
                      'SOCIO NUM.',
                      style: Tema.titulo(
                        size: 17,
                        color: tinta,
                        peso: FontWeight.w800,
                      ),
                    ),
                  ),
                ),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(6, 0, 6, 6),
                    child: CustomPaint(
                      painter: _Ondas(tinta.withValues(alpha: 0.5)),
                      child: Center(
                        child: Transform.rotate(
                          angle: -0.03,
                          child: Text(
                            num3,
                            style: _maq(
                              28,
                              color: Paleta.sello,
                              peso: FontWeight.w700,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),

        // --- Foto, algo torcida, pegada sobre el carnet ---
        Positioned(
          left: 32,
          top: 110,
          width: 152,
          height: 152 / _ratioFoto,
          child: Transform.rotate(angle: -0.03, child: _foto()),
        ),

        // --- Medalla de rango (desde la primera cartilla completada) ---
        if (nivel >= 1)
          Positioned(
            left: 140,
            top: 262,
            width: 58,
            height: 76,
            child: GestureDetector(
              onTap: () => _verRango(context),
              child: _medalla(),
            ),
          ),
      ],
    );
  }

  Widget _medalla() {
    final r = _Rango.de(nivel);
    return Stack(
      clipBehavior: Clip.none,
      children: [
        // Dos cintas que cuelgan por debajo
        for (final x in [14.0, 32.0])
          Positioned(
            left: x,
            top: 44,
            width: 13,
            height: 30,
            child: ClipPath(
              clipper: const _Cinta(),
              child: Container(color: r.cinta),
            ),
          ),
        // Aro + disco
        Positioned(
          left: 0,
          top: 0,
          width: 58,
          height: 58,
          child: Container(
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: r.aro,
              border: Border.all(color: _V.crema, width: 2.5),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.4),
                  blurRadius: 4,
                  offset: const Offset(1, 2),
                ),
              ],
            ),
            alignment: Alignment.center,
            child: Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(shape: BoxShape.circle, color: r.color),
              child: Icon(r.icono, size: 26, color: Colors.white),
            ),
          ),
        ),
      ],
    );
  }

  void _verRango(BuildContext context) {
    final r = _Rango.de(nivel);
    final sig = _Rango.de(nivel + 1);
    final cartillas = nivel == 1 ? '1 cartilla' : '$nivel cartillas';
    final sujeto = esMio ? 'Has' : 'Ha';
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Rango: ${r.nombre}'),
        content: Text(
          '$sujeto completado $cartillas de sellos (${nivel * 20} películas).'
          '${sig.nombre == r.nombre ? '' : '\n\nCompletando otra cartilla se sube a ${sig.nombre}.'}',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Vale'),
          ),
        ],
      ),
    );
  }

  /// Una línea de formulario: contenido sobre línea de puntos.
  Widget _renglon(Widget contenido, Color tinta) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 3),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            height: 32,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.bottomLeft,
              child: contenido,
            ),
          ),
          SizedBox(
            height: 1,
            child: CustomPaint(
              painter: _Punteada(tinta.withValues(alpha: 0.7)),
            ),
          ),
        ],
      ),
    );
  }

  Widget _foto() {
    final tiene = avatarUrl != null && avatarUrl!.isNotEmpty;
    return GestureDetector(
      onTap: alTocarFoto,
      child: Container(
        // Desde el nivel 1: tira de película del color del rango, con perforaciones
        padding: nivel >= 1
            ? const EdgeInsets.fromLTRB(13, 6, 13, 6)
            : const EdgeInsets.all(5),
        decoration: BoxDecoration(
          color: nivel >= 1 ? _Rango.de(nivel).color : _V.fotoMarco,
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.35),
              blurRadius: 5,
              offset: const Offset(1, 2),
            ),
          ],
        ),
        child: CustomPaint(
          foregroundPainter: nivel >= 1 ? _Perforaciones(_V.crema, 13) : null,
          child: Stack(
            fit: StackFit.expand,
            children: [
              if (tiene)
                ColorFiltered(
                  // Un punto de sepia para que parezca foto de carnet antigua
                  colorFilter: ColorFilter.mode(
                    const Color(0xFF7A6A4F).withValues(alpha: 0.18),
                    BlendMode.srcATop,
                  ),
                  child: Image.network(
                    avatarUrl!,
                    fit: BoxFit.cover,
                    errorBuilder: (_, _, _) => _sinFoto(),
                  ),
                )
              else
                _sinFoto(),
              if (esMio && alTocarFoto != null)
                Align(
                  alignment: Alignment.bottomLeft,
                  child: Container(
                    margin: const EdgeInsets.all(4),
                    padding: const EdgeInsets.all(6),
                    decoration: const BoxDecoration(
                      color: Colors.black54,
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      Icons.photo_camera,
                      size: 18,
                      color: Colors.white,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _sinFoto() => Container(
    color: const Color(0xFFE3D9BF),
    alignment: Alignment.center,
    child: Icon(
      Icons.person,
      size: 70,
      color: Paleta.tinta.withValues(alpha: 0.35),
    ),
  );
}

// ---------------------------------------------------------------------------
// Reverso del carnet: puntos + cartilla de sellos en un solo bloque
// ---------------------------------------------------------------------------

class _ReversoCarnet extends StatelessWidget {
  final int? saldo;
  final VoidCallback? alTocarPuntos;
  final Widget child;

  const _ReversoCarnet({
    required this.saldo,
    required this.alTocarPuntos,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    final tinta = Paleta.tinta;
    return Container(
      padding: const EdgeInsets.all(6),
      decoration: BoxDecoration(
        color: _V.crema,
        borderRadius: BorderRadius.circular(8),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.5),
            blurRadius: 12,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      child: Container(
        // Marco fino interior, como el doble borde de los carnets antiguos
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(4),
          border: Border.all(color: tinta.withValues(alpha: 0.35)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (saldo != null) ...[
              _FilaPuntos(saldo: saldo!, alTocar: alTocarPuntos),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 14),
                child: SizedBox(
                  height: 1,
                  child: CustomPaint(
                    painter: _Punteada(tinta.withValues(alpha: 0.55)),
                  ),
                ),
              ),
            ],
            child,
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Fila de puntos (pulsable)
// ---------------------------------------------------------------------------

class _FilaPuntos extends StatelessWidget {
  final int saldo;
  final VoidCallback? alTocar;

  const _FilaPuntos({required this.saldo, required this.alTocar});

    @override
  Widget build(BuildContext context) {
    final tinta = Paleta.tinta;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: alTocar,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Text('$saldo', style: Tema.maquina(size: 34, color: Paleta.sello)),
            const SizedBox(width: 8),
            Text('puntos', style: Tema.maquina(size: 15, color: tinta)),
            const Spacer(),
            if (alTocar != null) ...[
              Flexible(
                child: Text(
                  'Recompensas e historial',
                  textAlign: TextAlign.right,
                  style: Tema.maquina(size: 12, color: tinta),
                ),
              ),
              Icon(Icons.chevron_right, color: tinta.withValues(alpha: 0.7)),
            ],
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Cartilla de sellos: 2 filas x 10 casillas, hito cada 5, varias cartillas
// ---------------------------------------------------------------------------

class _CartillaSellos extends StatefulWidget {
  final List<Map<String, dynamic>> sellos;
  final Map<int, String> premios;
  final bool esMio;

  const _CartillaSellos({
    required this.sellos,
    required this.premios,
    required this.esMio,
  });

  @override
  State<_CartillaSellos> createState() => _CartillaSellosState();
}

class _CartillaSellosState extends State<_CartillaSellos> {
  static const _porCartilla = 20;
  static const _porFila = 10;

  late int _pagina;

  int _paginasDe(int n) => n ~/ _porCartilla + 1;
  int get _paginas => _paginasDe(widget.sellos.length);

  @override
  void initState() {
    super.initState();
    _pagina = _paginas - 1; // la cartilla en curso
  }

  @override
  void didUpdateWidget(covariant _CartillaSellos old) {
    super.didUpdateWidget(old);
    if (_paginasDe(old.sellos.length) != _paginas) {
      _pagina = _paginas - 1; // se ha empezado una cartilla nueva
    } else if (_pagina >= _paginas) {
      _pagina = _paginas - 1;
    }
  }

  void _tocar(int pos, Map<String, dynamic>? sello) {
    final hito = pos % 5 == 0;
    final premio = widget.premios[pos];
    String titulo;
    String cuerpo;
    if (sello != null) {
      final p = (sello['peliculas'] ?? {}) as Map<String, dynamic>;
      titulo = '${p['titulo'] ?? 'Película'}';
      final anio = (p['anio'] as num?)?.toInt();
      cuerpo = anio == null ? '' : '$anio';
      if (hito) {
        cuerpo +=
            '${cuerpo.isEmpty ? '' : '\n\n'}'
            'Casilla especial: $pos películas conseguidas.'
            '${premio == null ? '' : '\n$premio'}';
      }
    } else if (hito) {
      titulo = 'Casilla especial';
      cuerpo =
          'Se estampa al llegar a $pos películas en esta cartilla.'
          '${premio == null ? '' : '\n$premio'}';
    } else {
      return;
    }
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(titulo),
        content: cuerpo.isEmpty ? null : Text(cuerpo),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Vale'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final tinta = Paleta.tinta;
    final cron = widget.sellos.reversed
        .toList(); // de la más antigua a la más reciente
    final n = cron.length;
    final inicio = _pagina * _porCartilla;
    final llenos = (n - inicio).clamp(0, _porCartilla);
    final completa = llenos == _porCartilla;

      return Padding(
      padding: const EdgeInsets.fromLTRB(8, 8, 8, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              IconButton(
                tooltip: 'Cartilla anterior',
                visualDensity: VisualDensity.compact,
                color: tinta,
                disabledColor: tinta.withValues(alpha: 0.2),
                icon: const Icon(Icons.chevron_left),
                onPressed: _pagina > 0 ? () => setState(() => _pagina--) : null,
              ),
              Expanded(
                child: Column(
                  children: [
                    Text(
                      'CARTILLA DE SELLOS',
                      style: Tema.titulo(
                        size: 14,
                        color: tinta,
                        peso: FontWeight.w800,
                      ).copyWith(letterSpacing: 1.2),
                    ),
                    Text(
                      'Nº ${_pagina + 1}${completa ? ' · completa' : ''}',
                      style: Tema.maquina(size: 12, color: tinta),
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'Cartilla siguiente',
                visualDensity: VisualDensity.compact,
                color: tinta,
                disabledColor: tinta.withValues(alpha: 0.2),
                icon: const Icon(Icons.chevron_right),
                onPressed: _pagina < _paginas - 1
                    ? () => setState(() => _pagina++)
                    : null,
              ),
            ],
          ),
          const SizedBox(height: 6),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 220),
              child: Column(
                key: ValueKey(_pagina),
                children: [
                  for (var fila = 0; fila < 2; fila++)
                    Padding(
                      padding: EdgeInsets.only(bottom: fila == 0 ? 8 : 0),
                      child: _fila(cron, inicio, fila, llenos),
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 10),
          Text(
            widget.esMio
                ? '$llenos de $_porCartilla películas · cada 5, una casilla especial ★'
                : '$llenos de $_porCartilla películas · cada 5, una casilla especial ★',
            textAlign: TextAlign.center,
            style: Tema.maquina(size: 11, color: tinta.withValues(alpha: 0.8)),
          ),
          if (n == 0)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                widget.esMio
                    ? 'Marca una película como vista y se estampará aquí.'
                    : 'Todavía no tiene sellos.',
                textAlign: TextAlign.center,
                style: Tema.maquina(
                  size: 11,
                  color: tinta.withValues(alpha: 0.8),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _fila(
    List<Map<String, dynamic>> cron,
    int inicio,
    int fila,
    int llenos,
  ) {
    return LayoutBuilder(
      builder: (context, c) {
        const chico = 3.0;
        const grande = 12.0;
        final lado = (c.maxWidth - 8 * chico - grande) / _porFila;
        final hijos = <Widget>[];
        for (var k = 0; k < _porFila; k++) {
          final pos = fila * _porFila + k + 1; // 1..20
          final lleno = pos <= llenos;
          final sello = lleno ? cron[inicio + pos - 1] : null;
          hijos.add(
            _Casilla(
              lado: lado,
              pos: pos,
              sello: sello,
              hito: pos % 5 == 0,
              alTocar: () => _tocar(pos, sello),
            ),
          );
          if (k == 4) {
            hijos.add(const SizedBox(width: grande));
          } else if (k < _porFila - 1) {
            hijos.add(const SizedBox(width: chico));
          }
        }
        return Row(children: hijos);
      },
    );
  }
}

class _Casilla extends StatelessWidget {
  final double lado;
  final int pos;
  final Map<String, dynamic>? sello;
  final bool hito;
  final VoidCallback alTocar;

  const _Casilla({
    required this.lado,
    required this.pos,
    required this.sello,
    required this.hito,
    required this.alTocar,
  });

  @override
  Widget build(BuildContext context) {
    final tinta = Paleta.tinta;
    final lleno = sello != null;
    final semilla = lleno ? (sello!['tmdb_id'] as num).toInt() : pos;
    final angulo = ((semilla % 7) - 3) * 0.09;

    Widget interior;
    if (lleno) {
      interior = Transform.rotate(
        angle: angulo,
        child: Container(
          margin: EdgeInsets.all(lado * 0.1),
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(
              color: Paleta.sello.withValues(alpha: 0.85),
              width: 1.6,
            ),
          ),
          child: Icon(
            hito ? Icons.star : Icons.movie,
            size: lado * 0.5,
            color: Paleta.sello.withValues(alpha: 0.9),
          ),
        ),
      );
    } else if (hito) {
      interior = Icon(
        Icons.star_border,
        size: lado * 0.6,
        color: tinta.withValues(alpha: 0.55),
      );
    } else {
      interior = Text(
        '$pos',
        style: Tema.maquina(
          size: lado * 0.34,
          color: tinta.withValues(alpha: 0.3),
        ),
      );
    }

    return GestureDetector(
      onTap: alTocar,
      child: Container(
        width: lado,
        height: lado,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: hito
              ? _V.amarillo.withValues(alpha: lleno ? 0.9 : 0.35)
              : Colors.transparent,
          borderRadius: BorderRadius.circular(2),
          border: Border.all(
            color: tinta.withValues(alpha: hito ? 0.7 : 0.35),
            width: hito ? 1.5 : 1,
          ),
        ),
        child: interior,
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Pintores
// ---------------------------------------------------------------------------

/// Rangos de cinéfilo: se sube de rango al completar cada cartilla (20 películas).
class _Rango {
  final String nombre;
  final IconData icono;
  final Color color; // cuerpo de la medalla y tira de película
  final Color aro; // aro exterior de la medalla
  final Color cinta; // cintas que cuelgan de la medalla
  const _Rango(this.nombre, this.icono, this.color, this.aro, this.cinta);

  static const _lista = [
    _Rango(
      'Espectador',
      Icons.confirmation_number,
      Color(0xFF8C8272),
      Color(0xFF8C8272),
      Color(0xFF6B6354),
    ),
    _Rango(
      'Cinéfilo',
      Icons.local_movies,
      Color(0xFFB0763B),
      Color(0xFF7A4E22),
      Color(0xFF7A4E22),
    ), // bronce
    _Rango(
      'Crítico',
      Icons.rate_review,
      Color(0xFFA9B1B8),
      Color(0xFF6F777E),
      Color(0xFF6F777E),
    ), // plata
    _Rango(
      'Director',
      Icons.videocam,
      Color(0xFFD4A62A),
      Color(0xFF9A7414),
      Color(0xFF9A7414),
    ), // oro
    _Rango(
      'Productor',
      Icons.emoji_events,
      Color(0xFF1F3A5F),
      Color(0xFFD4A62A),
      Color(0xFF14253D),
    ), // azul medianoche
    _Rango(
      'Leyenda',
      Icons.auto_awesome,
      Color(0xFFB3342B),
      Color(0xFFD4A62A),
      Color(0xFF7E1F19),
    ), // rojo teatro
  ];

  static _Rango de(int nivel) => _lista[math.min(nivel, _lista.length - 1)];
}

/// Agujeros de perforación de una tira de película a izquierda y derecha.
class _Perforaciones extends CustomPainter {
  final Color agujero;
  final double franja;
  const _Perforaciones(this.agujero, this.franja);

  @override
  void paint(Canvas canvas, Size size) {
    final pin = Paint()..color = agujero;
    const w = 6.0, h = 8.0, paso = 14.0;
    final n = ((size.height - 8) / paso).floor();
    final ini = (size.height - (n - 1) * paso - h) / 2;
    for (var i = 0; i < n; i++) {
      final y = ini + i * paso;
      for (final x in [
        (franja - w) / 2,
        size.width - franja + (franja - w) / 2,
      ]) {
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(x, y, w, h),
            const Radius.circular(1.5),
          ),
          pin,
        );
      }
    }
  }

  @override
  bool shouldRepaint(_Perforaciones o) =>
      o.agujero != agujero || o.franja != franja;
}

/// Cinta que cuelga de la medalla (triángulo con muesca).
class _Cinta extends CustomClipper<Path> {
  const _Cinta();
  @override
  Path getClip(Size s) => Path()
    ..moveTo(0, 0)
    ..lineTo(s.width, 0)
    ..lineTo(s.width, s.height)
    ..lineTo(s.width / 2, s.height * 0.78)
    ..lineTo(0, s.height)
    ..close();
  @override
  bool shouldReclip(_Cinta o) => false;
}

/// Texto repetido muy suave como fondo del panel (estampado de papel de seguridad).
class _Patron extends CustomPainter {
  final String texto;
  final Color color;

  _Patron({required this.texto, required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final tp = TextPainter(
      text: TextSpan(
        text: texto,
        style: TextStyle(
          fontSize: 9,
          color: color,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.4,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    var fila = 0;
    for (var y = 2.0; y < size.height; y += 12, fila++) {
      var x = fila.isOdd ? -tp.width / 2 : 0.0;
      while (x < size.width) {
        tp.paint(canvas, Offset(x, y));
        x += tp.width + 6;
      }
    }
  }

  @override
  bool shouldRepaint(_Patron old) => old.texto != texto || old.color != color;
}

/// Ondas finas detrás del número de socio.
class _Ondas extends CustomPainter {
  final Color color;
  _Ondas(this.color);

  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    for (var y = 3.0; y < size.height; y += 5) {
      final path = Path()..moveTo(0, y);
      for (var x = 0.0; x <= size.width; x += 2) {
        path.lineTo(x, y + math.sin(x / 6 + y) * 1.6);
      }
      canvas.drawPath(path, p);
    }
  }

  @override
  bool shouldRepaint(_Ondas old) => old.color != color;
}

/// Línea de puntos de formulario.
class _Punteada extends CustomPainter {
  final Color color;
  _Punteada(this.color);

  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = color
      ..strokeWidth = 1;
    for (var x = 0.0; x < size.width; x += 4) {
      canvas.drawLine(Offset(x, 0.5), Offset(x + 1.6, 0.5), p);
    }
  }

  @override
  bool shouldRepaint(_Punteada old) => old.color != color;
}

class _FirmaPanel extends StatelessWidget {
  final String nombre;
  final String modo;
  final FirmaDatos? datos;
  final Color tinta;
  final VoidCallback? alTocar;
  final String fuente;

  const _FirmaPanel({
    required this.nombre,
    required this.modo,
    required this.datos,
    required this.tinta,
    required this.alTocar,
    required this.fuente,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: alTocar,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned(
            left: 0,
            right: 0,
            bottom: 16,
            height: 1,
            child: CustomPaint(
              painter: _Punteada(tinta.withValues(alpha: 0.7)),
            ),
          ),
          Positioned(
            left: 6,
            right: 6,
            top: 0,
            bottom: 17,
            child: FirmaVista(
              nombre: nombre,
              modo: modo,
              datos: datos,
              fuente: fuente,
              color: _V.azulTinta,
            ),
          ),
          if (alTocar != null)
            Positioned(
              right: 0,
              top: 0,
              child: Container(
                padding: const EdgeInsets.all(4),
                decoration: const BoxDecoration(
                  color: Colors.black54,
                  shape: BoxShape.circle,
                ),
                child: const Icon(Icons.edit, size: 12, color: Colors.white),
              ),
            ),
          Align(
            alignment: Alignment.bottomCenter,
            child: Text(
              'FIRMA DEL SOCIO',
              style: Tema.titulo(
                size: 11,
                color: tinta,
                peso: FontWeight.w700,
              ).copyWith(letterSpacing: 0.8),
            ),
          ),
        ],
      ),
    );
  }
}

import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';

/// Colores de Cineclub.
///
/// Oscuro: telón de terciopelo, casi negro con fondo rojizo, rojo butaca y latón.
/// Claro: vestíbulo del cine, piedra clara y los mismos acentos más profundos.
/// Papel: el carnet y sus sellos, igual en los dos temas (en el oscuro brilla
/// como un objeto sobre el terciopelo).
class Paleta {
  Paleta._();

  // Oscuro
  static const fondoOscuro = Color(0xFF160E11);
  static const sup1Oscuro = Color(0xFF1F1519);
  static const sup2Oscuro = Color(0xFF291C21);
  static const sup3Oscuro = Color(0xFF34242A);
  static const textoOscuro = Color(0xFFF3EAE2);
  static const apagadoOscuro = Color(0xFFB9A9A6);
  static const lineaOscuro = Color(0xFF3F2E34);
  static const butacaOscuro = Color(0xFFC93049);
  static const latonOscuro = Color(0xFFDDB65F);

  // Claro
  static const fondoClaro = Color(0xFFF2F0ED);
  static const sup1Claro = Color(0xFFFAF9F7);
  static const sup2Claro = Color(0xFFFFFFFF);
  static const sup3Claro = Color(0xFFE6E2DD);
  static const textoClaro = Color(0xFF211619);
  static const apagadoClaro = Color(0xFF6E5F60);
  static const lineaClaro = Color(0xFFD9D3CC);
  static const butacaClaro = Color(0xFFA81F35);
  static const latonClaro = Color(0xFF8A6512);

  // Papel del carnet
  static const papel = Color(0xFFEAE2CF);
  static const papel2 = Color(0xFFE0D6BF);
  static const tinta = Color(0xFF2A2019);
  static const sello = Color(0xFFA3222E);
}

/// Atajos para leer colores del tema desde cualquier pantalla.
extension TemaX on BuildContext {
  bool get oscuro => Theme.of(this).brightness == Brightness.dark;
  Color get laton => oscuro ? Paleta.latonOscuro : Paleta.latonClaro;
  Color get apagado => Theme.of(this).colorScheme.onSurfaceVariant;
  Color get linea => Theme.of(this).colorScheme.outlineVariant;
}

class Tema {
  Tema._();

  static ThemeData claro() => _construir(Brightness.light);
  static ThemeData oscuro() => _construir(Brightness.dark);

  /// Letra de máquina de escribir: solo para el carnet, los sellos y las cifras.
  static TextStyle maquina({
    double size = 14,
    Color? color,
    double? height,
  }) =>
      GoogleFonts.specialElite(
        fontSize: size,
        color: color ?? Paleta.tinta,
        height: height,
      );

  /// Letra de títulos (carteles de cine): serif de alto contraste.
  static TextStyle titulo({
    double size = 24,
    Color? color,
    FontWeight peso = FontWeight.w600,
    double? height,
  }) =>
      GoogleFonts.bodoniModa(
        fontSize: size,
        fontWeight: peso,
        color: color,
        height: height ?? 1.15,
      );

  static ThemeData _construir(Brightness b) {
    final o = b == Brightness.dark;

    final fondo = o ? Paleta.fondoOscuro : Paleta.fondoClaro;
    final sup1 = o ? Paleta.sup1Oscuro : Paleta.sup1Claro;
    final sup2 = o ? Paleta.sup2Oscuro : Paleta.sup2Claro;
    final sup3 = o ? Paleta.sup3Oscuro : Paleta.sup3Claro;
    final texto = o ? Paleta.textoOscuro : Paleta.textoClaro;
    final apagado = o ? Paleta.apagadoOscuro : Paleta.apagadoClaro;
    final linea = o ? Paleta.lineaOscuro : Paleta.lineaClaro;
    final butaca = o ? Paleta.butacaOscuro : Paleta.butacaClaro;
    final laton = o ? Paleta.latonOscuro : Paleta.latonClaro;

    final esquema = ColorScheme(
      brightness: b,
      primary: butaca,
      onPrimary: Colors.white,
      primaryContainer: o ? const Color(0xFF4A1721) : const Color(0xFFF3D3D8),
      onPrimaryContainer:
          o ? const Color(0xFFFFD9DE) : const Color(0xFF3F0A14),
      secondary: laton,
      onSecondary: o ? Paleta.fondoOscuro : Colors.white,
      secondaryContainer:
          o ? const Color(0xFF4A3C17) : const Color(0xFFF0E1B8),
      onSecondaryContainer:
          o ? const Color(0xFFF3DFA9) : const Color(0xFF3A2A00),
      error: o ? const Color(0xFFFF8A94) : const Color(0xFFB3261E),
      onError: o ? const Color(0xFF2B0A0D) : Colors.white,
      surface: fondo,
      onSurface: texto,
      onSurfaceVariant: apagado,
      outline: o ? const Color(0xFF7A6167) : const Color(0xFF8F8381),
      outlineVariant: linea,
      surfaceContainerLowest: o ? const Color(0xFF110A0D) : Colors.white,
      surfaceContainerLow: sup1,
      surfaceContainer: sup2,
      surfaceContainerHigh: sup3,
      surfaceContainerHighest: sup3,
      inverseSurface: texto,
      onInverseSurface: fondo,
      scrim: Colors.black,
      shadow: Colors.black,
    );

    TextStyle cuerpo(double size, FontWeight w, {Color? color, double h = 1.4}) =>
        GoogleFonts.instrumentSans(
          fontSize: size,
          fontWeight: w,
          color: color ?? texto,
          height: h,
        );
    TextStyle cartel(double size) => GoogleFonts.bodoniModa(
          fontSize: size,
          fontWeight: FontWeight.w600,
          color: texto,
          height: 1.15,
        );

    final textos = TextTheme(
      displaySmall: cartel(36),
      headlineMedium: cartel(30),
      headlineSmall: cartel(25),
      titleLarge: cartel(21),
      titleMedium: cuerpo(16, FontWeight.w600),
      titleSmall: cuerpo(14, FontWeight.w600),
      bodyLarge: cuerpo(16, FontWeight.w400, h: 1.5),
      bodyMedium: cuerpo(14.5, FontWeight.w400, h: 1.5),
      bodySmall: cuerpo(12.5, FontWeight.w400, color: apagado),
      labelLarge: cuerpo(14.5, FontWeight.w600),
      labelMedium: cuerpo(12.5, FontWeight.w600, color: apagado),
      labelSmall: cuerpo(11.5, FontWeight.w600, color: apagado),
    );

    final forma8 = RoundedRectangleBorder(borderRadius: BorderRadius.circular(8));

    return ThemeData(
      useMaterial3: true,
      brightness: b,
      colorScheme: esquema,
      scaffoldBackgroundColor: fondo,
      canvasColor: fondo,
      textTheme: textos,
      primaryTextTheme: textos,
      dividerTheme: DividerThemeData(color: linea, thickness: 1, space: 1),
      appBarTheme: AppBarTheme(
        backgroundColor: fondo,
        foregroundColor: texto,
        elevation: 0,
        scrolledUnderElevation: 0,
        surfaceTintColor: Colors.transparent,
        centerTitle: false,
        titleTextStyle: cartel(24),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: sup1,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        height: 68,
        indicatorColor: butaca.withValues(alpha: o ? 0.35 : 0.14),
        labelTextStyle: WidgetStateProperty.resolveWith((estados) {
          final activo = estados.contains(WidgetState.selected);
          return cuerpo(
            12,
            activo ? FontWeight.w700 : FontWeight.w500,
            color: activo ? texto : apagado,
          );
        }),
        iconTheme: WidgetStateProperty.resolveWith((estados) {
          final activo = estados.contains(WidgetState.selected);
          return IconThemeData(color: activo ? texto : apagado, size: 24);
        }),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: butaca,
          foregroundColor: Colors.white,
          minimumSize: const Size(64, 48),
          shape: forma8,
          textStyle: cuerpo(15, FontWeight.w700),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: texto,
          minimumSize: const Size(64, 48),
          shape: forma8,
          side: BorderSide(color: o ? const Color(0xFF7A6167) : const Color(0xFF8F8381)),
          textStyle: cuerpo(15, FontWeight.w600),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: laton,
          minimumSize: const Size(48, 44),
          shape: forma8,
          textStyle: cuerpo(14.5, FontWeight.w700),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: sup2,
        hintStyle: cuerpo(15, FontWeight.w400, color: apagado),
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
          borderSide: BorderSide(color: linea),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
          borderSide: BorderSide(color: linea),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
          borderSide: BorderSide(color: laton, width: 1.6),
        ),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: Colors.transparent,
        selectedColor: esquema.primaryContainer,
        side: BorderSide(color: linea),
        labelStyle: cuerpo(13.5, FontWeight.w600),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
        showCheckmark: false,
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: o ? sup3 : texto,
        contentTextStyle: cuerpo(14, FontWeight.w500, color: o ? texto : fondo),
        shape: forma8,
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: sup2,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        titleTextStyle: cartel(22),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: sup2,
        surfaceTintColor: Colors.transparent,
        showDragHandle: true,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
        ),
      ),
      cardTheme: CardThemeData(
        color: sup2,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(10),
          side: BorderSide(color: linea),
        ),
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(
        color: laton,
        linearTrackColor: linea,
      ),
    );
  }
}

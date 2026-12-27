import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';

import 'tema.dart';

/// Acerca de: qué es la app, cómo funciona el club y de dónde salen los datos.
class AcercaPage extends StatelessWidget {
  final String clubNombre;

  const AcercaPage({super.key, required this.clubNombre});

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Acerca de')),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 620),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
            children: [
              // --- Portada ---
              Icon(Icons.theaters_outlined, size: 44, color: context.laton),
              const SizedBox(height: 10),
              Text(
                clubNombre,
                textAlign: TextAlign.center,
                style: t.headlineMedium,
              ),
              const SizedBox(height: 6),
              Text(
                'El cineclub de los amigos: proponer, votar, ver y comentar.',
                textAlign: TextAlign.center,
                style: t.bodyMedium?.copyWith(color: context.apagado),
              ),

              const _Titulo('Cómo funciona'),
              const _Bloque(
                children: [
                  _Fila(
                    Icons.add_circle_outline,
                    'Proponer',
                    'Cada socio propone una película por ciclo. Con puntos se '
                        'puede añadir alguna más.',
                  ),
                  _Fila(
                    Icons.how_to_vote_outlined,
                    'Votar',
                    'Cuando quedáis, alguien inicia la votación. Puedes '
                        'repartir tus votos o darlos a la misma película.',
                  ),
                  _Fila(
                    Icons.star_outline,
                    'Puntuar',
                    'Después de verla, ponle de 1 a 5 estrellas y, si quieres, '
                        'un comentario.',
                  ),
                ],
              ),

              const _Titulo('Tu carnet'),
              const _Bloque(
                children: [
                  _Fila(
                    Icons.confirmation_number_outlined,
                    'Sellos',
                    'Cada película vista estampa un sello en tu cartilla de 20 '
                        'casillas.',
                  ),
                  _Fila(
                    Icons.card_giftcard,
                    'Premios',
                    'A las 5 y 10 películas ganas puntos; a las 15, una '
                        'propuesta extra.',
                  ),
                  _Fila(
                    Icons.workspace_premium_outlined,
                    'Rangos',
                    'Al completar cada cartilla subes: Cinéfilo, Crítico, '
                        'Director, Productor y Leyenda.',
                  ),
                ],
              ),

              const _Titulo('Créditos'),
              _Bloque(
                children: [
                  _Fuente(
                    logo: SvgPicture.asset(
                      'assets/logos/tmdb.svg',
                      height: 22,
                      errorBuilder: (_, _, _) =>
                          Text('TMDB', style: t.titleLarge),
                    ),
                    texto: 'Títulos, carteles y sinopsis.',
                    aviso: 'This product uses the TMDB API but is not endorsed '
                        'or certified by TMDB.',
                  ),
                  const Divider(height: 28),
                  _Fuente(
                    logo: Image.asset(
                      'assets/logos/justwatch.png',
                      height: 22,
                      errorBuilder: (_, _, _) =>
                          Text('JustWatch', style: t.titleLarge),
                    ),
                    texto: 'Plataformas donde ver cada película en España.',
                  ),
                ],
              ),

              const SizedBox(height: 20),
              Text(
                'Hecha con Flutter y Supabase.',
                textAlign: TextAlign.center,
                style: t.bodySmall,
              ),
              const SizedBox(height: 4),
              TextButton(
                onPressed: () => showLicensePage(
                  context: context,
                  applicationName: clubNombre,
                ),
                child: const Text('Licencias de código abierto'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Titulo extends StatelessWidget {
  final String texto;
  const _Titulo(this.texto);

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 28, bottom: 10),
        child: Text(texto, style: Theme.of(context).textTheme.titleLarge),
      );
}

class _Bloque extends StatelessWidget {
  final List<Widget> children;
  const _Bloque({required this.children});

  @override
  Widget build(BuildContext context) => Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: children,
          ),
        ),
      );
}

class _Fila extends StatelessWidget {
  final IconData icono;
  final String titulo;
  final String texto;
  const _Fila(this.icono, this.titulo, this.texto);

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 7),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icono, size: 22, color: context.laton),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(titulo, style: t.titleSmall),
                const SizedBox(height: 2),
                Text(texto, style: t.bodySmall),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Logotipo de una fuente de datos, para qué se usa y su aviso legal.
class _Fuente extends StatelessWidget {
  final Widget logo;
  final String texto;
  final String? aviso;
  const _Fuente({required this.logo, required this.texto, this.aviso});

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        logo,
        const SizedBox(height: 8),
        Text(texto, style: t.bodyMedium),
        if (aviso != null) ...[
          const SizedBox(height: 4),
          Text(aviso!, style: t.bodySmall),
        ],
      ],
    );
  }
}

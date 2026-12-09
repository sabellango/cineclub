import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Pantalla de inicio de un club (de momento, solo muestra el nombre y el
/// código de invitación; después irán el ciclo actual, la lista común, etc.).
class ClubHomePage extends StatelessWidget {
  final Map<String, dynamic> club;

  const ClubHomePage({super.key, required this.club});

  @override
  Widget build(BuildContext context) {
    final codigo = club['codigo_invitacion'] as String;

    return Scaffold(
      appBar: AppBar(title: Text(club['nombre'] as String)),
      body: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Código de invitación',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                SelectableText(
                  codigo,
                  style: Theme.of(context).textTheme.headlineSmall,
                ),
                IconButton(
                  tooltip: 'Copiar',
                  icon: const Icon(Icons.copy),
                  onPressed: () async {
                    await Clipboard.setData(ClipboardData(text: codigo));
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('Código copiado')),
                      );
                    }
                  },
                ),
              ],
            ),
            const SizedBox(height: 4),
            const Text('Compártelo con tus amigos para que se unan al club.'),
            const SizedBox(height: 32),
            const Text(
              'Próximamente: ciclo actual, lista común de películas y votaciones.',
            ),
          ],
        ),
      ),
    );
  }
}

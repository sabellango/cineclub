import 'package:material_ui/material_ui.dart';

import 'cambio_propuesta.dart';
import 'ciclo_service.dart';
import 'club_service.dart';
import 'componentes.dart';
import 'tema.dart';

/// Botón "Proponer al club" para la ficha de la película.
/// Abre una hoja inferior donde se elige el ciclo y se puede añadir el motivo.
/// Al proponer, el socio se apunta solo al ciclo.
/// Si viene [cambio], en lugar de crear una propuesta nueva sustituye la
/// película de esa propuesta propia.
class BotonProponer extends StatelessWidget {
  const BotonProponer({
    super.key,
    required this.clubId,
    required this.tmdbId,
    required this.titulo,
    this.tituloOriginal,
    this.anio,
    this.posterPath,
    this.sinopsis,
    this.duracionMin,
    this.generos,
    this.alProponer,
    this.cambio,
  });

  final String clubId;
  final int tmdbId;
  final String titulo;
  final String? tituloOriginal;
  final int? anio;
  final String? posterPath;
  final String? sinopsis;
  final int? duracionMin;
  final List<String>? generos;

  /// Se llama cuando la propuesta se ha guardado (o cambiado).
  final VoidCallback? alProponer;

  /// Propuesta propia que se va a sustituir (null = proponer una nueva).
  final CambioPropuesta? cambio;

  Future<void> _abrir(BuildContext context) async {
    final mensajero = ScaffoldMessenger.of(context);
    final ok = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => _HojaProponer(boton: this),
    );
    if (ok == true) {
      mensajero.showSnackBar(
        SnackBar(
          content: Text(
            cambio == null ? 'Propuesta enviada al club' : 'Propuesta cambiada',
          ),
        ),
      );
      alProponer?.call();
    }
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      child: FilledButton.icon(
        onPressed: () => _abrir(context),
        icon: Icon(cambio == null ? Icons.playlist_add : Icons.swap_horiz),
        label: Text(
          cambio == null
              ? 'Proponer al club'
              : 'Cambiar «${cambio!.titulo}» por esta',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
      ),
    );
  }
}

class _HojaProponer extends StatefulWidget {
  final BotonProponer boton;

  const _HojaProponer({required this.boton});

  @override
  State<_HojaProponer> createState() => _HojaProponerState();
}

class _HojaProponerState extends State<_HojaProponer> {
  final _motivo = TextEditingController();
  bool _enviando = false;
  String? _error;

  /// Ciclos abiertos del club (null mientras cargan).
  List<Map<String, dynamic>>? _ciclos;
  String? _cicloSel;

  @override
  void initState() {
    super.initState();
    if (widget.boton.cambio == null) _cargarCiclos();
  }

  Future<void> _cargarCiclos() async {
    try {
      final c = await CicloService.ciclosAbiertos(widget.boton.clubId);
      if (!mounted) return;
      setState(() {
        _ciclos = c;
        // Por defecto, el primero en el que ya estoy apuntado (si lo hay).
        final mios = c.where(CicloService.participo).toList();
        _cicloSel = c.isEmpty
            ? null
            : (mios.isNotEmpty ? mios.first['id'] : c.first['id']) as String;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _ciclos = [];
        _error = CicloService.mensaje(e);
      });
    }
  }

  @override
  void dispose() {
    _motivo.dispose();
    super.dispose();
  }

  Future<void> _enviar() async {
    final b = widget.boton;
    final cambio = b.cambio;
    final ciclo = cambio?.cicloId ?? _cicloSel;
    if (ciclo == null) return;
    setState(() {
      _enviando = true;
      _error = null;
    });
    try {
      if (cambio != null) {
        await ClubService.cambiarPropuesta(
          clubPeliculaId: cambio.clubPeliculaId,
          tmdbId: b.tmdbId,
          titulo: b.titulo,
          tituloOriginal: b.tituloOriginal,
          anio: b.anio,
          posterPath: b.posterPath,
          sinopsis: b.sinopsis,
          duracionMin: b.duracionMin,
          generos: b.generos,
          motivo: _motivo.text,
        );
      } else {
        await ClubService.proponerPelicula(
          clubId: b.clubId,
          cicloId: ciclo,
          tmdbId: b.tmdbId,
          titulo: b.titulo,
          tituloOriginal: b.tituloOriginal,
          anio: b.anio,
          posterPath: b.posterPath,
          sinopsis: b.sinopsis,
          duracionMin: b.duracionMin,
          generos: b.generos,
          motivo: _motivo.text,
        );
      }
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _enviando = false;
        _error = '$e'.replaceFirst('Exception: ', '');
      });
    }
  }

  List<Widget> _selectorCiclo(TextTheme t) {
    final ciclos = _ciclos;
    if (ciclos == null) {
      return [
        const Padding(
          padding: EdgeInsets.symmetric(vertical: 12),
          child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
        ),
      ];
    }
    if (ciclos.isEmpty) {
      return [
        Text(
          'No hay ningún ciclo abierto. Crea uno en la pestaña Ciclos y '
          'propón aquí tu película.',
          style: t.bodyMedium?.copyWith(color: context.apagado),
        ),
        const SizedBox(height: 12),
      ];
    }
    if (ciclos.length == 1) {
      return [
        Row(
          children: [
            Icon(Icons.autorenew, size: 18, color: context.laton),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                'Para ${CicloService.titulo(ciclos.first)}',
                style: t.titleSmall,
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
      ];
    }
    return [
      Text('¿En qué ciclo la propones?', style: t.titleSmall),
      const SizedBox(height: 4),
      for (final c in ciclos)
        ListTile(
          contentPadding: EdgeInsets.zero,
          dense: true,
          leading: Icon(
            _cicloSel == c['id']
                ? Icons.radio_button_checked
                : Icons.radio_button_unchecked,
            color: _cicloSel == c['id'] ? context.laton : context.apagado,
          ),
          title: Text(CicloService.titulo(c)),
          subtitle: Text(
            CicloService.participo(c)
                ? '${CicloService.participantes(c).length} apuntados · estás dentro'
                : '${CicloService.participantes(c).length} apuntados · te apuntarás al proponer',
          ),
          onTap: () => setState(() => _cicloSel = c['id'] as String),
        ),
      const SizedBox(height: 8),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final b = widget.boton;
    final t = Theme.of(context).textTheme;
    final teclado = MediaQuery.viewInsetsOf(context).bottom;

    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + teclado),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(width: 64, child: Poster(ruta: b.posterPath)),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      b.cambio == null ? 'Proponer al club' : 'Cambiar propuesta',
                      style: t.labelMedium,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      b.anio == null ? b.titulo : '${b.titulo} (${b.anio})',
                      style: t.titleLarge,
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),
          if (b.cambio != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Text(
                'Sustituirá a «${b.cambio!.titulo}». Si tenía votos, se borran '
                'y quienes los dieron los recuperan para repartirlos de nuevo.',
                style: t.bodyMedium,
              ),
            )
          else
            ..._selectorCiclo(t),
          TextField(
            controller: _motivo,
            minLines: 3,
            maxLines: 3,
            maxLength: 200,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(
              hintText: 'Por qué la propones (opcional)',
            ),
          ),
          if (_error != null) ...[
            const SizedBox(height: 4),
            Text(
              _error!,
              style: t.bodyMedium?.copyWith(
                color: Theme.of(context).colorScheme.error,
              ),
            ),
          ],
          const SizedBox(height: 16),
          FilledButton(
            onPressed: (_enviando || (b.cambio == null && _cicloSel == null))
                ? null
                : _enviar,
            child: _enviando
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : Text(b.cambio == null ? 'Proponer' : 'Cambiar propuesta'),
          ),
          const SizedBox(height: 8),
          Text(
            'Cada socio propone una película por ciclo. Al proponer te '
            'apuntas al ciclo.',
            style: t.bodySmall,
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }
}

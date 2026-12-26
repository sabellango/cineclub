import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Ventana "Editar carnet" (botón de editar de arriba a la derecha del perfil).
///
///  · Nombre y estado se escriben aquí y se guardan con "Guardar".
///  · Foto y firma abren sus propias ventanas (la ventana de edición sigue
///    abierta debajo, y el carnet se actualiza solo al terminar).
///
/// Devuelve true si se han guardado el nombre o el estado.
Future<bool> mostrarEditarCarnet(
  BuildContext context, {
  required String nombre,
  required String estado,
  required Future<void> Function() alCambiarFoto,
  required Future<void> Function() alCambiarFirma,
}) async {
  final r = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    builder: (_) => _EditarCarnetSheet(
      nombre: nombre,
      estado: estado,
      alCambiarFoto: alCambiarFoto,
      alCambiarFirma: alCambiarFirma,
    ),
  );
  return r == true;
}

class _EditarCarnetSheet extends StatefulWidget {
  final String nombre;
  final String estado;
  final Future<void> Function() alCambiarFoto;
  final Future<void> Function() alCambiarFirma;

  const _EditarCarnetSheet({
    required this.nombre,
    required this.estado,
    required this.alCambiarFoto,
    required this.alCambiarFirma,
  });

  @override
  State<_EditarCarnetSheet> createState() => _EditarCarnetSheetState();
}

class _EditarCarnetSheetState extends State<_EditarCarnetSheet> {
  late final _nombre = TextEditingController(text: widget.nombre);
  late final _estado = TextEditingController(text: widget.estado);
  bool _guardando = false;
  String? _error;

  @override
  void dispose() {
    _nombre.dispose();
    _estado.dispose();
    super.dispose();
  }

  Future<void> _guardar() async {
    final nombre = _nombre.text.trim();
    if (nombre.isEmpty) {
      setState(() => _error = 'Escribe tu nombre.');
      return;
    }
    setState(() {
      _guardando = true;
      _error = null;
    });
    try {
      await Supabase.instance.client.rpc('guardar_datos_carnet', params: {
        'p_nombre': nombre,
        'p_estado': _estado.text.trim(),
      });
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) {
        setState(() {
          _guardando = false;
          _error = 'No se pudo guardar: $e';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context).textTheme;
    final cs = Theme.of(context).colorScheme;
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          20,
          16,
          20,
          16 + MediaQuery.of(context).viewInsets.bottom,
        ),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('Editar carnet', style: tema.titleLarge),
              const SizedBox(height: 4),
              Text('Lo que cambies aquí se ve en tu carnet.', style: tema.bodySmall),
              const SizedBox(height: 16),
              TextField(
                controller: _nombre,
                maxLength: 30,
                textCapitalization: TextCapitalization.words,
                decoration: const InputDecoration(
                  labelText: 'Nombre',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: _estado,
                maxLength: 40,
                decoration: const InputDecoration(
                  labelText: 'Estado',
                  hintText: 'Una frase corta, por ejemplo: viendo cine de los 70',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 4),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.photo_camera_outlined),
                title: const Text('Foto'),
                subtitle: const Text('Cambiar la foto del carnet'),
                trailing: const Icon(Icons.chevron_right),
                onTap: widget.alCambiarFoto,
              ),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.draw_outlined),
                title: const Text('Firma'),
                subtitle: const Text('Elegir el tipo de letra o dibujarla a mano'),
                trailing: const Icon(Icons.chevron_right),
                onTap: widget.alCambiarFirma,
              ),
              const SizedBox(height: 4),
              Text(
                'El número de socio y la fecha de alta no se pueden cambiar.',
                style: tema.bodySmall,
              ),
              if (_error != null) ...[
                const SizedBox(height: 8),
                Text(_error!, style: tema.bodySmall?.copyWith(color: cs.error)),
              ],
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: _guardando ? null : () => Navigator.pop(context, false),
                      child: const Text('Cerrar'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: FilledButton(
                      onPressed: _guardando ? null : _guardar,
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
      ),
    );
  }
}

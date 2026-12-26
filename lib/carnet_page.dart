import 'package:material_ui/material_ui.dart';

import 'componentes.dart';
import 'perfil_page.dart';
import 'perfil_service.dart';

/// Pestaña "Carnet" de la barra inferior: es tu perfil (carnet con foto,
/// descripción, favoritas y vistas). Los puntos y las recompensas se abren
/// tocando la zona de puntos del carnet (ver puntos_sheet.dart).
///
/// Se mantiene con este nombre y esta firma para no tocar club_home_page.dart.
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
  final _perfilKey = GlobalKey<PerfilPageState>();

  @override
  Future<void> recargar() async {
    await _perfilKey.currentState?.recargar();
  }

  @override
  Widget build(BuildContext context) {
    return PerfilPage(
      key: _perfilKey,
      userId: PerfilService().miId,
      clubId: widget.clubId,
      clubNombre: widget.clubNombre,
      embebido: true,
    );
  }
}

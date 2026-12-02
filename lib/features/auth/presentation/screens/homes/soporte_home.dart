import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../../../dominio/permiso.dart';
import '../../../../../dominio/sesion.dart';
import '../../../../../presentacion/acceso/ruta_protegida.dart';
import '../../../../incidencias/presentation/widgets/listado_soporte.dart';
import '../../providers/auth_provider.dart';
import 'boton_cerrar_sesion.dart';

/// Pantalla principal de **Soporte técnico**: las incidencias reportadas
/// y las asignadas a este técnico (HU-ST-01, HU-ST-02, HU-ST-04).
class SoporteHome extends StatelessWidget {
  const SoporteHome({super.key});

  @override
  Widget build(BuildContext context) {
    final Sesion session = context.watch<AuthProvider>().session!;

    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Incidencias reportadas'),
            Text(
              session.nombreCompleto,
              style: Theme.of(context).textTheme.bodySmall,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
        actions: const [BotonCerrarSesion()],
      ),
      body: RutaProtegida(
        sesion: session,
        permiso: Permiso.consultarIncidencias,
        // Otra cuenta nunca reutiliza las incidencias ni los filtros.
        child: BandejaSoporte(key: ValueKey(session.usuarioId)),
      ),
    );
  }
}

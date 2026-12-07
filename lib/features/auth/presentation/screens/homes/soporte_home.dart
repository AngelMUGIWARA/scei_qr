import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../../../dominio/permiso.dart';
import '../../../../../dominio/sesion.dart';
import '../../../../../presentacion/acceso/ruta_protegida.dart';
import '../../../../escaneo/presentation/screens/escanear_qr_screen.dart';
import '../../../../incidencias/presentation/widgets/listado_soporte.dart';
import '../../providers/auth_provider.dart';
import 'boton_cerrar_sesion.dart';

/// Pantalla principal de **Soporte técnico**: las incidencias reportadas,
/// las asignadas a este técnico, su historial y el escaneo del QR de un
/// equipo (HU-ST-01, HU-ST-02, HU-ST-04, HU-ST-07, HU-ST-09).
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
        // Cerrar sesión con etiqueta visible, en una franja propia de la
        // barra para no recortar el título.
        bottom: const PreferredSize(
          preferredSize: Size.fromHeight(44),
          child: Padding(
            padding: EdgeInsets.only(right: 8, bottom: 4),
            child: Align(
              alignment: Alignment.centerRight,
              child: BotonCerrarSesion(),
            ),
          ),
        ),
      ),
      // Acción principal del técnico en sitio: siempre a la vista.
      floatingActionButton: FloatingActionButton.extended(
        key: const Key('soporte_escanear_qr'),
        tooltip: 'Escanear QR del equipo',
        icon: const Icon(Icons.qr_code_scanner),
        label: const Text('Escanear QR'),
        onPressed: () => Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => const EscanearQrScreen(modoSoporte: true),
          ),
        ),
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

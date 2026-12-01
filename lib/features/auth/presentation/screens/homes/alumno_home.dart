import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../../../dominio/permiso.dart';
import '../../../../../dominio/sesion.dart';
import '../../../../../presentacion/acceso/ruta_protegida.dart';
import '../../../../escaneo/presentation/screens/escanear_qr_screen.dart';
import '../../../../usos/presentation/screens/mis_registros_screen.dart';
import '../../../../usos/presentation/widgets/usos_pendientes_card.dart';
import '../../../../usos/presentation/widgets/uso_activo_card.dart';
import '../../providers/auth_provider.dart';
import '../../rol_ui.dart';
import 'boton_cerrar_sesion.dart';

/// Pantalla principal del **Alumno**: sesión activa, uso en curso y acceso a
/// las funciones del rol.
class AlumnoHome extends StatelessWidget {
  const AlumnoHome({super.key});

  @override
  Widget build(BuildContext context) {
    final Sesion session = context.watch<AuthProvider>().session!;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Alumno'),
        actions: [
          const BotonCerrarSesion(),
          Padding(
            padding: const EdgeInsets.only(right: 16),
            child: Center(child: Text(session.nombreCompleto)),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Card(
            child: ListTile(
              leading: const Icon(Icons.person),
              title: Text(session.nombreCompleto),
              subtitle: Text('${session.rol.etiqueta} · ${session.username}'),
            ),
          ),
          // HU-AL-03: registros sin conexión y su reintento.
          const UsosPendientesCard(),
          // HU-AL-04: uso activo con el botón "Finalizar uso".
          const UsoActivoCard(),
          const SizedBox(height: 8),
          const Text(
            '¿Qué quieres hacer?',
            style: TextStyle(fontWeight: FontWeight.bold),
          ),
          // HU-AL-02: escaneo del QR del equipo.
          ListTile(
            key: const Key('alumno_escanear_qr'),
            leading: const Icon(Icons.qr_code_scanner),
            title: const Text('Escanear código QR'),
            subtitle: const Text('Identifica el equipo con su código'),
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute<void>(builder: (_) => const EscanearQrScreen()),
            ),
          ),
          ListTile(
            key: const Key('alumno_registrar_uso'),
            leading: const Icon(Icons.computer),
            title: const Text('Registrar uso de un equipo'),
            subtitle: const Text('Escanea el QR y confirma el registro'),
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute<void>(builder: (_) => const EscanearQrScreen()),
            ),
          ),
          // HU-AL-05: historial de uso.
          ListTile(
            key: const Key('alumno_mis_registros'),
            leading: const Icon(Icons.history),
            title: const Text('Consultar mis registros'),
            subtitle: const Text('Equipos que has utilizado'),
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (context) {
                  final sesion = context.watch<AuthProvider>().session;
                  return RutaProtegida(
                    sesion: sesion,
                    permiso: Permiso.consultarMisRegistros,
                    // Otra cuenta nunca reutiliza los registros cargados.
                    child: MisRegistrosScreen(key: ValueKey(sesion?.usuarioId)),
                  );
                },
              ),
            ),
          ),
        ],
      ),
    );
  }
}

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../../../dominio/permiso.dart';
import '../../../../../dominio/regla_acceso.dart';
import '../../../../../dominio/sesion.dart';
import '../../../../../presentacion/acceso/ruta_protegida.dart';
import '../../../../../presentacion/widgets/encabezado_seccion.dart';
import '../../../../../presentacion/widgets/tarjeta_usuario.dart';
import '../../../../../presentacion/widgets/tile_menu.dart';
import '../../../../escaneo/presentation/screens/escanear_qr_screen.dart';
import '../../../../incidencias/presentation/screens/mis_reportes_screen.dart';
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
      appBar: AppBar(title: const Text('Alumno')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          TarjetaUsuario(
            nombre: session.nombreCompleto,
            rol: session.rol.etiqueta,
            usuario: session.username,
            accion: const BotonCerrarSesion(),
          ),
          // HU-AL-03: registros sin conexión y su reintento.
          const UsosPendientesCard(),
          // HU-AL-04: uso activo con el botón "Finalizar uso".
          const UsoActivoCard(),
          const SizedBox(height: 8),
          const EncabezadoSeccion(titulo: '¿Qué quieres hacer?'),
          // HU-AL-02: escaneo del QR del equipo.
          TileMenu(
            key: const Key('alumno_escanear_qr'),
            icono: Icons.qr_code_scanner,
            titulo: 'Escanear código QR',
            subtitulo: 'Identifica el equipo con su código',
            alSeleccionar: () => Navigator.of(context).push(
              MaterialPageRoute<void>(builder: (_) => const EscanearQrScreen()),
            ),
          ),
          TileMenu(
            key: const Key('alumno_registrar_uso'),
            icono: Icons.computer,
            titulo: 'Registrar uso de un equipo',
            subtitulo: 'Escanea el QR y confirma el registro',
            alSeleccionar: () => Navigator.of(context).push(
              MaterialPageRoute<void>(builder: (_) => const EscanearQrScreen()),
            ),
          ),
          // HU-AL-05: historial de uso.
          TileMenu(
            key: const Key('alumno_mis_registros'),
            icono: Icons.history,
            titulo: 'Consultar mis registros',
            subtitulo: 'Equipos que has utilizado',
            alSeleccionar: () => Navigator.of(context).push(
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
          // HU-AL-06: reporte de incidencia del equipo. Se muestra solo
          // con el permiso correspondiente, como el resto del menú.
          if (ReglaAcceso.validar(session.rol, Permiso.reportarIncidencia) ==
              null)
            TileMenu(
              key: const Key('alumno_reportar_incidencia'),
              icono: Icons.report_problem_outlined,
              titulo: 'Reportar incidencia',
              subtitulo: 'Reporta una falla en la computadora',
              alSeleccionar: () {
                // La pantalla de reporte requiere un equipo ya identificado.
                // Desde el home se llega primero al escaneo; la pantalla de
                // reporte se abre desde allí con el equipo resuelto.
                // El otro punto de entrada es la tarjeta del uso activo
                // (HU-AL-06), que ya trae el equipo del uso en curso.
                Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => const EscanearQrScreen(modoReporte: true),
                  ),
                );
              },
            ),
          // HU-AL-07: seguimiento de los reportes enviados.
          if (ReglaAcceso.validar(session.rol, Permiso.consultarMisReportes) ==
              null)
            TileMenu(
              key: const Key('alumno_mis_reportes'),
              icono: Icons.assignment_outlined,
              titulo: 'Mis reportes',
              subtitulo: 'Consulta el estado de tus incidencias',
              alSeleccionar: () =>
                  Navigator.of(context).push(MisReportesScreen.ruta()),
            ),
        ],
      ),
    );
  }
}

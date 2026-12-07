import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../../../dominio/permiso.dart';
import '../../../../../dominio/sesion.dart';
import '../../../../../presentacion/acceso/menu_por_rol.dart';
import '../../../../../presentacion/widgets/tarjeta_usuario.dart';
import '../../../../alumnos/presentation/screens/gestion_alumnos_screen.dart';
import '../../../../equipos/presentation/screens/gestionar_codigos_qr_screen.dart';
import '../../../../equipos/presentation/screens/listar_equipos_screen.dart';
import '../../../../equipos/presentation/screens/registrar_equipo_screen.dart';
import '../../../../estadisticas/presentation/screens/estadisticas_screen.dart';
import '../../../../exportacion/presentation/screens/exportar_reportes_screen.dart';
import '../../../../incidencias/presentation/screens/supervision_incidencias_screen.dart';
import '../../../../usuarios/presentation/screens/administrar_tecnicos_screen.dart';
import '../../../../usuarios/presentation/screens/registrar_tecnico_screen.dart';
import '../../../../usos/presentation/screens/historial_uso_screen.dart';
import '../../providers/auth_provider.dart';
import '../../rol_ui.dart';
import 'boton_cerrar_sesion.dart';

class AdminHome extends StatelessWidget {
  const AdminHome({super.key});

  @override
  Widget build(BuildContext context) {
    final Sesion session = context.watch<AuthProvider>().session!;

    // Secciones fijas del menú; los permisos de cada opción no cambian.
    const personas = 'Personas';
    const equipos = 'Equipos';
    const seguimiento = 'Seguimiento';
    const reportes = 'Reportes';

    final opciones = <OpcionMenu>[
      OpcionMenu(
        titulo: 'Administrar técnicos',
        permiso: Permiso.administrarSoporte,
        icono: Icons.support_agent,
        alSeleccionar: () => Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => const AdministrarTecnicosScreen(),
          ),
        ),
        seccion: personas,
      ),
      OpcionMenu(
        titulo: 'Gestionar alumnos',
        permiso: Permiso.gestionarAlumnos,
        icono: Icons.school,
        alSeleccionar: () => Navigator.of(context).push(
          MaterialPageRoute<void>(builder: (_) => const GestionAlumnosScreen()),
        ),
        seccion: personas,
      ),
      OpcionMenu(
        titulo: 'Registrar técnico',
        permiso: Permiso.administrarSoporte,
        icono: Icons.person_add_alt_1,
        alSeleccionar: () => Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => const RegistrarTecnicoScreen(),
          ),
        ),
        seccion: personas,
      ),
      OpcionMenu(
        titulo: 'Registrar equipo',
        permiso: Permiso.administrarEquipos,
        icono: Icons.add_to_queue,
        alSeleccionar: () => Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => const RegistrarEquipoScreen(),
          ),
        ),
        seccion: equipos,
      ),
      OpcionMenu(
        titulo: 'Administrar equipos',
        permiso: Permiso.administrarEquipos,
        icono: Icons.computer,
        alSeleccionar: () => Navigator.of(context).push(
          MaterialPageRoute<void>(builder: (_) => const ListarEquiposScreen()),
        ),
        seccion: equipos,
      ),
      OpcionMenu(
        titulo: 'Gestionar códigos QR',
        permiso: Permiso.gestionarQr,
        icono: Icons.qr_code,
        alSeleccionar: () => Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => const GestionarCodigosQrScreen(),
          ),
        ),
        seccion: equipos,
      ),
      OpcionMenu(
        titulo: 'Consultar historial de uso',
        permiso: Permiso.consultarHistorialUso,
        icono: Icons.history,
        alSeleccionar: () =>
            Navigator.of(context).push(HistorialUsoScreen.ruta()),
        seccion: seguimiento,
      ),
      OpcionMenu(
        titulo: 'Supervisar incidencias',
        permiso: Permiso.supervisarIncidencias,
        icono: Icons.report_problem,
        alSeleccionar: () =>
            Navigator.of(context).push(SupervisionIncidenciasScreen.ruta()),
        seccion: seguimiento,
      ),
      OpcionMenu(
        titulo: 'Consultar estadísticas',
        permiso: Permiso.consultarEstadisticas,
        icono: Icons.bar_chart,
        alSeleccionar: () =>
            Navigator.of(context).push(EstadisticasScreen.ruta()),
        seccion: reportes,
      ),
      OpcionMenu(
        titulo: 'Exportar reportes',
        permiso: Permiso.exportarReportes,
        icono: Icons.download,
        alSeleccionar: () =>
            Navigator.of(context).push(ExportarReportesScreen.ruta()),
        seccion: reportes,
      ),
    ];

    return Scaffold(
      appBar: AppBar(title: const Text('Panel de administración')),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
            child: TarjetaUsuario(
              nombre: session.nombreCompleto,
              rol: session.rol.etiqueta,
              usuario: session.username,
              icono: Icons.admin_panel_settings,
              accion: const BotonCerrarSesion(),
            ),
          ),
          Expanded(
            child: MenuPorRol(
              sesion: session,
              opciones: opciones,
              mensajeVacio: 'No tienes permisos de administración',
            ),
          ),
        ],
      ),
    );
  }
}

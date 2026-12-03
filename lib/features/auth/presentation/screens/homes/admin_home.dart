import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../../../dominio/permiso.dart';
import '../../../../../dominio/sesion.dart';
import '../../../../../presentacion/acceso/menu_por_rol.dart';
import '../../../../alumnos/presentation/screens/gestion_alumnos_screen.dart';
import '../../../../equipos/presentation/screens/gestionar_codigos_qr_screen.dart';
import '../../../../equipos/presentation/screens/listar_equipos_screen.dart';
import '../../../../equipos/presentation/screens/registrar_equipo_screen.dart';
import '../../../../estadisticas/presentation/screens/estadisticas_screen.dart';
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

    final opciones = <OpcionMenu>[
      OpcionMenu(
        titulo: 'Registrar técnico',
        permiso: Permiso.administrarSoporte,
        icono: Icons.person_add_alt_1,
        alSeleccionar: () => Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => const RegistrarTecnicoScreen(),
          ),
        ),
      ),
      OpcionMenu(
        titulo: 'Administrar soporte',
        permiso: Permiso.administrarSoporte,
        icono: Icons.support_agent,
        alSeleccionar: () => Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => const AdministrarTecnicosScreen(),
          ),
        ),
      ),
      OpcionMenu(
        titulo: 'Gestionar alumnos',
        permiso: Permiso.gestionarAlumnos,
        icono: Icons.school,
        alSeleccionar: () => Navigator.of(context).push(
          MaterialPageRoute<void>(builder: (_) => const GestionAlumnosScreen()),
        ),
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
      ),
      OpcionMenu(
        titulo: 'Administrar equipos',
        permiso: Permiso.administrarEquipos,
        icono: Icons.computer,
        alSeleccionar: () => Navigator.of(context).push(
          MaterialPageRoute<void>(builder: (_) => const ListarEquiposScreen()),
        ),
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
      ),
      OpcionMenu(
        titulo: 'Consultar historial de uso',
        permiso: Permiso.consultarHistorialUso,
        icono: Icons.history,
        alSeleccionar: () =>
            Navigator.of(context).push(HistorialUsoScreen.ruta()),
      ),
      OpcionMenu(
        titulo: 'Supervisar incidencias',
        permiso: Permiso.supervisarIncidencias,
        icono: Icons.report_problem,
        alSeleccionar: () =>
            Navigator.of(context).push(SupervisionIncidenciasScreen.ruta()),
      ),
      OpcionMenu(
        titulo: 'Consultar estadísticas',
        permiso: Permiso.consultarEstadisticas,
        icono: Icons.bar_chart,
        alSeleccionar: () =>
            Navigator.of(context).push(EstadisticasScreen.ruta()),
      ),
      OpcionMenu(
        titulo: 'Exportar reportes',
        permiso: Permiso.exportarReportes,
        icono: Icons.download,
        alSeleccionar: () => _proximamente(context, 'Exportar reportes'),
      ),
    ];

    return Scaffold(
      appBar: AppBar(
        title: const Text('Panel de administración'),
        actions: [
          const BotonCerrarSesion(),
          Padding(
            padding: const EdgeInsets.only(right: 16),
            child: Center(child: Text(session.nombreCompleto)),
          ),
        ],
      ),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
            child: Card(
              child: ListTile(
                leading: const Icon(Icons.admin_panel_settings),
                title: Text(session.nombreCompleto),
                subtitle: Text('${session.rol.etiqueta} · ${session.username}'),
              ),
            ),
          ),
          const Padding(
            padding: EdgeInsets.fromLTRB(16, 8, 16, 8),
            child: Text(
              'Menú de gestión',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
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

  void _proximamente(BuildContext context, String titulo) {
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text('$titulo: próximamente')));
  }
}

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../../dominio/permiso.dart';
import '../../../../presentacion/acceso/ruta_protegida.dart';
import '../../../auth/presentation/providers/auth_provider.dart';
import '../../../incidencias/presentation/screens/supervision_incidencias_screen.dart';
import '../../../usos/presentation/screens/historial_uso_screen.dart';

/// HU-AD-11: lleva a las tablas que se exportan. Ahí se filtra y se toca el
/// ícono de descarga.
class ExportarReportesScreen extends StatelessWidget {
  const ExportarReportesScreen({super.key});

  static Route<void> ruta() => MaterialPageRoute<void>(
    builder: (context) {
      final sesion = context.watch<AuthProvider>().session;
      return RutaProtegida(
        sesion: sesion,
        permiso: Permiso.exportarReportes,
        child: ExportarReportesScreen(key: ValueKey(sesion?.usuarioId)),
      );
    },
  );

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Exportar reportes')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const Text(
            'Elige qué exportar. Filtra la tabla y toca el ícono de descarga '
            'para generar un PDF o un CSV con lo filtrado, los filtros '
            'aplicados y la fecha de generación.',
          ),
          const SizedBox(height: 16),
          Card(
            child: ListTile(
              key: const Key('exportar_historial_uso'),
              leading: const Icon(Icons.history),
              title: const Text('Historial de uso'),
              subtitle: const Text('Por fechas, laboratorio, equipo y alumno'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () =>
                  Navigator.of(context).push(HistorialUsoScreen.ruta()),
            ),
          ),
          Card(
            child: ListTile(
              key: const Key('exportar_incidencias'),
              leading: const Icon(Icons.report_problem),
              title: const Text('Incidencias'),
              subtitle: const Text(
                'Por estado, laboratorio, técnico, fechas y atraso',
              ),
              trailing: const Icon(Icons.chevron_right),
              onTap: () =>
                  Navigator.of(context)
                      .push(SupervisionIncidenciasScreen.ruta()),
            ),
          ),
        ],
      ),
    );
  }
}

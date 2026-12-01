import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../../dominio/incidencia.dart';
import '../../../../dominio/permiso.dart';
import '../../../../presentacion/acceso/ruta_protegida.dart';
import '../../../auth/presentation/providers/auth_provider.dart';
import '../../domain/repositories/incidencias_repository.dart';
import '../../domain/usecases/listar_mis_reportes_usecase.dart';
import '../providers/consulta_provider.dart';
import '../widgets/chip_estado.dart';
import '../widgets/detalle_incidencia.dart';
import '../widgets/vista_consulta.dart';
import 'detalle_reporte_screen.dart';

/// HU-AL-07: incidencias que ha reportado el alumno y su estado actual.
class MisReportesScreen extends StatelessWidget {
  const MisReportesScreen({super.key});

  /// Ruta protegida por el permiso. Otra cuenta nunca reutiliza los datos.
  static Route<void> ruta() => MaterialPageRoute<void>(
    builder: (context) {
      final sesion = context.watch<AuthProvider>().session;
      return RutaProtegida(
        sesion: sesion,
        permiso: Permiso.consultarMisReportes,
        child: MisReportesScreen(key: ValueKey(sesion?.usuarioId)),
      );
    },
  );

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider(
      create: (context) => ConsultaProvider<List<Incidencia>>(
        ListarMisReportesUseCase(context.read<IncidenciasRepository>()).call,
      )..cargar(),
      child: const _MisReportesView(),
    );
  }
}

class _MisReportesView extends StatelessWidget {
  const _MisReportesView();

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<ConsultaProvider<List<Incidencia>>>();
    return Scaffold(
      appBar: AppBar(title: const Text('Mis reportes')),
      body: VistaConsulta<List<Incidencia>>(
        provider: provider,
        prefijo: 'mis_reportes',
        tituloError: 'No se pudieron cargar tus reportes',
        contenido: (reportes) => reportes.isEmpty
            ? const AvisoDesplazable(
                key: Key('mis_reportes_vacio'),
                icono: Icons.inbox_outlined,
                titulo: 'Aún no tienes reportes',
                mensaje:
                    'Cuando reportes una falla, podrás seguir aquí su estado.',
              )
            : ListView.separated(
                key: const Key('mis_reportes_lista'),
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                itemCount: reportes.length,
                separatorBuilder: (_, _) => const SizedBox(height: 8),
                itemBuilder: (context, index) => _ReporteCard(
                  reporte: reportes[index],
                  alAbrir: () => _abrir(context, provider, reportes[index]),
                ),
              ),
      ),
    );
  }

  Future<void> _abrir(
    BuildContext context,
    ConsultaProvider<List<Incidencia>> provider,
    Incidencia reporte,
  ) async {
    await Navigator.of(context).push(DetalleReporteScreen.ruta(reporte));
    // El estado pudo cambiar mientras se veía el detalle.
    if (context.mounted) await provider.cargar();
  }
}

class _ReporteCard extends StatelessWidget {
  const _ReporteCard({required this.reporte, required this.alAbrir});

  final Incidencia reporte;
  final VoidCallback alAbrir;

  @override
  Widget build(BuildContext context) {
    return Card(
      key: ValueKey('mis_reportes_card_${reporte.id}'),
      child: ListTile(
        onTap: alAbrir,
        title: Text(
          reporte.folio,
          style: const TextStyle(fontWeight: FontWeight.bold),
        ),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Equipo: ${equipoDe(reporte)}'),
            Text('Fecha: ${fechaHoraReporte(reporte.fechaReporte)}'),
            ChipEstado(estado: reporte.estado),
          ],
        ),
        trailing: const Icon(Icons.chevron_right),
        isThreeLine: true,
      ),
    );
  }
}

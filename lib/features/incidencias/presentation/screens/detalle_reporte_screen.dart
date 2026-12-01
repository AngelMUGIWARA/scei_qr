import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../../dominio/incidencia.dart';
import '../../../../dominio/permiso.dart';
import '../../../../presentacion/acceso/ruta_protegida.dart';
import '../../../auth/presentation/providers/auth_provider.dart';
import '../../domain/repositories/incidencias_repository.dart';
import '../../domain/usecases/obtener_detalle_reporte_usecase.dart';
import '../providers/consulta_provider.dart';
import '../widgets/detalle_incidencia.dart';
import '../widgets/vista_consulta.dart';

/// HU-AL-07: detalle de un reporte con su historial de estados y solución.
class DetalleReporteScreen extends StatelessWidget {
  const DetalleReporteScreen({super.key, required this.reporte});

  static Route<void> ruta(Incidencia reporte) => MaterialPageRoute<void>(
    builder: (context) {
      final sesion = context.watch<AuthProvider>().session;
      return RutaProtegida(
        sesion: sesion,
        permiso: Permiso.consultarMisReportes,
        child: DetalleReporteScreen(
          key: ValueKey(sesion?.usuarioId),
          reporte: reporte,
        ),
      );
    },
  );

  /// El de la lista: solo se usa para saber cuál consultar y su folio.
  final Incidencia reporte;

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider(
      create: (context) {
        final useCase = ObtenerDetalleReporteUseCase(
          context.read<IncidenciasRepository>(),
        );
        return ConsultaProvider<Incidencia>(() => useCase(reporte.id))
          ..cargar();
      },
      child: Builder(
        builder: (context) => Scaffold(
          appBar: AppBar(title: Text(reporte.folio)),
          body: VistaConsulta<Incidencia>(
            provider: context.watch<ConsultaProvider<Incidencia>>(),
            prefijo: 'detalle_reporte',
            tituloError: 'No se pudo cargar el reporte',
            contenido: (detalle) => DetalleIncidencia(detalle: detalle),
          ),
        ),
      ),
    );
  }
}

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

/// HU-ST-03: detalle de una incidencia con la computadora y su ubicación.
class DetalleIncidenciaScreen extends StatelessWidget {
  const DetalleIncidenciaScreen({super.key, required this.incidencia});

  static Route<void> ruta(Incidencia incidencia) => MaterialPageRoute<void>(
    builder: (context) {
      final sesion = context.watch<AuthProvider>().session;
      return RutaProtegida(
        sesion: sesion,
        permiso: Permiso.consultarIncidencias,
        child: DetalleIncidenciaScreen(
          key: ValueKey(sesion?.usuarioId),
          incidencia: incidencia,
        ),
      );
    },
  );

  /// La de la lista: solo se usa para saber cuál consultar y su folio.
  final Incidencia incidencia;

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider(
      create: (context) {
        final useCase = ObtenerDetalleReporteUseCase(
          context.read<IncidenciasRepository>(),
        );
        return ConsultaProvider<Incidencia>(() => useCase(incidencia.id))
          ..cargar();
      },
      child: Builder(
        builder: (context) => Scaffold(
          appBar: AppBar(title: Text(incidencia.folio)),
          body: VistaConsulta<Incidencia>(
            provider: context.watch<ConsultaProvider<Incidencia>>(),
            prefijo: 'detalle_incidencia',
            tituloError: 'No se pudo cargar la incidencia',
            contenido: (detalle) =>
                DetalleIncidencia(detalle: detalle, paraSoporte: true),
          ),
        ),
      ),
    );
  }
}

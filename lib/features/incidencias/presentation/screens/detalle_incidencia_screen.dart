import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../../dominio/incidencia.dart';
import '../../../../dominio/permiso.dart';
import '../../../../dominio/regla_acceso.dart';
import '../../../../presentacion/acceso/ruta_protegida.dart';
import '../../../auth/presentation/providers/auth_provider.dart';
import '../../domain/repositories/incidencias_repository.dart';
import '../../domain/usecases/agregar_nota_usecase.dart';
import '../../domain/usecases/obtener_detalle_reporte_usecase.dart';
import '../../domain/usecases/resolver_incidencia_usecase.dart';
import '../../domain/usecases/tomar_incidencia_usecase.dart';
import '../providers/detalle_incidencia_provider.dart';
import '../widgets/barra_acciones.dart';
import '../widgets/detalle_incidencia.dart';
import '../widgets/vista_consulta.dart';

/// HU-ST-03 a HU-ST-06: detalle de una incidencia con la computadora y su
/// ubicación, tomarla, resolverla y agregar notas.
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
        final repository = context.read<IncidenciasRepository>();
        return DetalleIncidenciaProvider(
          incidenciaId: incidencia.id,
          obtenerDetalle: ObtenerDetalleReporteUseCase(repository),
          tomar: TomarIncidenciaUseCase(repository),
          resolver: ResolverIncidenciaUseCase(repository),
          agregarNota: AgregarNotaUseCase(repository),
        )..cargar();
      },
      child: Builder(
        builder: (context) {
          final provider = context.watch<DetalleIncidenciaProvider>();
          return Scaffold(
            appBar: AppBar(title: Text(incidencia.folio)),
            body: VistaConsulta<Incidencia>(
              provider: provider,
              prefijo: 'detalle_incidencia',
              tituloError: 'No se pudo cargar la incidencia',
              contenido: (detalle) =>
                  DetalleIncidencia(detalle: detalle, paraSoporte: true),
            ),
            bottomNavigationBar: Builder(
              builder: (context) {
                final sesion = context.watch<AuthProvider>().session;
                return BarraAcciones(
                  provider: provider,
                  usuarioId: sesion?.usuarioId,
                  permitido:
                      ReglaAcceso.validarSesion(
                        sesion,
                        Permiso.atenderIncidencia,
                        DateTime.now(),
                      ) ==
                      null,
                );
              },
            ),
          );
        },
      ),
    );
  }
}

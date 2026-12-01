import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../../dominio/incidencia.dart';
import '../../../../dominio/permiso.dart';
import '../../../../presentacion/acceso/ruta_protegida.dart';
import '../../../auth/presentation/providers/auth_provider.dart';
import '../../domain/repositories/incidencias_repository.dart';
import '../../domain/usecases/obtener_detalle_reporte_usecase.dart';
import '../providers/consulta_provider.dart';
import '../widgets/chip_estado.dart';
import '../widgets/foto_incidencia.dart';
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
            contenido: (detalle) => _Detalle(detalle: detalle),
          ),
        ),
      ),
    );
  }
}

class _Detalle extends StatelessWidget {
  const _Detalle({required this.detalle});

  final Incidencia detalle;

  @override
  Widget build(BuildContext context) {
    final titulo = Theme.of(context).textTheme.titleMedium;
    final solucion = detalle.solucion;
    final ubicacion = detalle.equipoUbicacion;
    return ListView(
      key: const Key('detalle_reporte_contenido'),
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.all(16),
      children: [
        Align(
          alignment: Alignment.centerLeft,
          child: ChipEstado(
            key: const Key('detalle_reporte_estado'),
            estado: detalle.estado,
          ),
        ),
        const SizedBox(height: 8),
        Text('Equipo: ${equipoDe(detalle)}'),
        if (ubicacion != null) Text('Ubicación: $ubicacion'),
        Text('Tipo: ${detalle.tipo.etiqueta}'),
        Text('Fecha: ${fechaHoraReporte(detalle.fechaReporte)}'),
        const SizedBox(height: 16),
        Text('Descripción', style: titulo),
        Text(detalle.descripcion),
        if (detalle.tieneFoto) ...[
          const SizedBox(height: 16),
          Text('Foto', style: titulo),
          const SizedBox(height: 8),
          FotoIncidencia(incidenciaId: detalle.id),
        ],
        if (solucion != null) ...[
          const SizedBox(height: 16),
          Text('Solución', style: titulo),
          Text(solucion, key: const Key('detalle_reporte_solucion')),
        ],
        const SizedBox(height: 16),
        Text('Historial de estados', style: titulo),
        if (detalle.historial.isEmpty)
          const Text(
            'Sin cambios registrados.',
            key: Key('detalle_reporte_sin_historial'),
          )
        else
          for (final (i, cambio) in detalle.historial.indexed)
            ListTile(
              key: Key('detalle_reporte_cambio_$i'),
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.circle, size: 12),
              minLeadingWidth: 12,
              title: Text(
                cambio.anterior == null
                    ? 'Reporte creado: ${cambio.nuevo.etiqueta}'
                    : '${cambio.anterior!.etiqueta} → ${cambio.nuevo.etiqueta}',
              ),
              subtitle: Text(
                [
                  fechaHoraReporte(cambio.fecha),
                  if (cambio.autor != null) cambio.autor!,
                ].join(' · '),
              ),
            ),
      ],
    );
  }
}

/// Código del equipo o, si la respuesta no lo trajo, su id.
String equipoDe(Incidencia reporte) =>
    reporte.equipoIdentificador ?? 'Equipo #${reporte.equipoId}';

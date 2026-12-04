import 'package:flutter/material.dart';

import '../../../../dominio/incidencia.dart';
import 'chip_estado.dart';
import 'foto_incidencia.dart';

/// Contenido del detalle de una incidencia, para alumno (HU-AL-07) y soporte
/// (HU-ST-03).
class DetalleIncidencia extends StatelessWidget {
  const DetalleIncidencia({
    super.key,
    required this.detalle,
    this.paraSoporte = false,
  });

  final Incidencia detalle;

  /// Agrega quién reportó y el laboratorio, para llegar al equipo.
  final bool paraSoporte;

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
        if (paraSoporte) Text('Laboratorio: ${laboratorioDe(detalle)}'),
        if (ubicacion != null) Text('Ubicación: $ubicacion'),
        Text('Tipo: ${detalle.tipo.etiqueta}'),
        Text('Fecha: ${fechaHoraReporte(detalle.fechaReporte)}'),
        if (paraSoporte)
          Text('Reportó: ${detalle.alumnoNombre ?? 'No disponible'}'),
        if (paraSoporte) Text('Atiende: ${tecnicoDe(detalle)}'),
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
          if (detalle.fechaResolucion case final fecha?)
            Text(
              'Resuelta el ${fechaHoraReporte(fecha)}',
              key: const Key('detalle_reporte_fecha_resolucion'),
            ),
        ],
        if (detalle.notas.isNotEmpty) ...[
          const SizedBox(height: 16),
          Text('Notas', style: titulo, key: const Key('detalle_notas')),
          for (final (i, nota) in detalle.notas.indexed)
            ListTile(
              key: Key('detalle_nota_$i'),
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.sticky_note_2_outlined),
              minLeadingWidth: 24,
              title: Text(nota.texto),
              subtitle: Text(
                [
                  fechaHoraReporte(nota.fecha),
                  if (nota.autor != null) nota.autor!,
                ].join(' · '),
              ),
            ),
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
              title: Text(switch (cambio.anterior) {
                null => 'Reporte creado: ${cambio.nuevo.etiqueta}',
                // HU-ST-04: se asignó una que estaba sin técnico.
                final anterior when anterior == cambio.nuevo =>
                  'Asignada: ${cambio.nuevo.etiqueta}',
                final anterior =>
                  '${anterior.etiqueta} → ${cambio.nuevo.etiqueta}',
              }),
              subtitle: Text(
                [
                  [
                    fechaHoraReporte(cambio.fecha),
                    if (cambio.autor != null) cambio.autor!,
                  ].join(' · '),
                  // HU-AD-03: por ejemplo, su técnico fue dado de baja.
                  if (cambio.motivo != null) cambio.motivo!,
                ].join('\n'),
              ),
            ),
      ],
    );
  }
}

/// Código del equipo o, si la respuesta no lo trajo, su id.
String equipoDe(Incidencia reporte) =>
    reporte.equipoIdentificador ?? 'Equipo #${reporte.equipoId}';

/// Los equipos dados de alta antes de HU-AD-07 no tienen laboratorio.
String laboratorioDe(Incidencia incidencia) =>
    incidencia.laboratorio ?? 'Sin laboratorio';

/// Técnico asignado, o que nadie la atiende.
String tecnicoDe(Incidencia incidencia) {
  final id = incidencia.tecnicoId;
  if (id == null) return 'Sin asignar';
  return incidencia.tecnicoNombre ?? 'Técnico #$id';
}

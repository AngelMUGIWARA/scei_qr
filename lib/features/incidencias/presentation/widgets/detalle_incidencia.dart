import 'package:flutter/material.dart';

import '../../../../dominio/incidencia.dart';
import '../../../../presentacion/widgets/fila_dato.dart';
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
    final solucion = detalle.solucion;
    final ubicacion = detalle.equipoUbicacion;
    // Todo se construye de una vez: la ficha es corta y así cada sección
    // existe aunque quede fuera de la pantalla.
    return SingleChildScrollView(
      key: const Key('detalle_reporte_contenido'),
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 8,
        children: [
          _TarjetaSeccion(
            children: [
              Align(
                alignment: Alignment.centerLeft,
                child: ChipEstado(
                  key: const Key('detalle_reporte_estado'),
                  estado: detalle.estado,
                ),
              ),
              const SizedBox(height: 4),
              FilaDato(
                icono: Icons.category_outlined,
                etiqueta: 'Tipo',
                valor: detalle.tipo.etiqueta,
              ),
              FilaDato(
                icono: Icons.event_outlined,
                etiqueta: 'Fecha',
                valor: fechaHoraReporte(detalle.fechaReporte),
              ),
              if (paraSoporte)
                FilaDato(
                  icono: Icons.person_outline,
                  etiqueta: 'Reportó',
                  valor: detalle.alumnoNombre ?? 'No disponible',
                ),
              if (paraSoporte)
                FilaDato(
                  icono: Icons.engineering_outlined,
                  etiqueta: 'Atiende',
                  valor: tecnicoDe(detalle),
                ),
            ],
          ),
          _TarjetaSeccion(
            titulo: 'Equipo y ubicación',
            children: [
              FilaDato(
                icono: Icons.computer_outlined,
                etiqueta: 'Equipo',
                valor: equipoDe(detalle),
              ),
              if (paraSoporte)
                FilaDato(
                  icono: Icons.science_outlined,
                  etiqueta: 'Laboratorio',
                  valor: laboratorioDe(detalle),
                ),
              if (ubicacion != null)
                FilaDato(
                  icono: Icons.place_outlined,
                  etiqueta: 'Ubicación',
                  valor: ubicacion,
                ),
            ],
          ),
          _TarjetaSeccion(
            titulo: 'Descripción',
            children: [Text(detalle.descripcion)],
          ),
          if (detalle.tieneFoto)
            _TarjetaSeccion(
              titulo: 'Foto',
              children: [FotoIncidencia(incidenciaId: detalle.id)],
            ),
          if (solucion != null)
            _TarjetaSeccion(
              titulo: 'Solución',
              children: [
                Text(solucion, key: const Key('detalle_reporte_solucion')),
                if (detalle.fechaResolucion case final fecha?)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text(
                      'Resuelta el ${fechaHoraReporte(fecha)}',
                      key: const Key('detalle_reporte_fecha_resolucion'),
                    ),
                  ),
              ],
            ),
          if (detalle.notas.isNotEmpty)
            _TarjetaSeccion(
              titulo: 'Notas',
              tituloKey: const Key('detalle_notas'),
              children: [
                for (final (i, nota) in detalle.notas.indexed)
                  ListTile(
                    key: Key('detalle_nota_$i'),
                    contentPadding: EdgeInsets.zero,
                    dense: true,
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
            ),
          _TarjetaSeccion(
            titulo: 'Historial de estados',
            children: [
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
                    dense: true,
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
          ),
        ],
      ),
    );
  }
}

/// Una sección de la ficha, con título opcional.
class _TarjetaSeccion extends StatelessWidget {
  const _TarjetaSeccion({this.titulo, this.tituloKey, required this.children});

  final String? titulo;
  final Key? tituloKey;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final titulo = this.titulo;
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (titulo != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Semantics(
                  header: true,
                  child: Text(
                    titulo,
                    key: tituloKey,
                    style: tema.textTheme.titleSmall?.copyWith(
                      color: tema.colorScheme.primary,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ),
            ...children,
          ],
        ),
      ),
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

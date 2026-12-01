import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../../dominio/incidencia.dart';
import '../../domain/repositories/incidencias_repository.dart';
import '../../domain/usecases/listar_incidencias_usecase.dart';
import '../../domain/usecases/listar_laboratorios_usecase.dart';
import '../providers/incidencias_soporte_provider.dart';
import '../screens/detalle_incidencia_screen.dart';
import 'chip_estado.dart';
import 'detalle_incidencia.dart';
import 'filtros_incidencias.dart';
import 'vista_consulta.dart';

/// HU-ST-02: incidencias reportadas, con filtros y actualización manual.
class ListadoSoporte extends StatelessWidget {
  const ListadoSoporte({super.key, this.selectorRango = elegirRango});

  final SelectorRango selectorRango;

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider(
      create: (context) {
        final repository = context.read<IncidenciasRepository>();
        return IncidenciasSoporteProvider(
          listarIncidencias: ListarIncidenciasUseCase(repository),
          listarLaboratorios: ListarLaboratoriosUseCase(repository),
        )..cargar();
      },
      child: Builder(
        builder: (context) {
          final provider = context.watch<IncidenciasSoporteProvider>();
          return Column(
            children: [
              FiltrosIncidencias(
                provider: provider,
                selectorRango: selectorRango,
              ),
              Expanded(
                child: VistaConsulta<List<Incidencia>>(
                  provider: provider,
                  prefijo: 'incidencias',
                  tituloError: 'No se pudieron cargar las incidencias',
                  contenido: (incidencias) => incidencias.isEmpty
                      ? _Vacio(provider: provider)
                      : _Lista(provider: provider, incidencias: incidencias),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _Vacio extends StatelessWidget {
  const _Vacio({required this.provider});

  final IncidenciasSoporteProvider provider;

  @override
  Widget build(BuildContext context) {
    if (provider.filtro.vacio) {
      return const AvisoDesplazable(
        key: Key('incidencias_vacio'),
        icono: Icons.inbox_outlined,
        titulo: 'No hay incidencias reportadas',
        mensaje: 'Cuando un alumno reporte una falla, aparecerá aquí.',
      );
    }
    return AvisoDesplazable(
      key: const Key('incidencias_sin_resultados'),
      icono: Icons.search_off,
      titulo: 'Sin resultados con estos filtros',
      mensaje: 'Cambia los filtros para ver otras incidencias.',
      accion: FilledButton.tonal(
        onPressed: provider.limpiarFiltros,
        child: const Text('Limpiar filtros'),
      ),
    );
  }
}

class _Lista extends StatelessWidget {
  const _Lista({required this.provider, required this.incidencias});

  final IncidenciasSoporteProvider provider;
  final List<Incidencia> incidencias;

  @override
  Widget build(BuildContext context) {
    return ListView.separated(
      key: const Key('incidencias_lista'),
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
      itemCount: incidencias.length,
      separatorBuilder: (_, _) => const SizedBox(height: 8),
      itemBuilder: (context, index) => _IncidenciaCard(
        incidencia: incidencias[index],
        alAbrir: () => _abrir(context, incidencias[index]),
      ),
    );
  }

  Future<void> _abrir(BuildContext context, Incidencia incidencia) async {
    await Navigator.of(context).push(DetalleIncidenciaScreen.ruta(incidencia));
    // El estado pudo cambiar mientras se veía el detalle.
    if (context.mounted) await provider.cargar();
  }
}

class _IncidenciaCard extends StatelessWidget {
  const _IncidenciaCard({required this.incidencia, required this.alAbrir});

  final Incidencia incidencia;
  final VoidCallback alAbrir;

  @override
  Widget build(BuildContext context) {
    return Card(
      key: ValueKey('incidencias_card_${incidencia.id}'),
      child: ListTile(
        onTap: alAbrir,
        title: Text(
          incidencia.folio,
          style: const TextStyle(fontWeight: FontWeight.bold),
        ),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Equipo: ${equipoDe(incidencia)}'),
            Text('Laboratorio: ${laboratorioDe(incidencia)}'),
            Text('Tipo: ${incidencia.tipo.etiqueta}'),
            Text('Fecha: ${fechaHoraReporte(incidencia.fechaReporte)}'),
            ChipEstado(estado: incidencia.estado),
          ],
        ),
        trailing: const Icon(Icons.chevron_right),
        isThreeLine: true,
      ),
    );
  }
}

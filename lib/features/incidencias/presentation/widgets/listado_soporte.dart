import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../../dominio/filtro_incidencias.dart';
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

/// HU-ST-02, HU-ST-04 y HU-ST-07: incidencias reportadas, las abiertas que
/// atiende este técnico y las que ya resolvió, cada sección con sus filtros.
class BandejaSoporte extends StatefulWidget {
  const BandejaSoporte({super.key, this.selectorRango = elegirRango});

  final SelectorRango selectorRango;

  @override
  State<BandejaSoporte> createState() => _BandejaSoporteState();
}

class _BandejaSoporteState extends State<BandejaSoporte>
    with SingleTickerProviderStateMixin {
  late final TabController _tabs;
  late final List<IncidenciasSoporteProvider> _secciones;

  /// Secciones que ya se abrieron: las demás no se consultan todavía.
  final Set<int> _abiertas = {0};
  int _actual = 0;

  @override
  void initState() {
    super.initState();
    final repository = context.read<IncidenciasRepository>();
    _secciones = [
      for (final seccion in SeccionIncidencias.values)
        IncidenciasSoporteProvider(
          listarIncidencias: ListarIncidenciasUseCase(repository),
          listarLaboratorios: ListarLaboratoriosUseCase(repository),
          seccion: seccion,
        ),
    ];
    _tabs = TabController(length: _secciones.length, vsync: this)
      ..addListener(_alCambiar);
    _secciones.first.cargar();
  }

  /// Al entrar a una sección se actualiza: pudo cambiar desde la otra.
  void _alCambiar() {
    if (_tabs.index == _actual) return;
    _actual = _tabs.index;
    _abiertas.add(_actual);
    _secciones[_actual].cargar();
  }

  Future<void> _abrir(Incidencia incidencia) async {
    await Navigator.of(context).push(DetalleIncidenciaScreen.ruta(incidencia));
    // El estado o el técnico pudieron cambiar mientras se veía el detalle.
    if (!mounted) return;
    await Future.wait([for (final i in _abiertas) _secciones[i].cargar()]);
  }

  @override
  void dispose() {
    _tabs.dispose();
    for (final seccion in _secciones) {
      seccion.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        TabBar(
          controller: _tabs,
          tabs: const [
            Tab(key: Key('bandeja_todas'), text: 'Todas'),
            Tab(key: Key('bandeja_mias'), text: 'Mis incidencias'),
            Tab(key: Key('bandeja_historial'), text: 'Historial'),
          ],
        ),
        Expanded(
          child: TabBarView(
            controller: _tabs,
            children: [
              for (final seccion in _secciones)
                _Seccion(
                  provider: seccion,
                  selectorRango: widget.selectorRango,
                  alAbrir: _abrir,
                ),
            ],
          ),
        ),
      ],
    );
  }
}

class _Seccion extends StatelessWidget {
  const _Seccion({
    required this.provider,
    required this.selectorRango,
    required this.alAbrir,
  });

  final IncidenciasSoporteProvider provider;
  final SelectorRango selectorRango;
  final ValueChanged<Incidencia> alAbrir;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: provider,
      builder: (context, _) => Column(
        children: [
          FiltrosIncidencias(provider: provider, selectorRango: selectorRango),
          Expanded(
            child: VistaConsulta<List<Incidencia>>(
              provider: provider,
              prefijo: switch (provider.filtro.seccion) {
                SeccionIncidencias.todas => 'incidencias',
                SeccionIncidencias.mias => 'mis_incidencias',
                SeccionIncidencias.historial => 'historial',
              },
              tituloError: 'No se pudieron cargar las incidencias',
              contenido: (incidencias) => incidencias.isEmpty
                  ? _Vacio(provider: provider)
                  : _Lista(
                      incidencias: incidencias,
                      alAbrir: alAbrir,
                      historial: provider.filtro.historial,
                    ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Vacio extends StatelessWidget {
  const _Vacio({required this.provider});

  final IncidenciasSoporteProvider provider;

  @override
  Widget build(BuildContext context) {
    if (provider.filtro.vacio && provider.filtro.mias) {
      return const AvisoDesplazable(
        key: Key('mis_incidencias_vacio'),
        icono: Icons.assignment_ind_outlined,
        titulo: 'No tienes incidencias asignadas',
        mensaje: 'Cuando tomes una, aparecerá aquí.',
      );
    }
    if (provider.filtro.vacio && provider.filtro.historial) {
      return const AvisoDesplazable(
        key: Key('historial_vacio'),
        icono: Icons.history,
        titulo: 'Aún no has resuelto incidencias',
        mensaje: 'Las que resuelvas aparecerán aquí como referencia.',
      );
    }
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
  const _Lista({
    required this.incidencias,
    required this.alAbrir,
    required this.historial,
  });

  final List<Incidencia> incidencias;
  final ValueChanged<Incidencia> alAbrir;
  final bool historial;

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
        alAbrir: () => alAbrir(incidencias[index]),
        historial: historial,
      ),
    );
  }
}

class _IncidenciaCard extends StatelessWidget {
  const _IncidenciaCard({
    required this.incidencia,
    required this.alAbrir,
    required this.historial,
  });

  final Incidencia incidencia;
  final VoidCallback alAbrir;

  /// HU-ST-07: muestra cuándo se resolvió y la solución.
  final bool historial;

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
            if (historial) ...[
              if (incidencia.fechaResolucion case final fecha?)
                Text('Resuelta: ${fechaHoraReporte(fecha)}'),
              if (incidencia.solucion case final solucion?)
                Text(
                  'Solución: $solucion',
                  key: ValueKey('historial_solucion_${incidencia.id}'),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
            ] else if (incidencia.tecnicoId != null)
              Text('Atiende: ${tecnicoDe(incidencia)}'),
            ChipEstado(estado: incidencia.estado),
          ],
        ),
        trailing: const Icon(Icons.chevron_right),
        isThreeLine: true,
      ),
    );
  }
}

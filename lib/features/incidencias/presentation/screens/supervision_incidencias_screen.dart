import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../../dominio/antiguedad_incidencia.dart';
import '../../../../dominio/filtro_supervision.dart';
import '../../../../dominio/incidencia.dart';
import '../../../../dominio/permiso.dart';
import '../../../../presentacion/acceso/ruta_protegida.dart';
import '../../../auth/presentation/providers/auth_provider.dart';
import '../../../exportacion/domain/repositories/exportacion_repository.dart';
import '../../../exportacion/domain/usecases/exportar_usecases.dart';
import '../../../exportacion/presentation/widgets/boton_exportar.dart';
import '../../../usuarios/domain/repositories/usuarios_repository.dart';
import '../../../usuarios/domain/usecases/listar_tecnicos_usecase.dart';
import '../../domain/pagina_supervision.dart';
import '../../domain/repositories/incidencias_repository.dart';
import '../../domain/repositories/supervision_repository.dart';
import '../../domain/usecases/listar_laboratorios_usecase.dart';
import '../../domain/usecases/supervisar_incidencias_usecase.dart';
import '../providers/supervision_provider.dart';
import '../widgets/chip_estado.dart';
import '../widgets/filtros_incidencias.dart' show SelectorRango, elegirRango;
import '../widgets/vista_consulta.dart';
import 'detalle_incidencia_screen.dart';

/// Fecha y hora actuales; se reemplaza en las pruebas.
typedef Reloj = DateTime Function();

/// Valor del selector de técnico que significa "sin asignar".
const _sinAsignar = -1;

/// HU-AD-09: el administrador supervisa todas las incidencias, su avance y
/// las que llevan más tiempo sin resolverse.
class SupervisionIncidenciasScreen extends StatelessWidget {
  const SupervisionIncidenciasScreen({
    super.key,
    this.selectorRango = elegirRango,
    this.reloj = DateTime.now,
  });

  static Route<void> ruta() => MaterialPageRoute<void>(
    builder: (context) {
      final sesion = context.watch<AuthProvider>().session;
      return RutaProtegida(
        sesion: sesion,
        permiso: Permiso.supervisarIncidencias,
        child: SupervisionIncidenciasScreen(key: ValueKey(sesion?.usuarioId)),
      );
    },
  );

  final SelectorRango selectorRango;
  final Reloj reloj;

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider(
      create: (context) => SupervisionProvider(
        consultar: SupervisarIncidenciasUseCase(
          context.read<SupervisionRepository>(),
        ),
        listarLaboratorios: ListarLaboratoriosUseCase(
          context.read<IncidenciasRepository>(),
        ),
        listarTecnicos: ListarTecnicosUseCase(
          context.read<UsuariosRepository>(),
        ),
      )..cargar(),
      child: Builder(
        builder: (context) {
          final provider = context.watch<SupervisionProvider>();
          return Scaffold(
            appBar: AppBar(
              title: const Text('Supervisar incidencias'),
              actions: [
                BotonExportar(
                  prefijo: 'supervision',
                  habilitado: (provider.datos?.total ?? 0) > 0,
                  exportar: (formato) => ExportarSupervisionUseCase(
                    context.read<ExportacionRepository>(),
                  )(provider.filtro, formato),
                ),
              ],
            ),
            body: Column(
              children: [
                _Filtros(provider: provider, selectorRango: selectorRango),
                Expanded(
                  child: VistaConsulta<PaginaSupervision>(
                    provider: provider,
                    prefijo: 'supervision',
                    tituloError: 'No se pudieron consultar las incidencias',
                    contenido: (pagina) => _Contenido(
                      provider: provider,
                      pagina: pagina,
                      ahora: reloj(),
                    ),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _Filtros extends StatelessWidget {
  const _Filtros({required this.provider, required this.selectorRango});

  final SupervisionProvider provider;
  final SelectorRango selectorRango;

  @override
  Widget build(BuildContext context) {
    final filtro = provider.filtro;
    const decoracion = InputDecoration(
      border: OutlineInputBorder(),
      isDense: true,
    );
    final tecnicoElegido = filtro.sinAsignar ? _sinAsignar : filtro.tecnicoId;
    final tecnicos = provider.tecnicos;
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 0),
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                child: DropdownButtonFormField<EstadoIncidencia?>(
                  key: const Key('supervision_filtro_estado'),
                  initialValue: filtro.estado,
                  isExpanded: true,
                  decoration: decoracion.copyWith(labelText: 'Estado'),
                  items: [
                    const DropdownMenuItem(value: null, child: Text('Todos')),
                    for (final estado in EstadoIncidencia.values)
                      DropdownMenuItem(
                        value: estado,
                        child: Text(estado.etiqueta),
                      ),
                  ],
                  onChanged: (valor) =>
                      provider.filtrar(filtro.conEstado(valor)),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: DropdownButtonFormField<String?>(
                  key: const Key('supervision_filtro_laboratorio'),
                  initialValue: filtro.laboratorio,
                  isExpanded: true,
                  decoration: decoracion.copyWith(labelText: 'Laboratorio'),
                  items: [
                    const DropdownMenuItem(value: null, child: Text('Todos')),
                    for (final laboratorio in provider.laboratorios)
                      DropdownMenuItem(
                        value: laboratorio,
                        child: Text(
                          laboratorio,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                  ],
                  onChanged: (valor) =>
                      provider.filtrar(filtro.conLaboratorio(valor)),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          DropdownButtonFormField<int?>(
            key: const Key('supervision_filtro_tecnico'),
            initialValue: tecnicoElegido,
            isExpanded: true,
            decoration: decoracion.copyWith(labelText: 'Técnico'),
            items: [
              const DropdownMenuItem(value: null, child: Text('Todos')),
              const DropdownMenuItem(
                value: _sinAsignar,
                child: Text('Sin asignar'),
              ),
              for (final tecnico in tecnicos)
                DropdownMenuItem(
                  value: tecnico.id,
                  child: Text(
                    tecnico.activo
                        ? tecnico.nombreCompleto
                        : '${tecnico.nombreCompleto} (baja)',
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              // El elegido sigue visible aunque no esté en la lista.
              if (filtro.tecnicoId case final id?
                  when !tecnicos.any((t) => t.id == id))
                DropdownMenuItem(value: id, child: Text('Técnico $id')),
            ],
            onChanged: (valor) => provider.filtrar(
              valor == _sinAsignar
                  ? filtro.soloSinAsignar()
                  : filtro.conTecnico(valor),
            ),
          ),
          Row(
            children: [
              Expanded(
                child: TextButton.icon(
                  key: const Key('supervision_filtro_fechas'),
                  icon: const Icon(Icons.date_range),
                  label: Text(_rango(filtro), overflow: TextOverflow.ellipsis),
                  onPressed: () async {
                    final desde = filtro.desde;
                    final hasta = filtro.hasta;
                    final rango = await selectorRango(
                      context,
                      desde == null || hasta == null
                          ? null
                          : DateTimeRange(start: desde, end: hasta),
                    );
                    if (rango != null) {
                      provider.filtrar(
                        provider.filtro.conFechas(rango.start, rango.end),
                      );
                    }
                  },
                ),
              ),
              if (filtro.desde != null)
                IconButton(
                  key: const Key('supervision_quitar_fechas'),
                  tooltip: 'Quitar fechas',
                  icon: const Icon(Icons.clear),
                  onPressed: () =>
                      provider.filtrar(filtro.conFechas(null, null)),
                ),
            ],
          ),
          Row(
            children: [
              Expanded(
                child: SwitchListTile(
                  key: const Key('supervision_filtro_atrasadas'),
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Solo atrasadas (más de 24 h)'),
                  value: filtro.atrasadas,
                  onChanged: (valor) =>
                      provider.filtrar(filtro.conAtrasadas(valor)),
                ),
              ),
              if (!filtro.vacio)
                TextButton(
                  key: const Key('supervision_limpiar'),
                  onPressed: provider.limpiarFiltros,
                  child: const Text('Limpiar filtros'),
                ),
            ],
          ),
        ],
      ),
    );
  }

  static String _rango(FiltroSupervision filtro) {
    final desde = filtro.desde;
    final hasta = filtro.hasta;
    if (desde == null || hasta == null) return 'Reportadas: todas las fechas';
    final inicio = _fecha(desde);
    final fin = _fecha(hasta);
    return 'Reportadas: ${inicio == fin ? inicio : '$inicio – $fin'}';
  }
}

class _Contenido extends StatelessWidget {
  const _Contenido({
    required this.provider,
    required this.pagina,
    required this.ahora,
  });

  final SupervisionProvider provider;
  final PaginaSupervision pagina;
  final DateTime ahora;

  @override
  Widget build(BuildContext context) {
    if (pagina.total == 0) {
      return provider.filtro.vacio
          ? const AvisoDesplazable(
              key: Key('supervision_vacio'),
              icono: Icons.inbox_outlined,
              titulo: 'Aún no hay incidencias',
              mensaje: 'Aparecerán aquí cuando los alumnos reporten fallas.',
            )
          : AvisoDesplazable(
              key: const Key('supervision_sin_resultados'),
              icono: Icons.filter_alt_off,
              titulo: 'Sin resultados',
              mensaje: 'Ninguna incidencia cumple los filtros elegidos.',
              accion: FilledButton.tonal(
                onPressed: provider.limpiarFiltros,
                child: const Text('Limpiar filtros'),
              ),
            );
    }
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.only(bottom: 16),
      children: [
        _Tabla(
          provider: provider,
          incidencias: pagina.incidencias,
          ahora: ahora,
        ),
        _Paginacion(provider: provider, pagina: pagina),
      ],
    );
  }
}

/// Columnas en pantalla y por cuál ordena cada una.
const _columnas = [
  ('Folio', ColumnaIncidencia.folio),
  ('Equipo', ColumnaIncidencia.equipo),
  ('Laboratorio', ColumnaIncidencia.laboratorio),
  ('Alumno', ColumnaIncidencia.alumno),
  ('Técnico', ColumnaIncidencia.tecnico),
  ('Estado', ColumnaIncidencia.estado),
  ('Reportada', ColumnaIncidencia.reporte),
  ('Antigüedad', ColumnaIncidencia.antiguedad),
];

class _Tabla extends StatelessWidget {
  const _Tabla({
    required this.provider,
    required this.incidencias,
    required this.ahora,
  });

  final SupervisionProvider provider;
  final List<Incidencia> incidencias;
  final DateTime ahora;

  Future<void> _abrir(BuildContext context, Incidencia incidencia) async {
    await Navigator.of(context).push(DetalleIncidenciaScreen.ruta(incidencia));
    // Pudo cambiar mientras se veía el detalle.
    if (context.mounted) await provider.cargar();
  }

  @override
  Widget build(BuildContext context) {
    final filtro = provider.filtro;
    final orden = filtro.orden;
    final atenue = Theme.of(context).colorScheme.onSurfaceVariant;
    return SingleChildScrollView(
      key: const Key('supervision_tabla'),
      scrollDirection: Axis.horizontal,
      child: DataTable(
        sortColumnIndex: orden == null
            ? null
            : _columnas.indexWhere((c) => c.$2 == orden),
        sortAscending: !filtro.descendente,
        showCheckboxColumn: false,
        columnSpacing: 20,
        headingRowHeight: 44,
        dataRowMinHeight: 52,
        dataRowMaxHeight: 64,
        columns: [
          for (final (titulo, columna) in _columnas)
            DataColumn(
              label: Text(titulo, key: ValueKey('supervision_columna_$titulo')),
              onSort: (_, _) => provider.ordenarPor(columna),
            ),
        ],
        rows: [
          for (final incidencia in incidencias)
            _fila(context, incidencia, atenue),
        ],
      ),
    );
  }

  DataRow _fila(BuildContext context, Incidencia incidencia, Color atenue) {
    final nivel = nivelDe(incidencia, ahora);
    final antiguedad = antiguedadDe(incidencia, ahora);
    final color = _colorDe(nivel);
    return DataRow(
      color: color == null
          ? null
          : WidgetStatePropertyAll(color.withValues(alpha: 0.08)),
      onSelectChanged: (_) => _abrir(context, incidencia),
      cells: [
        DataCell(
          // DataRow no es un widget: la clave de la fila va aquí.
          Text(
            incidencia.folio,
            key: ValueKey('supervision_fila_${incidencia.id}'),
            style: const TextStyle(fontWeight: FontWeight.w600),
          ),
        ),
        DataCell(Text(incidencia.equipoIdentificador ?? '—')),
        DataCell(Text(incidencia.laboratorio ?? '—')),
        DataCell(
          Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(incidencia.alumnoNombre ?? 'Alumno ${incidencia.alumnoId}'),
              if (incidencia.alumnoMatricula case final matricula?)
                Text(matricula, style: TextStyle(fontSize: 12, color: atenue)),
            ],
          ),
        ),
        DataCell(
          incidencia.tecnicoId == null
              ? Text(
                  'Sin asignar',
                  style: TextStyle(fontStyle: FontStyle.italic, color: atenue),
                )
              : Text(
                  incidencia.tecnicoNombre ?? 'Técnico ${incidencia.tecnicoId}',
                ),
        ),
        DataCell(ChipEstado(estado: incidencia.estado)),
        DataCell(Text(fechaHoraReporte(incidencia.fechaReporte))),
        DataCell(
          _Antiguedad(
            key: ValueKey('supervision_antiguedad_${incidencia.id}'),
            incidencia: incidencia,
            nivel: nivel,
            antiguedad: antiguedad,
          ),
        ),
      ],
    );
  }
}

MaterialColor? _colorDe(NivelAtraso nivel) => switch (nivel) {
  NivelAtraso.aTiempo => null,
  NivelAtraso.atrasada => Colors.deepOrange,
  NivelAtraso.critica => Colors.red,
};

/// Abiertas: tiempo desde el reporte, con su nivel. Resueltas: lo que
/// tardaron.
class _Antiguedad extends StatelessWidget {
  const _Antiguedad({
    super.key,
    required this.incidencia,
    required this.nivel,
    required this.antiguedad,
  });

  final Incidencia incidencia;
  final NivelAtraso nivel;
  final Duration? antiguedad;

  @override
  Widget build(BuildContext context) {
    final duracion = antiguedad;
    if (incidencia.estado == EstadoIncidencia.resuelta) {
      return Text(
        duracion == null ? '—' : 'Resuelta en ${formatearAntiguedad(duracion)}',
      );
    }
    final texto = formatearAntiguedad(duracion!);
    final color = _colorDe(nivel);
    if (color == null) return Text(texto);
    final etiqueta = nivel == NivelAtraso.critica ? 'Crítica' : 'Atrasada';
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(
          nivel == NivelAtraso.critica
              ? Icons.error
              : Icons.warning_amber_rounded,
          color: color,
          size: 18,
        ),
        const SizedBox(width: 4),
        Text(
          '$texto · $etiqueta',
          style: TextStyle(color: color.shade800, fontWeight: FontWeight.w700),
        ),
      ],
    );
  }
}

class _Paginacion extends StatelessWidget {
  const _Paginacion({required this.provider, required this.pagina});

  final SupervisionProvider provider;
  final PaginaSupervision pagina;

  @override
  Widget build(BuildContext context) {
    final nombre = pagina.total == 1 ? 'incidencia' : 'incidencias';
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
      child: Row(
        children: [
          IconButton(
            key: const Key('supervision_anterior'),
            tooltip: 'Página anterior',
            icon: const Icon(Icons.chevron_left),
            onPressed: pagina.hayAnterior
                ? () => provider.irAPagina(pagina.pagina - 1)
                : null,
          ),
          Expanded(
            child: Text(
              'Página ${pagina.pagina} de ${pagina.totalPaginas} · '
              '${pagina.total} $nombre',
              key: const Key('supervision_pagina'),
              textAlign: TextAlign.center,
            ),
          ),
          IconButton(
            key: const Key('supervision_siguiente'),
            tooltip: 'Página siguiente',
            icon: const Icon(Icons.chevron_right),
            onPressed: pagina.haySiguiente
                ? () => provider.irAPagina(pagina.pagina + 1)
                : null,
          ),
        ],
      ),
    );
  }
}

String _fecha(DateTime valor) {
  String dos(int numero) => numero.toString().padLeft(2, '0');
  return '${dos(valor.day)}/${dos(valor.month)}/${valor.year}';
}

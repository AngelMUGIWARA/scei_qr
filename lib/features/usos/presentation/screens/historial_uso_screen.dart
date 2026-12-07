import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../../dominio/filtro_historial_uso.dart';
import '../../../../dominio/permiso.dart';
import '../../../../dominio/uso.dart';
import '../../../../presentacion/acceso/ruta_protegida.dart';
import '../../../auth/presentation/providers/auth_provider.dart';
import '../../../equipos/domain/repositories/equipos_repository.dart';
import '../../../exportacion/domain/repositories/exportacion_repository.dart';
import '../../../exportacion/domain/usecases/exportar_usecases.dart';
import '../../../exportacion/presentation/widgets/boton_exportar.dart';
import '../../../equipos/domain/usecases/listar_equipos_usecase.dart';
import '../../../incidencias/presentation/widgets/filtros_incidencias.dart'
    show SelectorRango, elegirRango;
import '../../../incidencias/presentation/widgets/vista_consulta.dart';
import '../../domain/pagina_historial_uso.dart';
import '../../domain/repositories/historial_uso_repository.dart';
import '../../domain/usecases/consultar_historial_uso_usecase.dart';
import '../../domain/usecases/finalizar_uso_admin_usecase.dart';
import '../providers/historial_uso_provider.dart';
import '../widgets/uso_activo_card.dart' show formatearDuracion;

/// HU-AD-08: el administrador consulta quién usó cada equipo, cuándo y por
/// cuánto tiempo.
class HistorialUsoScreen extends StatelessWidget {
  const HistorialUsoScreen({super.key, this.selectorRango = elegirRango});

  static Route<void> ruta() => MaterialPageRoute<void>(
    builder: (context) {
      final sesion = context.watch<AuthProvider>().session;
      return RutaProtegida(
        sesion: sesion,
        permiso: Permiso.consultarHistorialUso,
        child: HistorialUsoScreen(key: ValueKey(sesion?.usuarioId)),
      );
    },
  );

  final SelectorRango selectorRango;

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider(
      create: (context) => HistorialUsoProvider(
        consultar: ConsultarHistorialUsoUseCase(
          context.read<HistorialUsoRepository>(),
        ),
        listarEquipos: ListarEquiposUseCase(context.read<EquiposRepository>()),
        finalizar: FinalizarUsoAdminUseCase(
          context.read<HistorialUsoRepository>(),
        ),
      )..cargar(),
      child: Builder(
        builder: (context) {
          final provider = context.watch<HistorialUsoProvider>();
          return Scaffold(
            appBar: AppBar(
              title: const Text('Historial de uso'),
              actions: [
                BotonExportar(
                  prefijo: 'historial_uso',
                  habilitado: (provider.datos?.total ?? 0) > 0,
                  exportar: (formato) => ExportarHistorialUsoUseCase(
                    context.read<ExportacionRepository>(),
                  )(provider.filtro, formato),
                ),
              ],
            ),
            body: Column(
              children: [
                _Filtros(provider: provider, selectorRango: selectorRango),
                Expanded(
                  child: VistaConsulta<PaginaHistorialUso>(
                    provider: provider,
                    prefijo: 'historial_uso',
                    tituloError: 'No se pudo consultar el historial',
                    contenido: (pagina) =>
                        _Contenido(provider: provider, pagina: pagina),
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

  final HistorialUsoProvider provider;
  final SelectorRango selectorRango;

  @override
  Widget build(BuildContext context) {
    final filtro = provider.filtro;
    final laboratorios = provider.laboratorios;
    final equipos = provider.equipos;
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 4),
      child: Column(
        children: [
          _BuscarAlumno(
            // Al limpiar se vuelve a leer del filtro.
            key: ValueKey(filtro.alumno),
            provider: provider,
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: DropdownButtonFormField<String?>(
                  key: const Key('historial_uso_filtro_laboratorio'),
                  initialValue: filtro.laboratorio,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: 'Laboratorio',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                  items: [
                    const DropdownMenuItem(value: null, child: Text('Todos')),
                    for (final laboratorio in laboratorios)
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
              const SizedBox(width: 8),
              Expanded(
                child: DropdownButtonFormField<int?>(
                  // Cambia con el laboratorio: se reconstruye con sus equipos.
                  key: ValueKey(
                    'historial_uso_filtro_equipo_${filtro.laboratorio}',
                  ),
                  initialValue: filtro.equipoId,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: 'Equipo',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                  items: [
                    const DropdownMenuItem(value: null, child: Text('Todos')),
                    for (final equipo in equipos)
                      DropdownMenuItem(
                        value: equipo.id,
                        child: Text(
                          equipo.activo
                              ? equipo.identificador
                              : '${equipo.identificador} (baja)',
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    // El elegido sigue visible aunque no esté en la lista.
                    if (filtro.equipoId case final id?
                        when !equipos.any((e) => e.id == id))
                      DropdownMenuItem(value: id, child: Text('Equipo $id')),
                  ],
                  onChanged: (valor) =>
                      provider.filtrar(filtro.conEquipo(valor)),
                ),
              ),
            ],
          ),
          Row(
            children: [
              Expanded(
                child: TextButton.icon(
                  key: const Key('historial_uso_filtro_fechas'),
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
                  key: const Key('historial_uso_quitar_fechas'),
                  tooltip: 'Quitar fechas',
                  icon: const Icon(Icons.clear),
                  onPressed: () =>
                      provider.filtrar(filtro.conFechas(null, null)),
                ),
              if (!filtro.vacio)
                TextButton(
                  key: const Key('historial_uso_limpiar'),
                  onPressed: provider.limpiarFiltros,
                  child: const Text('Limpiar filtros'),
                ),
            ],
          ),
        ],
      ),
    );
  }

  static String _rango(FiltroHistorialUso filtro) {
    final desde = filtro.desde;
    final hasta = filtro.hasta;
    if (desde == null || hasta == null) return 'Todas las fechas';
    final inicio = _fecha(desde);
    final fin = _fecha(hasta);
    return inicio == fin ? inicio : '$inicio – $fin';
  }
}

/// Busca al enviar; vacío quita el filtro.
class _BuscarAlumno extends StatefulWidget {
  const _BuscarAlumno({super.key, required this.provider});

  final HistorialUsoProvider provider;

  @override
  State<_BuscarAlumno> createState() => _BuscarAlumnoState();
}

class _BuscarAlumnoState extends State<_BuscarAlumno> {
  late final TextEditingController _texto = TextEditingController(
    text: widget.provider.filtro.alumno,
  );

  @override
  void dispose() {
    _texto.dispose();
    super.dispose();
  }

  void _buscar(String? valor) {
    final provider = widget.provider;
    provider.filtrar(provider.filtro.conAlumno(valor));
  }

  @override
  Widget build(BuildContext context) {
    return TextField(
      key: const Key('historial_uso_buscar_alumno'),
      controller: _texto,
      maxLength: 100,
      textInputAction: TextInputAction.search,
      onSubmitted: _buscar,
      onChanged: (_) => setState(() {}),
      decoration: InputDecoration(
        labelText: 'Alumno',
        hintText: 'Nombre, usuario o matrícula',
        border: const OutlineInputBorder(),
        isDense: true,
        counterText: '',
        prefixIcon: const Icon(Icons.search),
        suffixIcon: _texto.text.isEmpty
            ? null
            : IconButton(
                key: const Key('historial_uso_buscar_limpiar'),
                tooltip: 'Quitar alumno',
                icon: const Icon(Icons.clear),
                onPressed: () {
                  _texto.clear();
                  _buscar(null);
                },
              ),
      ),
    );
  }
}

class _Contenido extends StatelessWidget {
  const _Contenido({required this.provider, required this.pagina});

  final HistorialUsoProvider provider;
  final PaginaHistorialUso pagina;

  @override
  Widget build(BuildContext context) {
    if (pagina.total == 0) {
      return provider.filtro.vacio
          ? const AvisoDesplazable(
              key: Key('historial_uso_vacio'),
              icono: Icons.history,
              titulo: 'Aún no hay registros de uso',
              mensaje:
                  'Aparecerán aquí cuando los alumnos registren el uso de un '
                  'equipo.',
            )
          : AvisoDesplazable(
              key: const Key('historial_uso_sin_resultados'),
              icono: Icons.filter_alt_off,
              titulo: 'Sin resultados',
              mensaje: 'Ningún registro cumple los filtros elegidos.',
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
        _Tabla(provider: provider, registros: pagina.registros),
        _Paginacion(provider: provider, pagina: pagina),
      ],
    );
  }
}

/// Columnas en pantalla y por cuál ordena cada una.
const _columnas = [
  ('Equipo', ColumnaUso.equipo),
  ('Laboratorio', ColumnaUso.laboratorio),
  ('Alumno', ColumnaUso.alumno),
  ('Fecha', ColumnaUso.inicio),
  ('Inicio', ColumnaUso.inicio),
  ('Fin', ColumnaUso.fin),
  ('Duración', ColumnaUso.duracion),
];

class _Tabla extends StatelessWidget {
  const _Tabla({required this.provider, required this.registros});

  final HistorialUsoProvider provider;
  final List<Uso> registros;

  @override
  Widget build(BuildContext context) {
    final filtro = provider.filtro;
    final atenue = Theme.of(context).colorScheme.onSurfaceVariant;
    return SingleChildScrollView(
      key: const Key('historial_uso_tabla'),
      scrollDirection: Axis.horizontal,
      child: DataTable(
        // "Fecha" e "Inicio" ordenan igual: se marca la fecha.
        sortColumnIndex: _columnas.indexWhere((c) => c.$2 == filtro.orden),
        sortAscending: !filtro.descendente,
        columnSpacing: 20,
        headingRowHeight: 44,
        dataRowMinHeight: 52,
        dataRowMaxHeight: 60,
        columns: [
          for (final (titulo, columna) in _columnas)
            DataColumn(
              label: Text(
                titulo,
                key: ValueKey('historial_uso_columna_$titulo'),
              ),
              numeric: columna == ColumnaUso.duracion,
              onSort: (_, _) => provider.ordenarPor(columna),
            ),
        ],
        rows: [
          for (final uso in registros)
            DataRow(
              cells: [
                DataCell(
                  // DataRow no es un widget: la clave de la fila va aquí.
                  Text(
                    uso.equipo?.identificador ?? 'Equipo ${uso.equipoId}',
                    key: ValueKey('historial_uso_fila_${uso.id}'),
                  ),
                ),
                DataCell(Text(uso.equipo?.laboratorio ?? '—')),
                DataCell(
                  Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(uso.alumno?.nombre ?? 'Alumno ${uso.alumnoId}'),
                      if (uso.alumno case final alumno?)
                        Text(
                          alumno.matricula ?? alumno.usuario,
                          style: TextStyle(fontSize: 12, color: atenue),
                        ),
                    ],
                  ),
                ),
                DataCell(Text(_fecha(uso.inicio))),
                DataCell(Text(_hora(uso.inicio))),
                DataCell(
                  uso.fin == null
                      ? Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            _ChipEnCurso(
                              key: ValueKey('historial_uso_en_curso_${uso.id}'),
                            ),
                            if (provider.puedeFinalizar) ...[
                              const SizedBox(width: 12),
                              _BotonFinalizar(provider: provider, uso: uso),
                            ],
                          ],
                        )
                      : Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(_finConFecha(uso.inicio, uso.fin!)),
                            if (cierreParaAdmin(uso) case final cierre?)
                              Text(
                                cierre,
                                key: ValueKey('historial_uso_cierre_${uso.id}'),
                                style: TextStyle(fontSize: 12, color: atenue),
                              ),
                          ],
                        ),
                ),
                DataCell(
                  Text(switch (uso.duracion) {
                    final duracion? => formatearDuracion(duracion),
                    null => '—',
                  }),
                ),
              ],
            ),
        ],
      ),
    );
  }
}

/// Estado "En curso", con el mismo estilo de chip que el estado de equipos e
/// incidencias, en los colores del tema.
class _ChipEnCurso extends StatelessWidget {
  const _ChipEnCurso({super.key});

  @override
  Widget build(BuildContext context) {
    final colores = Theme.of(context).colorScheme;
    return Chip(
      label: const Text('En curso'),
      visualDensity: VisualDensity.compact,
      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
      backgroundColor: colores.tertiaryContainer,
      labelStyle: TextStyle(
        color: colores.onTertiaryContainer,
        fontWeight: FontWeight.w600,
      ),
      side: BorderSide.none,
    );
  }
}

/// HU-AL-04: acción de la fila. Mientras se envía muestra "Finalizando…".
class _BotonFinalizar extends StatelessWidget {
  const _BotonFinalizar({required this.provider, required this.uso});

  final HistorialUsoProvider provider;
  final Uso uso;

  @override
  Widget build(BuildContext context) {
    final finalizando = provider.estaFinalizando(uso.id);
    final alumno = uso.alumno?.nombre ?? 'Alumno ${uso.alumnoId}';
    // MergeSemantics: el lector anuncia el tooltip junto con el botón.
    return MergeSemantics(
      child: Tooltip(
        message: 'Finalizar uso de ${equipoDeUso(uso)} ($alumno)',
        child: FilledButton.tonalIcon(
          key: ValueKey('historial_uso_finalizar_${uso.id}'),
          style: FilledButton.styleFrom(
            // Compacto solo en horizontal: la densidad vertical compacta
            // reduciría el área táctil a 40 dp; así se conservan 48 dp.
            visualDensity: VisualDensity(
              horizontal: VisualDensity.compact.horizontal,
            ),
            tapTargetSize: MaterialTapTargetSize.padded,
          ),
          onPressed: finalizando
              ? null
              : () => _confirmarFinalizar(context, provider, uso),
          icon: finalizando
              ? SizedBox.square(
                  key: ValueKey('historial_uso_finalizando_${uso.id}'),
                  dimension: 16,
                  child: const CircularProgressIndicator(strokeWidth: 2),
                )
              : const Icon(Icons.stop_circle_outlined),
          label: Text(finalizando ? 'Finalizando…' : 'Finalizar'),
        ),
      ),
    );
  }
}

class _Paginacion extends StatelessWidget {
  const _Paginacion({required this.provider, required this.pagina});

  final HistorialUsoProvider provider;
  final PaginaHistorialUso pagina;

  @override
  Widget build(BuildContext context) {
    final registros = pagina.total == 1 ? 'registro' : 'registros';
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
      child: Row(
        children: [
          IconButton(
            key: const Key('historial_uso_anterior'),
            tooltip: 'Página anterior',
            icon: const Icon(Icons.chevron_left),
            onPressed: pagina.hayAnterior
                ? () => provider.irAPagina(pagina.pagina - 1)
                : null,
          ),
          Expanded(
            child: Text(
              'Página ${pagina.pagina} de ${pagina.totalPaginas} · '
              '${pagina.total} $registros',
              key: const Key('historial_uso_pagina'),
              textAlign: TextAlign.center,
            ),
          ),
          IconButton(
            key: const Key('historial_uso_siguiente'),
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

String _dos(int numero) => numero.toString().padLeft(2, '0');

/// Fechas del servidor (UTC) en la hora local del dispositivo.
String _fecha(DateTime valor) {
  final local = valor.toLocal();
  return '${_dos(local.day)}/${_dos(local.month)}/${local.year}';
}

String _hora(DateTime valor) {
  final local = valor.toLocal();
  return '${_dos(local.hour)}:${_dos(local.minute)}';
}

/// Si terminó otro día, lo indica.
String _finConFecha(DateTime inicio, DateTime fin) {
  final a = inicio.toLocal();
  final b = fin.toLocal();
  final mismoDia = a.year == b.year && a.month == b.month && a.day == b.day;
  return mismoDia ? _hora(fin) : '${_hora(fin)} (${_fecha(fin)})';
}

/// HU-AL-04: cómo terminó, si no lo finalizó el alumno.
String? cierreParaAdmin(Uso uso) => switch (uso.cierre) {
  CierreUso.admin when uso.cerradoPor != null =>
    'Finalizado por ${uso.cerradoPor}',
  _ => etiquetaCierre(uso),
};

/// HU-AL-04: confirma antes de cerrar el uso de un alumno.
Future<void> _confirmarFinalizar(
  BuildContext context,
  HistorialUsoProvider provider,
  Uso uso,
) async {
  final alumno = uso.alumno?.nombre ?? 'El alumno';
  final equipo = equipoDeUso(uso);
  final confirmado = await showDialog<bool>(
    context: context,
    builder: (dialogo) => AlertDialog(
      key: const Key('historial_uso_finalizar_dialogo'),
      title: const Text('Finalizar uso'),
      content: Text(
        'El uso de $equipo terminará ahora. Si $alumno sigue en el equipo, '
        'tendrá que escanear su QR de nuevo.',
      ),
      actions: [
        TextButton(
          key: const Key('historial_uso_finalizar_cancelar'),
          onPressed: () => Navigator.of(dialogo).pop(false),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          key: const Key('historial_uso_finalizar_aceptar'),
          onPressed: () => Navigator.of(dialogo).pop(true),
          child: const Text('Finalizar'),
        ),
      ],
    ),
  );
  if (confirmado != true || !context.mounted) return;
  final mensajes = ScaffoldMessenger.of(context);
  final mensaje = await provider.finalizarUso(uso);
  mensajes
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        key: const Key('historial_uso_finalizar_mensaje'),
        content: Text(mensaje),
      ),
    );
}

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../../dominio/estadisticas.dart';
import '../../../../dominio/periodo_estadisticas.dart';
import '../../../../dominio/permiso.dart';
import '../../../../presentacion/acceso/ruta_protegida.dart';
import '../../../../presentacion/widgets/estado_vacio.dart';
import '../../../auth/presentation/providers/auth_provider.dart';
import '../../../incidencias/presentation/widgets/filtros_incidencias.dart'
    show SelectorRango, elegirRango;
import '../../../incidencias/presentation/widgets/vista_consulta.dart';
import '../../domain/repositories/estadisticas_repository.dart';
import '../../domain/usecases/consultar_dashboard_usecase.dart';
import '../providers/estadisticas_provider.dart';

/// Colores de cada estado, como en las listas de incidencias.
const _colorPendiente = Colors.orange;
const _colorEnAtencion = Colors.blue;
const _colorResuelta = Colors.green;

/// HU-AD-10: estadísticas de incidencias y uso de equipos por periodo.
class EstadisticasScreen extends StatelessWidget {
  const EstadisticasScreen({
    super.key,
    this.selectorRango = elegirRango,
    this.reloj = DateTime.now,
  });

  static Route<void> ruta() => MaterialPageRoute<void>(
    builder: (context) {
      final sesion = context.watch<AuthProvider>().session;
      return RutaProtegida(
        sesion: sesion,
        permiso: Permiso.consultarEstadisticas,
        child: EstadisticasScreen(key: ValueKey(sesion?.usuarioId)),
      );
    },
  );

  final SelectorRango selectorRango;
  final DateTime Function() reloj;

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider(
      create: (context) => EstadisticasProvider(
        consultar: ConsultarDashboardUseCase(
          context.read<EstadisticasRepository>(),
        ),
        reloj: reloj,
      )..cargar(),
      child: Builder(
        builder: (context) {
          final provider = context.watch<EstadisticasProvider>();
          return Scaffold(
            appBar: AppBar(title: const Text('Estadísticas')),
            body: Column(
              children: [
                _Periodos(provider: provider, selectorRango: selectorRango),
                Expanded(
                  child: VistaConsulta<Dashboard>(
                    provider: provider,
                    prefijo: 'estadisticas',
                    tituloError: 'No se pudieron consultar las estadísticas',
                    contenido: (datos) => _Contenido(datos: datos),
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

class _Periodos extends StatelessWidget {
  const _Periodos({required this.provider, required this.selectorRango});

  final EstadisticasProvider provider;
  final SelectorRango selectorRango;

  @override
  Widget build(BuildContext context) {
    final periodo = provider.periodo;
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              for (final tipo in TipoPeriodo.values)
                ChoiceChip(
                  key: ValueKey('estadisticas_periodo_${tipo.name}'),
                  label: Text(tipo.etiqueta),
                  selected: periodo.tipo == tipo,
                  onSelected: (_) async {
                    if (tipo != TipoPeriodo.personalizado) {
                      provider.elegir(tipo);
                      return;
                    }
                    final rango = await selectorRango(
                      context,
                      DateTimeRange(
                        start: periodo.desde,
                        end: periodo.ultimoDia,
                      ),
                    );
                    if (rango != null) {
                      provider.elegirRango(rango.start, rango.end);
                    }
                  },
                ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            periodo.rango,
            key: const Key('estadisticas_rango'),
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ],
      ),
    );
  }
}

class _Contenido extends StatelessWidget {
  const _Contenido({required this.datos});

  final Dashboard datos;

  @override
  Widget build(BuildContext context) {
    if (datos.vacio) {
      return const AvisoDesplazable(
        key: Key('estadisticas_vacio'),
        icono: Icons.insights,
        titulo: 'Sin datos en este periodo',
        mensaje: 'No hubo incidencias ni usos de equipos. Elige otro periodo.',
      );
    }
    final incidencias = datos.incidencias;
    final promedio = datos.promedioResolucion;
    final porLaboratorio = datos.porLaboratorio;
    final maximoLaboratorio = porLaboratorio.isEmpty
        ? 0
        : porLaboratorio.first.conteo.total;
    final maximoEstado = [
      incidencias.pendientes,
      incidencias.enAtencion,
      incidencias.resueltas,
    ].reduce((a, b) => a > b ? a : b);
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 24),
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            _Tarjeta(
              clave: 'incidencias',
              icono: Icons.report_problem_outlined,
              titulo: 'Incidencias',
              valor: '${incidencias.total}',
            ),
            _Tarjeta(
              clave: 'abiertas',
              icono: Icons.pending_actions,
              titulo: 'Abiertas',
              valor: '${incidencias.abiertas}',
            ),
            _Tarjeta(
              clave: 'resueltas',
              icono: Icons.task_alt,
              titulo: 'Resueltas',
              valor: '${incidencias.resueltas}',
            ),
            _Tarjeta(
              clave: 'promedio',
              icono: Icons.timer_outlined,
              titulo: 'Tiempo promedio de resolución',
              valor: promedio == null ? '—' : formatearDuracion(promedio),
              detalle: promedio == null
                  ? 'Sin incidencias resueltas'
                  : _cuenta(datos.resueltasConTiempo, 'resuelta', 'resueltas'),
            ),
            _Tarjeta(
              clave: 'usos',
              icono: Icons.computer,
              titulo: 'Usos de equipos',
              valor: '${datos.usos}',
              detalle: datos.usosEnCurso == 0
                  ? null
                  : '${datos.usosEnCurso} en curso',
            ),
            _Tarjeta(
              clave: 'tiempo_uso',
              icono: Icons.schedule,
              titulo: 'Tiempo de uso',
              valor: formatearHoras(datos.tiempoDeUso),
              detalle: 'De los usos terminados',
            ),
          ],
        ),
        const _Titulo('Incidencias por estado'),
        _Barra(
          clave: 'estado_pendientes',
          etiqueta: 'Pendientes',
          valor: incidencias.pendientes,
          maximo: maximoEstado,
          color: _colorPendiente,
        ),
        _Barra(
          clave: 'estado_en_atencion',
          etiqueta: 'En atención',
          valor: incidencias.enAtencion,
          maximo: maximoEstado,
          color: _colorEnAtencion,
        ),
        _Barra(
          clave: 'estado_resueltas',
          etiqueta: 'Resueltas',
          valor: incidencias.resueltas,
          maximo: maximoEstado,
          color: _colorResuelta,
        ),
        const _Titulo('Incidencias por laboratorio'),
        if (porLaboratorio.isEmpty)
          const EstadoVacio.enLinea('Sin incidencias en este periodo')
        else ...[
          const _Leyenda(),
          for (final (i, fila) in porLaboratorio.indexed)
            _BarraLaboratorio(
              key: ValueKey('estadisticas_laboratorio_$i'),
              fila: fila,
              maximo: maximoLaboratorio,
            ),
        ],
        const _Titulo('Equipos con más incidencias'),
        if (datos.equiposConMasIncidencias.isEmpty)
          const EstadoVacio.enLinea('Sin incidencias en este periodo')
        else
          for (final (i, fila) in datos.equiposConMasIncidencias.indexed)
            _FilaEquipo(
              key: ValueKey('estadisticas_mas_incidencias_${fila.equipo.id}'),
              posicion: i + 1,
              equipo: fila.equipo,
              valor: _cuenta(fila.total, 'incidencia', 'incidencias'),
            ),
        const _Titulo('Equipos más usados'),
        if (datos.equiposMasUsados.isEmpty)
          const EstadoVacio.enLinea('Sin usos en este periodo')
        else
          for (final (i, fila) in datos.equiposMasUsados.indexed)
            _FilaEquipo(
              key: ValueKey('estadisticas_mas_usados_${fila.equipo.id}'),
              posicion: i + 1,
              equipo: fila.equipo,
              valor:
                  '${_cuenta(fila.usos, 'uso', 'usos')} · '
                  '${formatearHoras(fila.tiempo)}',
            ),
      ],
    );
  }
}

/// Alto de una tarjeta con título de dos líneas y detalle.
const double _altoTarjeta = 140;

String _cuenta(int cantidad, String singular, String plural) =>
    '$cantidad ${cantidad == 1 ? singular : plural}';

/// Proporción de una barra; sin máximo, vacía.
double _proporcion(int valor, int maximo) =>
    maximo <= 0 ? 0 : (valor / maximo).clamp(0, 1).toDouble();

class _Tarjeta extends StatelessWidget {
  const _Tarjeta({
    required this.clave,
    required this.icono,
    required this.titulo,
    required this.valor,
    this.detalle,
  });

  final String clave;
  final IconData icono;
  final String titulo;
  final String valor;
  final String? detalle;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    // Altura mínima común: un título de dos líneas o un detalle no hacen
    // que una tarjeta sobresalga de las demás. Si el texto crece, crece.
    return ConstrainedBox(
      constraints: const BoxConstraints.tightFor(width: 160)
          .copyWith(minHeight: _altoTarjeta),
      child: Card(
        key: ValueKey('estadisticas_tarjeta_$clave'),
        margin: EdgeInsets.zero,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(icono, color: tema.colorScheme.primary),
              const SizedBox(height: 8),
              Text(valor, style: tema.textTheme.headlineSmall),
              Text(titulo, style: tema.textTheme.bodySmall),
              if (detalle case final texto?)
                Text(
                  texto,
                  style: tema.textTheme.bodySmall?.copyWith(
                    color: tema.colorScheme.onSurfaceVariant,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Titulo extends StatelessWidget {
  const _Titulo(this.texto);

  final String texto;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 24, bottom: 8),
    child: Text(texto, style: Theme.of(context).textTheme.titleMedium),
  );
}

class _Barra extends StatelessWidget {
  const _Barra({
    required this.clave,
    required this.etiqueta,
    required this.valor,
    required this.maximo,
    required this.color,
  });

  final String clave;
  final String etiqueta;
  final int valor;
  final int maximo;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          SizedBox(width: 96, child: Text(etiqueta)),
          Expanded(
            child: Align(
              alignment: Alignment.centerLeft,
              child: FractionallySizedBox(
                key: ValueKey('estadisticas_barra_$clave'),
                widthFactor: _proporcion(valor, maximo),
                child: Container(
                  height: 16,
                  decoration: BoxDecoration(
                    color: color,
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
              ),
            ),
          ),
          SizedBox(
            width: 40,
            child: Text(
              '$valor',
              key: ValueKey('estadisticas_valor_$clave'),
              textAlign: TextAlign.end,
            ),
          ),
        ],
      ),
    );
  }
}

class _Leyenda extends StatelessWidget {
  const _Leyenda();

  @override
  Widget build(BuildContext context) {
    Widget punto(Color color, String texto) => Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(width: 10, height: 10, color: color),
        const SizedBox(width: 4),
        Text(texto, style: Theme.of(context).textTheme.bodySmall),
      ],
    );
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Wrap(
        spacing: 12,
        children: [
          punto(_colorPendiente, 'Pendientes'),
          punto(_colorEnAtencion, 'En atención'),
          punto(_colorResuelta, 'Resueltas'),
        ],
      ),
    );
  }
}

/// Barra del total del laboratorio, dividida por estado.
class _BarraLaboratorio extends StatelessWidget {
  const _BarraLaboratorio({
    super.key,
    required this.fila,
    required this.maximo,
  });

  final IncidenciasDeLaboratorio fila;
  final int maximo;

  @override
  Widget build(BuildContext context) {
    final conteo = fila.conteo;
    final partes = [
      (conteo.pendientes, _colorPendiente),
      (conteo.enAtencion, _colorEnAtencion),
      (conteo.resueltas, _colorResuelta),
    ];
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  fila.laboratorio ?? 'Sin laboratorio',
                  overflow: TextOverflow.ellipsis,
                  style: fila.laboratorio == null
                      ? const TextStyle(fontStyle: FontStyle.italic)
                      : null,
                ),
              ),
              Text(
                '${conteo.total} en total',
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Align(
            alignment: Alignment.centerLeft,
            child: FractionallySizedBox(
              widthFactor: _proporcion(conteo.total, maximo),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: SizedBox(
                  height: 16,
                  // stretch: un ColoredBox sin hijo toma el alto mínimo que
                  // le dejan; centrado, quedaba en 0 y la barra no se veía.
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (final (valor, color) in partes)
                        if (valor > 0)
                          Expanded(
                            flex: valor,
                            child: ColoredBox(color: color),
                          ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 2),
          Text(
            [
              _cuenta(conteo.pendientes, 'pendiente', 'pendientes'),
              '${conteo.enAtencion} en atención',
              _cuenta(conteo.resueltas, 'resuelta', 'resueltas'),
            ].join(' · '),
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}

class _FilaEquipo extends StatelessWidget {
  const _FilaEquipo({
    super.key,
    required this.posicion,
    required this.equipo,
    required this.valor,
  });

  final int posicion;
  final EquipoResumen equipo;
  final String valor;

  @override
  Widget build(BuildContext context) {
    final atenue = Theme.of(context).colorScheme.onSurfaceVariant;
    final detalle = [
      equipo.nombre,
      equipo.laboratorio ?? 'Sin laboratorio',
      if (!equipo.activo) 'Dado de baja',
    ].join(' · ');
    return ListTile(
      contentPadding: EdgeInsets.zero,
      dense: true,
      leading: CircleAvatar(radius: 14, child: Text('$posicion')),
      title: Text(equipo.codigo),
      subtitle: Text(detalle, style: TextStyle(color: atenue)),
      trailing: Text(valor),
    );
  }
}

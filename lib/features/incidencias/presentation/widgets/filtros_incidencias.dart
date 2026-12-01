import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import '../../../../dominio/filtro_incidencias.dart';
import '../../../../dominio/incidencia.dart';
import '../providers/incidencias_soporte_provider.dart';

/// Elige un rango de días; `null` si se cancela.
typedef SelectorRango = Future<DateTimeRange?> Function(
  BuildContext context,
  DateTimeRange? actual,
);

Future<DateTimeRange?> elegirRango(
  BuildContext context,
  DateTimeRange? actual,
) {
  final hoy = DateUtils.dateOnly(DateTime.now());
  return showDateRangePicker(
    context: context,
    firstDate: DateTime(2020),
    lastDate: hoy,
    initialDateRange: actual,
    builder: (context, child) => Localizations.override(
      context: context,
      locale: const Locale('es'),
      delegates: GlobalMaterialLocalizations.delegates,
      child: child,
    ),
  );
}

/// HU-ST-02: filtros por estado, laboratorio y fecha.
class FiltrosIncidencias extends StatelessWidget {
  const FiltrosIncidencias({
    super.key,
    required this.provider,
    this.selectorRango = elegirRango,
  });

  final IncidenciasSoporteProvider provider;
  final SelectorRango selectorRango;

  @override
  Widget build(BuildContext context) {
    final filtro = provider.filtro;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                child: _Selector<EstadoIncidencia>(
                  llave: 'incidencias_filtro_estado',
                  etiqueta: 'Estado',
                  valor: filtro.estado,
                  opciones: EstadoIncidencia.values,
                  texto: (estado) => estado.etiqueta,
                  alCambiar: (estado) =>
                      provider.filtrar(filtro.conEstado(estado)),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _Selector<String>(
                  llave: 'incidencias_filtro_laboratorio',
                  etiqueta: 'Laboratorio',
                  valor: filtro.laboratorio,
                  opciones: provider.laboratorios,
                  texto: (laboratorio) => laboratorio,
                  alCambiar: (laboratorio) =>
                      provider.filtrar(filtro.conLaboratorio(laboratorio)),
                ),
              ),
            ],
          ),
          Row(
            children: [
              Expanded(
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton.icon(
                    key: const Key('incidencias_filtro_fechas'),
                    onPressed: () => _elegirFechas(context, filtro),
                    icon: const Icon(Icons.date_range),
                    label: Text(_rango(filtro)),
                  ),
                ),
              ),
              if (!filtro.vacio)
                TextButton(
                  key: const Key('incidencias_limpiar_filtros'),
                  onPressed: provider.limpiarFiltros,
                  child: const Text('Limpiar'),
                ),
            ],
          ),
        ],
      ),
    );
  }

  Future<void> _elegirFechas(
    BuildContext context,
    FiltroIncidencias filtro,
  ) async {
    final desde = filtro.desde;
    final hasta = filtro.hasta;
    final rango = await selectorRango(
      context,
      desde == null || hasta == null
          ? null
          : DateTimeRange(start: desde, end: hasta),
    );
    if (rango == null || !context.mounted) return;
    // El filtro vigente, por si cambió mientras se elegía.
    await provider.filtrar(provider.filtro.conFechas(rango.start, rango.end));
  }

  String _rango(FiltroIncidencias filtro) {
    final desde = filtro.desde;
    final hasta = filtro.hasta;
    if (desde == null || hasta == null) return 'Cualquier fecha';
    String dia(DateTime fecha) =>
        '${'${fecha.day}'.padLeft(2, '0')}/'
        '${'${fecha.month}'.padLeft(2, '0')}/${fecha.year}';
    return DateUtils.isSameDay(desde, hasta)
        ? dia(desde)
        : '${dia(desde)} - ${dia(hasta)}';
  }
}

class _Selector<T> extends StatelessWidget {
  const _Selector({
    required this.llave,
    required this.etiqueta,
    required this.valor,
    required this.opciones,
    required this.texto,
    required this.alCambiar,
  });

  final String llave;
  final String etiqueta;
  final T? valor;
  final List<T> opciones;
  final String Function(T) texto;
  final ValueChanged<T?> alCambiar;

  @override
  Widget build(BuildContext context) {
    return InputDecorator(
      decoration: InputDecoration(
        labelText: etiqueta,
        border: const OutlineInputBorder(),
        contentPadding: const EdgeInsets.symmetric(horizontal: 12),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<T?>(
          key: Key(llave),
          isExpanded: true,
          value: valor,
          items: [
            DropdownMenuItem<T?>(child: const Text('Todos')),
            for (final opcion in opciones)
              DropdownMenuItem<T?>(
                value: opcion,
                child: Text(texto(opcion), overflow: TextOverflow.ellipsis),
              ),
          ],
          onChanged: alCambiar,
        ),
      ),
    );
  }
}

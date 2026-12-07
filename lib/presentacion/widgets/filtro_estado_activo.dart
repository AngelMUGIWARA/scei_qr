import 'package:flutter/material.dart';

/// Opciones del filtro, con el valor de `activo` que representan.
enum OpcionEstadoActivo {
  todos('Todos', null),
  activos('Activos', true),
  inactivos('Inactivos', false);

  const OpcionEstadoActivo(this.etiqueta, this.activo);

  final String etiqueta;
  final bool? activo;

  static OpcionEstadoActivo de(bool? activo) =>
      values.firstWhere((opcion) => opcion.activo == activo);
}

/// Filtro Todos / Activos / Inactivos de las listas del administrador, como
/// control segmentado a todo el ancho.
class FiltroEstadoActivo extends StatelessWidget {
  const FiltroEstadoActivo({
    super.key,
    required this.activo,
    required this.alCambiar,
    this.claveOpcion,
  });

  /// `null`: todos.
  final bool? activo;
  final ValueChanged<bool?> alCambiar;

  /// Clave de la etiqueta de cada opción, para ubicarla o tocarla.
  final Key Function(OpcionEstadoActivo opcion)? claveOpcion;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      child: SegmentedButton<OpcionEstadoActivo>(
        showSelectedIcon: false,
        segments: [
          for (final opcion in OpcionEstadoActivo.values)
            ButtonSegment(
              value: opcion,
              label: Text(opcion.etiqueta, key: claveOpcion?.call(opcion)),
            ),
        ],
        selected: {OpcionEstadoActivo.de(activo)},
        onSelectionChanged: (seleccion) => alCambiar(seleccion.first.activo),
      ),
    );
  }
}

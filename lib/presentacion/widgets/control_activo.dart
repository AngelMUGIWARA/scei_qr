import 'package:flutter/material.dart';

/// Interruptor compartido para activar o desactivar un registro en las
/// listas de administración (técnicos, alumnos, equipos).
///
/// Solo presenta el estado: la confirmación, si la hay, la decide la
/// pantalla en [onChanged]. Mientras [cargando] es verdadero muestra un
/// indicador de progreso en lugar del interruptor.
class ControlActivo extends StatelessWidget {
  const ControlActivo({
    super.key,
    required this.activo,
    required this.onChanged,
    this.cargando = false,
    this.switchKey,
    this.cargandoKey,
    this.tooltip,
  });

  final bool activo;

  /// `null` deshabilita el interruptor.
  final ValueChanged<bool>? onChanged;
  final bool cargando;

  /// Key del [Switch] (los tests lo buscan y lo tocan por ella).
  final Key? switchKey;

  /// Key del indicador de progreso.
  final Key? cargandoKey;
  final String? tooltip;

  @override
  Widget build(BuildContext context) {
    if (cargando) {
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14),
        child: SizedBox(
          key: cargandoKey,
          height: 20,
          width: 20,
          child: const CircularProgressIndicator(strokeWidth: 2),
        ),
      );
    }

    final interruptor = Switch(
      key: switchKey,
      value: activo,
      onChanged: onChanged,
    );
    final mensaje = tooltip;
    if (mensaje == null) return interruptor;
    return Tooltip(message: mensaje, child: interruptor);
  }
}

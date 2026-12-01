import 'package:flutter/material.dart';

import '../../../../dominio/incidencia.dart';

/// Estado de una incidencia. El texto siempre acompaña al color.
class ChipEstado extends StatelessWidget {
  const ChipEstado({super.key, required this.estado});

  final EstadoIncidencia estado;

  @override
  Widget build(BuildContext context) {
    final color = switch (estado) {
      EstadoIncidencia.pendiente => Colors.orange,
      EstadoIncidencia.enAtencion => Colors.blue,
      EstadoIncidencia.resuelta => Colors.green,
    };
    return Chip(
      label: Text(estado.etiqueta),
      visualDensity: VisualDensity.compact,
      backgroundColor: color.withValues(alpha: 0.15),
      labelStyle: TextStyle(color: color.shade900, fontWeight: FontWeight.w600),
      side: BorderSide.none,
    );
  }
}

/// Fechas del servidor (UTC) en la hora local del dispositivo.
String fechaHoraReporte(DateTime valor) {
  final local = valor.toLocal();
  String dos(int numero) => numero.toString().padLeft(2, '0');
  return '${dos(local.day)}/${dos(local.month)}/${local.year} '
      '${dos(local.hour)}:${dos(local.minute)}';
}

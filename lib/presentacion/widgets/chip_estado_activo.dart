import 'package:flutter/material.dart';

/// Etiqueta compartida con el estado de un registro en las listas de
/// administración. Por defecto dice "Activo" o "Inactivo"; cada pantalla
/// puede usar su propio texto (p. ej. alumnos: "Activa").
class ChipEstadoActivo extends StatelessWidget {
  const ChipEstadoActivo({
    super.key,
    required this.activo,
    this.etiquetaActivo = 'Activo',
    this.etiquetaInactivo = 'Inactivo',
  });

  final bool activo;
  final String etiquetaActivo;
  final String etiquetaInactivo;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final fondo = activo
        ? colorScheme.primaryContainer
        : colorScheme.surfaceContainerHighest;
    final texto = activo
        ? colorScheme.onPrimaryContainer
        : colorScheme.onSurfaceVariant;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
      decoration: BoxDecoration(
        color: fondo,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(
        activo ? etiquetaActivo : etiquetaInactivo,
        style: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w600,
          color: texto,
        ),
      ),
    );
  }
}

import 'package:flutter/material.dart';

/// Encabezado fijo de una sección del menú (no se colapsa).
class EncabezadoSeccion extends StatelessWidget {
  const EncabezadoSeccion({super.key, required this.titulo});

  final String titulo;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    return Semantics(
      header: true,
      child: Padding(
        key: ValueKey('menu_seccion_$titulo'),
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
        child: Text(
          titulo,
          style: tema.textTheme.titleSmall?.copyWith(
            color: tema.colorScheme.primary,
            fontWeight: FontWeight.bold,
          ),
        ),
      ),
    );
  }
}

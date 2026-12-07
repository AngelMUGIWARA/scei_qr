import 'package:flutter/material.dart';

/// Botón de editar de las listas del administrador, siempre con el color
/// primario del tema (dentro o fuera de un `ListTile`).
class BotonEditar extends StatelessWidget {
  const BotonEditar({super.key, required this.tooltip, this.onPressed});

  final String tooltip;

  /// `null` lo deshabilita.
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return IconButton(
      tooltip: tooltip,
      color: Theme.of(context).colorScheme.primary,
      icon: const Icon(Icons.edit_outlined),
      onPressed: onPressed,
    );
  }
}

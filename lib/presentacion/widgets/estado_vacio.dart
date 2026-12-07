import 'package:flutter/material.dart';

/// Aviso de que no hay nada que mostrar: sin datos, sin resultados o error.
///
/// - Por defecto, centrado en el espacio disponible.
/// - [desplazable]: dentro de una lista que siempre se desliza, para poder
///   actualizar con `RefreshIndicator`.
/// - [EstadoVacio.enLinea]: solo el texto, dentro de una tarjeta o sección.
class EstadoVacio extends StatelessWidget {
  const EstadoVacio({
    super.key,
    required IconData this.icono,
    required this.titulo,
    required String this.mensaje,
    this.accion,
    this.desplazable = false,
  });

  const EstadoVacio.enLinea(this.titulo, {super.key})
    : icono = null,
      mensaje = null,
      accion = null,
      desplazable = false;

  final IconData? icono;
  final String titulo;
  final String? mensaje;
  final Widget? accion;
  final bool desplazable;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final icono = this.icono;
    final mensaje = this.mensaje;
    if (icono == null || mensaje == null) {
      return Text(
        titulo,
        style: TextStyle(color: tema.colorScheme.onSurfaceVariant),
      );
    }
    final contenido = [
      Icon(icono, size: 64, color: tema.colorScheme.outline),
      const SizedBox(height: 16),
      Text(
        titulo,
        textAlign: TextAlign.center,
        style: tema.textTheme.titleMedium,
      ),
      const SizedBox(height: 8),
      Text(mensaje, textAlign: TextAlign.center),
      if (accion != null) ...[
        const SizedBox(height: 16),
        Center(child: accion),
      ],
    ];
    if (desplazable) {
      return ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 48),
        children: contenido,
      );
    }
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(mainAxisSize: MainAxisSize.min, children: contenido),
      ),
    );
  }
}

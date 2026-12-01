import 'package:flutter/material.dart';

import '../providers/consulta_provider.dart';

/// Estados comunes de una consulta que se actualiza deslizando: carga, error
/// con reintento y aviso si falla una actualización.
class VistaConsulta<T> extends StatelessWidget {
  const VistaConsulta({
    super.key,
    required this.provider,
    required this.prefijo,
    required this.tituloError,
    required this.contenido,
  });

  final ConsultaProvider<T> provider;

  /// Prefijo de las claves de los widgets.
  final String prefijo;
  final String tituloError;

  /// Debe ser desplazable, para poder deslizar y actualizar.
  final Widget Function(T datos) contenido;

  @override
  Widget build(BuildContext context) {
    return RefreshIndicator(
      onRefresh: provider.cargar,
      child: switch (provider.status) {
        ConsultaStatus.cargando => Center(
          child: CircularProgressIndicator(key: Key('${prefijo}_cargando')),
        ),
        ConsultaStatus.error => AvisoDesplazable(
          key: Key('${prefijo}_error'),
          icono: Icons.cloud_off,
          titulo: tituloError,
          mensaje: provider.mensaje ?? '',
          accion: FilledButton.tonal(
            key: Key('${prefijo}_reintentar'),
            onPressed: provider.cargar,
            child: const Text('Reintentar'),
          ),
        ),
        ConsultaStatus.listo => Column(
          children: [
            if (provider.mensaje != null)
              _Banner(
                key: Key('${prefijo}_error_banner'),
                mensaje: provider.mensaje!,
              ),
            Expanded(child: contenido(provider.datos as T)),
          ],
        ),
      },
    );
  }
}

class _Banner extends StatelessWidget {
  const _Banner({super.key, required this.mensaje});

  final String mensaje;

  @override
  Widget build(BuildContext context) {
    final colores = Theme.of(context).colorScheme;
    return Container(
      width: double.infinity,
      color: colores.errorContainer,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Text(mensaje, style: TextStyle(color: colores.onErrorContainer)),
    );
  }
}

/// Aviso a pantalla completa en el que también se puede deslizar.
class AvisoDesplazable extends StatelessWidget {
  const AvisoDesplazable({
    super.key,
    required this.icono,
    required this.titulo,
    required this.mensaje,
    this.accion,
  });

  final IconData icono;
  final String titulo;
  final String mensaje;
  final Widget? accion;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 48),
      children: [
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
      ],
    );
  }
}

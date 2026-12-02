import 'package:flutter/material.dart';

import '../providers/detalle_incidencia_provider.dart';

/// HU-ST-04: tomar la incidencia y avisar del resultado.
class BarraTomar extends StatelessWidget {
  const BarraTomar({
    super.key,
    required this.provider,
    required this.permitido,
  });

  final DetalleIncidenciaProvider provider;

  /// La sesión puede atender incidencias.
  final bool permitido;

  @override
  Widget build(BuildContext context) {
    final colores = Theme.of(context).colorScheme;
    final aviso = provider.aviso;
    final disponible =
        permitido &&
        !provider.tomada &&
        (provider.datos?.sePuedeTomar ?? false);
    if (!disponible && aviso == null && !provider.tomada) {
      return const SizedBox.shrink();
    }

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (aviso != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text(
                  aviso,
                  key: const Key('tomar_aviso'),
                  style: TextStyle(color: colores.error),
                ),
              ),
            if (provider.tomada)
              const Text(
                'La incidencia quedó asignada a ti.',
                key: Key('tomar_confirmacion'),
                textAlign: TextAlign.center,
              ),
            if (disponible)
              FilledButton.icon(
                key: const Key('tomar_boton'),
                onPressed: provider.tomando ? null : () => _confirmar(context),
                icon: provider.tomando
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.assignment_ind_outlined),
                label: const Text('Tomar incidencia'),
              ),
          ],
        ),
      ),
    );
  }

  Future<void> _confirmar(BuildContext context) async {
    final aceptada = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('¿Tomar la incidencia?'),
        content: const Text('Quedará asignada a ti y pasará a "En atención".'),
        actions: [
          TextButton(
            key: const Key('tomar_cancelar'),
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            key: const Key('tomar_confirmar'),
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Tomar'),
          ),
        ],
      ),
    );
    if (aceptada == true && context.mounted) await provider.tomar();
  }
}

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../providers/sincronizacion_usos_provider.dart';

/// HU-AL-03: informa al alumno de sus registros sin enviar (con opción de
/// reintentar sin volver a escanear) y de los que el servidor rechazó.
class UsosPendientesCard extends StatelessWidget {
  const UsosPendientesCard({super.key});

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<SincronizacionUsosProvider?>();
    if (provider == null) return const SizedBox.shrink();

    final error = provider.error;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (provider.pendientes.isNotEmpty || error != null)
          Card(
            key: const Key('usos_pendientes_card'),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    provider.pendientes.isEmpty
                        ? 'Registros de uso'
                        : 'Uso pendiente de sincronizar',
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 8),
                  for (final pendiente in provider.pendientes)
                    Text(pendiente.equipoIdentificador),
                  if (error != null) ...[
                    const SizedBox(height: 8),
                    Text(
                      error,
                      key: const Key('usos_pendientes_error'),
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.error,
                      ),
                    ),
                  ],
                  const SizedBox(height: 12),
                  FilledButton.tonalIcon(
                    key: const Key('usos_pendientes_reintentar'),
                    onPressed: provider.sincronizando
                        ? null
                        : provider.sincronizar,
                    icon: const Icon(Icons.refresh),
                    label: Text(
                      provider.sincronizando ? 'Enviando…' : 'Reintentar',
                    ),
                  ),
                ],
              ),
            ),
          ),
        if (provider.descartados.isNotEmpty)
          Card(
            key: const Key('usos_pendientes_descartados'),
            color: Theme.of(context).colorScheme.errorContainer,
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text(
                    'No se pudo registrar el uso',
                    style: TextStyle(fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 8),
                  for (final descartado in provider.descartados)
                    Text(
                      '${descartado.pendiente.equipoIdentificador}: '
                      '${descartado.motivo}',
                    ),
                  Align(
                    alignment: Alignment.centerRight,
                    child: TextButton(
                      key: const Key('usos_pendientes_entendido'),
                      onPressed: provider.descartarAvisos,
                      child: const Text('Entendido'),
                    ),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

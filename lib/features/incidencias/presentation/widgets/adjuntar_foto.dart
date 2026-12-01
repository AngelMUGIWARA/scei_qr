import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../domain/selector_foto.dart';
import '../providers/reportar_incidencia_provider.dart';

/// HU-AL-08: adjuntar, cambiar o quitar la foto del reporte.
class AdjuntarFoto extends StatelessWidget {
  const AdjuntarFoto({super.key, required this.habilitado});

  final bool habilitado;

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<ReportarIncidenciaProvider>();
    final foto = provider.foto;
    final error = provider.errorFoto;
    final activo = habilitado && !provider.obteniendoFoto;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Foto (opcional)', style: Theme.of(context).textTheme.labelLarge),
        if (foto != null) ...[
          const SizedBox(height: 8),
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: Image.memory(
              foto.bytes,
              key: const Key('reporte_foto_miniatura'),
              height: 160,
              fit: BoxFit.contain,
              semanticLabel: 'Foto adjunta al reporte',
              errorBuilder: (_, _, _) => const SizedBox(
                height: 80,
                child: Center(child: Text('Vista previa no disponible')),
              ),
            ),
          ),
        ],
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            OutlinedButton.icon(
              key: const Key('reporte_foto_camara'),
              onPressed: activo
                  ? () => provider.adjuntarFoto(OrigenFoto.camara)
                  : null,
              icon: const Icon(Icons.photo_camera_outlined),
              label: Text(foto == null ? 'Tomar foto' : 'Tomar otra'),
            ),
            OutlinedButton.icon(
              key: const Key('reporte_foto_galeria'),
              onPressed: activo
                  ? () => provider.adjuntarFoto(OrigenFoto.galeria)
                  : null,
              icon: const Icon(Icons.photo_library_outlined),
              label: Text(foto == null ? 'Galería' : 'Elegir otra'),
            ),
            if (foto != null)
              TextButton.icon(
                key: const Key('reporte_foto_quitar'),
                onPressed: activo ? provider.quitarFoto : null,
                icon: const Icon(Icons.delete_outline),
                label: const Text('Quitar'),
              ),
          ],
        ),
        if (error != null) ...[
          const SizedBox(height: 8),
          Text(
            error,
            key: const Key('reporte_foto_error'),
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
          if (provider.permisoCamaraNegado)
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton(
                key: const Key('reporte_foto_ajustes'),
                onPressed: provider.abrirAjustes,
                child: const Text('Abrir Ajustes'),
              ),
            ),
        ],
        Text(
          'JPG, PNG o WEBP, hasta 5 MB.',
          style: Theme.of(context).textTheme.bodySmall,
        ),
      ],
    );
  }
}

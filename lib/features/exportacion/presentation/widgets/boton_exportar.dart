import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../../core/compartir/compartir_archivo.dart';
import '../../../../core/errors/app_exception.dart';
import '../../../../dominio/exportacion.dart';

/// HU-AD-11: ícono de la barra que pregunta PDF o CSV, genera el archivo con
/// los filtros vigentes y lo comparte.
class BotonExportar extends StatefulWidget {
  const BotonExportar({
    super.key,
    required this.prefijo,
    required this.habilitado,
    required this.exportar,
  });

  final String prefijo;

  /// Sin registros no hay nada que exportar.
  final bool habilitado;
  final Future<ArchivoExportado> Function(FormatoExportacion formato) exportar;

  @override
  State<BotonExportar> createState() => _BotonExportarState();
}

class _BotonExportarState extends State<BotonExportar> {
  bool _exportando = false;

  Future<void> _elegir() async {
    final formato = await showModalBottomSheet<FormatoExportacion>(
      context: context,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const ListTile(
              title: Text('Exportar lo filtrado'),
              subtitle: Text(
                'Incluye todos los registros que cumplen los filtros, '
                'no solo esta página.',
              ),
            ),
            ListTile(
              key: ValueKey('${widget.prefijo}_exportar_pdf'),
              leading: const Icon(Icons.picture_as_pdf),
              title: const Text('PDF'),
              subtitle: const Text('Para imprimir o compartir'),
              onTap: () => Navigator.pop(context, FormatoExportacion.pdf),
            ),
            ListTile(
              key: ValueKey('${widget.prefijo}_exportar_xlsx'),
              leading: const Icon(Icons.grid_on),
              title: const Text('Excel'),
              subtitle: const Text(
                'Con columnas ajustadas, para Excel u hojas de cálculo',
              ),
              onTap: () => Navigator.pop(context, FormatoExportacion.xlsx),
            ),
            ListTile(
              key: ValueKey('${widget.prefijo}_exportar_csv'),
              leading: const Icon(Icons.table_chart),
              title: const Text('CSV'),
              subtitle: const Text(
                'Datos sin formato, para importar en otros sistemas',
              ),
              onTap: () => Navigator.pop(context, FormatoExportacion.csv),
            ),
          ],
        ),
      ),
    );
    if (formato == null || !mounted) return;

    final compartir = context.read<CompartirArchivo>();
    final avisos = ScaffoldMessenger.of(context);
    setState(() => _exportando = true);
    String? error;
    try {
      final archivo = await widget.exportar(formato);
      await compartir.compartir(archivo);
    } on AppException catch (e) {
      error = e.message;
    } catch (_) {
      error = 'No se pudo exportar. Inténtalo de nuevo.';
    }
    if (mounted) setState(() => _exportando = false);
    if (error != null) {
      avisos.showSnackBar(
        SnackBar(
          key: ValueKey('${widget.prefijo}_exportar_error'),
          content: Text(error),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_exportando) {
      return Padding(
        key: ValueKey('${widget.prefijo}_exportando'),
        padding: const EdgeInsets.all(14),
        child: const SizedBox.square(
          dimension: 20,
          child: CircularProgressIndicator(strokeWidth: 2),
        ),
      );
    }
    return IconButton(
      key: ValueKey('${widget.prefijo}_exportar'),
      tooltip: 'Exportar a PDF o CSV',
      icon: const Icon(Icons.file_download_outlined),
      onPressed: widget.habilitado ? _elegir : null,
    );
  }
}

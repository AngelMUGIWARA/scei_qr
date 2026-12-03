// CAPA: DOMINIO — Archivos exportados por el administrador (HU-AD-11).

import 'dart:typed_data';

enum FormatoExportacion {
  pdf('PDF', 'application/pdf'),
  xlsx(
    'Excel',
    'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
  ),
  csv('CSV', 'text/csv');

  const FormatoExportacion(this.etiqueta, this.tipo);

  final String etiqueta;

  /// Tipo MIME, por si el servidor no lo indica.
  final String tipo;

  String get valorApi => name;
}

class ArchivoExportado {
  const ArchivoExportado({
    required this.bytes,
    required this.nombre,
    required this.tipo,
  });

  final Uint8List bytes;
  final String nombre;
  final String tipo;
}

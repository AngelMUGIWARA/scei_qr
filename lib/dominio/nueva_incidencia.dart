// CAPA: DOMINIO — Datos para crear una incidencia (HU-AL-06).
//
// El alumno no forma parte de los datos: lo asigna el servidor con el token.

import 'foto_adjunta.dart';
import 'incidencia.dart';

class NuevaIncidencia {
  const NuevaIncidencia({
    required this.equipoId,
    required this.tipo,
    required this.descripcion,
    required this.idempotencyKey,
    this.foto,
  });

  static const int maxDescripcion = 500;

  final int equipoId;

  /// Obligatorio: es nulo mientras el alumno no elige.
  final TipoProblema? tipo;

  final String descripcion;

  /// La misma en cada reintento, para no duplicar el reporte.
  final String idempotencyKey;

  /// HU-AL-08: opcional.
  final FotoAdjunta? foto;

  static String? validarTipo(TipoProblema? tipo) =>
      tipo == null ? 'Elige el tipo de problema.' : null;

  static String? validarDescripcion(String valor) {
    final texto = valor.trim();
    if (texto.isEmpty) return 'La descripción es obligatoria.';
    // Se cuenta igual que el servidor: un emoji puede ocupar varios.
    if (texto.runes.length > maxDescripcion) {
      return 'La descripción admite hasta $maxDescripcion caracteres.';
    }
    return null;
  }

  /// Primer error de los datos, o `null` si se puede enviar.
  String? get error =>
      validarTipo(tipo) ?? validarDescripcion(descripcion) ?? foto?.error;
}

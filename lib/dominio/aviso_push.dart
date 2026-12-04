// CAPA: DOMINIO — Notificación push de una incidencia (HU-AL-09, HU-ST-08) o
// del cierre de un uso (HU-AL-04).

/// A quién va y qué detalle abre al tocarla.
enum TipoAviso {
  /// Para el alumno: el detalle de su reporte (HU-AL-09).
  reporte,

  /// Para soporte: el detalle de la incidencia (HU-ST-08).
  incidencia,

  /// Para el alumno: su uso lo cerró el sistema o administración (HU-AL-04).
  /// No abre ningún detalle: actualiza su uso activo.
  uso,
}

class AvisoPush {
  const AvisoPush({
    required this.tipo,
    required this.incidenciaId,
    required this.usuarioId,
    this.titulo,
    this.cuerpo,
  });

  /// Lee los datos ocultos que manda el servidor; `null` si no son de una
  /// incidencia o vienen incompletos.
  static AvisoPush? deDatos(
    Map<String, dynamic> datos, {
    String? titulo,
    String? cuerpo,
  }) {
    final tipo = switch (datos['tipo']) {
      'reporte' => TipoAviso.reporte,
      'incidencia' => TipoAviso.incidencia,
      'uso' => TipoAviso.uso,
      _ => null,
    };
    final incidenciaId = tipo == TipoAviso.uso
        ? 0
        : int.tryParse('${datos['incidenciaId']}');
    final usuarioId = int.tryParse('${datos['usuarioId']}');
    if (tipo == null ||
        incidenciaId == null ||
        (tipo != TipoAviso.uso && incidenciaId < 1) ||
        usuarioId == null ||
        usuarioId < 1) {
      return null;
    }
    return AvisoPush(
      tipo: tipo,
      incidenciaId: incidenciaId,
      usuarioId: usuarioId,
      titulo: titulo,
      cuerpo: cuerpo,
    );
  }

  final TipoAviso tipo;

  /// 0 en los avisos de uso.
  final int incidenciaId;

  /// Destinatario: solo se abre con esa sesión.
  final int usuarioId;
  final String? titulo;
  final String? cuerpo;
}

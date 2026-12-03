// CAPA: DOMINIO — Periodo de las estadísticas del administrador (HU-AD-10).

enum TipoPeriodo {
  hoy('Hoy'),
  semana('7 días'),
  treintaDias('30 días'),
  esteMes('Este mes'),
  personalizado('Personalizado');

  const TipoPeriodo(this.etiqueta);

  final String etiqueta;
}

/// Días locales completos: [desde] se incluye y [hasta] (inicio del día
/// siguiente al último) no.
class PeriodoEstadisticas {
  const PeriodoEstadisticas._(this.tipo, this.desde, this.hasta);

  /// Un periodo que termina hoy, contado desde [ahora].
  factory PeriodoEstadisticas.de(TipoPeriodo tipo, DateTime ahora) {
    final hoy = DateTime(ahora.year, ahora.month, ahora.day);
    final manana = DateTime(hoy.year, hoy.month, hoy.day + 1);
    final desde = switch (tipo) {
      TipoPeriodo.hoy || TipoPeriodo.personalizado => hoy,
      // Hoy cuenta como uno de los días.
      TipoPeriodo.semana => DateTime(hoy.year, hoy.month, hoy.day - 6),
      TipoPeriodo.treintaDias => DateTime(hoy.year, hoy.month, hoy.day - 29),
      TipoPeriodo.esteMes => DateTime(hoy.year, hoy.month),
    };
    return PeriodoEstadisticas._(tipo, desde, manana);
  }

  /// Del primer al último día, ambos incluidos, en cualquier orden.
  factory PeriodoEstadisticas.personalizado(DateTime primero, DateTime ultimo) {
    final (a, b) = primero.isAfter(ultimo)
        ? (ultimo, primero)
        : (primero, ultimo);
    return PeriodoEstadisticas._(
      TipoPeriodo.personalizado,
      DateTime(a.year, a.month, a.day),
      DateTime(b.year, b.month, b.day + 1),
    );
  }

  /// Por defecto: los últimos 30 días.
  factory PeriodoEstadisticas.inicial(DateTime ahora) =>
      PeriodoEstadisticas.de(TipoPeriodo.treintaDias, ahora);

  final TipoPeriodo tipo;
  final DateTime desde;
  final DateTime hasta;

  /// Último día incluido.
  DateTime get ultimoDia => DateTime(hasta.year, hasta.month, hasta.day - 1);

  /// "03/12/2026" o "04/11/2026 – 03/12/2026".
  String get rango {
    final inicio = _fecha(desde);
    final fin = _fecha(ultimoDia);
    return inicio == fin ? inicio : '$inicio – $fin';
  }

  static String _fecha(DateTime valor) {
    String dos(int numero) => numero.toString().padLeft(2, '0');
    return '${dos(valor.day)}/${dos(valor.month)}/${valor.year}';
  }
}

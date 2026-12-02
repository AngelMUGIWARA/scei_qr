// CAPA: DOMINIO — Solución con la que soporte resuelve una incidencia
// (HU-ST-05, HU-ST-06).

abstract final class Solucion {
  static const int maximo = 2000;

  /// Motivo por el que no se puede enviar, o `null` si es válida.
  static String? validar(String valor) {
    final texto = valor.trim();
    if (texto.isEmpty) return 'Escribe la solución aplicada.';
    // Se cuenta igual que el servidor: un emoji puede ocupar varios.
    if (texto.runes.length > maximo) {
      return 'La solución admite hasta $maximo caracteres.';
    }
    return null;
  }
}

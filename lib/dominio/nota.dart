// CAPA: DOMINIO — Nota que soporte agrega a una incidencia ya resuelta
// (HU-ST-06). La solución no se edita: lo nuevo queda como nota.

abstract final class Nota {
  static const int maximo = 1000;

  /// Motivo por el que no se puede enviar, o `null` si es válida.
  static String? validar(String valor) {
    final texto = valor.trim();
    if (texto.isEmpty) return 'Escribe la nota.';
    // Se cuenta igual que el servidor: un emoji puede ocupar varios.
    if (texto.runes.length > maximo) {
      return 'La nota admite hasta $maximo caracteres.';
    }
    return null;
  }
}

// CAPA: DOMINIO — Foto opcional de un reporte (HU-AL-08).

import 'dart:typed_data';

enum FormatoFoto { jpg, png, webp }

class FotoAdjunta {
  const FotoAdjunta(this.bytes);

  static const int maxBytes = 5 * 1024 * 1024;

  final Uint8List bytes;

  /// Formato según el contenido: la extensión del archivo puede mentir.
  FormatoFoto? get formato {
    bool empieza(List<int> firma, [int desde = 0]) {
      if (bytes.length < desde + firma.length) return false;
      for (var i = 0; i < firma.length; i++) {
        if (bytes[desde + i] != firma[i]) return false;
      }
      return true;
    }

    if (empieza(const [0xFF, 0xD8, 0xFF])) return FormatoFoto.jpg;
    if (empieza(const [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A])) {
      return FormatoFoto.png;
    }
    // "RIFF" + tamaño + "WEBP".
    if (empieza(const [0x52, 0x49, 0x46, 0x46]) &&
        empieza(const [0x57, 0x45, 0x42, 0x50], 8)) {
      return FormatoFoto.webp;
    }
    return null;
  }

  /// Motivo por el que no se puede adjuntar, o `null` si es válida.
  String? get error {
    if (bytes.isEmpty) return 'La imagen está vacía.';
    if (formato == null) return 'Formato no permitido. Usa JPG, PNG o WEBP.';
    if (bytes.length > maxBytes) return 'La imagen supera el máximo de 5 MB.';
    return null;
  }
}

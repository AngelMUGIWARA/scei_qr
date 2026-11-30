// CAPA: CORE — Logger seguro (issue #35).
//
// Reglas:
// - debug: solo si el ambiente tiene logsVerbosos y no es release.
// - info: solo si el ambiente tiene logsVerbosos (en prod no imprime).
// - error: siempre; en release solo el tipo del error, en debug el mensaje.
// - Nunca se deben pasar tokens, contraseñas, correos ni cuerpos de
//   respuestas.

import 'package:flutter/foundation.dart' show debugPrint, kReleaseMode;

import 'config/ambiente.dart';

/// Destino de cada línea de log; las pruebas lo reemplazan.
typedef SalidaLog = void Function(String linea);

class LoggerSeguro {
  LoggerSeguro({this._ambiente, bool? esRelease, SalidaLog? salida})
    : esRelease = esRelease ?? kReleaseMode,
      _salida = salida ?? _salidaPorDefecto;

  final Ambiente? _ambiente;

  /// Si la app corre en modo release.
  final bool esRelease;

  final SalidaLog _salida;

  Ambiente get ambiente => _ambiente ?? Ambiente.actual;

  static void _salidaPorDefecto(String linea) => debugPrint(linea);

  void debug(String mensaje) {
    if (!ambiente.logsVerbosos || esRelease) return;
    _salida('[DEBUG] $mensaje');
  }

  void info(String mensaje) {
    if (!ambiente.logsVerbosos) return;
    _salida('[INFO] $mensaje');
  }

  void error(Object error) {
    if (esRelease) {
      _salida('[ERROR] ${error.runtimeType}');
      return;
    }
    _salida('[ERROR] ${error.runtimeType}: $error');
  }
}

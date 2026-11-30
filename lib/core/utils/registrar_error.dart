import 'package:flutter/foundation.dart';

import '../logger_seguro.dart';

/// Deja constancia de un error para diagnóstico.
typedef RegistrarError =
    void Function(String contexto, Object error, StackTrace? pila);

/// Escribe en el log del dispositivo dónde falló y el tipo de error. Nunca su
/// mensaje, que podría traer tokens o datos del alumno. La pila solo en debug.
void registrarErrorEnLog(String contexto, Object error, StackTrace? pila) {
  LoggerSeguro().fallo(contexto, error);
  if (kDebugMode && pila != null) debugPrintStack(stackTrace: pila);
}

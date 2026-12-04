import 'package:flutter/foundation.dart';

/// HU-AL-04: avisa que el uso del alumno cambió fuera de la app (lo cerró el
/// sistema o administración), para que la tarjeta del uso activo se
/// actualice sin esperar a que el alumno vuelva a la pantalla.
class CambiosDeUso extends ChangeNotifier {
  void avisar() => notifyListeners();
}

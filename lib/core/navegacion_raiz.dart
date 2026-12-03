import 'package:flutter/material.dart';

/// Navegador y avisos de la app, para abrir pantallas desde fuera de un
/// widget (HU-AL-09 y HU-ST-08: al tocar una notificación).
final navegadorRaiz = GlobalKey<NavigatorState>();
final mensajesRaiz = GlobalKey<ScaffoldMessengerState>();

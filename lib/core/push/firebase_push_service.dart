import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';

import '../../dominio/aviso_push.dart';
import '../logger_seguro.dart';
import 'push_service.dart';

/// Firebase Cloud Messaging. Requiere `android/app/google-services.json`.
class FirebasePushService implements PushService {
  FirebasePushService._(this._messaging);

  final FirebaseMessaging _messaging;

  /// Sin la configuración de Firebase la app funciona igual, sin push.
  static Future<PushService> iniciar() async {
    try {
      await Firebase.initializeApp();
      return FirebasePushService._(FirebaseMessaging.instance);
    } catch (e) {
      LoggerSeguro().info('Notificaciones push desactivadas: $e');
      return const PushDesactivado();
    }
  }

  static AvisoPush? _aviso(RemoteMessage mensaje) => AvisoPush.deDatos(
    mensaje.data,
    titulo: mensaje.notification?.title,
    cuerpo: mensaje.notification?.body,
  );

  static Stream<AvisoPush> _avisos(Stream<RemoteMessage> mensajes) =>
      mensajes.map(_aviso).where((aviso) => aviso != null).cast<AvisoPush>();

  @override
  Future<bool> pedirPermiso() async {
    final ajustes = await _messaging.requestPermission();
    return ajustes.authorizationStatus == AuthorizationStatus.authorized ||
        ajustes.authorizationStatus == AuthorizationStatus.provisional;
  }

  @override
  // El token de registro es el que usa firebase-admin en el servidor; el
  // reemplazo (register/onRegistered) entrega otro identificador (FID).
  // ignore: deprecated_member_use
  Future<String?> token() => _messaging.getToken();

  @override
  // El token de registro es el que usa firebase-admin en el servidor; el
  // reemplazo (register/onRegistered) entrega otro identificador (FID).
  // ignore: deprecated_member_use
  Stream<String> get tokenRenovado => _messaging.onTokenRefresh;

  @override
  Stream<AvisoPush> get abiertos =>
      _avisos(FirebaseMessaging.onMessageOpenedApp);

  @override
  Stream<AvisoPush> get recibidos => _avisos(FirebaseMessaging.onMessage);

  @override
  Future<AvisoPush?> inicial() async {
    final mensaje = await _messaging.getInitialMessage();
    return mensaje == null ? null : _aviso(mensaje);
  }
}

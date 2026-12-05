/// Errores tipados del dominio (arquitectura-login-sesion §4).
///
/// La UI nunca muestra mensajes crudos de la API: se traducen a estos
/// tipos para conservar el mensaje **genérico** exigido por HU-AL-01.
abstract class AppException implements Exception {
  const AppException(this.message);

  /// Mensaje seguro para mostrar al usuario.
  final String message;

  @override
  String toString() => message;
}

/// 401/400 de autenticación y validaciones de credenciales.
///
/// CA HU-AL-01: nunca revela si falló el usuario o la contraseña.
class AuthException extends AppException {
  const AuthException([super.message = 'Usuario o contraseña incorrectos']);
}

/// 429 al iniciar sesión: demasiados intentos fallidos seguidos y la cuenta
/// quedó bloqueada un rato (HU-AL-01, HU-ST-01, HU-AD-01).
class DemasiadosIntentosException extends AppException {
  const DemasiadosIntentosException([
    super.message = 'Demasiados intentos fallidos. Espera unos minutos e inténtalo de nuevo.',
  ]);

  /// Mensaje para una espera de [segundos] (mayor que 0), en minutos
  /// redondeados hacia arriba.
  factory DemasiadosIntentosException.esperando(int segundos) {
    final minutos = (segundos + 59) ~/ 60;
    final unidad = minutos == 1 ? 'minuto' : 'minutos';
    return DemasiadosIntentosException(
      'Demasiados intentos fallidos. Espera $minutos $unidad e inténtalo de nuevo.',
    );
  }
}

/// Sin conectividad, DNS o timeout.
class NetworkException extends AppException {
  const NetworkException([
    super.message = 'No se pudo conectar con el servidor. Revisa tu conexión e inténtalo de nuevo.',
  ]);
}

/// 5xx o respuesta malformada.
class ServerException extends AppException {
  const ServerException([
    super.message = 'Error del servidor. Inténtalo más tarde.',
  ]);
}

/// Campos vacíos o inválidos (validación local antes de enviar).
class ValidationException extends AppException {
  const ValidationException([
    super.message = 'Completa los campos requeridos.',
  ]);
}

/// 409: un dato único ya está registrado (usuario, correo, matrícula o
/// identificador de equipo).
class ConflictException extends AppException {
  const ConflictException(super.message, {this.campo});

  /// Campo del formulario que originó el conflicto, si el servidor lo indica.
  final String? campo;
}

/// 404: el recurso solicitado no existe.
class NotFoundException extends AppException {
  const NotFoundException([super.message = 'El recurso solicitado no existe.']);
}

/// 403: la cuenta autenticada no tiene permisos para la operación.
class ForbiddenException extends AppException {
  const ForbiddenException([
    super.message = 'No tienes permisos para realizar esta acción.',
  ]);
}

/// No se pudo escribir en el almacenamiento del dispositivo.
class PersistenciaException extends AppException {
  const PersistenciaException([
    super.message = 'No se pudo guardar la información en este dispositivo.',
  ]);
}

/// Error de configuración de la aplicación (URL/entorno inválidos).
class ConfigException extends AppException {
  const ConfigException([
    super.message = 'Configuración inválida. Para servidores remotos debe usarse HTTPS. HTTP solo está permitido para localhost, 127.0.0.1 o 10.0.2.2.',
  ]);
}

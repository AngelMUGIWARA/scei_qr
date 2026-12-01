// CAPA: CORE — Configuración global de la app.

import '../errors/app_exception.dart';
import 'ambiente.dart';

/// Configuración global de la app (arquitectura-login-sesion §3).
///
/// La URL base sale del [Ambiente] elegido con
/// `--dart-define=AMBIENTE=dev|prod` (ver README, sección "Ambientes").
///
/// Opcionalmente se puede sobrescribir en tiempo de compilación:
///   flutter run --dart-define=API_URL=http://10.0.2.2:3000/api/v1
///
/// En dev apunta a localhost. En Android se llega al backend de la
/// computadora ejecutando `dart run tool/setup_api_tunnel.dart` (adb reverse);
/// en emulador iOS, escritorio y web, localhost funciona directamente.
class AppConfig {
  AppConfig._();

  static const Set<String> _allowedHttpHosts = {
    'localhost',
    '127.0.0.1',
    '10.0.2.2',
  };

  /// Sobrescritura opcional de la URL (`--dart-define=API_URL=...`).
  static const String _apiUrlOverride = String.fromEnvironment('API_URL');

  /// Base de la API (global prefix `api/v1`), resuelta y validada una sola
  /// vez a partir de [Ambiente.actual] y de `API_URL`.
  static final String apiBaseUrl = resolverApiBaseUrl(
    Ambiente.actual,
    override: _apiUrlOverride,
  );

  /// Devuelve la URL base para [ambiente]; si [override] no está vacío,
  /// tiene prioridad. Lanza [ConfigException] si la URL no es válida para
  /// ese ambiente.
  static String resolverApiBaseUrl(Ambiente ambiente, {String override = ''}) {
    final limpio = override.trim();
    final url = limpio.isEmpty ? ambiente.apiBase : limpio;
    validateBaseUrl(url, ambiente: ambiente);
    return url;
  }

  /// Timeout de las peticiones HTTP.
  static const Duration requestTimeout = Duration(seconds: 15);

  /// Timeout para enviar o recibir una foto (HU-AL-08).
  static const Duration photoTimeout = Duration(seconds: 60);

  /// Valida la URL base de la API según la política de seguridad.
  ///
  /// - Acepta HTTPS para cualquier host válido.
  /// - Acepta HTTP únicamente para localhost, 127.0.0.1 y 10.0.2.2.
  /// - Rechaza HTTP remoto y cualquier otro protocolo.
  /// - Si [ambiente] es prod, rechaza cualquier URL HTTP.
  static void validateBaseUrl(String baseUrl, {Ambiente? ambiente}) {
    late final Uri uri;

    try {
      uri = Uri.parse(baseUrl);
    } on FormatException {
      throw const ConfigException();
    }

    if (!uri.hasScheme || !uri.hasAuthority || uri.host.isEmpty) {
      throw const ConfigException();
    }

    if (uri.userInfo.isNotEmpty) {
      throw const ConfigException();
    }

    if (uri.fragment.isNotEmpty) {
      throw const ConfigException();
    }

    if (uri.hasPort) {
      final port = uri.port;
      if (port < 1 || port > 65535) {
        throw const ConfigException();
      }
    }

    final scheme = uri.scheme.toLowerCase();
    final host = uri.host.toLowerCase();

    if (scheme == 'https') {
      return;
    }

    if (scheme == 'http') {
      if (ambiente != null && ambiente.esProd) {
        throw const ConfigException(
          'Configuración inválida. En producción la API debe usar HTTPS.',
        );
      }
      if (_allowedHttpHosts.contains(host)) {
        return;
      }
      throw const ConfigException();
    }

    throw const ConfigException();
  }
}

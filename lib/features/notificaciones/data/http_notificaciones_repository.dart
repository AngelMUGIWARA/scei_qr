import 'dart:convert';

import 'package:http/http.dart' as http;

import '../../../core/config/app_config.dart';
import '../../../core/errors/app_exception.dart';
import '../domain/notificaciones_repository.dart';

typedef TokenProvider = Future<String?> Function();

/// HU-AL-09 y HU-ST-08: `POST` y `DELETE /notificaciones/token`.
class HttpNotificacionesRepository implements NotificacionesRepository {
  HttpNotificacionesRepository({
    required this.baseUrl,
    required this.tokenProvider,
    http.Client? client,
  }) : _client = client ?? http.Client() {
    AppConfig.validateBaseUrl(baseUrl);
  }

  final String baseUrl;
  final TokenProvider tokenProvider;
  final http.Client _client;

  Uri get _uri => Uri.parse(
    '${baseUrl.replaceFirst(RegExp(r'/+$'), '')}/notificaciones/token',
  );

  Future<Map<String, String>> _cabeceras() async {
    final token = await tokenProvider();
    if (token == null || token.isEmpty) {
      throw const AuthException('Tu sesión expiró. Inicia sesión de nuevo.');
    }
    return {
      'Authorization': 'Bearer $token',
      'Content-Type': 'application/json',
    };
  }

  Future<http.Response> _enviar(Future<http.Response> peticion) async {
    try {
      return await peticion.timeout(AppConfig.requestTimeout);
    } catch (_) {
      throw const NetworkException();
    }
  }

  @override
  Future<void> registrar(String tokenTelefono) async {
    final response = await _enviar(
      _client.post(
        _uri,
        headers: await _cabeceras(),
        body: jsonEncode({'token': tokenTelefono}),
      ),
    );
    _revisar(response, 201);
  }

  @override
  Future<void> quitar() async {
    final response = await _enviar(
      _client.delete(_uri, headers: await _cabeceras()),
    );
    _revisar(response, 204);
  }

  static void _revisar(http.Response response, int esperado) {
    if (response.statusCode == esperado) return;
    switch (response.statusCode) {
      case 401:
        throw const AuthException('Tu sesión expiró. Inicia sesión de nuevo.');
      case 400 || 422:
        throw const ValidationException('Token de notificaciones inválido.');
      default:
        throw const ServerException();
    }
  }
}

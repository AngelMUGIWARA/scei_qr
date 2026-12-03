import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../../../../core/config/app_config.dart';
import '../../../../core/errors/app_exception.dart';
import '../../../../dominio/estadisticas.dart';
import '../../../../dominio/periodo_estadisticas.dart';
import '../models/dashboard_model.dart';
import 'estadisticas_remote_data_source.dart';

typedef TokenProvider = Future<String?> Function();

/// HU-AD-10: `GET /reportes/dashboard?desde=&hasta=`, con los límites de los
/// días locales en UTC.
class HttpEstadisticasDataSource implements EstadisticasRemoteDataSource {
  HttpEstadisticasDataSource({
    required this.baseUrl,
    required this.tokenProvider,
    http.Client? client,
  }) : _client = client ?? http.Client() {
    AppConfig.validateBaseUrl(baseUrl);
  }

  final String baseUrl;
  final TokenProvider tokenProvider;
  final http.Client _client;

  String get _base => baseUrl.replaceFirst(RegExp(r'/+$'), '');

  @override
  Future<Dashboard> dashboard(PeriodoEstadisticas periodo) async {
    final token = await tokenProvider();
    if (token == null || token.isEmpty) {
      throw const AuthException('Tu sesión expiró. Inicia sesión de nuevo.');
    }
    final uri = Uri.parse('$_base/reportes/dashboard').replace(
      queryParameters: {
        'desde': periodo.desde.toUtc().toIso8601String(),
        'hasta': periodo.hasta.toUtc().toIso8601String(),
      },
    );
    final http.Response response;
    try {
      response = await _client
          .get(uri, headers: {'Authorization': 'Bearer $token'})
          .timeout(AppConfig.requestTimeout);
    } catch (_) {
      throw const NetworkException();
    }
    final body = _decodificar(response.body);
    switch (response.statusCode) {
      case 200:
        try {
          return dashboardDesdeJson(body as Map<String, dynamic>);
        } catch (_) {
          throw const ServerException();
        }
      case 400 || 422:
        throw ValidationException(
          _mensaje(body) ?? 'El periodo elegido no es válido.',
        );
      case 401:
        throw const AuthException('Tu sesión expiró. Inicia sesión de nuevo.');
      case 403:
        throw const ForbiddenException(
          'Solo el administrador consulta las estadísticas.',
        );
      default:
        throw const ServerException();
    }
  }

  static Object? _decodificar(String texto) {
    try {
      return jsonDecode(texto);
    } catch (_) {
      return null;
    }
  }

  static String? _mensaje(Object? body) {
    final mensaje = body is Map ? body['message'] : null;
    if (mensaje is String && mensaje.isNotEmpty) return mensaje;
    if (mensaje is List) {
      final partes = mensaje.whereType<String>().toList();
      if (partes.isNotEmpty) return partes.join(' ');
    }
    return null;
  }
}

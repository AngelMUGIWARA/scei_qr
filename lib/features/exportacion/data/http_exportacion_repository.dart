import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../../../core/config/app_config.dart';
import '../../../core/errors/app_exception.dart';
import '../../../dominio/exportacion.dart';
import '../../../dominio/filtro_historial_uso.dart';
import '../../../dominio/filtro_supervision.dart';
import '../../incidencias/data/datasources/http_incidencias_data_source.dart'
    show parametrosSupervision;
import '../../usos/data/datasources/http_usos_data_source.dart'
    show parametrosHistorialUso;
import '../domain/repositories/exportacion_repository.dart';

typedef TokenProvider = Future<String?> Function();

/// HU-AD-11: `GET /usos/historial/exportar` y
/// `GET /incidencias/supervision/exportar` (rol ADMIN), con los mismos
/// filtros y orden que cada tabla, más `formato` (pdf, xlsx o csv) y `zona`.
class HttpExportacionRepository implements ExportacionRepository {
  HttpExportacionRepository({
    required this.baseUrl,
    required this.tokenProvider,
    http.Client? client,
  }) : _client = client ?? http.Client() {
    AppConfig.validateBaseUrl(baseUrl);
  }

  /// Hasta 5000 registros: generar el archivo tarda más que una consulta.
  static const timeout = Duration(seconds: 60);

  final String baseUrl;
  final TokenProvider tokenProvider;
  final http.Client _client;

  String get _base => baseUrl.replaceFirst(RegExp(r'/+$'), '');

  @override
  Future<ArchivoExportado> exportarHistorialUso(
    FiltroHistorialUso filtro,
    FormatoExportacion formato, {
    required int zonaMinutos,
  }) => _exportar(
    '/usos/historial/exportar',
    parametrosHistorialUso(filtro),
    formato,
    zonaMinutos,
    'historial-uso',
  );

  @override
  Future<ArchivoExportado> exportarSupervision(
    FiltroSupervision filtro,
    FormatoExportacion formato, {
    required int zonaMinutos,
  }) => _exportar(
    '/incidencias/supervision/exportar',
    parametrosSupervision(filtro),
    formato,
    zonaMinutos,
    'incidencias',
  );

  Future<ArchivoExportado> _exportar(
    String ruta,
    Map<String, String> filtros,
    FormatoExportacion formato,
    int zonaMinutos,
    String nombreBase,
  ) async {
    final token = await tokenProvider();
    if (token == null || token.isEmpty) {
      throw const AuthException('Tu sesión expiró. Inicia sesión de nuevo.');
    }
    final uri = Uri.parse('$_base$ruta').replace(
      queryParameters: {
        ...filtros,
        'formato': formato.valorApi,
        'zona': '$zonaMinutos',
      },
    );
    final http.Response response;
    try {
      response = await _client
          .get(uri, headers: {'Authorization': 'Bearer $token'})
          .timeout(timeout);
    } catch (_) {
      throw const NetworkException();
    }
    switch (response.statusCode) {
      case 200:
        if (response.bodyBytes.isEmpty) throw const ServerException();
        return ArchivoExportado(
          bytes: response.bodyBytes,
          nombre:
              _nombre(response.headers['content-disposition']) ??
              '$nombreBase.${formato.valorApi}',
          tipo: response.headers['content-type'] ?? formato.tipo,
        );
      case 400 || 422:
        throw ValidationException(
          _mensaje(response.body) ?? 'Revisa los filtros e inténtalo de nuevo.',
        );
      case 401:
        throw const AuthException('Tu sesión expiró. Inicia sesión de nuevo.');
      case 403:
        throw const ForbiddenException(
          'Solo el administrador exporta reportes.',
        );
      default:
        throw const ServerException();
    }
  }

  /// `attachment; filename="historial-uso-2026-12-03-1015.pdf"`.
  static String? _nombre(String? disposicion) {
    final nombre = RegExp(r'filename="([^"/\\]+)"')
        .firstMatch(disposicion ?? '')
        ?.group(1);
    return nombre == null || nombre.trim().isEmpty ? null : nombre;
  }

  static String? _mensaje(String cuerpo) {
    try {
      final json = jsonDecode(cuerpo);
      final mensaje = json is Map ? json['message'] : null;
      if (mensaje is String && mensaje.isNotEmpty) return mensaje;
      if (mensaje is List) {
        final partes = mensaje.whereType<String>().toList();
        if (partes.isNotEmpty) return partes.join(' ');
      }
    } catch (_) {}
    return null;
  }
}

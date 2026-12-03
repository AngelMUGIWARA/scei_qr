import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

import '../../../../core/config/app_config.dart';
import '../../../../core/errors/app_exception.dart';
import '../../../../dominio/filtro_incidencias.dart';
import '../../../../dominio/filtro_supervision.dart';
import '../../../../dominio/foto_adjunta.dart';
import '../../../../dominio/incidencia.dart';
import '../../../equipos/data/models/equipo_model.dart';
import '../models/incidencia_model.dart';
import 'incidencias_remote_data_source.dart';
import 'supervision_remote_data_source.dart';

typedef TokenProvider = Future<String?> Function();

/// HU-AD-09: filtros y orden de `GET /incidencias/supervision`. La
/// exportación (HU-AD-11) usa los mismos, sin página.
Map<String, String> parametrosSupervision(FiltroSupervision filtro) {
  final orden = filtro.orden;
  return {
    'estado': ?filtro.estado?.valorApi,
    'laboratorio': ?filtro.laboratorio,
    'tecnicoId': ?filtro.tecnicoId?.toString(),
    if (filtro.sinAsignar) 'sinAsignar': 'true',
    if (filtro.atrasadas) 'atrasadas': 'true',
    'desde': ?filtro.inicio?.toUtc().toIso8601String(),
    'hasta': ?filtro.fin?.toUtc().toIso8601String(),
    if (orden != null) ...{
      'orden': orden.valorApi,
      'dir': filtro.descendente ? 'desc' : 'asc',
    },
  };
}

/// Implementación HTTP del datasource de incidencias (HU-AL-06).
///
/// Contrato real (`scei_qr_api`, `app/api/v1/routers/incidencias.py`):
/// - `POST /incidencias` — rol ALUMNO, `multipart/form-data` con los campos
///   `equipoId`, `tipo`, `descripcion`, `idempotencyKey` y el archivo opcional
///   `foto` (HU-AL-08).
/// - `GET /incidencias/mis-reportes` — reportes del alumno (HU-AL-07).
/// - `GET /incidencias` y `GET /incidencias/laboratorios` — listado de soporte
///   y sus filtros (HU-ST-02).
/// - `GET /incidencias/{id}` — detalle con `historial` (HU-AL-07).
/// - `PATCH /incidencias/{id}/tomar` — asignación al técnico (HU-ST-04).
/// - `PATCH /incidencias/{id}/solucion` — resolución (HU-ST-05, HU-ST-06).
/// - `GET /incidencias/{id}/foto` — imagen privada del reporte.
/// - Respuesta `incident_public`:
///   `{ id, folio, tipo, equipoId, reportadaPorId, atendidaPorId, titulo, descripcion,
///      fotoUrl, estado, solucion, creadaEn, actualizadaEn, equipo,
///      reportadaPor, atendidaPor }`.
///
/// El folio lo genera el servidor. Repetir la misma `idempotencyKey` devuelve
/// el reporte ya creado en lugar de duplicarlo.
class HttpIncidenciasDataSource
    implements IncidenciasRemoteDataSource, SupervisionRemoteDataSource {
  HttpIncidenciasDataSource({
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
  Future<IncidenciaModel> reportarIncidencia({
    required int equipoId,
    required TipoProblema tipo,
    required String descripcion,
    required String idempotencyKey,
    FotoAdjunta? foto,
  }) async {
    final uri = Uri.parse('$_base/incidencias');
    final request = http.MultipartRequest('POST', uri)
      ..fields.addAll({
        'equipoId': '$equipoId',
        'tipo': tipo.valorApi,
        'descripcion': descripcion.trim(),
        'idempotencyKey': idempotencyKey,
      });
    if (foto != null) {
      request.files.add(
        http.MultipartFile.fromBytes(
          'foto',
          foto.bytes,
          filename: 'foto.${foto.formato?.name}',
        ),
      );
    }
    // FastAPI declara Form/File: exige multipart/form-data.
    final response = await _enviar(
      request,
      timeout: foto == null ? null : AppConfig.photoTimeout,
    );

    if (response.statusCode != 200 && response.statusCode != 201) {
      _throwHttpError(response);
    }

    try {
      return IncidenciaModel.fromJson(
        jsonDecode(response.body) as Map<String, dynamic>,
      );
    } catch (_) {
      throw const ServerException();
    }
  }

  @override
  Future<List<IncidenciaModel>> listarMisReportes() => _listar(
    Uri.parse('$_base/incidencias/mis-reportes'),
    mensaje404: 'No se encontraron tus reportes.',
  );

  @override
  Future<List<IncidenciaModel>> listarIncidencias(FiltroIncidencias filtro) {
    final historial = filtro.historial;
    final parametros = {
      // HU-ST-07: el historial son las que resolvió quien consulta.
      'estado': ?(historial
          ? EstadoIncidencia.resuelta.valorApi
          : filtro.estado?.valorApi),
      'laboratorio': ?filtro.laboratorio,
      'desde': ?filtro.inicio?.toUtc().toIso8601String(),
      'hasta': ?filtro.fin?.toUtc().toIso8601String(),
      if (filtro.seccion != SeccionIncidencias.todas) 'asignadas': 'mias',
      if (filtro.mias) 'abiertas': 'true',
      if (historial) 'fechaDe': 'resolucion',
      'q': ?filtro.busqueda,
    };
    final uri = Uri.parse('$_base/incidencias');
    return _listar(
      parametros.isEmpty ? uri : uri.replace(queryParameters: parametros),
      mensaje404: 'No se encontraron las incidencias.',
    );
  }

  /// HU-AD-09: `desde` y `hasta` son los límites de los días locales.
  @override
  Future<(List<IncidenciaModel>, int)> supervision(
    FiltroSupervision filtro,
  ) async {
    final uri = Uri.parse('$_base/incidencias/supervision').replace(
      queryParameters: {
        ...parametrosSupervision(filtro),
        'pagina': '${filtro.pagina}',
        'tamano': '${FiltroSupervision.tamano}',
      },
    );
    final response = await _enviar(http.Request('GET', uri));
    if (response.statusCode != 200) {
      _throwHttpError(
        response,
        mensaje404: 'No se encontraron las incidencias.',
        mensaje403DelServidor: true,
      );
    }
    try {
      final json = jsonDecode(response.body) as Map<String, dynamic>;
      return (
        [
          for (final item in json['items'] as List)
            IncidenciaModel.fromJson(item as Map<String, dynamic>),
        ],
        (json['total'] as num).toInt(),
      );
    } catch (_) {
      throw const ServerException();
    }
  }

  @override
  Future<List<String>> listarLaboratorios() async {
    final response = await _enviar(
      http.Request('GET', Uri.parse('$_base/incidencias/laboratorios')),
    );
    if (response.statusCode != 200) {
      _throwHttpError(
        response,
        mensaje404: 'No se encontraron los laboratorios.',
      );
    }
    try {
      return (jsonDecode(response.body) as List).cast<String>().toList();
    } catch (_) {
      throw const ServerException();
    }
  }

  Future<List<IncidenciaModel>> _listar(
    Uri uri, {
    required String mensaje404,
  }) async {
    final response = await _enviar(http.Request('GET', uri));
    if (response.statusCode != 200) {
      _throwHttpError(response, mensaje404: mensaje404);
    }
    try {
      return [
        for (final json in jsonDecode(response.body) as List)
          IncidenciaModel.fromJson(json as Map<String, dynamic>),
      ];
    } catch (_) {
      throw const ServerException();
    }
  }

  @override
  Future<IncidenciaModel> obtenerDetalle(int incidenciaId) =>
      _una(http.Request('GET', Uri.parse('$_base/incidencias/$incidenciaId')));

  @override
  Future<IncidenciaModel> tomarIncidencia(int incidenciaId) => _una(
    http.Request('PATCH', Uri.parse('$_base/incidencias/$incidenciaId/tomar')),
    mensaje409: 'La incidencia ya no está disponible.',
  );

  @override
  Future<IncidenciaModel> resolverIncidencia(
    int incidenciaId,
    String solucion,
  ) {
    final request =
        http.Request(
            'PATCH',
            Uri.parse('$_base/incidencias/$incidenciaId/solucion'),
          )
          ..headers['Content-Type'] = 'application/json'
          ..body = jsonEncode({'solucion': solucion.trim()});
    return _una(
      request,
      mensaje409: 'La incidencia ya no se puede resolver.',
      // Explica si no es el técnico asignado.
      mensaje403DelServidor: true,
    );
  }

  @override
  Future<IncidenciaModel> agregarNota(
    int incidenciaId,
    String texto, {
    required String idempotencyKey,
  }) {
    final request =
        http.Request(
            'POST',
            Uri.parse('$_base/incidencias/$incidenciaId/notas'),
          )
          ..headers['Content-Type'] = 'application/json'
          ..body = jsonEncode({
            'texto': texto.trim(),
            'idempotencyKey': idempotencyKey,
          });
    return _una(request, mensaje409: 'La incidencia ya no admite notas.');
  }

  @override
  Future<(EquipoModel, List<IncidenciaModel>)> consultarPorQr(
    String qrToken,
  ) async {
    final response = await _enviar(
      http.Request(
        'GET',
        Uri.parse('$_base/incidencias/qr/${Uri.encodeComponent(qrToken)}'),
      ),
    );
    if (response.statusCode != 200) {
      _throwHttpError(response, mensaje404: 'QR no válido o equipo inactivo.');
    }
    try {
      final json = jsonDecode(response.body) as Map<String, dynamic>;
      return (
        EquipoModel.fromJson(json['equipo'] as Map<String, dynamic>),
        [
          for (final incidencia in json['incidencias'] as List)
            IncidenciaModel.fromJson(incidencia as Map<String, dynamic>),
        ],
      );
    } catch (_) {
      throw const ServerException();
    }
  }

  Future<IncidenciaModel> _una(
    http.Request request, {
    String? mensaje409,
    bool mensaje403DelServidor = false,
  }) async {
    final response = await _enviar(request);
    if (response.statusCode != 200) {
      _throwHttpError(
        response,
        mensaje404: 'El reporte ya no existe.',
        mensaje409: mensaje409,
        mensaje403DelServidor: mensaje403DelServidor,
      );
    }
    try {
      return IncidenciaModel.fromJson(
        jsonDecode(response.body) as Map<String, dynamic>,
      );
    } catch (_) {
      throw const ServerException();
    }
  }

  @override
  Future<Uint8List> obtenerFoto(int incidenciaId) async {
    final response = await _enviar(
      http.Request('GET', Uri.parse('$_base/incidencias/$incidenciaId/foto')),
      timeout: AppConfig.photoTimeout,
    );
    if (response.statusCode != 200) {
      _throwHttpError(response, mensaje404: 'La foto ya no está disponible.');
    }
    if (response.bodyBytes.isEmpty) throw const ServerException();
    return response.bodyBytes;
  }

  Future<http.Response> _enviar(
    http.BaseRequest request, {
    Duration? timeout,
  }) async {
    final token = await tokenProvider();
    if (token == null || token.isEmpty) {
      throw const AuthException('Tu sesión expiró. Inicia sesión de nuevo.');
    }

    request.headers['Authorization'] = 'Bearer $token';
    final limite = timeout ?? AppConfig.requestTimeout;

    try {
      final streamed = await _client.send(request).timeout(limite);
      return await http.Response.fromStream(streamed).timeout(limite);
    } on AppException {
      rethrow;
    } on TimeoutException {
      throw const NetworkException();
    } on http.ClientException {
      throw const NetworkException();
    } catch (_) {
      throw const NetworkException();
    }
  }

  Never _throwHttpError(
    http.Response response, {
    String mensaje404 = 'El equipo no existe o está dado de baja.',
    String? mensaje409,
    bool mensaje403DelServidor = false,
  }) {
    final body = _decodeBody(response.body);

    switch (response.statusCode) {
      case 400:
        throw ValidationException(
          _mensaje(body) ?? 'Revisa los datos e inténtalo de nuevo.',
        );
      case 401:
        throw const AuthException('Tu sesión expiró. Inicia sesión de nuevo.');
      case 403:
        final mensaje = mensaje403DelServidor ? _mensaje(body) : null;
        throw mensaje == null
            ? const ForbiddenException()
            : ForbiddenException(mensaje);
      case 404:
        throw NotFoundException(_mensaje(body) ?? mensaje404);
      case 409 when mensaje409 != null:
        throw ConflictException(_mensaje(body) ?? mensaje409);
      case 413:
        throw ValidationException(
          _mensaje(body) ?? 'La imagen supera el máximo de 5 MB.',
        );
      case 422:
        throw ValidationException(
          _mensaje(body) ?? 'Revisa los datos e inténtalo de nuevo.',
        );
      default:
        throw const ServerException();
    }
  }

  Map<String, dynamic>? _decodeBody(String body) {
    try {
      final decoded = jsonDecode(body);
      return decoded is Map<String, dynamic> ? decoded : null;
    } catch (_) {
      return null;
    }
  }

  String? _mensaje(Map<String, dynamic>? body) {
    final message = body?['message'];
    if (message is String && message.isNotEmpty) return message;
    if (message is List) {
      final partes = message.whereType<String>().toList(growable: false);
      if (partes.isNotEmpty) return partes.join(' ');
    }
    return null;
  }
}

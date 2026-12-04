import 'package:http/http.dart' as http;

/// HU-GEN-02: cliente HTTP compartido por las peticiones con sesión.
///
/// Si el servidor responde 401 a una petición que llevaba token (vencido o
/// revocado al cerrar sesión), avisa con ese token para que la app cierre la
/// sesión en un solo lugar, en lugar de mostrar el error en cada pantalla.
class ClienteConSesion extends http.BaseClient {
  ClienteConSesion([http.Client? interno])
    : _interno = interno ?? http.Client();

  final http.Client _interno;

  /// Recibe el token que el servidor rechazó.
  void Function(String token)? alNoAutorizado;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    final respuesta = await _interno.send(request);
    final token = _token(request.headers['Authorization']);
    if (respuesta.statusCode == 401 && token != null) {
      alNoAutorizado?.call(token);
    }
    return respuesta;
  }

  static String? _token(String? cabecera) {
    if (cabecera == null) return null;
    const prefijo = 'Bearer ';
    if (!cabecera.startsWith(prefijo)) return null;
    final token = cabecera.substring(prefijo.length).trim();
    return token.isEmpty ? null : token;
  }

  @override
  void close() => _interno.close();
}

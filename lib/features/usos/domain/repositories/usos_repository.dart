import '../../../../dominio/uso.dart';

abstract class UsosRepository {
  /// [accessToken] es el del alumno dueño del registro: no se lee de la sesión
  /// al enviar, porque la cuenta puede cambiar entre tanto.
  Future<Uso> iniciarUso(
    String qrToken, {
    required String accessToken,
    String? idempotencyKey,
  });
}

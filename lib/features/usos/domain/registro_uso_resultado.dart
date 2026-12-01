import '../../../../dominio/uso.dart';
import 'uso_pendiente.dart';

enum EstadoRegistroUso { registrado, pendiente }

/// Resultado de intentar registrar un uso.
///
/// [EstadoRegistroUso.registrado] indica que el backend confirmó el uso.
/// [EstadoRegistroUso.pendiente] indica que faltó conexión y el registro quedó
/// guardado localmente para sincronizarse después.
class RegistroUsoResultado {
  const RegistroUsoResultado.registrado(this.uso)
    : estado = EstadoRegistroUso.registrado,
      pendiente = null;

  const RegistroUsoResultado.pendiente(this.pendiente)
    : estado = EstadoRegistroUso.pendiente,
      uso = null;

  final EstadoRegistroUso estado;
  final Uso? uso;

  /// Registro que quedó en la cola; su clave identifica el resultado cuando se
  /// sincronice.
  final UsoPendiente? pendiente;

  bool get esPendiente => estado == EstadoRegistroUso.pendiente;
}

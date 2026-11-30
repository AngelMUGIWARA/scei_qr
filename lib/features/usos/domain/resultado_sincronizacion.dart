import '../../../../dominio/uso.dart';
import 'uso_pendiente.dart';

/// Pendiente que el servidor confirmó.
class UsoConfirmado {
  const UsoConfirmado({required this.pendiente, required this.uso});

  final UsoPendiente pendiente;
  final Uso uso;
}

/// Pendiente que el servidor rechazó de forma definitiva.
class UsoDescartado {
  const UsoDescartado({required this.pendiente, required this.motivo});

  final UsoPendiente pendiente;
  final String motivo;
}

/// Resumen de una ejecución de sincronización de usos pendientes.
class ResultadoSincronizacion {
  const ResultadoSincronizacion({
    this.confirmados = const [],
    this.fallidos = 0,
    this.descartados = const [],
    this.interrumpido = false,
    this.sinConexion = false,
  });

  /// Pendientes confirmados por el servidor.
  final List<UsoConfirmado> confirmados;

  int get sincronizados => confirmados.length;

  /// Pendientes que fallaron por un error transitorio y siguen en la cola.
  final int fallidos;

  /// Pendientes rechazados (equipo ocupado, dado de baja…): ya no se envían y
  /// su aviso queda guardado hasta que el alumno lo vea.
  final List<UsoDescartado> descartados;

  /// `true` si se detuvo por falta de conexión o de sesión válida.
  final bool interrumpido;

  /// `true` si se detuvo porque no se pudo llegar al servidor.
  final bool sinConexion;

  /// Vale la pena volver a intentarlo solo con dejar pasar el tiempo.
  bool get convieneReintentar => sinConexion || fallidos > 0;
}

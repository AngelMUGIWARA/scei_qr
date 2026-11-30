import 'uso_pendiente.dart';

/// Pendiente que el servidor rechazó de forma definitiva.
class UsoDescartado {
  const UsoDescartado({required this.pendiente, required this.motivo});

  final UsoPendiente pendiente;
  final String motivo;
}

/// Resumen de una ejecución de sincronización de usos pendientes.
class ResultadoSincronizacion {
  const ResultadoSincronizacion({
    this.sincronizados = 0,
    this.fallidos = 0,
    this.descartados = const [],
    this.interrumpido = false,
  });

  /// Pendientes confirmados por el servidor.
  final int sincronizados;

  /// Pendientes que fallaron por un error transitorio y siguen en la cola.
  final int fallidos;

  /// Pendientes rechazados (equipo ocupado, dado de baja…): ya no se envían y
  /// su aviso queda guardado hasta que el alumno lo vea.
  final List<UsoDescartado> descartados;

  /// `true` si se detuvo por falta de conexión o de sesión válida.
  final bool interrumpido;
}

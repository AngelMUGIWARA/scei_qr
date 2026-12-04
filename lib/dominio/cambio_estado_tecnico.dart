import 'tecnico.dart';

/// HU-AD-03: resultado de activar o desactivar a un técnico.
class CambioEstadoTecnico {
  const CambioEstadoTecnico({
    required this.tecnico,
    this.incidenciasLiberadas = 0,
  });

  final Tecnico tecnico;

  /// Incidencias en atención que volvieron a Pendiente al darlo de baja.
  final int incidenciasLiberadas;
}

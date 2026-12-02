// CAPA: DOMINIO — Equipo escaneado por soporte en el laboratorio (HU-ST-09).

import 'equipo.dart';
import 'incidencia.dart';

class EquipoEnSitio {
  const EquipoEnSitio({required this.equipo, required this.abiertas});

  final Equipo equipo;

  /// Pendientes primero, de la más antigua a la más reciente.
  final List<Incidencia> abiertas;
}

// CAPA: DOMINIO — Filtros del listado de soporte (HU-ST-02).

import 'incidencia.dart';

class FiltroIncidencias {
  const FiltroIncidencias({
    this.estado,
    this.laboratorio,
    this.desde,
    this.hasta,
    this.mias = false,
  });

  final EstadoIncidencia? estado;
  final String? laboratorio;

  /// Primer y último día local, ambos incluidos.
  final DateTime? desde;
  final DateTime? hasta;

  /// HU-ST-04: solo las asignadas a quien consulta. Es la sección, no un
  /// filtro que se limpie.
  final bool mias;

  bool get vacio =>
      estado == null && laboratorio == null && desde == null && hasta == null;

  FiltroIncidencias conEstado(EstadoIncidencia? valor) => FiltroIncidencias(
    estado: valor,
    laboratorio: laboratorio,
    desde: desde,
    hasta: hasta,
    mias: mias,
  );

  FiltroIncidencias conLaboratorio(String? valor) => FiltroIncidencias(
    estado: estado,
    laboratorio: valor,
    desde: desde,
    hasta: hasta,
    mias: mias,
  );

  FiltroIncidencias conFechas(DateTime? primero, DateTime? ultimo) =>
      FiltroIncidencias(
        estado: estado,
        laboratorio: laboratorio,
        desde: primero,
        hasta: ultimo,
        mias: mias,
      );

  /// Inicio del primer día, en la hora local del dispositivo.
  DateTime? get inicio {
    final dia = desde;
    return dia == null ? null : DateTime(dia.year, dia.month, dia.day);
  }

  /// Inicio del día siguiente al último: el límite no se incluye. Se calcula
  /// con el calendario porque no todos los días duran 24 horas.
  DateTime? get fin {
    final dia = hasta;
    return dia == null ? null : DateTime(dia.year, dia.month, dia.day + 1);
  }
}

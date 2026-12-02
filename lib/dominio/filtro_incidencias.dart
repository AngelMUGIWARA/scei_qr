// CAPA: DOMINIO — Filtros del listado de soporte (HU-ST-02, HU-ST-04,
// HU-ST-07).

import 'incidencia.dart';

/// Sección de la bandeja de soporte.
enum SeccionIncidencias {
  /// HU-ST-02: todas las reportadas.
  todas,

  /// HU-ST-04: las abiertas que atiende quien consulta.
  mias,

  /// HU-ST-07: las que resolvió quien consulta, por fecha de resolución.
  historial,
}

class FiltroIncidencias {
  const FiltroIncidencias({
    this.estado,
    this.laboratorio,
    this.desde,
    this.hasta,
    this.seccion = SeccionIncidencias.todas,
    this.busqueda,
  });

  final EstadoIncidencia? estado;
  final String? laboratorio;

  /// Primer y último día local, ambos incluidos. En el historial son días de
  /// resolución.
  final DateTime? desde;
  final DateTime? hasta;

  /// Es la sección, no un filtro que se limpie.
  final SeccionIncidencias seccion;

  /// HU-ST-07: folio o código o nombre del equipo.
  final String? busqueda;

  bool get mias => seccion == SeccionIncidencias.mias;
  bool get historial => seccion == SeccionIncidencias.historial;

  bool get vacio =>
      estado == null &&
      laboratorio == null &&
      desde == null &&
      hasta == null &&
      busqueda == null;

  FiltroIncidencias _con({
    required EstadoIncidencia? estado,
    required String? laboratorio,
    required DateTime? desde,
    required DateTime? hasta,
    required String? busqueda,
  }) => FiltroIncidencias(
    estado: estado,
    laboratorio: laboratorio,
    desde: desde,
    hasta: hasta,
    seccion: seccion,
    busqueda: busqueda,
  );

  FiltroIncidencias conEstado(EstadoIncidencia? valor) => _con(
    estado: valor,
    laboratorio: laboratorio,
    desde: desde,
    hasta: hasta,
    busqueda: busqueda,
  );

  FiltroIncidencias conLaboratorio(String? valor) => _con(
    estado: estado,
    laboratorio: valor,
    desde: desde,
    hasta: hasta,
    busqueda: busqueda,
  );

  FiltroIncidencias conFechas(DateTime? primero, DateTime? ultimo) => _con(
    estado: estado,
    laboratorio: laboratorio,
    desde: primero,
    hasta: ultimo,
    busqueda: busqueda,
  );

  /// Sin espacios de más; vacía es sin búsqueda.
  FiltroIncidencias conBusqueda(String? valor) {
    final texto = valor?.trim() ?? '';
    return _con(
      estado: estado,
      laboratorio: laboratorio,
      desde: desde,
      hasta: hasta,
      busqueda: texto.isEmpty ? null : texto,
    );
  }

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

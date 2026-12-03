// CAPA: DOMINIO — Filtros, orden y página de la supervisión de incidencias
// del administrador (HU-AD-09).

import 'incidencia.dart';

/// Columnas por las que el servidor puede ordenar.
enum ColumnaIncidencia {
  folio('folio'),
  equipo('equipo'),
  laboratorio('laboratorio'),
  alumno('alumno'),
  tecnico('tecnico'),
  estado('estado'),
  reporte('reporte'),
  antiguedad('antiguedad');

  const ColumnaIncidencia(this.valorApi);

  final String valorApi;

  /// Folio, fecha y antigüedad empiezan por lo más reciente o lo más largo;
  /// los textos, de la A a la Z, y el estado, por las pendientes.
  bool get descendentePorDefecto =>
      this == folio || this == reporte || this == antiguedad;
}

class FiltroSupervision {
  const FiltroSupervision({
    this.estado,
    this.laboratorio,
    this.tecnicoId,
    this.sinAsignar = false,
    this.atrasadas = false,
    this.desde,
    this.hasta,
    this.orden,
    this.descendente = false,
    this.pagina = 1,
  });

  /// Incidencias por página.
  static const tamano = 20;

  final EstadoIncidencia? estado;
  final String? laboratorio;

  /// Técnico asignado; excluye a [sinAsignar].
  final int? tecnicoId;
  final bool sinAsignar;

  /// Solo las abiertas con más de 24 h desde el reporte.
  final bool atrasadas;

  /// Primer y último día local, ambos incluidos, según la fecha de reporte.
  final DateTime? desde;
  final DateTime? hasta;

  /// Sin orden: lo atrasado primero (lo decide el servidor).
  final ColumnaIncidencia? orden;
  final bool descendente;
  final int pagina;

  /// Sin filtros; el orden y la página no cuentan.
  bool get vacio =>
      estado == null &&
      laboratorio == null &&
      tecnicoId == null &&
      !sinAsignar &&
      !atrasadas &&
      desde == null &&
      hasta == null;

  /// Inicio del primer día, en la hora local del dispositivo.
  DateTime? get inicio {
    final dia = desde;
    return dia == null ? null : DateTime(dia.year, dia.month, dia.day);
  }

  /// Inicio del día siguiente al último: el servidor lo excluye.
  DateTime? get fin {
    final dia = hasta;
    return dia == null ? null : DateTime(dia.year, dia.month, dia.day + 1);
  }

  FiltroSupervision _copiar({
    EstadoIncidencia? estado,
    String? laboratorio,
    int? tecnicoId,
    bool? sinAsignar,
    bool? atrasadas,
    DateTime? desde,
    DateTime? hasta,
    bool quitarEstado = false,
    bool quitarLaboratorio = false,
    bool quitarTecnico = false,
    bool quitarFechas = false,
  }) => FiltroSupervision(
    estado: quitarEstado ? null : estado ?? this.estado,
    laboratorio: quitarLaboratorio ? null : laboratorio ?? this.laboratorio,
    tecnicoId: quitarTecnico ? null : tecnicoId ?? this.tecnicoId,
    sinAsignar: sinAsignar ?? this.sinAsignar,
    atrasadas: atrasadas ?? this.atrasadas,
    desde: quitarFechas ? null : desde ?? this.desde,
    hasta: quitarFechas ? null : hasta ?? this.hasta,
    orden: orden,
    descendente: descendente,
    // Cambiar un filtro vuelve a la primera página.
  );

  FiltroSupervision conEstado(EstadoIncidencia? valor) =>
      _copiar(estado: valor, quitarEstado: valor == null);

  FiltroSupervision conLaboratorio(String? valor) =>
      _copiar(laboratorio: valor, quitarLaboratorio: valor == null);

  /// Un técnico concreto, o todos con `null`.
  FiltroSupervision conTecnico(int? id) =>
      _copiar(tecnicoId: id, quitarTecnico: id == null, sinAsignar: false);

  /// Las que nadie ha tomado.
  FiltroSupervision soloSinAsignar() =>
      _copiar(quitarTecnico: true, sinAsignar: true);

  FiltroSupervision conAtrasadas(bool valor) => _copiar(atrasadas: valor);

  FiltroSupervision conFechas(DateTime? primero, DateTime? ultimo) =>
      primero == null || ultimo == null
      ? _copiar(quitarFechas: true)
      : _copiar(desde: primero, hasta: ultimo);

  /// Quita los filtros y conserva el orden.
  FiltroSupervision sinFiltros() =>
      FiltroSupervision(orden: orden, descendente: descendente);

  /// La misma columna invierte el sentido; otra empieza en su sentido
  /// habitual. Vuelve a la primera página.
  FiltroSupervision ordenarPor(ColumnaIncidencia columna) => FiltroSupervision(
    estado: estado,
    laboratorio: laboratorio,
    tecnicoId: tecnicoId,
    sinAsignar: sinAsignar,
    atrasadas: atrasadas,
    desde: desde,
    hasta: hasta,
    orden: columna,
    descendente: columna == orden
        ? !descendente
        : columna.descendentePorDefecto,
  );

  FiltroSupervision enPagina(int numero) => FiltroSupervision(
    estado: estado,
    laboratorio: laboratorio,
    tecnicoId: tecnicoId,
    sinAsignar: sinAsignar,
    atrasadas: atrasadas,
    desde: desde,
    hasta: hasta,
    orden: orden,
    descendente: descendente,
    pagina: numero < 1 ? 1 : numero,
  );
}

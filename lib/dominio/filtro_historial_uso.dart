// CAPA: DOMINIO — Filtros, orden y página del historial de uso del
// administrador (HU-AD-08).

/// Columnas por las que el servidor puede ordenar.
enum ColumnaUso {
  inicio('inicio'),
  fin('fin'),
  duracion('duracion'),
  equipo('equipo'),
  laboratorio('laboratorio'),
  alumno('alumno');

  const ColumnaUso(this.valorApi);

  final String valorApi;

  /// Fechas y duraciones empiezan por lo más reciente o largo; los textos,
  /// de la A a la Z.
  bool get descendentePorDefecto =>
      this == inicio || this == fin || this == duracion;
}

class FiltroHistorialUso {
  const FiltroHistorialUso({
    this.desde,
    this.hasta,
    this.laboratorio,
    this.equipoId,
    this.alumno,
    this.orden = ColumnaUso.inicio,
    this.descendente = true,
    this.pagina = 1,
  });

  /// Registros por página.
  static const tamano = 20;

  /// Primer y último día local, ambos incluidos, según la hora de inicio.
  final DateTime? desde;
  final DateTime? hasta;
  final String? laboratorio;
  final int? equipoId;

  /// Nombre, usuario o matrícula del alumno.
  final String? alumno;

  final ColumnaUso orden;
  final bool descendente;
  final int pagina;

  /// Sin filtros; el orden y la página no cuentan.
  bool get vacio =>
      desde == null &&
      hasta == null &&
      laboratorio == null &&
      equipoId == null &&
      alumno == null;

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

  /// Cambiar un filtro vuelve a la primera página.
  FiltroHistorialUso _filtrado({
    required DateTime? desde,
    required DateTime? hasta,
    required String? laboratorio,
    required int? equipoId,
    required String? alumno,
  }) => FiltroHistorialUso(
    desde: desde,
    hasta: hasta,
    laboratorio: laboratorio,
    equipoId: equipoId,
    alumno: alumno,
    orden: orden,
    descendente: descendente,
  );

  FiltroHistorialUso conFechas(DateTime? primero, DateTime? ultimo) =>
      _filtrado(
        desde: primero,
        hasta: ultimo,
        laboratorio: laboratorio,
        equipoId: equipoId,
        alumno: alumno,
      );

  /// El equipo elegido es de un laboratorio: cambiarlo lo quita.
  FiltroHistorialUso conLaboratorio(String? valor) => _filtrado(
    desde: desde,
    hasta: hasta,
    laboratorio: valor,
    equipoId: valor == laboratorio ? equipoId : null,
    alumno: alumno,
  );

  FiltroHistorialUso conEquipo(int? valor) => _filtrado(
    desde: desde,
    hasta: hasta,
    laboratorio: laboratorio,
    equipoId: valor,
    alumno: alumno,
  );

  /// Sin espacios de más; vacío es sin filtro.
  FiltroHistorialUso conAlumno(String? valor) {
    final texto = valor?.trim() ?? '';
    return _filtrado(
      desde: desde,
      hasta: hasta,
      laboratorio: laboratorio,
      equipoId: equipoId,
      alumno: texto.isEmpty ? null : texto,
    );
  }

  /// Quita los filtros y conserva el orden.
  FiltroHistorialUso sinFiltros() =>
      FiltroHistorialUso(orden: orden, descendente: descendente);

  /// La misma columna invierte el sentido; otra empieza en su sentido
  /// habitual. Vuelve a la primera página.
  FiltroHistorialUso ordenarPor(ColumnaUso columna) => FiltroHistorialUso(
    desde: desde,
    hasta: hasta,
    laboratorio: laboratorio,
    equipoId: equipoId,
    alumno: alumno,
    orden: columna,
    descendente: columna == orden
        ? !descendente
        : columna.descendentePorDefecto,
  );

  FiltroHistorialUso enPagina(int numero) => FiltroHistorialUso(
    desde: desde,
    hasta: hasta,
    laboratorio: laboratorio,
    equipoId: equipoId,
    alumno: alumno,
    orden: orden,
    descendente: descendente,
    pagina: numero < 1 ? 1 : numero,
  );
}

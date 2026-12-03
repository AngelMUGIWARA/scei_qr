// CAPA: DOMINIO — Agregados del dashboard del administrador (HU-AD-10).

/// Incidencias por estado.
class ConteoEstados {
  const ConteoEstados({
    required this.pendientes,
    required this.enAtencion,
    required this.resueltas,
  });

  static const cero = ConteoEstados(pendientes: 0, enAtencion: 0, resueltas: 0);

  final int pendientes;
  final int enAtencion;
  final int resueltas;

  int get total => pendientes + enAtencion + resueltas;

  /// Pendientes y en atención.
  int get abiertas => pendientes + enAtencion;
}

class IncidenciasDeLaboratorio {
  const IncidenciasDeLaboratorio({
    required this.laboratorio,
    required this.conteo,
  });

  /// `null`: equipos sin laboratorio.
  final String? laboratorio;
  final ConteoEstados conteo;
}

class EquipoResumen {
  const EquipoResumen({
    required this.id,
    required this.codigo,
    required this.nombre,
    this.laboratorio,
    this.activo = true,
  });

  final int id;
  final String codigo;
  final String nombre;
  final String? laboratorio;

  /// Los dados de baja cuentan: sus datos son del periodo.
  final bool activo;
}

class EquipoConIncidencias {
  const EquipoConIncidencias({required this.equipo, required this.total});

  final EquipoResumen equipo;
  final int total;
}

class EquipoUsado {
  const EquipoUsado({
    required this.equipo,
    required this.usos,
    required this.tiempo,
  });

  final EquipoResumen equipo;
  final int usos;

  /// Solo de los usos terminados.
  final Duration tiempo;
}

class Dashboard {
  const Dashboard({
    required this.incidencias,
    this.porLaboratorio = const [],
    this.promedioResolucion,
    this.resueltasConTiempo = 0,
    this.equiposConMasIncidencias = const [],
    this.usos = 0,
    this.usosEnCurso = 0,
    this.tiempoDeUso = Duration.zero,
    this.equiposMasUsados = const [],
  });

  final ConteoEstados incidencias;

  /// De más a menos incidencias.
  final List<IncidenciasDeLaboratorio> porLaboratorio;

  /// De las reportadas en el periodo que ya se resolvieron; `null` sin ellas.
  final Duration? promedioResolucion;
  final int resueltasConTiempo;

  /// Los 5 con más incidencias.
  final List<EquipoConIncidencias> equiposConMasIncidencias;

  final int usos;
  final int usosEnCurso;

  /// De los usos terminados.
  final Duration tiempoDeUso;

  /// Los 5 con más usos.
  final List<EquipoUsado> equiposMasUsados;

  bool get vacio => incidencias.total == 0 && usos == 0;
}

/// "45 min", "3 h", "3 h 20 min", "2 d 4 h".
String formatearDuracion(Duration duracion) {
  final total = duracion.isNegative ? Duration.zero : duracion;
  if (total.inHours < 1) return '${total.inMinutes} min';
  if (total.inDays < 1) {
    final minutos = total.inMinutes.remainder(60);
    return minutos == 0
        ? '${total.inHours} h'
        : '${total.inHours} h $minutos min';
  }
  final horas = total.inHours.remainder(24);
  return horas == 0 ? '${total.inDays} d' : '${total.inDays} d $horas h';
}

/// Horas de uso sin pasar a días: "45 min", "3 h", "125 h 30 min".
String formatearHoras(Duration duracion) {
  final total = duracion.isNegative ? Duration.zero : duracion;
  if (total.inHours < 1) return '${total.inMinutes} min';
  final minutos = total.inMinutes.remainder(60);
  return minutos == 0
      ? '${total.inHours} h'
      : '${total.inHours} h $minutos min';
}

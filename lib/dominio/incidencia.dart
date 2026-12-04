// CAPA: DOMINIO — Incidencia reportada por un alumno.
//
// HU-AL-06: el alumno reporta una falla en la computadora que usa.
// El sistema crea la incidencia con estado "Pendiente" y devuelve un folio
// de seguimiento.

/// Tipos de problema que el alumno puede reportar (CA HU-AL-06).
enum TipoProblema {
  hardware,
  software,
  red,
  perifericos,
  otro;

  /// Etiqueta visible en la UI.
  String get etiqueta {
    switch (this) {
      case TipoProblema.hardware:
        return 'Hardware';
      case TipoProblema.software:
        return 'Software';
      case TipoProblema.red:
        return 'Red';
      case TipoProblema.perifericos:
        return 'Periféricos';
      case TipoProblema.otro:
        return 'Otro';
    }
  }

  /// Valor del campo `tipo` en la API.
  String get valorApi => name.toUpperCase();

  static TipoProblema desdeApi(String valor) {
    switch (valor.toUpperCase()) {
      case 'HARDWARE':
        return TipoProblema.hardware;
      case 'SOFTWARE':
        return TipoProblema.software;
      case 'RED':
        return TipoProblema.red;
      case 'PERIFERICOS':
        return TipoProblema.perifericos;
      default:
        return TipoProblema.otro;
    }
  }
}

/// Estados de una incidencia (README §3).
enum EstadoIncidencia {
  pendiente('PENDIENTE', 'Pendiente'),
  enAtencion('EN_ATENCION', 'En atención'),
  resuelta('RESUELTA', 'Resuelta');

  const EstadoIncidencia(this.valorApi, this.etiqueta);

  final String valorApi;

  /// Etiqueta visible en la UI.
  final String etiqueta;

  static EstadoIncidencia desdeApi(String valor) => values.firstWhere(
    (estado) => estado.valorApi == valor.toUpperCase(),
    orElse: () => throw FormatException('Estado de incidencia: $valor'),
  );
}

/// HU-AL-07: cambio de estado de una incidencia.
class CambioEstado {
  const CambioEstado({
    required this.nuevo,
    required this.fecha,
    this.anterior,
    this.autor,
    this.motivo,
  });

  /// Nulo en la creación del reporte.
  final EstadoIncidencia? anterior;
  final EstadoIncidencia nuevo;
  final DateTime fecha;

  /// Nombre de quien hizo el cambio, si su cuenta aún existe.
  final String? autor;

  /// HU-AD-03: por qué cambió cuando no lo decidió quien la atiende (por
  /// ejemplo, su técnico fue dado de baja).
  final String? motivo;
}

/// HU-ST-06: nota agregada después de resolver la incidencia.
class NotaIncidencia {
  const NotaIncidencia({required this.texto, required this.fecha, this.autor});

  final String texto;
  final DateTime fecha;

  /// Nombre de quien la escribió, si su cuenta aún existe.
  final String? autor;
}

/// Entidad de dominio que representa una incidencia reportada.
class Incidencia {
  const Incidencia({
    required this.id,
    required this.folio,
    required this.equipoId,
    required this.alumnoId,
    required this.tipo,
    required this.descripcion,
    required this.estado,
    required this.fechaReporte,
    this.equipoIdentificador,
    this.equipoUbicacion,
    this.tieneFoto = false,
    this.solucion,
    this.historial = const [],
    this.notas = const [],
    this.laboratorio,
    this.alumnoNombre,
    this.alumnoMatricula,
    this.tecnicoId,
    this.tecnicoNombre,
    this.resueltaEn,
  });

  final int id;

  /// Folio visible para el alumno (CA HU-AL-06: "Se muestra al alumno un
  /// folio para dar seguimiento al reporte").
  final String folio;

  final int equipoId;
  final int alumnoId;
  final TipoProblema tipo;

  /// Descripción obligatoria del problema (CA HU-AL-06).
  final String descripcion;

  final EstadoIncidencia estado;
  final DateTime fechaReporte;

  // Datos del equipo embebidos para mostrar en confirmación.
  final String? equipoIdentificador;
  final String? equipoUbicacion;

  /// HU-AL-08: la imagen se pide aparte, con la sesión.
  final bool tieneFoto;

  /// HU-AL-07: solución que registró soporte, si ya existe.
  final String? solucion;

  /// HU-AL-07: cambios de estado, del más antiguo al más reciente. Solo viene
  /// en el detalle.
  final List<CambioEstado> historial;

  /// HU-ST-06: notas posteriores al cierre, de la más antigua a la más
  /// reciente. Solo vienen en el detalle.
  final List<NotaIncidencia> notas;

  /// HU-ST-02: laboratorio del equipo, si lo tiene.
  final String? laboratorio;

  /// HU-ST-03: nombre de quien reportó.
  final String? alumnoNombre;

  /// HU-AD-09: solo en la supervisión del administrador.
  final String? alumnoMatricula;

  /// HU-ST-04: técnico asignado, si lo hay.
  final int? tecnicoId;
  final String? tecnicoNombre;

  /// HU-ST-05: solo quien la atiende puede resolverla.
  bool sePuedeResolver(int usuarioId) =>
      estado == EstadoIncidencia.enAtencion && tecnicoId == usuarioId;

  /// HU-ST-07: cuándo se resolvió, según el servidor (también en listas).
  final DateTime? resueltaEn;

  /// HU-ST-06: cuándo se resolvió; sin dato del servidor, según el historial.
  DateTime? get fechaResolucion {
    if (resueltaEn case final fecha?) return fecha;
    for (final cambio in historial.reversed) {
      if (cambio.nuevo == EstadoIncidencia.resuelta) return cambio.fecha;
    }
    return null;
  }

  /// HU-ST-06: después de resolverla, lo nuevo se agrega como nota.
  bool get admiteNotas => estado == EstadoIncidencia.resuelta;

  /// HU-ST-04: pendiente, o en atención sin nadie que la atienda.
  bool get sePuedeTomar => switch (estado) {
    EstadoIncidencia.pendiente => true,
    EstadoIncidencia.enAtencion => tecnicoId == null,
    EstadoIncidencia.resuelta => false,
  };
}

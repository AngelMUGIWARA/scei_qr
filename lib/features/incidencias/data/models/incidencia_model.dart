import '../../../../dominio/incidencia.dart';

/// Modelo de datos que mapea la respuesta JSON del backend a la entidad
/// [Incidencia] del dominio.
///
/// Contrato real de `POST /incidencias` (serializador `incident_public`):
/// ```json
/// {
///   "id": 1,
///   "folio": "INC-2026-0001",
///   "tipo": "HARDWARE",
///   "equipoId": 3,
///   "reportadaPorId": 7,
///   "atendidaPorId": null,
///   "titulo": "Hardware",
///   "descripcion": "La pantalla parpadea",
///   "fotoUrl": null,
///   "estado": "PENDIENTE",
///   "solucion": null,
///   "creadaEn": "2026-11-25T10:30:00.000Z",
///   "actualizadaEn": "2026-11-25T10:30:00.000Z",
///   "equipo": { "codigo": "PC-LAB1-01", "ubicacion": "Laboratorio 1" },
///   "reportadaPor": { "id": 7, "username": "alumno1", "fullName": "..." },
///   "atendidaPor": null
/// }
/// ```
///
/// El `folio` siempre es el del servidor: nunca se inventa en la app.
class IncidenciaModel {
  const IncidenciaModel({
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
  final String folio;
  final int equipoId;
  final int alumnoId;
  final TipoProblema tipo;
  final String descripcion;
  final EstadoIncidencia estado;
  final DateTime fechaReporte;
  final String? equipoIdentificador;
  final String? equipoUbicacion;
  final bool tieneFoto;
  final String? solucion;
  final List<CambioEstado> historial;
  final List<NotaIncidencia> notas;
  final String? laboratorio;
  final String? alumnoNombre;
  final String? alumnoMatricula;
  final int? tecnicoId;
  final String? tecnicoNombre;
  final DateTime? resueltaEn;

  factory IncidenciaModel.fromJson(Map<String, dynamic> json) {
    final rawId = json['id'];
    final rawFolio = json['folio'];
    final rawTipo = json['tipo'];
    final rawFoto = json['fotoUrl'];
    final rawEquipoId = json['equipoId'];
    final rawAlumnoId = json['reportadaPorId'];
    final rawDescripcion = json['descripcion'];
    final rawEstado = json['estado'];
    final rawFecha = json['creadaEn'];
    final rawSolucion = json['solucion'];
    final rawHistorial = json['historial'];
    final rawNotas = json['notas'];
    final rawAlumno = json['reportadaPor'];
    final rawTecnicoId = json['atendidaPorId'];
    final rawTecnico = json['atendidaPor'];
    final rawResuelta = json['resueltaEn'];

    if (rawId is! num ||
        rawFolio is! String ||
        rawFolio.trim().isEmpty ||
        rawTipo is! String ||
        rawEquipoId is! num ||
        rawAlumnoId is! num ||
        rawDescripcion is! String ||
        rawEstado is! String ||
        rawFecha is! String) {
      throw const FormatException('Respuesta de incidencia inválida');
    }

    // Datos del equipo embebidos (opcionales).
    String? equipoIdentificador;
    String? equipoUbicacion;
    String? laboratorio;
    final rawEquipo = json['equipo'];
    if (rawEquipo is Map<String, dynamic>) {
      final codigo = rawEquipo['codigo'];
      final ubicacion = rawEquipo['ubicacion'];
      equipoIdentificador = codigo is String ? codigo : null;
      equipoUbicacion = ubicacion is String ? ubicacion : null;
      laboratorio = _texto(rawEquipo['laboratorio']);
    }

    return IncidenciaModel(
      id: rawId.toInt(),
      folio: rawFolio,
      equipoId: rawEquipoId.toInt(),
      alumnoId: rawAlumnoId.toInt(),
      tipo: TipoProblema.desdeApi(rawTipo),
      descripcion: rawDescripcion,
      estado: EstadoIncidencia.desdeApi(rawEstado),
      fechaReporte: DateTime.parse(rawFecha),
      equipoIdentificador: equipoIdentificador,
      equipoUbicacion: equipoUbicacion,
      tieneFoto: rawFoto is String && rawFoto.isNotEmpty,
      solucion: rawSolucion is String && rawSolucion.trim().isNotEmpty
          ? rawSolucion.trim()
          : null,
      historial: rawHistorial is List
          ? [for (final cambio in rawHistorial) _cambio(cambio)]
          : const [],
      notas: rawNotas is List
          ? [for (final nota in rawNotas) _nota(nota)]
          : const [],
      laboratorio: laboratorio,
      alumnoNombre: rawAlumno is Map<String, dynamic>
          ? _texto(rawAlumno['fullName'])
          : null,
      alumnoMatricula: rawAlumno is Map<String, dynamic>
          ? _texto(rawAlumno['matricula'])
          : null,
      tecnicoId: rawTecnicoId is num ? rawTecnicoId.toInt() : null,
      tecnicoNombre: rawTecnico is Map<String, dynamic>
          ? _texto(rawTecnico['fullName'])
          : null,
      resueltaEn: rawResuelta is String ? DateTime.parse(rawResuelta) : null,
    );
  }

  Incidencia toEntity() => Incidencia(
    id: id,
    folio: folio,
    equipoId: equipoId,
    alumnoId: alumnoId,
    tipo: tipo,
    descripcion: descripcion,
    estado: estado,
    fechaReporte: fechaReporte,
    equipoIdentificador: equipoIdentificador,
    equipoUbicacion: equipoUbicacion,
    tieneFoto: tieneFoto,
    solucion: solucion,
    historial: historial,
    notas: notas,
    laboratorio: laboratorio,
    alumnoNombre: alumnoNombre,
    alumnoMatricula: alumnoMatricula,
    tecnicoId: tecnicoId,
    tecnicoNombre: tecnicoNombre,
    resueltaEn: resueltaEn,
  );

  static String? _texto(Object? valor) =>
      valor is String && valor.trim().isNotEmpty ? valor.trim() : null;

  static NotaIncidencia _nota(Object? json) {
    if (json is! Map<String, dynamic>) {
      throw const FormatException('Nota inválida');
    }
    final autor = json['autor'];
    return NotaIncidencia(
      texto: json['texto'] as String,
      fecha: DateTime.parse(json['fecha'] as String),
      autor: autor is Map<String, dynamic> ? _texto(autor['fullName']) : null,
    );
  }

  static CambioEstado _cambio(Object? json) {
    if (json is! Map<String, dynamic>) {
      throw const FormatException('Cambio de estado inválido');
    }
    final anterior = json['estadoAnterior'];
    final usuario = json['usuario'];
    final autor = usuario is Map<String, dynamic> ? usuario['fullName'] : null;
    final motivo = json['motivo'];
    return CambioEstado(
      anterior: anterior == null
          ? null
          : EstadoIncidencia.desdeApi(anterior as String),
      nuevo: EstadoIncidencia.desdeApi(json['estadoNuevo'] as String),
      fecha: DateTime.parse(json['fecha'] as String),
      autor: autor is String && autor.trim().isNotEmpty ? autor.trim() : null,
      motivo: motivo is String && motivo.trim().isNotEmpty
          ? motivo.trim()
          : null,
    );
  }
}

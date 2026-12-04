import '../../../../dominio/uso.dart';
import '../../../equipos/data/models/equipo_model.dart';

class UsoModel {
  const UsoModel({
    required this.id,
    required this.alumnoId,
    required this.equipoId,
    required this.inicio,
    required this.estado,
    this.fin,
    this.equipo,
    this.alumno,
    this.cierre,
    this.cerradoPor,
  });

  final int id;
  final int alumnoId;
  final int equipoId;
  final DateTime inicio;
  final DateTime? fin;
  final EstadoUso estado;
  final EquipoModel? equipo;
  final AlumnoDeUso? alumno;
  final CierreUso? cierre;
  final String? cerradoPor;

  factory UsoModel.fromJson(Map<String, dynamic> json) {
    final rawId = json['id'];
    final rawAlumnoId = json['alumnoId'];
    final rawEquipoId = json['equipoId'];
    final rawInicio = json['inicio'];

    if (rawId is! num ||
        rawAlumnoId is! num ||
        rawEquipoId is! num ||
        rawInicio is! String) {
      throw const FormatException('Respuesta de uso inválida');
    }

    final rawEquipo = json['equipo'];
    final rawEstado = json['estado'];

    return UsoModel(
      id: rawId.toInt(),
      alumnoId: rawAlumnoId.toInt(),
      equipoId: rawEquipoId.toInt(),
      inicio: DateTime.parse(rawInicio),
      fin: _fecha(json['fin']),
      estado: EstadoUso.desdeApi(rawEstado is String ? rawEstado : 'ACTIVO'),
      equipo: rawEquipo is Map<String, dynamic>
          ? EquipoModel.fromJson(rawEquipo)
          : null,
      alumno: _alumno(json['alumno']),
      cierre: CierreUso.desdeApi(json['cierre']),
      cerradoPor: _nombre(json['cerradoPor']),
    );
  }

  /// HU-AL-04: solo lo incluye el historial del administrador.
  static String? _nombre(Object? valor) {
    if (valor is! Map<String, dynamic>) return null;
    final nombre = valor['fullName'];
    if (nombre is String && nombre.trim().isNotEmpty) return nombre.trim();
    final usuario = valor['username'];
    return usuario is String && usuario.isNotEmpty ? usuario : null;
  }

  /// HU-AD-08: solo lo incluye el historial del administrador.
  static AlumnoDeUso? _alumno(Object? valor) {
    if (valor is! Map<String, dynamic>) return null;
    final id = valor['id'];
    final usuario = valor['username'];
    if (id is! num || usuario is! String) return null;
    final nombre = valor['fullName'];
    final matricula = valor['matricula'];
    return AlumnoDeUso(
      id: id.toInt(),
      usuario: usuario,
      nombre: nombre is String && nombre.isNotEmpty ? nombre : usuario,
      matricula: matricula is String && matricula.isNotEmpty ? matricula : null,
    );
  }

  Uso toEntity() => Uso(
    id: id,
    alumnoId: alumnoId,
    equipoId: equipoId,
    inicio: inicio,
    fin: fin,
    estado: estado,
    equipo: equipo?.toEntity(),
    alumno: alumno,
    cierre: cierre,
    cerradoPor: cerradoPor,
  );

  static DateTime? _fecha(Object? value) {
    if (value is! String) return null;
    return DateTime.tryParse(value);
  }
}

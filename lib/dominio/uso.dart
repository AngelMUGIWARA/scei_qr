// CAPA: DOMINIO — Registro de uso de un equipo (HU-AL-03, HU-AL-04).
//
// `inicio` y `fin` son las fechas que asigna el servidor (UTC). La duración
// se calcula siempre con ellas, nunca con la hora del dispositivo.
import 'equipo.dart';

enum EstadoUso {
  activo,
  finalizado;

  static EstadoUso desdeApi(String valor) {
    return valor.toUpperCase() == 'FINALIZADO'
        ? EstadoUso.finalizado
        : EstadoUso.activo;
  }

  String get valorApi => name.toUpperCase();
}

/// HU-AL-04: quién terminó el uso.
enum CierreUso {
  /// Lo finalizó el alumno.
  alumno,

  /// Lo finalizó el administrador, o se cerró al dar de baja el equipo o al
  /// alumno.
  admin,

  /// Se cerró solo al cumplir el tiempo máximo.
  automatico;

  /// `null` mientras sigue activo o si el valor no se reconoce.
  static CierreUso? desdeApi(Object? valor) => switch (valor) {
    'ALUMNO' => CierreUso.alumno,
    'ADMIN' => CierreUso.admin,
    'AUTOMATICO' => CierreUso.automatico,
    _ => null,
  };
}

/// HU-AD-08: el alumno de un uso, tal como lo ve el administrador.
class AlumnoDeUso {
  const AlumnoDeUso({
    required this.id,
    required this.nombre,
    required this.usuario,
    this.matricula,
  });

  final int id;
  final String nombre;
  final String usuario;
  final String? matricula;
}

class Uso {
  const Uso({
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
  final Equipo? equipo;

  /// Solo en el historial del administrador.
  final AlumnoDeUso? alumno;

  /// HU-AL-04: nulo mientras sigue activo.
  final CierreUso? cierre;

  /// HU-AL-04: nombre de quien lo finalizó; solo en el historial del
  /// administrador.
  final String? cerradoPor;

  bool get estaActivo => estado == EstadoUso.activo;

  /// HU-AL-04: duración del uso (`fin - inicio`). Nula mientras el uso
  /// siga activo (el servidor todavía no asignó `fin`).
  Duration? get duracion {
    final fecha = fin;
    if (fecha == null) return null;
    return fecha.difference(inicio);
  }
}

/// HU-AL-04: cómo terminó, si no lo finalizó el alumno.
String? etiquetaCierre(Uso uso) => switch (uso.cierre) {
  CierreUso.automatico => 'Cerrado automáticamente',
  CierreUso.admin => 'Finalizado por administración',
  CierreUso.alumno || null => null,
};

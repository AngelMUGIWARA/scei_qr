import '../../../../dominio/estadisticas.dart';

/// HU-AD-10: respuesta de `GET /reportes/dashboard`.
///
/// ```json
/// {
///   "desde": "...Z", "hasta": "...Z",
///   "incidencias": {
///     "total": 14, "pendientes": 7, "enAtencion": 3, "resueltas": 4,
///     "porLaboratorio": [{ "laboratorio": "Lab 1", "total": 7, "pendientes": 3,
///                          "enAtencion": 1, "resueltas": 3 }],
///     "resolucion": { "promedioSegundos": 21600, "resueltas": 4 },
///     "equiposConMas": [{ "equipo": { "id": 1, "codigo": "PC-01", "nombre": "...",
///                                     "laboratorio": "Lab 1", "activo": true },
///                         "total": 4 }]
///   },
///   "usos": { "total": 11, "enCurso": 1, "segundos": 23700,
///             "equiposMasUsados": [{ "equipo": {...}, "total": 3, "segundos": 1800 }] }
/// }
/// ```
/// Lanza [FormatException] si falta algo obligatorio.
Dashboard dashboardDesdeJson(Map<String, dynamic> json) {
  final incidencias = _mapa(json['incidencias']);
  final usos = _mapa(json['usos']);
  final resolucion = _mapa(incidencias['resolucion']);
  final promedio = resolucion['promedioSegundos'];
  if (promedio != null && promedio is! num) {
    throw const FormatException('promedioSegundos inválido');
  }
  return Dashboard(
    incidencias: _conteo(incidencias),
    porLaboratorio: [
      for (final fila in _lista(incidencias['porLaboratorio']))
        IncidenciasDeLaboratorio(
          laboratorio: _textoOpcional(_mapa(fila)['laboratorio']),
          conteo: _conteo(_mapa(fila)),
        ),
    ],
    promedioResolucion: promedio == null
        ? null
        : Duration(seconds: (promedio as num).round()),
    resueltasConTiempo: _entero(resolucion['resueltas']),
    equiposConMasIncidencias: [
      for (final fila in _lista(incidencias['equiposConMas']))
        EquipoConIncidencias(
          equipo: _equipo(_mapa(fila)['equipo']),
          total: _entero(_mapa(fila)['total']),
        ),
    ],
    usos: _entero(usos['total']),
    usosEnCurso: _entero(usos['enCurso']),
    tiempoDeUso: Duration(seconds: _entero(usos['segundos'])),
    equiposMasUsados: [
      for (final fila in _lista(usos['equiposMasUsados']))
        EquipoUsado(
          equipo: _equipo(_mapa(fila)['equipo']),
          usos: _entero(_mapa(fila)['total']),
          tiempo: Duration(seconds: _entero(_mapa(fila)['segundos'])),
        ),
    ],
  );
}

ConteoEstados _conteo(Map<String, dynamic> json) => ConteoEstados(
  pendientes: _entero(json['pendientes']),
  enAtencion: _entero(json['enAtencion']),
  resueltas: _entero(json['resueltas']),
);

EquipoResumen _equipo(Object? valor) {
  final json = _mapa(valor);
  final id = json['id'];
  final codigo = json['codigo'];
  final nombre = json['nombre'];
  if (id is! num || codigo is! String || nombre is! String) {
    throw const FormatException('Equipo inválido');
  }
  final activo = json['activo'];
  return EquipoResumen(
    id: id.toInt(),
    codigo: codigo,
    nombre: nombre,
    laboratorio: _textoOpcional(json['laboratorio']),
    activo: activo is bool ? activo : true,
  );
}

Map<String, dynamic> _mapa(Object? valor) => valor is Map<String, dynamic>
    ? valor
    : throw const FormatException('Se esperaba un objeto');

List<Object?> _lista(Object? valor) => valor is List
    ? valor
    : throw const FormatException('Se esperaba una lista');

int _entero(Object? valor) => valor is num && valor >= 0
    ? valor.toInt()
    : throw const FormatException('Se esperaba un número');

/// Vacío o en blanco cuenta como sin laboratorio.
String? _textoOpcional(Object? valor) {
  if (valor is! String) return null;
  final limpio = valor.trim();
  return limpio.isEmpty ? null : limpio;
}

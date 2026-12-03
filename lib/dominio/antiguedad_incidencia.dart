// CAPA: DOMINIO — Antigüedad de una incidencia y su nivel de atraso
// (HU-AD-09).

import 'incidencia.dart';

/// Qué tan atrasada está una incidencia abierta.
enum NivelAtraso {
  /// Resuelta, o abierta hace menos de [horasAtraso].
  aTiempo,

  /// Abierta desde hace [horasAtraso] o más.
  atrasada,

  /// Abierta desde hace [horasCritica] o más.
  critica,
}

/// Coincide con el filtro "Solo atrasadas" del servidor.
const horasAtraso = 24;
const horasCritica = 72;

/// Abierta: desde el reporte hasta [ahora]. Resuelta: lo que tardó en
/// resolverse, o `null` si no se sabe cuándo.
Duration? antiguedadDe(Incidencia incidencia, DateTime ahora) {
  if (incidencia.estado == EstadoIncidencia.resuelta) {
    return incidencia.fechaResolucion?.difference(incidencia.fechaReporte);
  }
  final transcurrido = ahora.difference(incidencia.fechaReporte);
  // Un reloj del dispositivo atrasado no da antigüedades negativas.
  return transcurrido.isNegative ? Duration.zero : transcurrido;
}

NivelAtraso nivelDe(Incidencia incidencia, DateTime ahora) {
  if (incidencia.estado == EstadoIncidencia.resuelta) {
    return NivelAtraso.aTiempo;
  }
  final horas = antiguedadDe(incidencia, ahora)!.inMinutes / 60;
  if (horas >= horasCritica) return NivelAtraso.critica;
  if (horas >= horasAtraso) return NivelAtraso.atrasada;
  return NivelAtraso.aTiempo;
}

/// "45 min", "3 h", "2 d 4 h".
String formatearAntiguedad(Duration duracion) {
  final total = duracion.isNegative ? Duration.zero : duracion;
  if (total.inHours < 1) return '${total.inMinutes} min';
  if (total.inDays < 1) return '${total.inHours} h';
  final horas = total.inHours.remainder(24);
  return horas == 0 ? '${total.inDays} d' : '${total.inDays} d $horas h';
}

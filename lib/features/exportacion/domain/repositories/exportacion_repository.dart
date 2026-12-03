import '../../../../dominio/exportacion.dart';
import '../../../../dominio/filtro_historial_uso.dart';
import '../../../../dominio/filtro_supervision.dart';

/// HU-AD-11: lo filtrado en pantalla, completo, en PDF o CSV. [zonaMinutos]
/// es el desfase de la hora local, para que el archivo muestre las mismas
/// horas que la pantalla.
abstract class ExportacionRepository {
  Future<ArchivoExportado> exportarHistorialUso(
    FiltroHistorialUso filtro,
    FormatoExportacion formato, {
    required int zonaMinutos,
  });

  Future<ArchivoExportado> exportarSupervision(
    FiltroSupervision filtro,
    FormatoExportacion formato, {
    required int zonaMinutos,
  });
}

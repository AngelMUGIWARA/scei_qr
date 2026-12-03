import '../../../../dominio/filtro_historial_uso.dart';
import '../pagina_historial_uso.dart';

/// HU-AD-08: registros de uso de todos los alumnos, para el administrador.
abstract class HistorialUsoRepository {
  Future<PaginaHistorialUso> consultarHistorial(FiltroHistorialUso filtro);
}

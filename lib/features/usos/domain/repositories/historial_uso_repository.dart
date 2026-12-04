import '../../../../dominio/filtro_historial_uso.dart';
import '../../../../dominio/uso.dart';
import '../pagina_historial_uso.dart';

/// HU-AD-08: registros de uso de todos los alumnos, para el administrador.
abstract class HistorialUsoRepository {
  Future<PaginaHistorialUso> consultarHistorial(FiltroHistorialUso filtro);

  /// HU-AL-04: cierra un uso que el alumno olvidó finalizar.
  Future<Uso> finalizarUso(int usoId);
}

import '../../../../dominio/filtro_supervision.dart';
import '../pagina_supervision.dart';

/// HU-AD-09: todas las incidencias, para el administrador.
abstract class SupervisionRepository {
  Future<PaginaSupervision> consultar(FiltroSupervision filtro);
}

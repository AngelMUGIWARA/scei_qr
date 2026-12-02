import '../../../../dominio/filtro_incidencias.dart';
import '../../../../dominio/incidencia.dart';
import '../../domain/usecases/listar_incidencias_usecase.dart';
import '../../domain/usecases/listar_laboratorios_usecase.dart';
import 'consulta_provider.dart';

/// Filtro vigente, compartido con la consulta.
class _Filtro {
  _Filtro(this.valor);

  FiltroIncidencias valor;
}

/// HU-ST-02, HU-ST-04 y HU-ST-07: una sección de la bandeja de soporte con
/// sus filtros. Actualizar los conserva.
class IncidenciasSoporteProvider extends ConsultaProvider<List<Incidencia>> {
  factory IncidenciasSoporteProvider({
    required ListarIncidenciasUseCase listarIncidencias,
    required ListarLaboratoriosUseCase listarLaboratorios,
    SeccionIncidencias seccion = SeccionIncidencias.todas,
  }) => IncidenciasSoporteProvider._(
    listarIncidencias,
    listarLaboratorios,
    _Filtro(FiltroIncidencias(seccion: seccion)),
  );

  IncidenciasSoporteProvider._(
    ListarIncidenciasUseCase listar,
    this._listarLaboratorios,
    this._filtro,
  ) : super(() => listar(_filtro.valor));

  final ListarLaboratoriosUseCase _listarLaboratorios;
  final _Filtro _filtro;
  List<String> _laboratorios = const [];

  FiltroIncidencias get filtro => _filtro.valor;

  /// Incluye el elegido aunque el servidor ya no lo devuelva.
  List<String> get laboratorios {
    final elegido = filtro.laboratorio;
    return elegido == null || _laboratorios.contains(elegido)
        ? _laboratorios
        : [..._laboratorios, elegido];
  }

  @override
  Future<void> cargar() async {
    await Future.wait([super.cargar(), _cargarLaboratorios()]);
  }

  Future<void> filtrar(FiltroIncidencias filtro) {
    _filtro.valor = filtro;
    return reiniciar();
  }

  Future<void> limpiarFiltros() =>
      filtrar(FiltroIncidencias(seccion: filtro.seccion));

  Future<void> _cargarLaboratorios() async {
    try {
      _laboratorios = await _listarLaboratorios();
    } catch (_) {
      // Sin ellos solo falta un filtro; se vuelven a pedir al actualizar.
      return;
    }
    notificar();
  }
}

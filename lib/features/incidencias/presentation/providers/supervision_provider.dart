import '../../../../dominio/filtro_supervision.dart';
import '../../../../dominio/tecnico.dart';
import '../../../usuarios/domain/usecases/listar_tecnicos_usecase.dart';
import '../../domain/pagina_supervision.dart';
import '../../domain/usecases/listar_laboratorios_usecase.dart';
import '../../domain/usecases/supervisar_incidencias_usecase.dart';
import 'consulta_provider.dart';

/// Filtro vigente, compartido con la consulta.
class _Filtro {
  _Filtro(this.valor);

  FiltroSupervision valor;
}

/// HU-AD-09: una página de incidencias con sus filtros y orden. Actualizar
/// conserva la página, los filtros y el orden.
class SupervisionProvider extends ConsultaProvider<PaginaSupervision> {
  factory SupervisionProvider({
    required SupervisarIncidenciasUseCase consultar,
    required ListarLaboratoriosUseCase listarLaboratorios,
    required ListarTecnicosUseCase listarTecnicos,
  }) => SupervisionProvider._(
    consultar,
    listarLaboratorios,
    listarTecnicos,
    _Filtro(const FiltroSupervision()),
  );

  SupervisionProvider._(
    SupervisarIncidenciasUseCase consultar,
    this._listarLaboratorios,
    this._listarTecnicos,
    this._filtro,
  ) : super(() => consultar(_filtro.valor));

  final ListarLaboratoriosUseCase _listarLaboratorios;
  final ListarTecnicosUseCase _listarTecnicos;
  final _Filtro _filtro;
  List<String> _laboratorios = const [];
  List<Tecnico> _tecnicos = const [];

  FiltroSupervision get filtro => _filtro.valor;

  /// Incluye el elegido aunque el servidor ya no lo devuelva.
  List<String> get laboratorios {
    final elegido = filtro.laboratorio;
    return elegido == null || _laboratorios.contains(elegido)
        ? _laboratorios
        : [..._laboratorios, elegido];
  }

  /// Todos, también los dados de baja: pueden tener incidencias. Por nombre.
  List<Tecnico> get tecnicos =>
      [..._tecnicos]
        ..sort((a, b) => a.nombreCompleto.compareTo(b.nombreCompleto));

  @override
  Future<void> cargar() async {
    await Future.wait([_consultarPagina(), _cargarOpciones()]);
  }

  Future<void> _consultarPagina() async {
    await super.cargar();
    // Si entretanto hay menos incidencias, la página pedida ya no existe.
    final pagina = datos;
    if (pagina != null &&
        pagina.incidencias.isEmpty &&
        pagina.pagina > pagina.totalPaginas) {
      _filtro.valor = filtro.enPagina(pagina.totalPaginas);
      await super.cargar();
    }
  }

  Future<void> filtrar(FiltroSupervision nuevo) {
    _filtro.valor = nuevo;
    return reiniciar();
  }

  Future<void> limpiarFiltros() => filtrar(filtro.sinFiltros());

  Future<void> ordenarPor(ColumnaIncidencia columna) =>
      filtrar(filtro.ordenarPor(columna));

  Future<void> irAPagina(int numero) => filtrar(filtro.enPagina(numero));

  /// Se piden una vez; si fallan, en la siguiente consulta. Sin ellas solo
  /// faltan dos filtros.
  Future<void> _cargarOpciones() async {
    var cambio = false;
    if (_laboratorios.isEmpty) {
      try {
        _laboratorios = await _listarLaboratorios();
        cambio = true;
      } catch (_) {}
    }
    if (_tecnicos.isEmpty) {
      try {
        _tecnicos = await _listarTecnicos();
        cambio = true;
      } catch (_) {}
    }
    if (cambio) notificar();
  }
}

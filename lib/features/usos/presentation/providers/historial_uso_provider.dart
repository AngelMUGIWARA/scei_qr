import '../../../../dominio/equipo.dart';
import '../../../../dominio/filtro_historial_uso.dart';
import '../../../equipos/domain/usecases/listar_equipos_usecase.dart';
import '../../../incidencias/presentation/providers/consulta_provider.dart';
import '../../domain/pagina_historial_uso.dart';
import '../../domain/usecases/consultar_historial_uso_usecase.dart';

/// Filtro vigente, compartido con la consulta.
class _Filtro {
  _Filtro(this.valor);

  FiltroHistorialUso valor;
}

/// HU-AD-08: una página del historial de uso con sus filtros y orden.
/// Actualizar conserva la página, los filtros y el orden.
class HistorialUsoProvider extends ConsultaProvider<PaginaHistorialUso> {
  factory HistorialUsoProvider({
    required ConsultarHistorialUsoUseCase consultar,
    required ListarEquiposUseCase listarEquipos,
  }) => HistorialUsoProvider._(
    consultar,
    listarEquipos,
    _Filtro(const FiltroHistorialUso()),
  );

  HistorialUsoProvider._(
    ConsultarHistorialUsoUseCase consultar,
    this._listarEquipos,
    this._filtro,
  ) : super(() => consultar(_filtro.valor));

  final ListarEquiposUseCase _listarEquipos;
  final _Filtro _filtro;
  List<Equipo> _equipos = const [];

  FiltroHistorialUso get filtro => _filtro.valor;

  /// Laboratorios de todos los equipos, también los dados de baja: su
  /// historial cuenta.
  List<String> get laboratorios {
    final nombres = {
      for (final equipo in _equipos) ?equipo.laboratorio,
      ?filtro.laboratorio,
    }.toList()..sort();
    return nombres;
  }

  /// Los del laboratorio elegido, o todos.
  List<Equipo> get equipos {
    final laboratorio = filtro.laboratorio;
    return [
      for (final equipo in _equipos)
        if (laboratorio == null || equipo.laboratorio == laboratorio) equipo,
    ]..sort((a, b) => a.identificador.compareTo(b.identificador));
  }

  @override
  Future<void> cargar() async {
    await Future.wait([_consultarPagina(), _cargarEquipos()]);
  }

  Future<void> _consultarPagina() async {
    await super.cargar();
    // Si entretanto hay menos registros, la página pedida ya no existe.
    final pagina = datos;
    if (pagina != null &&
        pagina.registros.isEmpty &&
        pagina.pagina > pagina.totalPaginas) {
      _filtro.valor = filtro.enPagina(pagina.totalPaginas);
      await super.cargar();
    }
  }

  Future<void> filtrar(FiltroHistorialUso nuevo) {
    _filtro.valor = nuevo;
    return reiniciar();
  }

  Future<void> limpiarFiltros() => filtrar(filtro.sinFiltros());

  Future<void> ordenarPor(ColumnaUso columna) =>
      filtrar(filtro.ordenarPor(columna));

  Future<void> irAPagina(int numero) => filtrar(filtro.enPagina(numero));

  Future<void> _cargarEquipos() async {
    if (_equipos.isNotEmpty) return;
    try {
      _equipos = await _listarEquipos();
    } catch (_) {
      // Sin ellos solo faltan dos filtros; se vuelven a pedir al actualizar.
      return;
    }
    notificar();
  }
}

import '../../../../core/errors/app_exception.dart';
import '../../../../dominio/equipo.dart';
import '../../../../dominio/filtro_historial_uso.dart';
import '../../../../dominio/uso.dart';
import '../../../equipos/domain/usecases/listar_equipos_usecase.dart';
import '../../../incidencias/presentation/providers/consulta_provider.dart';
import '../../domain/pagina_historial_uso.dart';
import '../../domain/usecases/consultar_historial_uso_usecase.dart';
import '../../domain/usecases/finalizar_uso_admin_usecase.dart';

/// Cómo se nombra el equipo de un uso en mensajes y etiquetas.
String equipoDeUso(Uso uso) =>
    uso.equipo?.identificador ?? 'Equipo ${uso.equipoId}';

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
    FinalizarUsoAdminUseCase? finalizar,
  }) => HistorialUsoProvider._(
    consultar,
    listarEquipos,
    finalizar,
    _Filtro(const FiltroHistorialUso()),
  );

  HistorialUsoProvider._(
    ConsultarHistorialUsoUseCase consultar,
    this._listarEquipos,
    this._finalizar,
    this._filtro,
  ) : super(() => consultar(_filtro.valor));

  final ListarEquiposUseCase _listarEquipos;
  final FinalizarUsoAdminUseCase? _finalizar;
  final _Filtro _filtro;
  final Set<int> _finalizando = {};
  List<Equipo> _equipos = const [];

  /// HU-AL-04: si se puede finalizar desde aquí.
  bool get puedeFinalizar => _finalizar != null;

  /// HU-AL-04: mientras se envía, el botón no se puede volver a tocar.
  bool estaFinalizando(int usoId) => _finalizando.contains(usoId);

  /// HU-AL-04: cierra el uso y vuelve a consultar la página. Devuelve el
  /// mensaje para mostrar.
  Future<String> finalizarUso(Uso uso) async {
    final finalizar = _finalizar;
    if (finalizar == null || !_finalizando.add(uso.id)) {
      return 'No se pudo finalizar el uso.';
    }
    notificar();
    String mensaje;
    var recargar = true;
    try {
      await finalizar(uso.id);
      mensaje = 'Uso de ${equipoDeUso(uso)} finalizado';
    } on ConflictException catch (error) {
      // Ya lo había cerrado el alumno, otro administrador o el sistema.
      mensaje = error.message;
    } on NotFoundException catch (error) {
      mensaje = error.message;
    } on AppException catch (error) {
      mensaje = error.message;
      recargar = false;
    } catch (_) {
      mensaje = 'No se pudo finalizar el uso. Inténtalo de nuevo.';
      recargar = false;
    }
    _finalizando.remove(uso.id);
    if (recargar) {
      await _consultarPagina();
    } else {
      notificar();
    }
    return mensaje;
  }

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

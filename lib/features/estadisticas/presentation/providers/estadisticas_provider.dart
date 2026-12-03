import '../../../../dominio/estadisticas.dart';
import '../../../../dominio/periodo_estadisticas.dart';
import '../../../incidencias/presentation/providers/consulta_provider.dart';
import '../../domain/usecases/consultar_dashboard_usecase.dart';

/// Periodo vigente, compartido con la consulta.
class _Periodo {
  _Periodo(this.valor);

  PeriodoEstadisticas valor;
}

/// HU-AD-10: el dashboard del periodo elegido. Actualizar conserva el
/// periodo; si falla, se siguen mostrando los datos anteriores.
class EstadisticasProvider extends ConsultaProvider<Dashboard> {
  factory EstadisticasProvider({
    required ConsultarDashboardUseCase consultar,
    required DateTime Function() reloj,
  }) => EstadisticasProvider._(
    consultar,
    reloj,
    _Periodo(PeriodoEstadisticas.inicial(reloj())),
  );

  EstadisticasProvider._(
    ConsultarDashboardUseCase consultar,
    this._reloj,
    this._periodo,
  ) : super(() => consultar(_periodo.valor));

  final DateTime Function() _reloj;
  final _Periodo _periodo;

  PeriodoEstadisticas get periodo => _periodo.valor;

  /// Hoy, 7 días, 30 días o este mes, contados desde ahora.
  Future<void> elegir(TipoPeriodo tipo) =>
      _cambiar(PeriodoEstadisticas.de(tipo, _reloj()));

  Future<void> elegirRango(DateTime primero, DateTime ultimo) =>
      _cambiar(PeriodoEstadisticas.personalizado(primero, ultimo));

  /// Los periodos relativos se recalculan: pudo cambiar el día.
  @override
  Future<void> cargar() {
    if (periodo.tipo != TipoPeriodo.personalizado) {
      _periodo.valor = PeriodoEstadisticas.de(periodo.tipo, _reloj());
    }
    return super.cargar();
  }

  Future<void> _cambiar(PeriodoEstadisticas nuevo) {
    _periodo.valor = nuevo;
    return reiniciar();
  }
}

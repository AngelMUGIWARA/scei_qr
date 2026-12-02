import '../../../../core/errors/app_exception.dart';
import '../../../../dominio/incidencia.dart';
import '../../domain/usecases/obtener_detalle_reporte_usecase.dart';
import '../../domain/usecases/resolver_incidencia_usecase.dart';
import '../../domain/usecases/tomar_incidencia_usecase.dart';
import 'consulta_provider.dart';

/// HU-ST-03 a HU-ST-06: detalle de una incidencia, su asignación y su
/// resolución.
class DetalleIncidenciaProvider extends ConsultaProvider<Incidencia> {
  DetalleIncidenciaProvider({
    required this.incidenciaId,
    required ObtenerDetalleReporteUseCase obtenerDetalle,
    required this._tomar,
    required this._resolver,
  }) : super(() => obtenerDetalle(incidenciaId));

  final int incidenciaId;
  final TomarIncidenciaUseCase _tomar;
  final ResolverIncidenciaUseCase _resolver;

  bool _tomando = false;
  bool _tomada = false;
  bool _resolviendo = false;
  bool _resuelta = false;
  String? _aviso;

  /// Solución escrita; se conserva si se cancela o falla el envío.
  String solucion = '';

  bool get tomando => _tomando;
  bool get resolviendo => _resolviendo;
  bool get enviando => _tomando || _resolviendo;

  /// Este técnico la acaba de tomar.
  bool get tomada => _tomada;

  /// Este técnico la acaba de resolver.
  bool get resuelta => _resuelta;

  /// Por qué no se pudo tomar o resolver.
  String? get aviso => _aviso;

  Future<void> tomar() async {
    // Protección contra toques repetidos.
    if (enviando || _tomada) return;
    _tomando = true;
    await _ejecutar(() => _tomar(incidenciaId), alLograr: () => _tomada = true);
  }

  Future<void> resolver() async {
    if (enviando || _resuelta) return;
    _resolviendo = true;
    // El caso de uso rechaza una solución vacía sin llamar a la API.
    await _ejecutar(
      () => _resolver(incidenciaId, solucion),
      alLograr: () => _resuelta = true,
    );
  }

  /// Envía [accion]; si el servidor la rechaza, muestra cómo quedó la
  /// incidencia.
  Future<void> _ejecutar(
    Future<Incidencia> Function() accion, {
    required void Function() alLograr,
  }) async {
    _aviso = null;
    notificar();

    var actualizar = true;
    try {
      final incidencia = await accion();
      alLograr();
      // Si la consulta siguiente falla, ya se ve el cambio.
      mostrar(incidencia);
    } on NetworkException catch (e) {
      // Se conserva el detalle: reintentar es seguro.
      _aviso = e.message;
      actualizar = false;
    } on ServerException catch (e) {
      _aviso = e.message;
      actualizar = false;
    } on ValidationException catch (e) {
      _aviso = e.message;
      actualizar = false;
    } on AppException catch (e) {
      // Otro la tomó, cambió de técnico o ya no existe: se muestra cómo quedó.
      _aviso = e.message;
    } catch (_) {
      _aviso = 'No se pudo completar la acción. Inténtalo de nuevo.';
      actualizar = false;
    } finally {
      _tomando = false;
      _resolviendo = false;
      notificar();
    }
    if (actualizar) await cargar();
  }
}

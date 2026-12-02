import '../../../../core/errors/app_exception.dart';
import '../../../../dominio/incidencia.dart';
import '../../domain/usecases/obtener_detalle_reporte_usecase.dart';
import '../../domain/usecases/tomar_incidencia_usecase.dart';
import 'consulta_provider.dart';

/// HU-ST-03 y HU-ST-04: detalle de una incidencia y su asignación.
class DetalleIncidenciaProvider extends ConsultaProvider<Incidencia> {
  DetalleIncidenciaProvider({
    required this.incidenciaId,
    required ObtenerDetalleReporteUseCase obtenerDetalle,
    required this._tomar,
  }) : super(() => obtenerDetalle(incidenciaId));

  final int incidenciaId;
  final TomarIncidenciaUseCase _tomar;

  bool _tomando = false;
  bool _tomada = false;
  String? _aviso;

  bool get tomando => _tomando;

  /// Este técnico la acaba de tomar.
  bool get tomada => _tomada;

  /// Por qué no se pudo tomar.
  String? get aviso => _aviso;

  Future<void> tomar() async {
    // Protección contra toques repetidos.
    if (_tomando || _tomada) return;
    _tomando = true;
    _aviso = null;
    notificar();

    var actualizar = true;
    try {
      final incidencia = await _tomar(incidenciaId);
      _tomada = true;
      // Si la consulta siguiente falla, ya no se ve como pendiente.
      mostrar(incidencia);
    } on NetworkException catch (e) {
      // Se conserva el detalle: reintentar es seguro.
      _aviso = e.message;
      actualizar = false;
    } on ServerException catch (e) {
      _aviso = e.message;
      actualizar = false;
    } on AppException catch (e) {
      // Otro la tomó, ya no existe o la sesión no lo permite: se muestra cómo
      // quedó.
      _aviso = e.message;
    } catch (_) {
      _aviso = 'No se pudo tomar la incidencia. Inténtalo de nuevo.';
      actualizar = false;
    } finally {
      _tomando = false;
      notificar();
    }
    if (actualizar) await cargar();
  }
}

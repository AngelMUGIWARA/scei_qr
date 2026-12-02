import '../../../../core/errors/app_exception.dart';
import '../../../../dominio/equipo_en_sitio.dart';
import '../../domain/usecases/consultar_equipo_en_sitio_usecase.dart';
import '../../domain/usecases/tomar_incidencia_usecase.dart';
import 'consulta_provider.dart';

/// HU-ST-09: el equipo escaneado, sus incidencias abiertas y tomarlas desde
/// ahí.
class EquipoEnSitioProvider extends ConsultaProvider<EquipoEnSitio> {
  EquipoEnSitioProvider({
    required String qrToken,
    required ConsultarEquipoEnSitioUseCase consultar,
    required this._tomar,
  }) : super(() => consultar(qrToken));

  final TomarIncidenciaUseCase _tomar;

  int? _tomando;
  int? _tomada;
  String? _aviso;

  /// Incidencia que se está tomando.
  int? get tomando => _tomando;
  bool get enviando => _tomando != null;

  /// La última que este técnico tomó desde aquí.
  int? get tomada => _tomada;

  /// Por qué no se pudo tomar.
  String? get aviso => _aviso;

  Future<void> tomar(int incidenciaId) async {
    // Protección contra toques repetidos.
    if (enviando) return;
    _tomando = incidenciaId;
    _tomada = null;
    _aviso = null;
    notificar();

    var actualizar = true;
    try {
      await _tomar(incidenciaId);
      _tomada = incidenciaId;
    } on NetworkException catch (e) {
      // Reintentar es seguro: tomarla de nuevo no cambia nada.
      _aviso = e.message;
      actualizar = false;
    } on ServerException catch (e) {
      _aviso = e.message;
      actualizar = false;
    } on AppException catch (e) {
      // Otro la tomó o ya no existe: se muestra cómo quedó.
      _aviso = e.message;
    } catch (_) {
      _aviso = 'No se pudo tomar la incidencia. Inténtalo de nuevo.';
      actualizar = false;
    } finally {
      _tomando = null;
      notificar();
    }
    if (actualizar) await cargar();
  }
}

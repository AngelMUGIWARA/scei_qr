import '../../../../core/errors/app_exception.dart';
import '../../../../core/utils/idempotency_key.dart';
import '../../../../dominio/incidencia.dart';
import '../../domain/usecases/agregar_nota_usecase.dart';
import '../../domain/usecases/obtener_detalle_reporte_usecase.dart';
import '../../domain/usecases/resolver_incidencia_usecase.dart';
import '../../domain/usecases/tomar_incidencia_usecase.dart';
import 'consulta_provider.dart';

/// HU-ST-03 a HU-ST-06: detalle de una incidencia, su asignación, su
/// resolución y las notas posteriores.
class DetalleIncidenciaProvider extends ConsultaProvider<Incidencia> {
  DetalleIncidenciaProvider({
    required this.incidenciaId,
    required ObtenerDetalleReporteUseCase obtenerDetalle,
    required this._tomar,
    required this._resolver,
    required this._agregarNota,
  }) : super(() => obtenerDetalle(incidenciaId));

  final int incidenciaId;
  final TomarIncidenciaUseCase _tomar;
  final ResolverIncidenciaUseCase _resolver;
  final AgregarNotaUseCase _agregarNota;

  bool _tomando = false;
  bool _tomada = false;
  bool _resolviendo = false;
  bool _resuelta = false;
  bool _agregandoNota = false;
  bool _notaAgregada = false;
  String? _aviso;

  /// Clave de cada texto enviado: reintentar el mismo no duplica la nota.
  final Map<String, String> _clavesNota = {};

  /// Nota escrita; se conserva si se cancela o falla el envío.
  String nota = '';

  /// Solución escrita; se conserva si se cancela o falla el envío.
  String solucion = '';

  bool get tomando => _tomando;
  bool get resolviendo => _resolviendo;
  bool get agregandoNota => _agregandoNota;
  bool get enviando => _tomando || _resolviendo || _agregandoNota;

  /// La última nota se guardó.
  bool get notaAgregada => _notaAgregada;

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

  Future<void> agregarNota() async {
    if (enviando) return;
    _agregandoNota = true;
    _notaAgregada = false;
    final texto = nota.trim();
    await _ejecutar(
      () => _agregarNota(
        incidenciaId,
        nota,
        idempotencyKey: _clavesNota.putIfAbsent(texto, generarIdempotencyKey),
      ),
      alLograr: () {
        _notaAgregada = true;
        _clavesNota.clear();
        nota = '';
      },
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
      _agregandoNota = false;
      notificar();
    }
    if (actualizar) await cargar();
  }
}

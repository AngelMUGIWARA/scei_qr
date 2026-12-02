// Fakes compartidos de las pruebas de incidencias (HU-AL-06).
// Este archivo no termina en _test.dart: no se ejecuta como prueba.

import 'dart:convert';
import 'dart:typed_data';

import 'package:scei_qr/dominio/equipo.dart';
import 'package:scei_qr/dominio/equipo_en_sitio.dart';
import 'package:scei_qr/dominio/filtro_incidencias.dart';
import 'package:scei_qr/dominio/foto_adjunta.dart';
import 'package:scei_qr/dominio/incidencia.dart';
import 'package:scei_qr/dominio/nueva_incidencia.dart';
import 'package:scei_qr/features/incidencias/domain/repositories/incidencias_repository.dart';
import 'package:scei_qr/features/incidencias/domain/selector_foto.dart';

/// Equipo de ejemplo para las pruebas de reporte (ya identificado).
const Equipo equipoDePrueba = Equipo(
  id: 12,
  identificador: 'LAB-PC-001',
  nombre: 'PC de la fila A',
  ubicacion: 'Fila A, Mesa 3',
  activo: true,
  qrToken: 'qr-token',
);

/// Incidencia de ejemplo tal como la devuelve `POST /incidencias`.
Incidencia incidenciaDePrueba({
  int id = 42,
  TipoProblema tipo = TipoProblema.hardware,
  String descripcion = 'La pantalla parpadea',
  DateTime? fecha,
  bool tieneFoto = false,
}) => Incidencia(
  id: id,
  folio: 'INC-2026-${id.toString().padLeft(4, '0')}',
  equipoId: equipoDePrueba.id,
  alumnoId: 9,
  tipo: tipo,
  descripcion: descripcion,
  estado: EstadoIncidencia.pendiente,
  fechaReporte: fecha ?? DateTime.utc(2026, 11, 25, 10, 30),
  equipoIdentificador: equipoDePrueba.identificador,
  equipoUbicacion: equipoDePrueba.ubicacion,
  tieneFoto: tieneFoto,
);

/// Repositorio falso: registra cada envío y puede fallar a pedido.
class FakeIncidenciasRepository implements IncidenciasRepository {
  FakeIncidenciasRepository({this.incidencia, this.error});

  /// Incidencia devuelta en el envío exitoso.
  Incidencia? incidencia;

  /// Si existe, todo envío falla con este error.
  Object? error;

  /// Número de llamadas al repositorio.
  int llamadas = 0;

  /// Último payload recibido (para verificar tipo, descripción, equipo).
  NuevaIncidencia? ultimoEnvio;

  /// Claves de idempotencia recibidas, en orden.
  final List<String> claves = [];

  /// HU-AL-07: lo que devuelven la lista y el detalle, o el error si existe.
  List<Incidencia> reportes = [];
  Incidencia? detalle;
  Object? errorConsulta;
  int consultasLista = 0;
  final List<int> detallesPedidos = [];

  @override
  Future<List<Incidencia>> listarMisReportes() async {
    consultasLista++;
    final fallo = errorConsulta;
    if (fallo != null) throw fallo;
    return reportes;
  }

  /// HU-ST-04: lo que devuelve tomar, o el error si existe.
  Incidencia? tomada;
  Object? errorTomar;
  final List<int> tomadas = [];

  @override
  Future<Incidencia> tomarIncidencia(int incidenciaId) async {
    tomadas.add(incidenciaId);
    final fallo = errorTomar;
    if (fallo != null) throw fallo;
    return tomada!;
  }

  /// HU-ST-09: lo que devuelve la consulta por QR, o el error si existe.
  EquipoEnSitio? enSitio;
  Object? errorQr;
  final List<String> qrConsultados = [];

  @override
  Future<EquipoEnSitio> consultarPorQr(String qrToken) async {
    qrConsultados.add(qrToken);
    final fallo = errorQr;
    if (fallo != null) throw fallo;
    return enSitio!;
  }

  /// HU-ST-06: lo que devuelve agregar nota, o el error si existe.
  Incidencia? conNota;
  Object? errorNota;
  final List<(int, String, String)> notas = [];

  @override
  Future<Incidencia> agregarNota(
    int incidenciaId,
    String texto, {
    required String idempotencyKey,
  }) async {
    notas.add((incidenciaId, texto, idempotencyKey));
    final fallo = errorNota;
    if (fallo != null) throw fallo;
    return conNota!;
  }

  /// HU-ST-05: lo que devuelve resolver, o el error si existe.
  Incidencia? resuelta;
  Object? errorResolver;
  final List<(int, String)> resoluciones = [];

  @override
  Future<Incidencia> resolverIncidencia(
    int incidenciaId,
    String solucion,
  ) async {
    resoluciones.add((incidenciaId, solucion));
    final fallo = errorResolver;
    if (fallo != null) throw fallo;
    return resuelta!;
  }

  /// HU-ST-02: lo que devuelven el listado de soporte y sus laboratorios.
  List<Incidencia> incidencias = [];
  List<String> laboratorios = [];
  Object? errorLaboratorios;
  final List<FiltroIncidencias> filtros = [];

  @override
  Future<List<Incidencia>> listarIncidencias(FiltroIncidencias filtro) async {
    filtros.add(filtro);
    final fallo = errorConsulta;
    if (fallo != null) throw fallo;
    return incidencias;
  }

  @override
  Future<List<String>> listarLaboratorios() async {
    final fallo = errorLaboratorios;
    if (fallo != null) throw fallo;
    return laboratorios;
  }

  @override
  Future<Incidencia> obtenerDetalle(int incidenciaId) async {
    detallesPedidos.add(incidenciaId);
    final fallo = errorConsulta;
    if (fallo != null) throw fallo;
    return detalle!;
  }

  /// HU-AL-08: foto que devuelve [obtenerFoto], o el error si existe.
  Uint8List foto = pngDePrueba;
  Object? errorFoto;
  final List<int> fotosPedidas = [];

  @override
  Future<Uint8List> obtenerFoto(int incidenciaId) async {
    fotosPedidas.add(incidenciaId);
    final fallo = errorFoto;
    if (fallo != null) throw fallo;
    return foto;
  }

  @override
  Future<Incidencia> reportarIncidencia(NuevaIncidencia datos) async {
    llamadas++;
    ultimoEnvio = datos;
    claves.add(datos.idempotencyKey);
    final fallo = error;
    if (fallo != null) throw fallo;
    return incidencia ?? incidenciaDePrueba();
  }
}

/// PNG real de 1x1, que Flutter puede decodificar.
final Uint8List pngDePrueba = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==',
);

/// Cámara y galería simuladas.
class FakeSelectorFoto implements SelectorFoto {
  FakeSelectorFoto({this.foto, this.perdida, this.error});

  FotoAdjunta? foto;
  FotoAdjunta? perdida;
  Object? error;
  final List<OrigenFoto> origenes = [];
  int ajustesAbiertos = 0;

  @override
  Future<FotoAdjunta?> obtener(OrigenFoto origen) async {
    origenes.add(origen);
    final fallo = error;
    if (fallo != null) throw fallo;
    return foto;
  }

  @override
  Future<FotoAdjunta?> recuperar() async => perdida;

  @override
  Future<void> abrirAjustes() async => ajustesAbiertos++;
}

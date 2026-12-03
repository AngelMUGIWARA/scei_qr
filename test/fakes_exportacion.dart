// HU-AD-11: dobles de la exportación y de la hoja de compartir.
import 'dart:async';
import 'dart:typed_data';

import 'package:scei_qr/core/compartir/compartir_archivo.dart';
import 'package:scei_qr/dominio/exportacion.dart';
import 'package:scei_qr/dominio/filtro_historial_uso.dart';
import 'package:scei_qr/dominio/filtro_supervision.dart';
import 'package:scei_qr/features/exportacion/domain/repositories/exportacion_repository.dart';

/// Registra cada pedido. Con [espera] la respuesta queda pendiente hasta
/// completarla; con [error] falla.
class FakeExportacion implements ExportacionRepository {
  final List<(Object, FormatoExportacion, int)> pedidos = [];
  Object? error;
  Completer<void>? espera;

  Future<ArchivoExportado> _responder(
    Object filtro,
    FormatoExportacion formato,
    int zona,
    String nombre,
  ) async {
    pedidos.add((filtro, formato, zona));
    await espera?.future;
    final fallo = error;
    if (fallo != null) throw fallo;
    return ArchivoExportado(
      bytes: Uint8List.fromList([1, 2, 3]),
      nombre: '$nombre.${formato.valorApi}',
      tipo: formato.tipo,
    );
  }

  @override
  Future<ArchivoExportado> exportarHistorialUso(
    FiltroHistorialUso filtro,
    FormatoExportacion formato, {
    required int zonaMinutos,
  }) => _responder(filtro, formato, zonaMinutos, 'historial-uso');

  @override
  Future<ArchivoExportado> exportarSupervision(
    FiltroSupervision filtro,
    FormatoExportacion formato, {
    required int zonaMinutos,
  }) => _responder(filtro, formato, zonaMinutos, 'incidencias');
}

class FakeCompartir implements CompartirArchivo {
  final List<ArchivoExportado> archivos = [];
  Object? error;

  @override
  Future<void> compartir(ArchivoExportado archivo) async {
    final fallo = error;
    if (fallo != null) throw fallo;
    archivos.add(archivo);
  }
}

import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';

import '../../../dominio/foto_adjunta.dart';
import '../../escaneo/data/permiso_camara_handler.dart';
import '../../escaneo/domain/permiso_camara.dart';
import '../domain/selector_foto.dart';

class ImagePickerSelectorFoto implements SelectorFoto {
  ImagePickerSelectorFoto({
    ImagePicker? picker,
    this.permisoCamara = const PermisoCamaraHandler(),
  }) : _picker = picker ?? ImagePicker();

  /// Suficiente para ver la falla y ligera para enviarla.
  static const double _ladoMaximo = 1920;
  static const int _calidad = 85;

  final ImagePicker _picker;
  final PermisoCamara permisoCamara;

  @override
  Future<FotoAdjunta?> obtener(OrigenFoto origen) async {
    final camara = origen == OrigenFoto.camara;
    // El manifiesto declara CAMERA (escaneo QR), así que Android exige
    // concederlo también para tomar la foto.
    if (camara &&
        !await permisoCamara.estaConcedido() &&
        !await permisoCamara.solicitar()) {
      throw const PermisoCamaraNegadoException();
    }

    try {
      return await _leer(
        await _picker.pickImage(
          source: camara ? ImageSource.camera : ImageSource.gallery,
          maxWidth: _ladoMaximo,
          maxHeight: _ladoMaximo,
          imageQuality: _calidad,
          requestFullMetadata: false,
        ),
      );
    } on PlatformException catch (error) {
      if (error.code == 'camera_access_denied') {
        throw const PermisoCamaraNegadoException();
      }
      rethrow;
    }
  }

  @override
  Future<FotoAdjunta?> recuperar() async {
    final perdida = await _picker.retrieveLostData();
    return _leer(perdida.isEmpty ? null : perdida.file);
  }

  @override
  Future<void> abrirAjustes() => permisoCamara.abrirAjustes();

  Future<FotoAdjunta?> _leer(XFile? archivo) async =>
      archivo == null ? null : FotoAdjunta(await archivo.readAsBytes());
}

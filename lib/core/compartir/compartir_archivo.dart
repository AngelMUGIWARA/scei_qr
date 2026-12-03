import 'package:share_plus/share_plus.dart';

import '../../dominio/exportacion.dart';

/// HU-AD-11: entrega un archivo con la hoja de compartir del sistema (guardar
/// en Archivos o Drive, enviar por correo...). Se reemplaza en las pruebas.
abstract class CompartirArchivo {
  Future<void> compartir(ArchivoExportado archivo);
}

class SharePlusCompartirArchivo implements CompartirArchivo {
  const SharePlusCompartirArchivo();

  @override
  Future<void> compartir(ArchivoExportado archivo) async {
    await SharePlus.instance.share(
      ShareParams(
        title: archivo.nombre,
        files: [
          XFile.fromData(
            archivo.bytes,
            name: archivo.nombre,
            mimeType: archivo.tipo,
          ),
        ],
        fileNameOverrides: [archivo.nombre],
      ),
    );
  }
}

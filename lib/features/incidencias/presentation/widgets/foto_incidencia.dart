import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../../core/errors/app_exception.dart';
import '../../domain/repositories/incidencias_repository.dart';
import '../../domain/usecases/obtener_foto_incidencia_usecase.dart';

/// HU-AL-08: foto privada de un reporte, para cualquier pantalla de detalle
/// (alumno, soporte o administrador). El servidor decide quién puede verla.
class FotoIncidencia extends StatefulWidget {
  const FotoIncidencia({
    super.key,
    required this.incidenciaId,
    this.obtenerFotoUseCase,
  });

  final int incidenciaId;
  final ObtenerFotoIncidenciaUseCase? obtenerFotoUseCase;

  @override
  State<FotoIncidencia> createState() => _FotoIncidenciaState();
}

class _FotoIncidenciaState extends State<FotoIncidencia> {
  late Future<Uint8List> _foto;

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  @override
  void didUpdateWidget(FotoIncidencia anterior) {
    super.didUpdateWidget(anterior);
    if (anterior.incidenciaId != widget.incidenciaId) _cargar();
  }

  void _cargar() {
    final useCase =
        widget.obtenerFotoUseCase ??
        ObtenerFotoIncidenciaUseCase(context.read<IncidenciasRepository>());
    _foto = useCase(widget.incidenciaId);
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 220,
      child: FutureBuilder<Uint8List>(
        // Al cambiar de reporte no se muestra la foto del anterior.
        key: ValueKey(widget.incidenciaId),
        future: _foto,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const Center(
              child: CircularProgressIndicator(
                key: Key('foto_incidencia_cargando'),
              ),
            );
          }
          final error = snapshot.error;
          if (error != null) {
            return _Error(
              mensaje: error is AppException
                  ? error.message
                  : 'No se pudo cargar la foto.',
              alReintentar: () => setState(_cargar),
            );
          }
          return Image.memory(
            snapshot.data!,
            key: const Key('foto_incidencia'),
            fit: BoxFit.contain,
            semanticLabel: 'Foto del reporte',
            errorBuilder: (_, _, _) => _Error(
              mensaje: 'No se pudo mostrar la foto.',
              alReintentar: () => setState(_cargar),
            ),
          );
        },
      ),
    );
  }
}

class _Error extends StatelessWidget {
  const _Error({required this.mensaje, required this.alReintentar});

  final String mensaje;
  final VoidCallback alReintentar;

  @override
  Widget build(BuildContext context) {
    return Column(
      key: const Key('foto_incidencia_error'),
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        const Icon(Icons.broken_image_outlined, size: 40),
        const SizedBox(height: 8),
        Text(mensaje, textAlign: TextAlign.center),
        TextButton(
          key: const Key('foto_incidencia_reintentar'),
          onPressed: alReintentar,
          child: const Text('Reintentar'),
        ),
      ],
    );
  }
}

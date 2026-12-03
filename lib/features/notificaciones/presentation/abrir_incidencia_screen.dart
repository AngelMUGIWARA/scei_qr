import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/errors/app_exception.dart';
import '../../../dominio/aviso_push.dart';
import '../../../dominio/incidencia.dart';
import '../../incidencias/domain/repositories/incidencias_repository.dart';
import '../../incidencias/presentation/screens/detalle_incidencia_screen.dart';
import '../../incidencias/presentation/screens/detalle_reporte_screen.dart';

/// HU-AL-09 y HU-ST-08: la notificación solo trae el id. Se carga la
/// incidencia y se cambia por su detalle: el del alumno o el de soporte.
class AbrirIncidenciaScreen extends StatefulWidget {
  const AbrirIncidenciaScreen({super.key, required this.aviso});

  static Route<void> ruta(AvisoPush aviso) => MaterialPageRoute<void>(
    builder: (_) => AbrirIncidenciaScreen(aviso: aviso),
  );

  final AvisoPush aviso;

  @override
  State<AbrirIncidenciaScreen> createState() => _AbrirIncidenciaScreenState();
}

class _AbrirIncidenciaScreenState extends State<AbrirIncidenciaScreen> {
  String? _error;

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  Future<void> _cargar() async {
    setState(() => _error = null);
    final Incidencia incidencia;
    try {
      incidencia = await context.read<IncidenciasRepository>().obtenerDetalle(
        widget.aviso.incidenciaId,
      );
    } on AppException catch (e) {
      if (mounted) setState(() => _error = e.message);
      return;
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'No se pudo abrir la incidencia.');
      }
      return;
    }
    if (!mounted) return;
    Navigator.of(context).pushReplacement(
      widget.aviso.tipo == TipoAviso.reporte
          ? DetalleReporteScreen.ruta(incidencia)
          : DetalleIncidenciaScreen.ruta(incidencia),
    );
  }

  @override
  Widget build(BuildContext context) {
    final error = _error;
    return Scaffold(
      appBar: AppBar(title: Text(widget.aviso.titulo ?? 'Incidencia')),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: error == null
              ? const Column(
                  key: Key('abrir_incidencia_cargando'),
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    CircularProgressIndicator(),
                    SizedBox(height: 16),
                    Text('Cargando…'),
                  ],
                )
              : Column(
                  key: const Key('abrir_incidencia_error'),
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(error, textAlign: TextAlign.center),
                    const SizedBox(height: 16),
                    FilledButton(
                      key: const Key('abrir_incidencia_reintentar'),
                      onPressed: _cargar,
                      child: const Text('Reintentar'),
                    ),
                  ],
                ),
        ),
      ),
    );
  }
}

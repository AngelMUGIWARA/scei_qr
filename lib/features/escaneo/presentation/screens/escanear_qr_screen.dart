import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:provider/provider.dart';

import '../../../../dominio/equipo.dart';
import '../../../equipos/domain/repositories/equipos_repository.dart';
import '../../../equipos/domain/usecases/validar_qr_usecase.dart';
import '../../../incidencias/presentation/screens/equipo_en_sitio_screen.dart';
import '../../../incidencias/presentation/screens/reportar_incidencia_screen.dart';
import '../../../usos/domain/usecases/registrar_uso_usecase.dart';
import '../../../usos/presentation/screens/confirmar_uso_screen.dart';
import '../../data/permiso_camara_handler.dart';
import '../../domain/permiso_camara.dart';
import '../providers/escaneo_provider.dart';

/// Constructor de la vista de cámara. Permite inyectar una cámara falsa en
/// los tests de widgets (la real necesita dispositivo/emulador).
typedef CamaraBuilder = Widget Function(
  BuildContext context,
  void Function(String valor) onDetectado,
);

/// HU-AL-02: escaneo del QR de un equipo con la cámara del teléfono.
///
/// Muestra la cámara mientras se pide el permiso, valida el QR leído
/// contra el backend y muestra el equipo identificado (o el error con
/// opción de reintentar).
///
/// En modo alumno, "Confirmar uso" es la única confirmación (HU-AL-03): abre
/// [ConfirmarUsoScreen], que registra al abrirse, reemplazando esta pantalla.
/// [modoReporte]: cuando es `true`, el botón "Confirmar" navega a
/// [ReportarIncidenciaScreen] en lugar de [ConfirmarUsoScreen] (HU-AL-06).
/// [modoSoporte]: soporte confirma el equipo y ve sus incidencias abiertas
/// (HU-ST-09).
class EscanearQrScreen extends StatelessWidget {
  const EscanearQrScreen({
    super.key,
    this.validarQrUseCase,
    this.registrarUsoUseCase,
    this.permisoCamara,
    this.camaraBuilder,
    this.modoReporte = false,
    this.modoSoporte = false,
  });

  final ValidarQrUseCase? validarQrUseCase;
  final RegistrarUsoUseCase? registrarUsoUseCase;
  final PermisoCamara? permisoCamara;

  /// Reemplaza la cámara real (tests / preview).
  final CamaraBuilder? camaraBuilder;

  /// Cuando es `true`, al identificar el equipo navega a
  /// [ReportarIncidenciaScreen] en lugar de [ConfirmarUsoScreen] (HU-AL-06).
  final bool modoReporte;

  /// HU-ST-09: al confirmar el equipo se ven sus incidencias abiertas.
  final bool modoSoporte;

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider(
      create: (context) {
        final repository = validarQrUseCase == null
            ? context.read<EquiposRepository>()
            : null;
        return EscaneoProvider(
          validarQrUseCase: validarQrUseCase ?? ValidarQrUseCase(repository!),
          permisoCamara: permisoCamara ?? const PermisoCamaraHandler(),
        )..iniciar();
      },
      child: _EscanearQrBody(
        camaraBuilder: camaraBuilder,
        registrarUsoUseCase: registrarUsoUseCase,
        modoReporte: modoReporte,
        modoSoporte: modoSoporte,
      ),
    );
  }
}

class _EscanearQrBody extends StatelessWidget {
  const _EscanearQrBody({
    this.camaraBuilder,
    this.registrarUsoUseCase,
    this.modoReporte = false,
    this.modoSoporte = false,
  });

  final CamaraBuilder? camaraBuilder;
  final RegistrarUsoUseCase? registrarUsoUseCase;

  /// `true` → al confirmar el equipo se navega a
  /// [ReportarIncidenciaScreen] en lugar de [ConfirmarUsoScreen] (HU-AL-06).
  final bool modoReporte;
  final bool modoSoporte;

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<EscaneoProvider>();

    return Scaffold(
      appBar: AppBar(title: const Text('Escanear código QR')),
      body: _contenido(context, provider),
    );
  }

  Widget _contenido(BuildContext context, EscaneoProvider provider) {
    switch (provider.status) {
      case EscaneoStatus.solicitandoPermiso:
        return const _CentroCarga(
          key: Key('escaneo_solicitando_permiso'),
          mensaje: 'Solicitando permiso de cámara…',
        );

      case EscaneoStatus.permisoDenegado:
        return _PermisoDenegado(
          key: const Key('escaneo_permiso_denegado'),
          onAbrirAjustes: provider.abrirAjustes,
          onReintentar: provider.iniciar,
        );

      case EscaneoStatus.escaneando:
        return _VistaCamara(
          camaraBuilder: camaraBuilder,
          onDetectado: provider.procesarQr,
        );

      case EscaneoStatus.validando:
        return Stack(
          children: [
            _VistaCamara(
              camaraBuilder: camaraBuilder,
              onDetectado: provider.procesarQr,
            ),
            const ColoredBox(
              color: Color(0x99000000),
              child: Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    CircularProgressIndicator(
                      key: Key('escaneo_validando_spinner'),
                    ),
                    SizedBox(height: 16),
                    Text(
                      'Validando código…',
                      style: TextStyle(color: Colors.white, fontSize: 16),
                    ),
                  ],
                ),
              ),
            ),
          ],
        );

      case EscaneoStatus.equipoEncontrado:
        return _EquipoEncontrado(
          key: const Key('escaneo_equipo_encontrado'),
          equipo: provider.equipo!,
          modoReporte: modoReporte,
          modoSoporte: modoSoporte,
          onEscanearOtro: provider.reintentar,
          onConfirmar: () {
            if (modoSoporte) {
              Navigator.of(context).push(
                EquipoEnSitioScreen.ruta(provider.qrToken!, provider.equipo!),
              );
              return;
            }
            // HU-AL-06: en modo reporte el equipo ya identificado alimenta
            // el formulario; no se inicia uso.
            if (modoReporte) {
              Navigator.of(context)
                  .push(ReportarIncidenciaScreen.ruta(provider.equipo!));
              return;
            }
            // HU-AL-03: este botón es la única confirmación. El escaneo sale
            // de la pila para que al terminar se vuelva al inicio.
            Navigator.of(context).pushReplacement(
              MaterialPageRoute<void>(
                builder: (_) => ConfirmarUsoScreen(
                  equipo: provider.equipo!,
                  qrToken: provider.qrToken!,
                  registrarUsoUseCase: registrarUsoUseCase,
                ),
              ),
            );
          },
        );

      case EscaneoStatus.errorQr:
        return _ErrorQr(
          key: const Key('escaneo_error_qr'),
          mensaje: provider.errorQr ?? 'El código QR no es válido.',
          onReintentar: provider.puedeRevalidar
              ? provider.revalidar
              : provider.reintentar,
          onEscanearOtro: provider.puedeRevalidar ? provider.reintentar : null,
        );
    }
  }
}

/// Cámara por defecto: `MobileScanner` real.
Widget _camaraReal(BuildContext context, void Function(String) onDetectado) {
  return MobileScanner(
    key: const Key('escaneo_camara'),
    onDetect: (capture) {
      final valor = capture.barcodes.isNotEmpty
          ? capture.barcodes.first.rawValue
          : null;
      if (valor != null && valor.isNotEmpty) onDetectado(valor);
    },
  );
}

class _VistaCamara extends StatelessWidget {
  const _VistaCamara({required this.camaraBuilder, required this.onDetectado});

  final CamaraBuilder? camaraBuilder;
  final void Function(String valor) onDetectado;

  @override
  Widget build(BuildContext context) {
    final construir = camaraBuilder ?? _camaraReal;
    return Stack(
      fit: StackFit.expand,
      children: [
        construir(context, onDetectado),
        // Marco de apuntado + instrucción (CA: responde en pocos segundos).
        const Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              _MarcoEscaneo(),
              SizedBox(height: 24),
              Text(
                'Apunta al código QR del equipo',
                key: Key('escaneo_hint'),
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                  shadows: [Shadow(color: Colors.black, blurRadius: 8)],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _MarcoEscaneo extends StatelessWidget {
  const _MarcoEscaneo();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 240,
      height: 240,
      decoration: BoxDecoration(
        border: Border.all(color: Colors.white, width: 3),
        borderRadius: BorderRadius.circular(16),
      ),
    );
  }
}

class _PermisoDenegado extends StatelessWidget {
  const _PermisoDenegado({
    super.key,
    required this.onAbrirAjustes,
    required this.onReintentar,
  });

  final Future<void> Function() onAbrirAjustes;
  final Future<void> Function() onReintentar;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.no_photography, size: 64, color: colorScheme.outline),
            const SizedBox(height: 16),
            Text(
              'Se necesita el permiso de cámara',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 8),
            const Text(
              'Para escanear el código QR del equipo, habilita el acceso a '
              'la cámara desde los ajustes de la aplicación:\n\n'
              'Ajustes → Aplicaciones → Scei Qr → Permiso → Cámara.',
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 24),
            FilledButton.icon(
              key: const Key('escaneo_abrir_ajustes'),
              onPressed: () => onAbrirAjustes(),
              icon: const Icon(Icons.settings),
              label: const Text('Abrir ajustes'),
            ),
            const SizedBox(height: 8),
            TextButton(
              key: const Key('escaneo_reintentar_permiso'),
              onPressed: () => onReintentar(),
              child: const Text('Reintentar'),
            ),
          ],
        ),
      ),
    );
  }
}

class _EquipoEncontrado extends StatelessWidget {
  const _EquipoEncontrado({
    super.key,
    required this.equipo,
    required this.onEscanearOtro,
    required this.onConfirmar,
    this.modoReporte = false,
    this.modoSoporte = false,
  });

  final Equipo equipo;
  final VoidCallback onEscanearOtro;
  final VoidCallback onConfirmar;

  /// `true` → el botón principal reporta incidencia (HU-AL-06) en lugar de
  /// confirmar el uso del equipo.
  final bool modoReporte;

  /// HU-ST-09: el botón principal muestra las incidencias del equipo.
  final bool modoSoporte;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.check_circle, color: Colors.green, size: 72),
            const SizedBox(height: 16),
            Text(
              'Equipo identificado',
              style: Theme.of(context).textTheme.headlineSmall,
            ),
            const SizedBox(height: 16),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  children: [
                    const Icon(Icons.computer, size: 48),
                    const SizedBox(height: 8),
                    Text(
                      equipo.identificador,
                      key: const Key('escaneo_equipo_identificador'),
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    if (equipo.nombreVisible != equipo.identificador) ...[
                      const SizedBox(height: 4),
                      Text(
                        equipo.nombreVisible,
                        textAlign: TextAlign.center,
                        style: TextStyle(color: colorScheme.outline),
                      ),
                    ],
                    const SizedBox(height: 12),
                    // CA: identificador + laboratorio. El contrato actual no
                    // expone `laboratorio`; se muestra `ubicacion`.
                    Text(
                      'Ubicación: ${equipo.ubicacion}',
                      key: const Key('escaneo_equipo_ubicacion'),
                      textAlign: TextAlign.center,
                    ),
                    if ((equipo.descripcion ?? '').trim().isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(
                        equipo.descripcion!,
                        textAlign: TextAlign.center,
                        style: TextStyle(color: colorScheme.outline),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            if (!modoReporte && !modoSoporte) ...[
              const SizedBox(height: 16),
              const Text(
                'Se registrará tu uso con la fecha y hora actual.',
                key: Key('escaneo_aviso_registro'),
                textAlign: TextAlign.center,
              ),
            ],
            const SizedBox(height: 24),
            FilledButton.icon(
              // HU-AL-06: clave propia en modo reporte para no reutilizar
              // la del alta de uso.
              key: modoSoporte
                  ? const Key('escaneo_ver_incidencias')
                  : modoReporte
                  ? const Key('escaneo_reportar_incidencia')
                  : const Key('escaneo_confirmar_uso'),
              onPressed: onConfirmar,
              icon: Icon(
                modoSoporte
                    ? Icons.build_circle_outlined
                    : modoReporte
                    ? Icons.report_problem
                    : Icons.check,
              ),
              label: Text(
                modoSoporte
                    ? 'Ver incidencias del equipo'
                    : modoReporte
                    ? 'Reportar incidencia'
                    : 'Confirmar uso',
              ),
            ),
            const SizedBox(height: 8),
            FilledButton.tonalIcon(
              key: const Key('escaneo_escanear_otro'),
              onPressed: onEscanearOtro,
              icon: const Icon(Icons.qr_code_scanner),
              label: const Text('Escanear otro código'),
            ),
          ],
        ),
      ),
    );
  }
}

class _ErrorQr extends StatelessWidget {
  const _ErrorQr({
    super.key,
    required this.mensaje,
    required this.onReintentar,
    this.onEscanearOtro,
  });

  final String mensaje;
  final VoidCallback onReintentar;

  /// Solo sin conexión: el QR leído se conserva para reintentar (HU-AL-03).
  final VoidCallback? onEscanearOtro;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.error_outline, size: 64, color: colorScheme.error),
            const SizedBox(height: 16),
            Text(
              onEscanearOtro == null ? 'Código QR no válido' : 'Sin conexión',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 8),
            Text(
              mensaje,
              key: const Key('escaneo_error_mensaje'),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 24),
            FilledButton.icon(
              key: const Key('escaneo_reintentar_qr'),
              onPressed: onReintentar,
              icon: const Icon(Icons.refresh),
              label: const Text('Reintentar'),
            ),
            if (onEscanearOtro != null) ...[
              const SizedBox(height: 8),
              TextButton(
                key: const Key('escaneo_error_escanear_otro'),
                onPressed: onEscanearOtro,
                child: const Text('Escanear otro'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _CentroCarga extends StatelessWidget {
  const _CentroCarga({super.key, required this.mensaje});

  final String mensaje;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const CircularProgressIndicator(),
          const SizedBox(height: 16),
          Text(mensaje),
        ],
      ),
    );
  }
}

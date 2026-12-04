import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../../dominio/uso.dart';
import '../../domain/repositories/usos_repository.dart';
import '../../domain/usecases/obtener_mis_registros_usecase.dart';
import '../providers/mis_registros_provider.dart';
import '../widgets/uso_activo_card.dart';

/// HU-AL-05: historial de los equipos que ha utilizado el alumno.
class MisRegistrosScreen extends StatelessWidget {
  const MisRegistrosScreen({super.key, this.obtenerMisRegistrosUseCase});

  final ObtenerMisRegistrosUseCase? obtenerMisRegistrosUseCase;

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider(
      create: (context) => MisRegistrosProvider(
        obtenerMisRegistrosUseCase:
            obtenerMisRegistrosUseCase ??
            ObtenerMisRegistrosUseCase(context.read<UsosRepository>()),
      )..cargar(),
      child: const _MisRegistrosView(),
    );
  }
}

class _MisRegistrosView extends StatelessWidget {
  const _MisRegistrosView();

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<MisRegistrosProvider>();

    return Scaffold(
      appBar: AppBar(title: const Text('Mis registros')),
      body: RefreshIndicator(
        onRefresh: provider.cargar,
        child: _contenido(provider),
      ),
    );
  }

  Widget _contenido(MisRegistrosProvider provider) {
    if (provider.status == MisRegistrosStatus.cargando) {
      return const Center(
        child: CircularProgressIndicator(key: Key('mis_registros_cargando')),
      );
    }

    if (provider.status == MisRegistrosStatus.error) {
      return _Aviso(
        key: const Key('mis_registros_error'),
        icono: Icons.cloud_off,
        titulo: 'No se pudieron cargar tus registros',
        mensaje: provider.mensaje ?? 'Revisa tu conexión e inténtalo de nuevo.',
        accion: FilledButton.tonal(
          key: const Key('mis_registros_reintentar'),
          onPressed: provider.cargar,
          child: const Text('Reintentar'),
        ),
      );
    }

    if (provider.estaVacio) {
      return const _Aviso(
        key: Key('mis_registros_vacio'),
        icono: Icons.history,
        titulo: 'Aún no tienes registros de uso',
        mensaje:
            'Cuando registres el uso de un equipo, aparecerá en esta lista.',
      );
    }

    return _Lista(provider: provider);
  }
}

class _Lista extends StatelessWidget {
  const _Lista({required this.provider});

  /// Registros que faltan por ver cuando se pide la página siguiente.
  static const int _anticipacion = 3;

  final MisRegistrosProvider provider;

  @override
  Widget build(BuildContext context) {
    final registros = provider.registros;

    return Column(
      children: [
        if (provider.mensaje != null) _BannerError(mensaje: provider.mensaje!),
        Expanded(
          child: ListView.separated(
            key: const Key('mis_registros_lista'),
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
            itemCount: registros.length + (provider.hayMas ? 1 : 0),
            separatorBuilder: (_, _) => const SizedBox(height: 8),
            itemBuilder: (context, index) {
              if (index >= registros.length - _anticipacion) {
                // Fuera del build: cargarMas notifica a sus oyentes.
                WidgetsBinding.instance.addPostFrameCallback((_) {
                  if (context.mounted) provider.cargarMas();
                });
              }
              if (index == registros.length) return _Pie(provider: provider);
              return _RegistroCard(uso: registros[index]);
            },
          ),
        ),
      ],
    );
  }
}

class _Pie extends StatelessWidget {
  const _Pie({required this.provider});

  final MisRegistrosProvider provider;

  @override
  Widget build(BuildContext context) {
    final mensaje = provider.mensajeMas;
    if (mensaje == null) {
      return const Padding(
        padding: EdgeInsets.all(16),
        child: Center(
          child: CircularProgressIndicator(
            key: Key('mis_registros_cargando_mas'),
          ),
        ),
      );
    }

    return Column(
      key: const Key('mis_registros_error_mas'),
      children: [
        Text(mensaje, textAlign: TextAlign.center),
        TextButton(
          key: const Key('mis_registros_reintentar_mas'),
          onPressed: () => provider.cargarMas(reintentar: true),
          child: const Text('Reintentar'),
        ),
      ],
    );
  }
}

class _RegistroCard extends StatelessWidget {
  const _RegistroCard({required this.uso});

  final Uso uso;

  @override
  Widget build(BuildContext context) {
    return Card(
      key: ValueKey('mis_registros_card_${uso.id}'),
      child: ListTile(
        leading: const CircleAvatar(child: Icon(Icons.computer)),
        title: Text(
          codigoEquipo(uso),
          style: const TextStyle(fontWeight: FontWeight.bold),
        ),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(_lugar),
            Text('Fecha: ${formatearFechaLocal(uso.inicio)}'),
            Text('Inicio: ${formatearHoraLocal(uso.inicio)}'),
            Text('Fin: $_fin'),
            // HU-AL-04: si no lo finalizó el alumno.
            if (etiquetaCierre(uso) case final cierre?)
              Text(
                cierre,
                key: ValueKey('mis_registros_cierre_${uso.id}'),
                style: TextStyle(
                  fontStyle: FontStyle.italic,
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
          ],
        ),
        isThreeLine: true,
      ),
    );
  }

  /// Los equipos dados de alta sin laboratorio solo tienen ubicación.
  String get _lugar {
    final laboratorio = uso.equipo?.laboratorio;
    if (laboratorio != null) return 'Laboratorio: $laboratorio';
    final ubicacion = uso.equipo?.ubicacion;
    return ubicacion == null
        ? 'Laboratorio: no disponible'
        : 'Ubicación: $ubicacion';
  }

  String get _fin {
    if (uso.estaActivo) return 'En curso';
    final fin = uso.fin;
    if (fin == null) return '—';
    // Un uso que terminó otro día necesita la fecha para no confundirse.
    return formatearFechaLocal(fin) == formatearFechaLocal(uso.inicio)
        ? formatearHoraLocal(fin)
        : formatearFechaHoraLocal(fin);
  }
}

class _BannerError extends StatelessWidget {
  const _BannerError({required this.mensaje});

  final String mensaje;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Container(
      key: const Key('mis_registros_error_banner'),
      width: double.infinity,
      color: colorScheme.errorContainer,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Text(
        mensaje,
        style: TextStyle(color: colorScheme.onErrorContainer),
      ),
    );
  }
}

/// Aviso a pantalla completa; es desplazable para poder deslizar y actualizar.
class _Aviso extends StatelessWidget {
  const _Aviso({
    super.key,
    required this.icono,
    required this.titulo,
    required this.mensaje,
    this.accion,
  });

  final IconData icono;
  final String titulo;
  final String mensaje;
  final Widget? accion;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 48),
      children: [
        Icon(icono, size: 64, color: tema.colorScheme.outline),
        const SizedBox(height: 16),
        Text(
          titulo,
          textAlign: TextAlign.center,
          style: tema.textTheme.titleMedium,
        ),
        const SizedBox(height: 8),
        Text(mensaje, textAlign: TextAlign.center),
        if (accion != null) ...[
          const SizedBox(height: 16),
          Center(child: accion),
        ],
      ],
    );
  }
}

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../../dominio/equipo.dart';
import '../../../../dominio/equipo_en_sitio.dart';
import '../../../../dominio/incidencia.dart';
import '../../../../dominio/permiso.dart';
import '../../../../presentacion/acceso/ruta_protegida.dart';
import '../../../auth/presentation/providers/auth_provider.dart';
import '../../domain/repositories/incidencias_repository.dart';
import '../../domain/usecases/consultar_equipo_en_sitio_usecase.dart';
import '../../domain/usecases/tomar_incidencia_usecase.dart';
import '../providers/equipo_en_sitio_provider.dart';
import '../widgets/chip_estado.dart';
import '../widgets/detalle_incidencia.dart';
import '../widgets/vista_consulta.dart';
import 'detalle_incidencia_screen.dart';

/// HU-ST-09: soporte confirma en el laboratorio el equipo escaneado, ve sus
/// incidencias abiertas y toma las pendientes.
class EquipoEnSitioScreen extends StatelessWidget {
  const EquipoEnSitioScreen({
    super.key,
    required this.qrToken,
    required this.equipo,
  });

  static Route<void> ruta(String qrToken, Equipo equipo) =>
      MaterialPageRoute<void>(
        builder: (context) {
          final sesion = context.watch<AuthProvider>().session;
          return RutaProtegida(
            sesion: sesion,
            permiso: Permiso.atenderIncidencia,
            child: EquipoEnSitioScreen(
              key: ValueKey(sesion?.usuarioId),
              qrToken: qrToken,
              equipo: equipo,
            ),
          );
        },
      );

  final String qrToken;

  /// El del escaneo: solo se usa para el título.
  final Equipo equipo;

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider(
      create: (context) {
        final repository = context.read<IncidenciasRepository>();
        return EquipoEnSitioProvider(
          qrToken: qrToken,
          consultar: ConsultarEquipoEnSitioUseCase(repository),
          tomar: TomarIncidenciaUseCase(repository),
        )..cargar();
      },
      child: Builder(
        builder: (context) {
          final provider = context.watch<EquipoEnSitioProvider>();
          return Scaffold(
            appBar: AppBar(title: Text(equipo.identificador)),
            body: VistaConsulta<EquipoEnSitio>(
              provider: provider,
              prefijo: 'en_sitio',
              tituloError: 'No se pudo consultar el equipo',
              contenido: (datos) =>
                  _Contenido(provider: provider, datos: datos),
            ),
          );
        },
      ),
    );
  }
}

class _Contenido extends StatelessWidget {
  const _Contenido({required this.provider, required this.datos});

  final EquipoEnSitioProvider provider;
  final EquipoEnSitio datos;

  @override
  Widget build(BuildContext context) {
    final equipo = datos.equipo;
    final titulo = Theme.of(context).textTheme.titleMedium;
    final aviso = provider.aviso;
    return ListView(
      key: const Key('en_sitio_contenido'),
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.all(16),
      children: [
        Card(
          child: ListTile(
            leading: const Icon(Icons.computer),
            title: Text(
              equipo.identificador,
              key: const Key('en_sitio_equipo'),
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
            subtitle: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (equipo.nombre case final nombre?) Text(nombre),
                Text('Laboratorio: ${equipo.laboratorio ?? 'Sin laboratorio'}'),
                Text('Ubicación: ${equipo.ubicacion}'),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),
        Text('Incidencias abiertas', style: titulo),
        if (aviso != null)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              aviso,
              key: const Key('en_sitio_aviso'),
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          ),
        if (provider.tomada != null)
          const Padding(
            padding: EdgeInsets.only(top: 8),
            child: Text(
              'La incidencia quedó asignada a ti. Ábrela para resolverla.',
              key: Key('en_sitio_tomada'),
            ),
          ),
        const SizedBox(height: 8),
        if (datos.abiertas.isEmpty)
          const Padding(
            key: Key('en_sitio_sin_abiertas'),
            padding: EdgeInsets.symmetric(vertical: 24),
            child: Column(
              children: [
                Icon(Icons.task_alt, size: 48),
                SizedBox(height: 8),
                Text('Sin incidencias abiertas'),
                Text(
                  'Este equipo no tiene reportes pendientes ni en atención.',
                  textAlign: TextAlign.center,
                ),
              ],
            ),
          )
        else
          for (final incidencia in datos.abiertas)
            _Abierta(provider: provider, incidencia: incidencia),
      ],
    );
  }
}

class _Abierta extends StatelessWidget {
  const _Abierta({required this.provider, required this.incidencia});

  final EquipoEnSitioProvider provider;
  final Incidencia incidencia;

  @override
  Widget build(BuildContext context) {
    final tomando = provider.tomando == incidencia.id;
    return Card(
      key: ValueKey('en_sitio_card_${incidencia.id}'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ListTile(
            onTap: () => _abrir(context),
            title: Text(
              incidencia.folio,
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
            subtitle: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Tipo: ${incidencia.tipo.etiqueta}'),
                Text(
                  incidencia.descripcion,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                Text('Fecha: ${fechaHoraReporte(incidencia.fechaReporte)}'),
                Text('Atiende: ${tecnicoDe(incidencia)}'),
                ChipEstado(estado: incidencia.estado),
              ],
            ),
            trailing: const Icon(Icons.chevron_right),
          ),
          if (incidencia.sePuedeTomar)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
              child: FilledButton.icon(
                key: ValueKey('en_sitio_tomar_${incidencia.id}'),
                onPressed: provider.enviando ? null : () => _confirmar(context),
                icon: tomando
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.assignment_ind_outlined),
                label: const Text('Tomar incidencia'),
              ),
            ),
        ],
      ),
    );
  }

  Future<void> _abrir(BuildContext context) async {
    await Navigator.of(context).push(DetalleIncidenciaScreen.ruta(incidencia));
    // Pudo tomarse o resolverse en el detalle.
    if (context.mounted) await provider.cargar();
  }

  Future<void> _confirmar(BuildContext context) async {
    final aceptada = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('¿Tomar la incidencia?'),
        content: Text(
          '${incidencia.folio} quedará asignada a ti y pasará a "En atención".',
        ),
        actions: [
          TextButton(
            key: const Key('en_sitio_tomar_cancelar'),
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            key: const Key('en_sitio_tomar_confirmar'),
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Tomar'),
          ),
        ],
      ),
    );
    if (aceptada == true && context.mounted) {
      await provider.tomar(incidencia.id);
    }
  }
}

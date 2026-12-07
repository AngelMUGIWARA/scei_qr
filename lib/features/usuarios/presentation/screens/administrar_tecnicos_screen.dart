import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../../dominio/filtro_supervision.dart';
import '../../../../dominio/incidencia.dart';
import '../../../../dominio/tecnico.dart';
import '../../../../presentacion/widgets/boton_editar.dart';
import '../../../../presentacion/widgets/chip_estado_activo.dart';
import '../../../../presentacion/widgets/control_activo.dart';
import '../../../../presentacion/widgets/estado_vacio.dart';
import '../../../../presentacion/widgets/filtro_estado_activo.dart';
import '../../../incidencias/domain/repositories/supervision_repository.dart';
import '../../domain/repositories/usuarios_repository.dart';
import '../../domain/usecases/cambiar_estado_tecnico_usecase.dart';
import '../../domain/usecases/editar_tecnico_usecase.dart';
import '../../domain/usecases/listar_tecnicos_usecase.dart';
import '../providers/administrar_tecnicos_provider.dart';
import 'editar_tecnico_screen.dart';
import 'registrar_tecnico_screen.dart';

class AdministrarTecnicosScreen extends StatelessWidget {
  const AdministrarTecnicosScreen({
    super.key,
    this.listarUseCase,
    this.cambiarEstadoUseCase,
    this.editarUseCase,
    this.contarEnAtencion,
  });

  final ListarTecnicosUseCase? listarUseCase;
  final CambiarEstadoTecnicoUseCase? cambiarEstadoUseCase;
  final EditarTecnicoUseCase? editarUseCase;

  /// HU-AD-03: cuántas incidencias atiende el técnico ahora mismo. Por
  /// defecto se consulta en la supervisión del administrador.
  final Future<int> Function(int tecnicoId)? contarEnAtencion;

  static Future<int> Function(int)? _contarConSupervision(
    BuildContext context,
  ) {
    final SupervisionRepository repositorio;
    try {
      repositorio = context.read<SupervisionRepository>();
    } on ProviderNotFoundException {
      return null;
    }
    return (tecnicoId) async => (await repositorio.consultar(
      FiltroSupervision(
        estado: EstadoIncidencia.enAtencion,
        tecnicoId: tecnicoId,
      ),
    )).total;
  }

  @override
  Widget build(BuildContext context) {
    final UsuariosRepository? repository =
        listarUseCase == null ||
            cambiarEstadoUseCase == null ||
            editarUseCase == null
        ? context.read<UsuariosRepository>()
        : null;

    return ChangeNotifierProvider(
      create: (_) => AdministrarTecnicosProvider(
        listarTecnicosUseCase:
            listarUseCase ?? ListarTecnicosUseCase(repository!),
        cambiarEstadoTecnicoUseCase:
            cambiarEstadoUseCase ?? CambiarEstadoTecnicoUseCase(repository!),
      ),
      child: _AdministrarTecnicosView(
        editarUseCase: editarUseCase ?? EditarTecnicoUseCase(repository!),
        contarEnAtencion: contarEnAtencion ?? _contarConSupervision(context),
      ),
    );
  }
}

class _AdministrarTecnicosView extends StatefulWidget {
  const _AdministrarTecnicosView({
    required this.editarUseCase,
    this.contarEnAtencion,
  });

  final EditarTecnicoUseCase editarUseCase;
  final Future<int> Function(int tecnicoId)? contarEnAtencion;

  @override
  State<_AdministrarTecnicosView> createState() =>
      _AdministrarTecnicosViewState();
}

class _AdministrarTecnicosViewState extends State<_AdministrarTecnicosView> {
  final _busquedaController = TextEditingController();
  Timer? _debounce;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      context.read<AdministrarTecnicosProvider>().cargar();
    });
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _busquedaController.dispose();
    super.dispose();
  }

  void _onBuscar(String value) {
    setState(() {});
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 350), () {
      if (!mounted) return;
      context.read<AdministrarTecnicosProvider>().buscar(value);
    });
  }

  Future<void> _editar(Tecnico tecnico) async {
    final editado = await Navigator.of(context).push<TecnicoEditado>(
      MaterialPageRoute<TecnicoEditado>(
        builder: (_) => EditarTecnicoScreen(
          tecnico: tecnico,
          useCase: widget.editarUseCase,
        ),
      ),
    );
    if (editado == null || !mounted) return;

    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(editado.mensaje)));
    await context.read<AdministrarTecnicosProvider>().cargar();
  }

  Future<void> _registrar() async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => const RegistrarTecnicoScreen()),
    );
    // Al volver del alta se recarga la lista para incluir la cuenta nueva.
    if (!mounted) return;
    await context.read<AdministrarTecnicosProvider>().cargar();
  }

  /// HU-AD-03: `null` si no se pudo saber.
  Future<int?> _enAtencion(Tecnico tecnico) async {
    final contar = widget.contarEnAtencion;
    if (contar == null) return null;
    try {
      return await contar(tecnico.id).timeout(const Duration(seconds: 5));
    } catch (_) {
      return null;
    }
  }

  Future<void> _cambiarEstado(Tecnico tecnico, bool activo) async {
    final enAtencion = activo ? 0 : await _enAtencion(tecnico);
    if (!mounted) return;
    final confirmado = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        key: const Key('confirmar_estado_dialog'),
        title: Text(activo ? 'Reactivar técnico' : 'Desactivar técnico'),
        content: Text(
          activo
              ? 'La cuenta de ${tecnico.nombreCompleto} podrá iniciar sesión '
                    'nuevamente.'
              : 'La cuenta de ${tecnico.nombreCompleto} ya no podrá iniciar '
                    'sesión. ${avisoIncidenciasEnAtencion(enAtencion)}'
                    'Sus incidencias resueltas se conservarán.',
        ),
        actions: [
          TextButton(
            key: const Key('confirmar_estado_cancelar'),
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            key: const Key('confirmar_estado_aceptar'),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(activo ? 'Reactivar' : 'Desactivar'),
          ),
        ],
      ),
    );

    if (confirmado != true || !mounted) return;

    final provider = context.read<AdministrarTecnicosProvider>();
    final ok = await provider.cambiarEstado(tecnico, activo: activo);
    if (!mounted) return;

    final mensaje = ok
        ? (activo
              ? 'Técnico reactivado'
              : 'Técnico desactivado.'
                    '${incidenciasDevueltas(provider.incidenciasLiberadas)}')
        : (provider.errorMessage ?? 'No se pudo actualizar la cuenta');
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(mensaje)));
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<AdministrarTecnicosProvider>();

    return Scaffold(
      appBar: AppBar(title: const Text('Administrar técnicos')),
      floatingActionButton: FloatingActionButton.extended(
        key: const Key('registrar_tecnico_fab'),
        onPressed: _registrar,
        icon: const Icon(Icons.person_add_alt_1),
        label: const Text('Registrar técnico'),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
            child: TextField(
              key: const Key('buscar_tecnicos_field'),
              controller: _busquedaController,
              textInputAction: TextInputAction.search,
              onChanged: _onBuscar,
              decoration: InputDecoration(
                labelText: 'Buscar por nombre',
                prefixIcon: const Icon(Icons.search),
                border: const OutlineInputBorder(),
                suffixIcon: _busquedaController.text.isEmpty
                    ? null
                    : IconButton(
                        key: const Key('limpiar_busqueda_tecnicos'),
                        tooltip: 'Limpiar búsqueda',
                        icon: const Icon(Icons.clear),
                        onPressed: () {
                          _busquedaController.clear();
                          setState(() {});
                          provider.buscar('');
                        },
                      ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: FiltroEstadoActivo(
              activo: provider.filtro.activo,
              claveOpcion: (opcion) => Key('filtro_tecnicos_${opcion.name}'),
              alCambiar: (activo) => provider.cambiarFiltro(
                FiltroEstadoTecnicos.values.firstWhere(
                  (filtro) => filtro.activo == activo,
                ),
              ),
            ),
          ),
          Expanded(child: _contenido(provider)),
        ],
      ),
    );
  }

  Widget _contenido(AdministrarTecnicosProvider provider) {
    if (provider.isLoading && provider.tecnicos.isEmpty) {
      return const Center(
        child: CircularProgressIndicator(key: Key('tecnicos_loading')),
      );
    }

    if (provider.hasError && provider.tecnicos.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.error_outline,
                size: 48,
                color: Theme.of(context).colorScheme.error,
              ),
              const SizedBox(height: 12),
              Text(
                provider.errorMessage ?? 'No se pudieron cargar los técnicos.',
                key: const Key('tecnicos_error'),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 16),
              FilledButton(
                key: const Key('tecnicos_reintentar'),
                onPressed: provider.cargar,
                child: const Text('Reintentar'),
              ),
            ],
          ),
        ),
      );
    }

    if (provider.isEmpty) {
      // Los filtros están siempre a la vista: no hace falta «Limpiar».
      final hayFiltros =
          provider.busqueda.isNotEmpty ||
          provider.filtro != FiltroEstadoTecnicos.todos;
      return EstadoVacio(
        key: const Key('tecnicos_vacio'),
        icono: hayFiltros ? Icons.search_off : Icons.support_agent,
        titulo: hayFiltros
            ? 'No hay técnicos que coincidan'
            : 'Aún no hay técnicos registrados',
        mensaje: hayFiltros
            ? 'Ajusta la búsqueda o los filtros para ver más resultados.'
            : 'Usa el botón «Registrar técnico» para dar de alta el primero.',
      );
    }

    return RefreshIndicator(
      onRefresh: provider.cargar,
      child: ListView.separated(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 88),
        itemCount: provider.tecnicos.length,
        separatorBuilder: (_, _) => const SizedBox(height: 8),
        itemBuilder: (context, index) {
          final tecnico = provider.tecnicos[index];
          return _TecnicoTile(
            tecnico: tecnico,
            cambiando: provider.isCambiandoEstado(tecnico),
            deshabilitado: provider.hayCambioEnCurso,
            onEditar: () => _editar(tecnico),
            onCambiarEstado: (activo) => _cambiarEstado(tecnico, activo),
          );
        },
      ),
    );
  }
}

class _TecnicoTile extends StatelessWidget {
  const _TecnicoTile({
    required this.tecnico,
    required this.cambiando,
    required this.deshabilitado,
    required this.onEditar,
    required this.onCambiarEstado,
  });

  final Tecnico tecnico;
  final bool cambiando;
  final bool deshabilitado;
  final VoidCallback onEditar;
  final ValueChanged<bool> onCambiarEstado;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    return Card(
      key: Key('tecnico_item_${tecnico.id}'),
      margin: EdgeInsets.zero,
      child: ListTile(
        contentPadding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
        leading: CircleAvatar(
          backgroundColor: tecnico.activo
              ? colorScheme.primaryContainer
              : colorScheme.surfaceContainerHighest,
          child: Icon(
            Icons.support_agent,
            color: tecnico.activo
                ? colorScheme.onPrimaryContainer
                : colorScheme.onSurfaceVariant,
          ),
        ),
        title: Text(tecnico.nombreCompleto),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // El correo no tiene espacios: en vez de partirlo a media
            // palabra se reduce lo justo para que quepa en una línea.
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                tecnico.correo.isEmpty ? 'Sin correo' : tecnico.correo,
                maxLines: 1,
                softWrap: false,
              ),
            ),
            Text('Usuario: ${tecnico.usuario}'),
            const SizedBox(height: 4),
            ChipEstadoActivo(activo: tecnico.activo),
          ],
        ),
        isThreeLine: true,
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            ControlActivo(
              switchKey: Key('tecnico_switch_${tecnico.id}'),
              cargandoKey: const Key('tecnico_estado_loading'),
              activo: tecnico.activo,
              cargando: cambiando,
              onChanged: deshabilitado ? null : onCambiarEstado,
            ),
            BotonEditar(
              key: Key('tecnico_editar_${tecnico.id}'),
              tooltip: 'Editar técnico',
              onPressed: deshabilitado ? null : onEditar,
            ),
          ],
        ),
      ),
    );
  }
}

/// HU-AD-03: qué pasa con lo que atiende; [enAtencion] nulo si no se pudo saber.
String avisoIncidenciasEnAtencion(int? enAtencion) => switch (enAtencion) {
  null =>
    'Si tiene incidencias en atención, volverán a Pendiente para que otro '
        'técnico las tome. ',
  0 => '',
  1 =>
    'Tiene 1 incidencia en atención: volverá a Pendiente para que otro '
        'técnico la tome. ',
  final n =>
    'Tiene $n incidencias en atención: volverán a Pendiente para que otro '
        'técnico las tome. ',
};

/// HU-AD-03: complemento del aviso de baja.
String incidenciasDevueltas(int liberadas) => switch (liberadas) {
  <= 0 => '',
  1 => ' 1 incidencia volvió a Pendiente.',
  final n => ' $n incidencias volvieron a Pendiente.',
};

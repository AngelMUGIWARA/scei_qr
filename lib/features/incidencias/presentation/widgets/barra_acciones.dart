import 'package:flutter/material.dart';

import '../../../../dominio/solucion.dart';
import '../providers/detalle_incidencia_provider.dart';

/// HU-ST-04 a HU-ST-06: tomar o resolver la incidencia y avisar del resultado.
class BarraAcciones extends StatelessWidget {
  const BarraAcciones({
    super.key,
    required this.provider,
    required this.permitido,
    required this.usuarioId,
  });

  final DetalleIncidenciaProvider provider;

  /// La sesión puede atender incidencias.
  final bool permitido;

  /// Usuario de la sesión: solo el técnico asignado puede resolver.
  final int? usuarioId;

  @override
  Widget build(BuildContext context) {
    final colores = Theme.of(context).colorScheme;
    final aviso = provider.aviso;
    final datos = provider.datos;
    final usuario = usuarioId;
    final tomar =
        permitido && !provider.tomada && (datos?.sePuedeTomar ?? false);
    final resolver =
        permitido &&
        !provider.resuelta &&
        usuario != null &&
        (datos?.sePuedeResolver(usuario) ?? false);
    if (!tomar &&
        !resolver &&
        aviso == null &&
        !provider.tomada &&
        !provider.resuelta) {
      return const SizedBox.shrink();
    }

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (aviso != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text(
                  aviso,
                  key: const Key('acciones_aviso'),
                  style: TextStyle(color: colores.error),
                ),
              ),
            if (provider.resuelta)
              const Text(
                'La incidencia quedó resuelta.',
                key: Key('resolver_confirmacion'),
                textAlign: TextAlign.center,
              )
            else if (provider.tomada)
              const Text(
                'La incidencia quedó asignada a ti.',
                key: Key('tomar_confirmacion'),
                textAlign: TextAlign.center,
              ),
            if (tomar)
              _Boton(
                llave: 'tomar_boton',
                texto: 'Tomar incidencia',
                icono: Icons.assignment_ind_outlined,
                enviando: provider.tomando,
                bloqueado: provider.enviando,
                alTocar: () => _confirmarTomar(context),
              ),
            if (resolver) ...[
              if (tomar || provider.tomada) const SizedBox(height: 8),
              _Boton(
                llave: 'resolver_boton',
                texto: 'Marcar como resuelta',
                icono: Icons.task_alt,
                enviando: provider.resolviendo,
                bloqueado: provider.enviando,
                alTocar: () => _pedirSolucion(context),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Future<void> _confirmarTomar(BuildContext context) async {
    final aceptada = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('¿Tomar la incidencia?'),
        content: const Text('Quedará asignada a ti y pasará a "En atención".'),
        actions: [
          TextButton(
            key: const Key('tomar_cancelar'),
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            key: const Key('tomar_confirmar'),
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Tomar'),
          ),
        ],
      ),
    );
    if (aceptada == true && context.mounted) await provider.tomar();
  }

  Future<void> _pedirSolucion(BuildContext context) async {
    final aceptada = await showDialog<bool>(
      context: context,
      builder: (context) => _DialogoSolucion(provider: provider),
    );
    if (aceptada == true && context.mounted) await provider.resolver();
  }
}

class _Boton extends StatelessWidget {
  const _Boton({
    required this.llave,
    required this.texto,
    required this.icono,
    required this.enviando,
    required this.bloqueado,
    required this.alTocar,
  });

  final String llave;
  final String texto;
  final IconData icono;
  final bool enviando;
  final bool bloqueado;
  final VoidCallback alTocar;

  @override
  Widget build(BuildContext context) {
    return FilledButton.icon(
      key: Key(llave),
      onPressed: bloqueado ? null : alTocar,
      icon: enviando
          ? const SizedBox(
              width: 16,
              height: 16,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          : Icon(icono),
      label: Text(texto),
    );
  }
}

/// HU-ST-06: la solución es obligatoria para marcarla como resuelta.
class _DialogoSolucion extends StatefulWidget {
  const _DialogoSolucion({required this.provider});

  final DetalleIncidenciaProvider provider;

  @override
  State<_DialogoSolucion> createState() => _DialogoSolucionState();
}

class _DialogoSolucionState extends State<_DialogoSolucion> {
  late final TextEditingController _texto = TextEditingController(
    text: widget.provider.solucion,
  );
  String? _error;

  @override
  void dispose() {
    _texto.dispose();
    super.dispose();
  }

  void _confirmar() {
    final error = Solucion.validar(_texto.text);
    if (error != null) {
      setState(() => _error = error);
      return;
    }
    Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Marcar como resuelta'),
      content: TextField(
        key: const Key('resolver_solucion'),
        controller: _texto,
        autofocus: true,
        minLines: 3,
        maxLines: 6,
        maxLength: Solucion.maximo,
        textCapitalization: TextCapitalization.sentences,
        decoration: InputDecoration(
          labelText: 'Solución aplicada *',
          hintText: 'Describe qué hiciste para resolverla',
          border: const OutlineInputBorder(),
          errorText: _error,
        ),
        // El texto se conserva si se cancela o falla el envío.
        onChanged: (valor) {
          widget.provider.solucion = valor;
          if (_error != null) setState(() => _error = null);
        },
      ),
      actions: [
        TextButton(
          key: const Key('resolver_cancelar'),
          onPressed: () => Navigator.of(context).pop(false),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          key: const Key('resolver_confirmar'),
          onPressed: _confirmar,
          child: const Text('Resolver'),
        ),
      ],
    );
  }
}

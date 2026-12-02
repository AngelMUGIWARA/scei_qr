import 'package:flutter/material.dart';

import '../../../../dominio/nota.dart';
import '../../../../dominio/solucion.dart';
import '../providers/detalle_incidencia_provider.dart';

/// HU-ST-04 a HU-ST-06: tomar, resolver o agregar notas y avisar del
/// resultado.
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
    final notar = permitido && (datos?.admiteNotas ?? false);
    if (!tomar &&
        !resolver &&
        !notar &&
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
            if (provider.notaAgregada)
              const Text(
                'Nota agregada.',
                key: Key('nota_confirmacion'),
                textAlign: TextAlign.center,
              )
            else if (provider.resuelta)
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
            if (notar) ...[
              if (provider.resuelta || provider.notaAgregada)
                const SizedBox(height: 8),
              _Boton(
                llave: 'nota_boton',
                texto: 'Agregar nota',
                icono: Icons.note_add_outlined,
                enviando: provider.agregandoNota,
                bloqueado: provider.enviando,
                alTocar: () => _pedirNota(context),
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
      builder: (context) => _DialogoTexto(
        prefijo: 'resolver',
        titulo: 'Marcar como resuelta',
        etiqueta: 'Solución aplicada *',
        ayuda: 'Describe qué hiciste para resolverla',
        confirmar: 'Resolver',
        maximo: Solucion.maximo,
        inicial: provider.solucion,
        validar: Solucion.validar,
        alCambiar: (valor) => provider.solucion = valor,
      ),
    );
    if (aceptada == true && context.mounted) await provider.resolver();
  }

  Future<void> _pedirNota(BuildContext context) async {
    final aceptada = await showDialog<bool>(
      context: context,
      builder: (context) => _DialogoTexto(
        prefijo: 'nota',
        titulo: 'Agregar nota',
        etiqueta: 'Nota *',
        ayuda: 'La solución no cambia; la nota queda aparte',
        confirmar: 'Agregar',
        maximo: Nota.maximo,
        inicial: provider.nota,
        validar: Nota.validar,
        alCambiar: (valor) => provider.nota = valor,
      ),
    );
    if (aceptada == true && context.mounted) await provider.agregarNota();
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

/// HU-ST-06: texto obligatorio para resolver (la solución) o para agregar una
/// nota. Se conserva si se cancela o falla el envío.
class _DialogoTexto extends StatefulWidget {
  const _DialogoTexto({
    required this.prefijo,
    required this.titulo,
    required this.etiqueta,
    required this.ayuda,
    required this.confirmar,
    required this.maximo,
    required this.inicial,
    required this.validar,
    required this.alCambiar,
  });

  /// Prefijo de las llaves: `resolver_solucion` o `nota_texto`, etc.
  final String prefijo;
  final String titulo;
  final String etiqueta;
  final String ayuda;
  final String confirmar;
  final int maximo;
  final String inicial;
  final String? Function(String) validar;
  final void Function(String) alCambiar;

  @override
  State<_DialogoTexto> createState() => _DialogoTextoState();
}

class _DialogoTextoState extends State<_DialogoTexto> {
  late final TextEditingController _texto = TextEditingController(
    text: widget.inicial,
  );
  String? _error;

  @override
  void dispose() {
    _texto.dispose();
    super.dispose();
  }

  void _confirmar() {
    final error = widget.validar(_texto.text);
    if (error != null) {
      setState(() => _error = error);
      return;
    }
    Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final prefijo = widget.prefijo;
    return AlertDialog(
      title: Text(widget.titulo),
      content: TextField(
        key: Key(
          prefijo == 'resolver' ? 'resolver_solucion' : '${prefijo}_texto',
        ),
        controller: _texto,
        autofocus: true,
        minLines: 3,
        maxLines: 6,
        maxLength: widget.maximo,
        textCapitalization: TextCapitalization.sentences,
        decoration: InputDecoration(
          labelText: widget.etiqueta,
          hintText: widget.ayuda,
          border: const OutlineInputBorder(),
          errorText: _error,
        ),
        onChanged: (valor) {
          widget.alCambiar(valor);
          if (_error != null) setState(() => _error = null);
        },
      ),
      actions: [
        TextButton(
          key: Key('${prefijo}_cancelar'),
          onPressed: () => Navigator.of(context).pop(false),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          key: Key('${prefijo}_confirmar'),
          onPressed: _confirmar,
          child: Text(widget.confirmar),
        ),
      ],
    );
  }
}

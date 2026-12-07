import 'package:flutter/material.dart';

/// Filtros secundarios plegables: un botón «Filtros» los muestra u oculta.
///
/// Las [acciones] (por ejemplo «Limpiar») quedan siempre visibles junto al
/// botón, y [activos] indica cuántos filtros hay aplicados aunque el panel
/// esté plegado.
class PanelFiltros extends StatefulWidget {
  const PanelFiltros({
    super.key,
    required this.botonKey,
    required this.child,
    this.activos = 0,
    this.acciones = const [],
    this.abiertoAlInicio = false,
  });

  final Key botonKey;
  final Widget child;
  final int activos;
  final List<Widget> acciones;
  final bool abiertoAlInicio;

  @override
  State<PanelFiltros> createState() => _PanelFiltrosState();
}

class _PanelFiltrosState extends State<PanelFiltros> {
  late bool _abierto = widget.abiertoAlInicio;

  @override
  Widget build(BuildContext context) {
    final activos = widget.activos;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Semantics(
              expanded: _abierto,
              child: TextButton.icon(
                key: widget.botonKey,
                onPressed: () => setState(() => _abierto = !_abierto),
                icon: Icon(_abierto ? Icons.expand_less : Icons.tune),
                label: Text(activos > 0 ? 'Filtros ($activos)' : 'Filtros'),
              ),
            ),
            const Spacer(),
            ...widget.acciones,
          ],
        ),
        AnimatedSize(
          duration: const Duration(milliseconds: 200),
          alignment: Alignment.topCenter,
          child: _abierto
              ? Padding(
                  padding: const EdgeInsets.only(bottom: 4),
                  child: widget.child,
                )
              : const SizedBox(width: double.infinity),
        ),
      ],
    );
  }
}

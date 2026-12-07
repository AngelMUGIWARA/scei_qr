import 'package:flutter/material.dart';

/// Un dato de una ficha, como `Etiqueta: valor`, con un icono opcional.
///
/// La etiqueta y el valor van en un solo [Text] para que se lea y se busque
/// igual que una línea de texto.
class FilaDato extends StatelessWidget {
  const FilaDato({
    super.key,
    required this.etiqueta,
    required this.valor,
    this.icono,
    this.textoKey,
  });

  final String etiqueta;
  final String valor;
  final IconData? icono;

  /// Clave del [Text], para ubicar el dato.
  final Key? textoKey;

  String get texto => '$etiqueta: $valor';

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final linea = Text(texto, key: textoKey);
    final icono = this.icono;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: icono == null
          ? linea
          : Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.only(top: 1, right: 8),
                  child: Icon(
                    icono,
                    size: 18,
                    color: tema.colorScheme.onSurfaceVariant,
                  ),
                ),
                Expanded(child: linea),
              ],
            ),
    );
  }
}

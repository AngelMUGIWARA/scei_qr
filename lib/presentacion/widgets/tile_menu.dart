import 'package:flutter/material.dart';

/// Opción de menú con el mismo estilo en los tres roles: icono, título,
/// subtítulo opcional y chevron.
///
/// Extiende [ListTile] para que los tests que leen la opción como `ListTile`
/// (por ejemplo `tester.widget<ListTile>(find.byKey(...))`) sigan funcionando.
class TileMenu extends ListTile {
  TileMenu({
    super.key,
    required IconData icono,
    required String titulo,
    String? subtitulo,
    VoidCallback? alSeleccionar,
  }) : super(
         leading: Icon(icono),
         title: Text(titulo),
         subtitle: subtitulo == null ? null : Text(subtitulo),
         trailing: const Icon(Icons.chevron_right),
         onTap: alSeleccionar,
       );
}

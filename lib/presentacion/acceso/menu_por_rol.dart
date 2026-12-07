import 'package:flutter/material.dart';

import '../../dominio/permiso.dart';
import '../../dominio/regla_acceso.dart';
import '../../dominio/sesion.dart';
import '../widgets/encabezado_seccion.dart';
import '../widgets/tile_menu.dart';

class OpcionMenu {
  const OpcionMenu({
    required this.titulo,
    required this.permiso,
    required this.icono,
    required this.alSeleccionar,
    this.seccion,
  });

  final String titulo;
  final Permiso permiso;
  final IconData icono;
  final VoidCallback alSeleccionar;

  /// Encabezado bajo el que se agrupa la opción en [MenuPorRol]. Solo es
  /// presentación: no influye en [opcionesPermitidas].
  final String? seccion;
}

List<OpcionMenu> opcionesPermitidas({
  required Iterable<OpcionMenu> opciones,
  required Sesion? sesion,
  DateTime? ahora,
}) {
  final momento = ahora ?? DateTime.now();
  return opciones
      .where(
        (opcion) =>
            ReglaAcceso.validarSesion(sesion, opcion.permiso, momento) == null,
      )
      .toList(growable: false);
}

class MenuPorRol extends StatelessWidget {
  const MenuPorRol({
    super.key,
    required this.sesion,
    required this.opciones,
    this.ahora,
    this.mensajeVacio = 'No hay opciones disponibles para tu rol',
  });

  final Sesion? sesion;
  final List<OpcionMenu> opciones;
  final DateTime? ahora;
  final String mensajeVacio;

  @override
  Widget build(BuildContext context) {
    final visibles = opcionesPermitidas(
      opciones: opciones,
      sesion: sesion,
      ahora: ahora,
    );

    if (visibles.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(mensajeVacio, textAlign: TextAlign.center),
        ),
      );
    }

    // Sin secciones: lista plana, como antes.
    if (visibles.every((opcion) => opcion.seccion == null)) {
      return ListView.separated(
        itemCount: visibles.length,
        separatorBuilder: (_, _) => const Divider(height: 1),
        itemBuilder: (context, index) => _tile(visibles[index]),
      );
    }

    // Con secciones: encabezados fijos en el orden en que aparecen, sin
    // perder el orden de las opciones dentro de cada una.
    final secciones = <String?, List<OpcionMenu>>{};
    for (final opcion in visibles) {
      secciones.putIfAbsent(opcion.seccion, () => []).add(opcion);
    }
    return ListView(
      padding: const EdgeInsets.only(bottom: 16),
      children: [
        for (final MapEntry(key: seccion, value: grupo)
            in secciones.entries) ...[
          if (seccion != null) EncabezadoSeccion(titulo: seccion),
          for (final opcion in grupo) _tile(opcion),
        ],
      ],
    );
  }

  Widget _tile(OpcionMenu opcion) => TileMenu(
    icono: opcion.icono,
    titulo: opcion.titulo,
    alSeleccionar: opcion.alSeleccionar,
  );
}

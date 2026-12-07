import 'package:flutter/material.dart';

/// Tarjeta con los datos de la sesión: nombre, rol y usuario.
///
/// [accion] (por ejemplo el botón de cerrar sesión) se muestra al pie,
/// alineada a la derecha.
class TarjetaUsuario extends StatelessWidget {
  const TarjetaUsuario({
    super.key,
    required this.nombre,
    required this.rol,
    required this.usuario,
    this.icono = Icons.person,
    this.accion,
  });

  final String nombre;
  final String rol;
  final String usuario;
  final IconData icono;
  final Widget? accion;

  @override
  Widget build(BuildContext context) {
    final esquema = Theme.of(context).colorScheme;
    return Card(
      key: const Key('tarjeta_usuario'),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: CircleAvatar(
                backgroundColor: esquema.primaryContainer,
                foregroundColor: esquema.onPrimaryContainer,
                child: Icon(icono),
              ),
              title: Text(nombre, maxLines: 2, overflow: TextOverflow.ellipsis),
              subtitle: Text('$rol · $usuario'),
            ),
            if (accion case final accion?)
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: Align(alignment: Alignment.centerRight, child: accion),
              ),
          ],
        ),
      ),
    );
  }
}

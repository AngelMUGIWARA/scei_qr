import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../providers/auth_provider.dart';

/// Opción "Cerrar sesión" compartida por los tres homes (HU-GEN-02).
///
/// Pide confirmación; al aceptar, avisa al servidor (el token deja de servir),
/// borra el token persistido y pone la sesión en `null`.
/// La navegación de vuelta al login **no** vive aquí: la centraliza
/// [HomeScreen], que observa el `AuthProvider` y limpia la pila de rutas
/// (`pushNamedAndRemoveUntil('/login')`), cumpliendo el CA de no poder volver
/// a las pantallas internas con el botón "atrás".
///
/// Muestra la etiqueta "Cerrar sesión" junto al icono (no solo el tooltip),
/// para que la acción se entienda sin mantener presionado.
class BotonCerrarSesion extends StatelessWidget {
  const BotonCerrarSesion({super.key});

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: 'Cerrar sesión',
      child: TextButton.icon(
        key: const Key('logout_button'),
        icon: const Icon(Icons.logout),
        label: const Text('Cerrar sesión'),
        onPressed: () => confirmarCierre(context),
      ),
    );
  }

  /// Diálogo "¿Cerrar sesión?" para evitar cierres por un toque accidental.
  static Future<void> confirmarCierre(BuildContext context) async {
    final auth = context.read<AuthProvider>();
    final confirmado = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        key: const Key('confirmar_cierre'),
        title: const Text('¿Cerrar sesión?'),
        content: const Text(
          'Tendrás que iniciar sesión de nuevo para usar la aplicación.',
        ),
        actions: [
          TextButton(
            key: const Key('confirmar_cierre_cancelar'),
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            key: const Key('confirmar_cierre_aceptar'),
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Cerrar sesión'),
          ),
        ],
      ),
    );
    if (confirmado ?? false) await auth.cerrarSesion();
  }
}

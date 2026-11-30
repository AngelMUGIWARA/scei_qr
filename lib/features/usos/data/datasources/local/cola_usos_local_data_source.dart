import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../../../../../core/errors/app_exception.dart';
import '../../models/uso_pendiente_model.dart';

abstract class ColaUsosLocalDataSource {
  /// Lanza [PersistenciaException] si el dispositivo no permite leer.
  Future<List<UsoPendienteModel>> leer();

  /// Lanza [PersistenciaException] si no quedó escrito en el dispositivo.
  Future<void> guardar(List<UsoPendienteModel> pendientes);
}

/// Persistencia de la cola de usos pendientes en `SharedPreferences`.
///
/// No guarda secretos (solo el token de QR y metadatos del equipo), por lo que
/// no requiere almacenamiento seguro.
class SharedPreferencesColaUsosLocalDataSource
    implements ColaUsosLocalDataSource {
  SharedPreferencesColaUsosLocalDataSource({
    Future<SharedPreferences> Function()? obtenerPrefs,
  }) : _obtenerPrefs = obtenerPrefs ?? SharedPreferences.getInstance;

  static const String _clave = 'usos_pendientes_v1';

  final Future<SharedPreferences> Function() _obtenerPrefs;

  @override
  Future<List<UsoPendienteModel>> leer() async {
    final (_, raw) = await _abrir();
    if (raw == null || raw.isEmpty) return const [];

    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) return const [];
      return decoded
          .whereType<Map>()
          .map((item) => _leerUno(Map<String, dynamic>.from(item)))
          .nonNulls
          .toList(growable: false);
    } catch (_) {
      // Datos corruptos: se descartan para no romper el arranque.
      return const [];
    }
  }

  Future<(SharedPreferences, String?)> _abrir() async {
    try {
      final prefs = await _obtenerPrefs();
      return (prefs, prefs.getString(_clave));
    } catch (_) {
      throw const PersistenciaException(
        'No se pudo leer la información guardada en este dispositivo. '
        'Inténtalo de nuevo.',
      );
    }
  }

  /// Un elemento corrupto se descarta sin perder el resto de la cola.
  UsoPendienteModel? _leerUno(Map<String, dynamic> json) {
    try {
      return UsoPendienteModel.fromJson(json);
    } on FormatException {
      return null;
    }
  }

  @override
  Future<void> guardar(List<UsoPendienteModel> pendientes) async {
    final (prefs, anterior) = await _abrir();
    final raw = jsonEncode(
      pendientes.map((pendiente) => pendiente.toJson()).toList(),
    );
    if (await _escribir(prefs, raw)) return;

    // `SharedPreferences` cambia su copia en memoria antes de escribir en
    // disco: se repone para no mostrar como guardado lo que no lo está.
    await _reponer(prefs, anterior);
    throw const PersistenciaException();
  }

  Future<bool> _escribir(SharedPreferences prefs, String raw) async {
    try {
      return await prefs.setString(_clave, raw);
    } catch (_) {
      return false;
    }
  }

  Future<void> _reponer(SharedPreferences prefs, String? anterior) async {
    try {
      if (anterior == null) {
        await prefs.remove(_clave);
      } else {
        await prefs.setString(_clave, anterior);
      }
    } catch (_) {
      // El disco ya conserva el valor anterior.
    }
  }
}

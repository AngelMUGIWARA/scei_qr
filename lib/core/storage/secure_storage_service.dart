import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Wrapper de `flutter_secure_storage` (arquitectura-login-sesion §6).
///
/// El token JWT vive **únicamente** aquí (Keychain en iOS / Keystore en
/// Android), nunca en SharedPreferences.
///
/// Tolerante a fallos: si el almacenamiento no está disponible (tests,
/// plataforma sin soporte) devuelve `null`/ignora en lugar de romper el
/// arranque de la app.
class SecureStorageService {
  SecureStorageService({FlutterSecureStorage? storage})
    : _storage = storage ?? const FlutterSecureStorage();

  final FlutterSecureStorage _storage;

  static const String _sessionKey = 'auth_session';
  static const String _tokenKey = 'auth_token';
  static const String _userKey = 'auth_user';
  static const String _cierresKey = 'auth_cierres_pendientes';

  /// HU-GEN-02: tope de cierres de sesión pendientes que se conservan.
  static const int maxCierresPendientes = 10;

  /// Guarda el token y los datos mínimos de la sesión en una única estructura.
  /// Usa únicamente la clave [auth_session]. Si falla la escritura, se intenta
  /// limpiar todas las claves y se relanza el error para que el repositorio
  /// pueda manejarlo.
  Future<void> saveSession({
    required String token,
    required String userJson,
  }) async {
    try {
      final combined = jsonEncode({'token': token, 'user': userJson});
      await _storage.write(key: _sessionKey, value: combined);
    } catch (e) {
      try {
        await clear();
      } catch (_) {}
      rethrow;
    }
  }

  Future<String?> readSessionJson() async {
    try {
      return await _storage.read(key: _sessionKey);
    } catch (_) {
      return null;
    }
  }

  Future<String?> readToken() async {
    try {
      return await _storage.read(key: _tokenKey);
    } catch (_) {
      return null;
    }
  }

  Future<String?> readAccessToken() async {
    final sessionJson = await readSessionJson();
    if (sessionJson != null) {
      try {
        final combined = jsonDecode(sessionJson) as Map<String, dynamic>;
        final token = combined['token'];
        if (token is String && token.isNotEmpty) return token;
      } catch (_) {
        return null;
      }
    }
    return readToken();
  }

  Future<String?> readUserJson() async {
    try {
      return await _storage.read(key: _userKey);
    } catch (_) {
      return null;
    }
  }

  /// Borra solo las claves legacy (auth_token y auth_user).
  Future<void> clearLegacySession() async {
    Object? error;
    try {
      await _storage.delete(key: _tokenKey);
    } catch (e) {
      error = e;
    }
    try {
      await _storage.delete(key: _userKey);
    } catch (e) {
      error ??= e;
    }
    if (error != null) {
      throw error;
    }
  }

  /// HU-GEN-02: tokens de sesiones cerradas sin conexión, que aún hay que
  /// avisar al servidor. No los borra [clear].
  Future<List<String>> leerCierresPendientes() async {
    try {
      final valor = await _storage.read(key: _cierresKey);
      if (valor == null) return const [];
      final lista = jsonDecode(valor);
      if (lista is! List) return const [];
      return lista.whereType<String>().where((t) => t.isNotEmpty).toList();
    } catch (_) {
      return const [];
    }
  }

  /// Guarda los últimos [maxCierresPendientes]; sin tokens borra la clave.
  Future<void> guardarCierresPendientes(List<String> tokens) async {
    if (tokens.isEmpty) {
      await _storage.delete(key: _cierresKey);
      return;
    }
    final ultimos = tokens.length > maxCierresPendientes
        ? tokens.sublist(tokens.length - maxCierresPendientes)
        : tokens;
    await _storage.write(key: _cierresKey, value: jsonEncode(ultimos));
  }

  /// Borra toda la sesión (clave unificada y claves antiguas).
  Future<void> clear() async {
    Object? error;
    try {
      await _storage.delete(key: _sessionKey);
    } catch (e) {
      error ??= e;
    }
    try {
      await _storage.delete(key: _tokenKey);
    } catch (e) {
      error ??= e;
    }
    try {
      await _storage.delete(key: _userKey);
    } catch (e) {
      error ??= e;
    }
    if (error != null) {
      throw error;
    }
  }
}

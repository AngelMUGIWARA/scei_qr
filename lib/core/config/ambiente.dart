// CAPA: CORE — Configuración por ambiente (issue #35).
//
// Selección en tiempo de compilación:
//   flutter run --dart-define=AMBIENTE=dev
//   flutter build apk --release --dart-define=AMBIENTE=prod

import 'package:flutter/foundation.dart' show kReleaseMode;
import 'package:flutter/material.dart' show Color, Colors;

import '../errors/app_exception.dart';

/// Ambiente de ejecución de la app (dev o prod).
class Ambiente {
  const Ambiente._({
    required this.nombre,
    required this.apiBase,
    required this.logsVerbosos,
    required this.mostrarBanner,
    required this.color,
  });

  /// PENDIENTE: URL HTTPS del servidor de producción, aún no definido.
  /// Sustituir cuando se tenga el dominio real.
  static const String apiBaseProdPendiente = 'https://pendiente.example/api/v1';

  /// Desarrollo: backend local alcanzado con `adb reverse` (ver README).
  static const Ambiente dev = Ambiente._(
    nombre: 'dev',
    apiBase: 'http://localhost:3000/api/v1',
    logsVerbosos: true,
    mostrarBanner: true,
    color: Colors.orange,
  );

  /// Producción: solo HTTPS, sin banner ni logs verbosos.
  static const Ambiente prod = Ambiente._(
    nombre: 'prod',
    apiBase: apiBaseProdPendiente,
    logsVerbosos: false,
    mostrarBanner: false,
    color: Colors.green,
  );

  /// Nombre corto del ambiente (`dev` / `prod`).
  final String nombre;

  /// URL base de la API para este ambiente.
  final String apiBase;

  /// Si se permiten logs de depuración/informativos.
  final bool logsVerbosos;

  /// Si se muestra el banner con el nombre del ambiente.
  final bool mostrarBanner;

  /// Color del banner.
  final Color color;

  /// Texto del banner ("DEV").
  String get textoBanner => nombre.toUpperCase();

  bool get esProd => identical(this, prod);

  static const String _valorCompilado = String.fromEnvironment('AMBIENTE');

  static final Ambiente _actual = Ambiente.desde(
    _valorCompilado,
    esRelease: kReleaseMode,
  );

  /// Ambiente con el que se compiló la app. Lanza [ConfigException] si en
  /// release falta `AMBIENTE` o tiene un valor desconocido.
  static Ambiente get actual => _actual;

  /// Resuelve el ambiente a partir del valor de `--dart-define=AMBIENTE`.
  ///
  /// - `dev` / `prod`, sin distinguir mayúsculas.
  /// - Vacío en debug: `dev`.
  /// - Vacío o desconocido en release: error (la app no arranca).
  /// - Desconocido en debug: error, para no ocultar un error de escritura.
  factory Ambiente.desde(String valor, {required bool esRelease}) {
    final normalizado = valor.trim().toLowerCase();

    switch (normalizado) {
      case 'dev':
        return dev;
      case 'prod':
        return prod;
      case '':
        if (!esRelease) return dev;
        throw const ConfigException(
          'Falta el ambiente. Compila con --dart-define=AMBIENTE=prod '
          '(o AMBIENTE=dev). Ejemplo: '
          'flutter build apk --release --dart-define=AMBIENTE=prod',
        );
      default:
        throw ConfigException(
          'Ambiente desconocido: "$valor". Valores permitidos: dev, prod. '
          'Usa --dart-define=AMBIENTE=dev o --dart-define=AMBIENTE=prod.',
        );
    }
  }

  @override
  String toString() => 'Ambiente($nombre)';
}

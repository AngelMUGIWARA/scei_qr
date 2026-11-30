// Issue #35: LoggerSeguro imprime según el ambiente y nunca filtra datos.

import 'package:flutter_test/flutter_test.dart';
import 'package:scei_qr/core/config/ambiente.dart';
import 'package:scei_qr/core/errors/app_exception.dart';
import 'package:scei_qr/core/logger_seguro.dart';

void main() {
  for (final esRelease in [false, true]) {
    test('fallo: contexto y tipo, nunca el mensaje (release=$esRelease)', () {
      final lineas = <String>[];
      LoggerSeguro(
        ambiente: Ambiente.prod,
        esRelease: esRelease,
        salida: lineas.add,
      ).fallo('Sincronizar', StateError('token-secreto'));

      expect(lineas, ['[ERROR] Sincronizar: StateError']);
    });
  }

  late List<String> lineas;

  LoggerSeguro crear(Ambiente ambiente, {required bool esRelease}) =>
      LoggerSeguro(
        ambiente: ambiente,
        esRelease: esRelease,
        salida: lineas.add,
      );

  setUp(() => lineas = []);

  test('en dev imprime debug e info', () {
    final log = crear(Ambiente.dev, esRelease: false);
    log.debug('detalle');
    log.info('Ambiente: dev');
    expect(lineas, ['[DEBUG] detalle', '[INFO] Ambiente: dev']);
  });

  test('debug no imprime en release aunque el ambiente sea verboso', () {
    crear(Ambiente.dev, esRelease: true).debug('detalle');
    expect(lineas, isEmpty);
  });

  test('en prod no imprime debug ni info', () {
    final log = crear(Ambiente.prod, esRelease: true);
    log.debug('detalle');
    log.info('Ambiente: prod');
    expect(lineas, isEmpty);
  });

  test('error en release imprime solo el tipo, sin el mensaje', () {
    crear(
      Ambiente.prod,
      esRelease: true,
    ).error(const ConfigException('mensaje secreto'));
    expect(lineas, ['[ERROR] ConfigException']);
    expect(lineas.single, isNot(contains('mensaje secreto')));
  });

  test('error en debug imprime el mensaje', () {
    crear(
      Ambiente.dev,
      esRelease: false,
    ).error(const ConfigException('URL inválida'));
    expect(lineas, ['[ERROR] ConfigException: URL inválida']);
  });
}

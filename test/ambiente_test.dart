// Issue #35: selección de ambiente y validación de la URL base por ambiente.

import 'package:flutter_test/flutter_test.dart';
import 'package:scei_qr/core/config/ambiente.dart';
import 'package:scei_qr/core/config/app_config.dart';
import 'package:scei_qr/core/errors/app_exception.dart';

void main() {
  group('Ambiente.desde', () {
    test('"dev" selecciona dev', () {
      final a = Ambiente.desde('dev', esRelease: false);
      expect(a, same(Ambiente.dev));
      expect(a.apiBase, 'http://localhost:3000/api/v1');
      expect(a.mostrarBanner, isTrue);
      expect(a.textoBanner, 'DEV');
      expect(a.logsVerbosos, isTrue);
    });

    test('"prod" selecciona prod (HTTPS, sin banner ni logs)', () {
      final a = Ambiente.desde('prod', esRelease: true);
      expect(a, same(Ambiente.prod));
      expect(a.apiBase, startsWith('https://'));
      expect(a.apiBase, 'https://scei-qr.duckdns.org/api/v1');
      expect(a.apiBase, Ambiente.apiBaseProd);
      expect(a.mostrarBanner, isFalse);
      expect(a.logsVerbosos, isFalse);
    });

    test('no distingue mayúsculas', () {
      expect(Ambiente.desde('DEV', esRelease: false), same(Ambiente.dev));
      expect(Ambiente.desde('Prod', esRelease: true), same(Ambiente.prod));
      expect(Ambiente.desde(' PROD ', esRelease: true), same(Ambiente.prod));
    });

    test('vacío en debug usa dev', () {
      expect(Ambiente.desde('', esRelease: false), same(Ambiente.dev));
    });

    test('vacío en release lanza error con instrucciones', () {
      expect(
        () => Ambiente.desde('', esRelease: true),
        throwsA(
          isA<ConfigException>().having(
            (e) => e.message,
            'message',
            contains('--dart-define=AMBIENTE=prod'),
          ),
        ),
      );
    });

    test('valor desconocido en release lanza error con instrucciones', () {
      expect(
        () => Ambiente.desde('staging', esRelease: true),
        throwsA(
          isA<ConfigException>().having(
            (e) => e.message,
            'message',
            allOf(contains('staging'), contains('--dart-define=AMBIENTE=')),
          ),
        ),
      );
    });

    test('Ambiente.actual en pruebas (debug sin AMBIENTE) es dev', () {
      expect(Ambiente.actual, same(Ambiente.dev));
    });
  });

  group('AppConfig.resolverApiBaseUrl', () {
    test('sin override usa la API del ambiente', () {
      expect(
        AppConfig.resolverApiBaseUrl(Ambiente.dev),
        'http://localhost:3000/api/v1',
      );
      expect(
        AppConfig.resolverApiBaseUrl(Ambiente.prod),
        'https://scei-qr.duckdns.org/api/v1',
      );
    });

    test('override con API_URL tiene prioridad', () {
      expect(
        AppConfig.resolverApiBaseUrl(
          Ambiente.dev,
          override: 'http://10.0.2.2:3000/api/v1',
        ),
        'http://10.0.2.2:3000/api/v1',
      );
      expect(
        AppConfig.resolverApiBaseUrl(
          Ambiente.prod,
          override: 'https://api.ejemplo.mx/api/v1',
        ),
        'https://api.ejemplo.mx/api/v1',
      );
    });

    test('en prod una URL http se rechaza (incluso localhost)', () {
      for (final url in [
        'http://localhost:3000/api/v1',
        'http://10.0.2.2:3000/api/v1',
        'http://api.ejemplo.mx/api/v1',
      ]) {
        expect(
          () => AppConfig.resolverApiBaseUrl(Ambiente.prod, override: url),
          throwsA(isA<ConfigException>()),
          reason: url,
        );
      }
    });

    test('en dev, http solo hacia localhost, 127.0.0.1 y 10.0.2.2', () {
      for (final url in [
        'http://localhost:3000/api/v1',
        'http://127.0.0.1:3000/api/v1',
        'http://10.0.2.2:3000/api/v1',
      ]) {
        expect(AppConfig.resolverApiBaseUrl(Ambiente.dev, override: url), url);
      }
      expect(
        () => AppConfig.resolverApiBaseUrl(
          Ambiente.dev,
          override: 'http://192.168.1.10:3000/api/v1',
        ),
        throwsA(isA<ConfigException>()),
      );
    });

    test('AppConfig.apiBaseUrl en pruebas sale del ambiente dev', () {
      expect(AppConfig.apiBaseUrl, Ambiente.dev.apiBase);
    });
  });
}

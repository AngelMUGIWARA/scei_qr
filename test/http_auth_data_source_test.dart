import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:scei_qr/core/errors/app_exception.dart';
import 'package:scei_qr/features/auth/data/datasources/http_auth_data_source.dart';

void main() {
  const baseUrl = 'http://localhost:3000/api/v1';

  Map<String, dynamic> cuerpoLogin({String rol = 'ALUMNO'}) => {
    'accessToken': 'jwt',
    'tokenType': 'Bearer',
    'expiresIn': 28800,
    'user': {
      'id': 1,
      'username': 'alumno1',
      'fullName': 'Lucía Fernández',
      'rol': rol,
    },
  };

  group('HttpAuthDataSource.login', () {
    test('200: parsea el contrato real de scei_qr_api', () async {
      final client = MockClient((request) async {
        expect(request.method, 'POST');
        expect(request.url.toString(), '$baseUrl/auth/login');
        expect(request.headers['Content-Type'], contains('application/json'));
        expect(jsonDecode(request.body), {
          'username': 'alumno1',
          'password': 'Password123!',
        });
        return http.Response(jsonEncode(cuerpoLogin(rol: 'SOPORTE')), 200);
      });

      final ds = HttpAuthDataSource(baseUrl: baseUrl, client: client);
      final model = await ds.login('alumno1', 'Password123!');

      expect(model.accessToken, 'jwt');
      expect(model.expiresIn, 28800);
      expect(model.rol, 'SOPORTE');
      expect(model.fullName, 'Lucía Fernández');
    });

    test('URL sin barra final construye correctamente el endpoint', () async {
      final client = MockClient((request) async {
        expect(
          request.url.toString(),
          'http://localhost:3000/api/v1/auth/login',
        );
        return http.Response(jsonEncode(cuerpoLogin()), 200);
      });

      final ds = HttpAuthDataSource(
        baseUrl: 'http://localhost:3000/api/v1',
        client: client,
      );

      await ds.login('alumno1', 'Password123!');
    });

    test(
      'URL con una barra final construye correctamente el endpoint',
      () async {
        final client = MockClient((request) async {
          expect(
            request.url.toString(),
            'http://localhost:3000/api/v1/auth/login',
          );
          return http.Response(jsonEncode(cuerpoLogin()), 200);
        });

        final ds = HttpAuthDataSource(
          baseUrl: 'http://localhost:3000/api/v1/',
          client: client,
        );

        await ds.login('alumno1', 'Password123!');
      },
    );

    test(
      'URL con varias barras finales construye correctamente el endpoint',
      () async {
        final client = MockClient((request) async {
          expect(
            request.url.toString(),
            'http://localhost:3000/api/v1/auth/login',
          );
          return http.Response(jsonEncode(cuerpoLogin()), 200);
        });

        final ds = HttpAuthDataSource(
          baseUrl: 'http://localhost:3000/api/v1///',
          client: client,
        );

        await ds.login('alumno1', 'Password123!');
      },
    );

    test('401 lanza AuthException con mensaje genérico (HU-AL-01)', () async {
      final client = MockClient(
        (_) async => http.Response(
          jsonEncode({
            'statusCode': 401,
            'message': 'Usuario o contraseña incorrectos',
            'error': 'Unauthorized',
          }),
          401,
        ),
      );

      final ds = HttpAuthDataSource(baseUrl: baseUrl, client: client);

      await expectLater(
        ds.login('alumno1', 'mala'),
        throwsA(
          isA<AuthException>().having(
            (e) => e.message,
            'mensaje',
            'Usuario o contraseña incorrectos',
          ),
        ),
      );
    });

    test('400 (DTO inválido) también usa el mensaje genérico', () async {
      final client = MockClient(
        (_) async => http.Response(
          jsonEncode({
            'statusCode': 400,
            'message': ['password too short'],
          }),
          400,
        ),
      );

      final ds = HttpAuthDataSource(baseUrl: baseUrl, client: client);

      await expectLater(
        ds.login('alumno1', '123'),
        throwsA(
          isA<AuthException>().having(
            (e) => e.message,
            'mensaje',
            'Usuario o contraseña incorrectos',
          ),
        ),
      );
    });

    test('500 lanza ServerException', () async {
      final client = MockClient(
        (_) async => http.Response('{"statusCode":500}', 500),
      );

      final ds = HttpAuthDataSource(baseUrl: baseUrl, client: client);

      await expectLater(
        ds.login('alumno1', 'Password123!'),
        throwsA(isA<ServerException>()),
      );
    });

    test('respuesta 200 con body inválido lanza ServerException', () async {
      final client = MockClient((_) async => http.Response('<html>', 200));

      final ds = HttpAuthDataSource(baseUrl: baseUrl, client: client);

      await expectLater(
        ds.login('alumno1', 'Password123!'),
        throwsA(isA<ServerException>()),
      );
    });

    test('sin conexión lanza NetworkException (no AuthException)', () async {
      final client = MockClient(
        (_) async => throw http.ClientException('Failed host lookup'),
      );

      final ds = HttpAuthDataSource(baseUrl: baseUrl, client: client);

      await expectLater(
        ds.login('alumno1', 'Password123!'),
        throwsA(isA<NetworkException>()),
      );
    });

    group('429 por demasiados intentos', () {
      Future<Object?> errorDe(http.Response respuesta) async {
        final ds = HttpAuthDataSource(
          baseUrl: baseUrl,
          client: MockClient((_) async => respuesta),
        );
        try {
          await ds.login('admin', 'NoEsLaClave1');
        } catch (e) {
          return e;
        }
        return null;
      }

      String cuerpo429(String mensaje) => jsonEncode({
        'statusCode': 429,
        'message': mensaje,
        'error': 'Too Many Requests',
      });

      for (final (segundos, texto) in [
        ('900', 'Espera 15 minutos e'),
        (' 61 ', 'Espera 2 minutos e'),
        ('60', 'Espera 1 minuto e'),
        ('30', 'Espera 1 minuto e'),
        ('1', 'Espera 1 minuto e'),
      ]) {
        test('Retry-After "$segundos" → "$texto"', () async {
          final e = await errorDe(
            http.Response(
              cuerpo429('otro texto'),
              429,
              headers: {'retry-after': segundos},
            ),
          );
          expect(e, isA<DemasiadosIntentosException>());
          expect(
            (e as DemasiadosIntentosException).message,
            'Demasiados intentos fallidos. $texto inténtalo de nuevo.',
          );
        });
      }

      for (final encabezado in [null, '', '0', '-5', 'Wed, 21 Oct 2026']) {
        test('sin Retry-After útil ("$encabezado") usa el mensaje del '
            'servidor', () async {
          final e = await errorDe(
            http.Response.bytes(
              utf8.encode(cuerpo429('  Espera 3 minutos, dice el servidor.  ')),
              429,
              headers: {
                'content-type': 'application/json; charset=utf-8',
                'retry-after': ?encabezado,
              },
            ),
          );
          expect(e, isA<DemasiadosIntentosException>());
          expect(
            (e as DemasiadosIntentosException).message,
            'Espera 3 minutos, dice el servidor.',
          );
        });
      }

      for (final cuerpo in [
        '',
        'no es json',
        '{"message": "  "}',
        '{"message": 5}',
        '[]',
      ]) {
        test('sin tiempo ni mensaje ("$cuerpo") da el genérico', () async {
          final e = await errorDe(http.Response(cuerpo, 429));
          expect(e, isA<DemasiadosIntentosException>());
          expect(
            (e as DemasiadosIntentosException).message,
            'Demasiados intentos fallidos. Espera unos minutos e inténtalo '
            'de nuevo.',
          );
        });
      }

      test('otros códigos no cambian', () async {
        expect(await errorDe(http.Response('', 401)), isA<AuthException>());
        expect(await errorDe(http.Response('', 503)), isA<ServerException>());
      });
    });
  });

  group('HttpAuthDataSource - validación de URL', () {
    test('http con host remoto lanza ConfigException', () {
      final client = MockClient((_) async => http.Response('', 200));
      expect(
        () => HttpAuthDataSource(
          baseUrl: 'http://api.ejemplo.com/api/v1',
          client: client,
        ),
        throwsA(isA<ConfigException>()),
      );
    });

    test('http con IP remota lanza ConfigException', () {
      final client = MockClient((_) async => http.Response('', 200));
      expect(
        () => HttpAuthDataSource(
          baseUrl: 'http://192.168.1.100:3000/api/v1',
          client: client,
        ),
        throwsA(isA<ConfigException>()),
      );
    });

    test('http://localhost:3000/api/v1 es permitido', () {
      final client = MockClient((_) async => http.Response('', 200));
      expect(
        () => HttpAuthDataSource(
          baseUrl: 'http://localhost:3000/api/v1',
          client: client,
        ),
        returnsNormally,
      );
    });

    test('http://127.0.0.1:3000/api/v1 es permitido', () {
      final client = MockClient((_) async => http.Response('', 200));
      expect(
        () => HttpAuthDataSource(
          baseUrl: 'http://127.0.0.1:3000/api/v1',
          client: client,
        ),
        returnsNormally,
      );
    });

    test('http://10.0.2.2:3000/api/v1 es permitido', () {
      final client = MockClient((_) async => http.Response('', 200));
      expect(
        () => HttpAuthDataSource(
          baseUrl: 'http://10.0.2.2:3000/api/v1',
          client: client,
        ),
        returnsNormally,
      );
    });

    test('https con cualquier host es permitido', () {
      final client = MockClient((_) async => http.Response('', 200));
      expect(
        () => HttpAuthDataSource(
          baseUrl: 'https://api.ejemplo.com/api/v1',
          client: client,
        ),
        returnsNormally,
      );
    });
  });
}

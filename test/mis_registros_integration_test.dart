import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:scei_qr/core/errors/app_exception.dart';
import 'package:scei_qr/dominio/rol.dart';
import 'package:scei_qr/features/auth/domain/usecases/cerrar_sesion_usecase.dart';
import 'package:scei_qr/features/auth/domain/usecases/login_usecase.dart';
import 'package:scei_qr/features/auth/domain/usecases/restore_session_usecase.dart';
import 'package:scei_qr/features/auth/presentation/providers/auth_provider.dart';
import 'package:scei_qr/features/auth/presentation/screens/home_screen.dart';
import 'package:scei_qr/features/auth/presentation/screens/login_screen.dart';
import 'package:scei_qr/features/usos/data/datasources/http_usos_data_source.dart';
import 'package:scei_qr/features/usos/data/repositories/usos_repository_impl.dart';
import 'package:scei_qr/features/usos/domain/repositories/usos_repository.dart';
import 'package:scei_qr/features/usos/domain/usecases/obtener_mis_registros_usecase.dart';
import 'package:scei_qr/features/usos/presentation/providers/mis_registros_provider.dart';
import 'package:scei_qr/features/usos/presentation/screens/mis_registros_screen.dart';

import 'fakes_auth.dart';

// Hora local fija, enviada en UTC como la API: el texto esperado no depende de
// la zona horaria de quien ejecuta la prueba.
final _inicio = DateTime(2026, 11, 8, 9, 5).toUtc();

Map<String, dynamic> _uso(
  int id, {
  int alumnoId = 9,
  DateTime? inicio,
  DateTime? fin,
  bool activo = false,
  String? laboratorio = 'Laboratorio 1',
}) {
  final comienzo = inicio ?? _inicio;
  return {
    'id': id,
    'alumnoId': alumnoId,
    'equipoId': 12,
    'inicio': comienzo.toIso8601String(),
    'fin': activo
        ? null
        : (fin ?? comienzo.add(const Duration(minutes: 5))).toIso8601String(),
    'estado': activo ? 'ACTIVO' : 'FINALIZADO',
    'equipo': {
      'id': 12,
      'codigo': 'PC-$id',
      'nombre': 'PC-$id',
      'descripcion': null,
      'ubicacion': 'Fila A',
      'laboratorio': laboratorio,
      'qrToken': 'qr',
      'activo': true,
      'createdAt': '2026-11-05T12:00:00.000Z',
    },
  };
}

/// API simulada: filtra por el token y pagina como `scei_qr_api`.
class _Api {
  _Api(this.porToken, {this.pagina = true});

  final Map<String, List<Map<String, dynamic>>> porToken;

  /// `false`: versión anterior, que ignora `limit` y `antesDeId`.
  final bool pagina;
  final List<http.Request> peticiones = [];
  bool Function(http.Request)? falla;

  http.Client get client => MockClient((request) async {
    peticiones.add(request);
    if (falla?.call(request) ?? false) throw http.ClientException('sin red');
    final token = request.headers['Authorization']!.replaceFirst('Bearer ', '');
    var registros = porToken[token] ?? [];
    final limit = int.tryParse(request.url.queryParameters['limit'] ?? '');
    final antesDe = int.tryParse(
      request.url.queryParameters['antesDeId'] ?? '',
    );
    if (pagina && limit != null) {
      final limite = registros.indexWhere((uso) => uso['id'] == antesDe);
      registros = registros.skip(limite + 1).take(limit).toList();
    }
    return http.Response.bytes(utf8.encode(jsonEncode(registros)), 200);
  });

  UsosRepositoryImpl repo({String token = 'jwt-9'}) => UsosRepositoryImpl(
    HttpUsosDataSource(
      baseUrl: 'http://localhost:3000/api/v1',
      tokenProvider: () async => token,
      client: client,
    ),
  );

  List<String?> get limites => [
    for (final p in peticiones)
      if (p.url.queryParameters.containsKey('limit'))
        p.url.queryParameters['antesDeId'],
  ];
}

List<Map<String, dynamic>> _usos(int total) => [
  for (var id = total; id > 0; id--) _uso(id),
];

Future<void> _pantalla(WidgetTester tester, _Api api) async {
  await tester.pumpWidget(
    MaterialApp(
      home: MisRegistrosScreen(
        obtenerMisRegistrosUseCase: ObtenerMisRegistrosUseCase(api.repo()),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

final _lista = find.descendant(
  of: find.byKey(const Key('mis_registros_lista')),
  matching: find.byType(Scrollable),
);

void main() {
  group('Repositorio de mis registros — HU-AL-05', () {
    test('pide páginas de 20 hasta recibir una incompleta', () async {
      final api = _Api({'jwt-9': _usos(41)});

      final primera = await api.repo().obtenerMisRegistros(
        cantidad: 20,
      );
      final ultima = await api.repo().obtenerMisRegistros(
        cantidad: 20,
        antesDeId: 2,
      );

      expect(
        api.peticiones.first.url.toString(),
        'http://localhost:3000/api/v1/usos/mis-registros?limit=20',
      );
      expect(primera.registros, hasLength(20));
      expect(primera.registros.first.id, 41);
      expect(primera.hayMas, isTrue);
      expect(ultima.registros.single.id, 1);
      expect(ultima.hayMas, isFalse);
    });

    for (final pagina in [true, false]) {
      for (final total in [0, 1, 19, 20, 21, 22, 40, 41, 50]) {
        test('con $total registros y una API '
            '${pagina ? 'con' : 'sin'} paginación los muestra todos', () async {
          final api = _Api({'jwt-9': _usos(total)}, pagina: pagina);
          final provider = MisRegistrosProvider(
            obtenerMisRegistrosUseCase: ObtenerMisRegistrosUseCase(api.repo()),
          );

          await provider.cargar();
          while (provider.hayMas) {
            await provider.cargarMas();
          }

          expect(
            [for (final uso in provider.registros) uso.id],
            [for (var id = total; id > 0; id--) id],
          );
          // Sin paginación basta una petición, o dos si llegan justo 20.
          expect(api.peticiones.length, lessThanOrEqualTo(pagina ? 4 : 2));
        });
      }
    }

    for (final pagina in [true, false]) {
      for (final nuevos in [1, 19, 20, 21, 45]) {
        test('con $nuevos usos nuevos entre páginas y una API '
            '${pagina ? 'con' : 'sin'} paginación conserva el orden y no '
            'omite registros', () async {
          // Justo 20 para que la API sin paginación también pida otra página.
          final total = pagina ? 45 : 20;
          final registros = _usos(total);
          final api = _Api({'jwt-9': registros}, pagina: pagina);
          final provider = MisRegistrosProvider(
            obtenerMisRegistrosUseCase: ObtenerMisRegistrosUseCase(api.repo()),
          );
          List<int> ids() => [for (final uso in provider.registros) uso.id];

          await provider.cargar();
          expect(provider.hayMas, isTrue);
          registros.insertAll(0, [
            for (var i = nuevos; i > 0; i--) _uso(total + i),
          ]);
          while (provider.hayMas) {
            await provider.cargarMas();
          }
          expect(ids(), [for (var id = total; id > 0; id--) id]);

          // Al actualizar aparecen los nuevos, arriba y completos.
          await provider.cargar();
          while (provider.hayMas) {
            await provider.cargarMas();
          }
          expect(ids(), [for (var id = total + nuevos; id > 0; id--) id]);
        });
      }
    }

    // El filtrado por alumno lo hace el servidor y se prueba contra el endpoint
    // real en scei_qr_api (tests/test_mis_registros_paginado.py).
    test('cada página se pide con el token de la sesión y sin elegir '
        'alumno', () async {
      final api = _Api({});

      for (final token in ['jwt-9', 'jwt-10']) {
        final repo = api.repo(token: token);
        await repo.obtenerMisRegistros(cantidad: 20);
        await repo.obtenerMisRegistros(cantidad: 20, antesDeId: 5);
      }

      expect(
        [for (final p in api.peticiones) p.headers['Authorization']],
        ['Bearer jwt-9', 'Bearer jwt-9', 'Bearer jwt-10', 'Bearer jwt-10'],
      );
      expect(
        [for (final p in api.peticiones) p.url.query],
        [
          for (var i = 0; i < 2; i++) ...['limit=20', 'limit=20&antesDeId=5'],
        ],
      );
    });

    test('sin red lanza NetworkException', () async {
      final api = _Api({})..falla = (_) => true;

      await expectLater(
        api.repo().obtenerMisRegistros(cantidad: 20),
        throwsA(isA<NetworkException>()),
      );
    });

    test('el uso activo de HU-AL-04 sigue consultando sin parámetros', () async {
      final api = _Api({
        'jwt-9': [..._usos(30), _uso(99, activo: true)],
      });

      expect((await api.repo().obtenerUsoActivo())?.id, 99);
      expect(api.peticiones.single.url.hasQuery, isFalse);
    });
  });

  group('MisRegistrosScreen — HU-AL-05', () {
    testWidgets('muestra equipo, laboratorio, fecha, inicio y fin', (
      tester,
    ) async {
      final fin = DateTime(2026, 11, 8, 17, 40).toUtc();
      await _pantalla(
        tester,
        _Api({
          'jwt-9': [_uso(1, fin: fin)],
        }),
      );

      expect(find.text('PC-1'), findsOneWidget);
      expect(find.text('Laboratorio: Laboratorio 1'), findsOneWidget);
      expect(find.text('Fecha: 08/11/2026'), findsOneWidget);
      expect(find.text('Inicio: 09:05'), findsOneWidget);
      expect(find.text('Fin: 17:40'), findsOneWidget);
      expect(find.byKey(const Key('mis_registros_cargando_mas')), findsNothing);
    });

    testWidgets('en curso, otro día y equipo sin laboratorio', (tester) async {
      final otroDia = DateTime(2026, 11, 10, 7, 3).toUtc();
      await _pantalla(
        tester,
        _Api({
          'jwt-9': [
            _uso(2, activo: true, laboratorio: null),
            _uso(1, fin: otroDia),
          ],
        }),
      );

      expect(find.text('Fin: En curso'), findsOneWidget);
      expect(find.text('Ubicación: Fila A'), findsOneWidget);
      expect(find.text('Fin: 10/11/2026 07:03'), findsOneWidget);
    });

    testWidgets('respeta el orden del más reciente al más antiguo', (
      tester,
    ) async {
      // Ids al revés que las fechas: ordenar por id no debe pasar.
      await _pantalla(
        tester,
        _Api({
          'jwt-9': [
            _uso(1, inicio: _inicio.add(const Duration(hours: 2))),
            _uso(3, inicio: _inicio.add(const Duration(hours: 1))),
            _uso(2, inicio: _inicio),
          ],
        }),
      );

      double posicion(String equipo) => tester.getTopLeft(find.text(equipo)).dy;
      expect(posicion('PC-1'), lessThan(posicion('PC-3')));
      expect(posicion('PC-3'), lessThan(posicion('PC-2')));
    });

    testWidgets('sin registros muestra el aviso y permite actualizar', (
      tester,
    ) async {
      final registros = <Map<String, dynamic>>[];
      await _pantalla(tester, _Api({'jwt-9': registros}));
      expect(find.byKey(const Key('mis_registros_vacio')), findsOneWidget);
      expect(find.text('Aún no tienes registros de uso'), findsOneWidget);

      registros.add(_uso(1));
      await tester.fling(
        find.text('Aún no tienes registros de uso'),
        const Offset(0, 400),
        1000,
      );
      await tester.pumpAndSettle();

      expect(find.text('PC-1'), findsOneWidget);
    });

    testWidgets('carga las páginas al desplazarse', (tester) async {
      final api = _Api({'jwt-9': _usos(45)});
      await _pantalla(tester, api);
      expect(api.limites, [null]);

      await tester.scrollUntilVisible(
        find.text('PC-1'),
        400,
        scrollable: _lista,
        maxScrolls: 100,
      );
      await tester.pumpAndSettle();

      expect(api.limites, [null, '26', '6']);
      expect(find.byKey(const Key('mis_registros_cargando_mas')), findsNothing);
    });

    testWidgets('en una pantalla muy alta carga sin desplazarse', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(800, 10000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final api = _Api({'jwt-9': _usos(45)});

      await _pantalla(tester, api);

      expect(api.limites, [null, '26', '6']);
      expect(find.text('PC-1'), findsOneWidget);
    });

    testWidgets('sin conexión muestra el error y se puede reintentar', (
      tester,
    ) async {
      final api = _Api({'jwt-9': _usos(1)})..falla = (_) => true;
      await _pantalla(tester, api);
      expect(find.byKey(const Key('mis_registros_error')), findsOneWidget);

      api.falla = null;
      await tester.tap(find.byKey(const Key('mis_registros_reintentar')));
      await tester.pumpAndSettle();

      expect(find.text('PC-1'), findsOneWidget);
    });

    testWidgets('si falla otra página conserva la lista y reintenta', (
      tester,
    ) async {
      final api = _Api({'jwt-9': _usos(25)})
        ..falla = (r) => r.url.queryParameters['antesDeId'] == '6';
      await _pantalla(tester, api);

      final reintentar = find.byKey(const Key('mis_registros_reintentar_mas'));
      await tester.scrollUntilVisible(reintentar, 400, scrollable: _lista);
      await tester.pumpAndSettle();
      expect(api.limites, [null, '6']);
      expect(find.text('PC-6'), findsOneWidget);

      api.falla = null;
      await tester.ensureVisible(reintentar);
      await tester.pumpAndSettle();
      await tester.tap(reintentar);
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text('PC-1'),
        400,
        scrollable: _lista,
      );

      expect(api.limites, [null, '6', '6']);
    });

    testWidgets('si falla al actualizar conserva la lista y avisa', (
      tester,
    ) async {
      final api = _Api({'jwt-9': _usos(2)});
      await _pantalla(tester, api);

      api.falla = (_) => true;
      await tester.fling(find.text('PC-2'), const Offset(0, 400), 1000);
      await tester.pumpAndSettle();

      expect(
        find.byKey(const Key('mis_registros_error_banner')),
        findsOneWidget,
      );
      expect(find.text('PC-2'), findsOneWidget);
    });
  });

  testWidgets('el alumno abre su historial desde el inicio', (tester) async {
    final api = _Api({'jwt-9': _usos(1)});
    final auth = FakeAuthRepository(
      alLogin: (_, _) async => sesionDePrueba(rol: Rol.alumno),
    );
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          Provider<UsosRepository>.value(value: api.repo()),
          ChangeNotifierProvider(
            create: (_) => AuthProvider(
              loginUseCase: LoginUseCase(auth),
              restoreSessionUseCase: RestoreSessionUseCase(auth),
              cerrarSesionUseCase: CerrarSesionUseCase(auth),
            ),
          ),
        ],
        child: MaterialApp(
          home: const LoginScreen(),
          routes: {'/home': (_) => const HomeScreen()},
        ),
      ),
    );
    await tester.enterText(find.byType(TextFormField).at(0), 'alumno1');
    await tester.enterText(find.byType(TextFormField).at(1), 'Password123!');
    await tester.tap(find.byKey(const Key('login_button')));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('alumno_mis_registros')));
    await tester.pumpAndSettle();

    expect(find.byType(MisRegistrosScreen), findsOneWidget);
    expect(find.text('PC-1'), findsOneWidget);
  });
}

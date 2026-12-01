// HU-AL-07: consulta de los reportes del alumno, detalle y actualización.
import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:scei_qr/core/errors/app_exception.dart';
import 'package:scei_qr/dominio/incidencia.dart';
import 'package:scei_qr/dominio/rol.dart';
import 'package:scei_qr/features/auth/domain/usecases/cerrar_sesion_usecase.dart';
import 'package:scei_qr/features/auth/domain/usecases/login_usecase.dart';
import 'package:scei_qr/features/auth/domain/usecases/restore_session_usecase.dart';
import 'package:scei_qr/features/auth/presentation/providers/auth_provider.dart';
import 'package:scei_qr/features/auth/presentation/screens/homes/alumno_home.dart';
import 'package:scei_qr/features/incidencias/data/datasources/http_incidencias_data_source.dart';
import 'package:scei_qr/features/incidencias/data/repositories/incidencias_repository_impl.dart';
import 'package:scei_qr/features/incidencias/domain/repositories/incidencias_repository.dart';
import 'package:scei_qr/features/incidencias/presentation/providers/consulta_provider.dart';
import 'package:scei_qr/features/incidencias/presentation/screens/detalle_reporte_screen.dart';
import 'package:scei_qr/features/incidencias/presentation/screens/mis_reportes_screen.dart';
import 'package:scei_qr/features/usos/domain/pagina_usos.dart';
import 'package:scei_qr/features/usos/domain/repositories/usos_repository.dart';
import 'package:scei_qr/dominio/uso.dart';

import 'fakes_auth.dart';
import 'fakes_incidencias.dart';
import 'fakes_usos.dart';

// Horas locales fijas, en UTC como las envía la API: el texto esperado no
// depende de la zona horaria de quien ejecuta la prueba.
final _creado = DateTime(2026, 12, 1, 9, 5).toUtc();
final _tomado = DateTime(2026, 12, 2, 14, 30).toUtc();
final _resuelto = DateTime(2026, 12, 3, 7, 8).toUtc();

Incidencia _reporte(
  int id, {
  EstadoIncidencia estado = EstadoIncidencia.pendiente,
  DateTime? fecha,
  String? equipo = 'LAB-PC-001',
  String? solucion,
  bool tieneFoto = false,
  List<CambioEstado> historial = const [],
}) => Incidencia(
  id: id,
  folio: 'INC-2026-${'$id'.padLeft(4, '0')}',
  equipoId: 12,
  alumnoId: 9,
  tipo: TipoProblema.perifericos,
  descripcion: 'El ratón no responde',
  estado: estado,
  fechaReporte: fecha ?? _creado,
  equipoIdentificador: equipo,
  equipoUbicacion: 'Fila A',
  solucion: solucion,
  tieneFoto: tieneFoto,
  historial: historial,
);

final _historial = [
  CambioEstado(
    nuevo: EstadoIncidencia.pendiente,
    fecha: _creado,
    autor: 'Lucía Fernández',
  ),
  CambioEstado(
    anterior: EstadoIncidencia.pendiente,
    nuevo: EstadoIncidencia.enAtencion,
    fecha: _tomado,
    autor: 'Carlos Mena',
  ),
  CambioEstado(
    anterior: EstadoIncidencia.enAtencion,
    nuevo: EstadoIncidencia.resuelta,
    fecha: _resuelto,
  ),
];

Map<String, dynamic> _json({
  int id = 42,
  String estado = 'RESUELTA',
  Object? solucion = ' Cable cambiado ',
  Object? historial,
}) => {
  'id': id,
  'folio': 'INC-2026-0042',
  'tipo': 'RED',
  'equipoId': 12,
  'reportadaPorId': 9,
  'descripcion': 'Sin señal',
  'fotoUrl': null,
  'estado': estado,
  'solucion': solucion,
  'creadaEn': '2026-12-01T10:30:00.000Z',
  'equipo': {'codigo': 'LAB-PC-001', 'ubicacion': 'Fila A'},
  'historial': ?historial,
};

final _cambios = [
  {
    'estadoAnterior': null,
    'estadoNuevo': 'PENDIENTE',
    'fecha': '2026-12-01T10:30:00.000Z',
    'usuario': {'id': 9, 'username': 'a', 'fullName': ' Lucía Fernández '},
  },
  {
    'estadoAnterior': 'PENDIENTE',
    'estadoNuevo': 'EN_ATENCION',
    'fecha': '2026-12-02T10:30:00.000Z',
    'usuario': null,
  },
];

class _UsosVacio implements UsosRepository {
  @override
  Future<Uso?> obtenerUsoActivo() async => null;

  @override
  Future<Uso> finalizarUso(int usoId) async => throw UnimplementedError();

  @override
  Future<Uso> iniciarUso(
    String qrToken, {
    required String accessToken,
    String? idempotencyKey,
  }) async => throw UnimplementedError();

  @override
  Future<PaginaUsos> obtenerMisRegistros({
    required int cantidad,
    int? antesDeId,
  }) async => throw UnimplementedError();
}

void main() {
  group('HttpIncidenciasDataSource — HU-AL-07', () {
    late http.Request peticion;

    IncidenciasRepositoryImpl repo(Object? cuerpo, {int status = 200}) =>
        IncidenciasRepositoryImpl(
          HttpIncidenciasDataSource(
            baseUrl: 'http://localhost:3000/api/v1',
            tokenProvider: () async => 'jwt-alumno',
            client: MockClient((r) async {
              peticion = r;
              return http.Response.bytes(
                utf8.encode(cuerpo is String ? cuerpo : jsonEncode(cuerpo)),
                status,
                headers: {'content-type': 'application/json'},
              );
            }),
          ),
        );

    test('lista mis reportes con la sesión, sin elegir alumno y en el orden '
        'del servidor', () async {
      final reportes = await repo([_json(id: 1), _json(id: 3), _json(id: 2)])
          .listarMisReportes();

      expect(
        peticion.url.toString(),
        'http://localhost:3000/api/v1/incidencias/mis-reportes',
      );
      expect(peticion.method, 'GET');
      expect(peticion.headers['Authorization'], 'Bearer jwt-alumno');
      expect([for (final r in reportes) r.id], [1, 3, 2]);
      expect(reportes.first.descripcion, 'Sin señal');
      expect(reportes.first.historial, isEmpty);
    });

    test('una lista vacía no es un error', () async {
      expect(await repo(<Object>[]).listarMisReportes(), isEmpty);
    });

    test('lee el detalle con solución e historial en orden', () async {
      final detalle = await repo(_json(historial: _cambios)).obtenerDetalle(42);

      expect(
        peticion.url.toString(),
        'http://localhost:3000/api/v1/incidencias/42',
      );
      expect(detalle.solucion, 'Cable cambiado');
      final [creacion, tomada] = detalle.historial;
      expect(creacion.anterior, isNull);
      expect(creacion.nuevo, EstadoIncidencia.pendiente);
      expect(creacion.autor, 'Lucía Fernández');
      expect(creacion.fecha, DateTime.utc(2026, 12, 1, 10, 30));
      expect(tomada.anterior, EstadoIncidencia.pendiente);
      expect(tomada.nuevo, EstadoIncidencia.enAtencion);
      expect(tomada.autor, isNull);
    });

    for (final solucion in [null, '', '   ']) {
      test('solución "$solucion" es sin solución', () async {
        final detalle = await repo(_json(solucion: solucion))
            .obtenerDetalle(42);
        expect(detalle.solucion, isNull);
      });
    }

    for (final (nombre, cuerpo) in [
      ('estado desconocido', _json(estado: 'CANCELADA')),
      ('sin folio', _json()..remove('folio')),
      (
        'cambio con estado desconocido',
        _json(
          historial: [
            {..._cambios.first, 'estadoNuevo': 'X'},
          ],
        ),
      ),
      (
        'cambio sin fecha',
        _json(
          historial: [
            {..._cambios.first}..remove('fecha'),
          ],
        ),
      ),
      ('cambio que no es objeto', _json(historial: ['x'])),
      ('no es JSON', '<html>'),
    ]) {
      test('$nombre produce ServerException', () async {
        await expectLater(
          repo(cuerpo).obtenerDetalle(42),
          throwsA(isA<ServerException>()),
        );
      });
    }

    test('un elemento inválido de la lista produce ServerException', () async {
      for (final cuerpo in [
        [_json(), 'x'],
        {'items': <Object>[]},
      ]) {
        await expectLater(
          repo(cuerpo).listarMisReportes(),
          throwsA(isA<ServerException>()),
        );
      }
    });

    for (final (status, tipo) in [
      (401, isA<AuthException>()),
      (403, isA<ForbiddenException>()),
      (404, isA<NotFoundException>()),
      (500, isA<ServerException>()),
    ]) {
      test('$status produce su error en lista y detalle', () async {
        await expectLater(
          repo('', status: status).listarMisReportes(),
          throwsA(tipo),
        );
        await expectLater(
          repo('', status: status).obtenerDetalle(42),
          throwsA(
            tipo.having((e) => e.message, 'mensaje', isNot(contains('equipo'))),
          ),
        );
      });
    }
  });

  group('ConsultaProvider', () {
    test(
      'si falla una actualización conserva los datos y se recupera',
      () async {
        Object? error;
        var valor = 1;
        final provider = ConsultaProvider<int>(() async {
          if (error != null) throw error;
          return valor;
        });
        expect(provider.status, ConsultaStatus.cargando);
        await provider.cargar();
        expect((provider.status, provider.datos), (ConsultaStatus.listo, 1));

        error = const NetworkException();
        await provider.cargar();
        expect((provider.status, provider.datos), (ConsultaStatus.listo, 1));
        expect(provider.mensaje, const NetworkException().message);

        error = null;
        valor = 2;
        await provider.cargar();
        expect((provider.datos, provider.mensaje), (2, null));
      },
    );

    for (final error in [
      const AuthException('Sesión expirada'),
      const ForbiddenException(),
    ]) {
      test('${error.runtimeType} retira los datos de la pantalla', () async {
        var falla = false;
        final provider = ConsultaProvider<int>(() async {
          if (falla) throw error;
          return 1;
        });
        await provider.cargar();
        falla = true;
        await provider.cargar();

        expect(provider.datos, isNull);
        expect(provider.status, ConsultaStatus.error);
      });
    }

    test('un error inesperado no muestra detalles internos', () async {
      final provider = ConsultaProvider<int>(
        () async => throw StateError('interno'),
      );
      await provider.cargar();
      expect(provider.status, ConsultaStatus.error);
      expect(provider.mensaje, isNot(contains('interno')));
    });

    test('solo cuenta la consulta más reciente', () async {
      final esperas = [Completer<int>(), Completer<int>()];
      var i = 0;
      final provider = ConsultaProvider<int>(() => esperas[i++].future);
      final vieja = provider.cargar();
      final nueva = provider.cargar();
      esperas[1].complete(2);
      await nueva;
      esperas[0].complete(1);
      await vieja;
      expect(provider.datos, 2);
    });

    test('cerrar la pantalla durante la consulta no falla', () async {
      final espera = Completer<int>();
      final provider = ConsultaProvider<int>(() => espera.future);
      final carga = provider.cargar();
      provider.dispose();
      espera.complete(1);
      await expectLater(carga, completes);
    });
  });

  Future<AuthProvider> montar(
    WidgetTester tester,
    FakeIncidenciasRepository repo,
    Route<void> ruta, {
    Rol rol = Rol.alumno,
  }) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final auth = await authConSesion(rol: rol);
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          Provider<IncidenciasRepository>.value(value: repo),
          Provider<UsosRepository>.value(value: _UsosVacio()),
          ChangeNotifierProvider.value(value: auth),
        ],
        child: MaterialApp(onGenerateRoute: (_) => ruta),
      ),
    );
    await tester.pumpAndSettle();
    return auth;
  }

  Future<void> deslizar(WidgetTester tester, Finder finder) async {
    await tester.fling(finder, const Offset(0, 1000), 1500);
    await tester.pumpAndSettle();
  }

  group('MisReportesScreen', () {
    testWidgets('muestra folio, equipo, fecha y estado en el orden recibido', (
      tester,
    ) async {
      final repo = FakeIncidenciasRepository()
        ..reportes = [
          // Ids que no siguen el orden de las fechas.
          _reporte(1, estado: EstadoIncidencia.resuelta, fecha: _resuelto),
          _reporte(3, estado: EstadoIncidencia.enAtencion, fecha: _tomado),
          _reporte(2, equipo: null),
        ];
      await montar(tester, repo, MisReportesScreen.ruta());

      for (final (id, equipo, fecha, estado) in [
        (1, 'LAB-PC-001', '03/12/2026 07:08', 'Resuelta'),
        (3, 'LAB-PC-001', '02/12/2026 14:30', 'En atención'),
        (2, 'Equipo #12', '01/12/2026 09:05', 'Pendiente'),
      ]) {
        final card = find.byKey(ValueKey('mis_reportes_card_$id'));
        for (final texto in [
          'INC-2026-000$id',
          'Equipo: $equipo',
          'Fecha: $fecha',
          estado,
        ]) {
          expect(
            find.descendant(of: card, matching: find.text(texto)),
            findsOneWidget,
            reason: '$id: $texto',
          );
        }
      }
      double y(int id) =>
          tester.getTopLeft(find.byKey(ValueKey('mis_reportes_card_$id'))).dy;
      expect(y(1), lessThan(y(3)));
      expect(y(3), lessThan(y(2)));
    });

    testWidgets('sin reportes avisa, y al deslizar aparece uno nuevo', (
      tester,
    ) async {
      final repo = FakeIncidenciasRepository();
      await montar(tester, repo, MisReportesScreen.ruta());
      expect(find.byKey(const Key('mis_reportes_vacio')), findsOneWidget);

      repo.reportes = [_reporte(5)];
      await deslizar(tester, find.text('Aún no tienes reportes'));

      expect(find.text('INC-2026-0005'), findsOneWidget);
      expect(repo.consultasLista, 2);
    });

    testWidgets('al deslizar refleja el nuevo estado', (tester) async {
      final repo = FakeIncidenciasRepository()..reportes = [_reporte(5)];
      await montar(tester, repo, MisReportesScreen.ruta());
      expect(find.text('Pendiente'), findsOneWidget);

      repo.reportes = [_reporte(5, estado: EstadoIncidencia.enAtencion)];
      await deslizar(tester, find.text('INC-2026-0005'));

      expect(find.text('En atención'), findsOneWidget);
      expect(find.text('Pendiente'), findsNothing);
    });

    testWidgets('sin conexión muestra error y permite reintentar', (
      tester,
    ) async {
      final repo = FakeIncidenciasRepository()
        ..errorConsulta = const NetworkException();
      await montar(tester, repo, MisReportesScreen.ruta());
      expect(find.byKey(const Key('mis_reportes_error')), findsOneWidget);
      expect(find.text(const NetworkException().message), findsOneWidget);

      repo
        ..errorConsulta = null
        ..reportes = [_reporte(5)];
      await tester.tap(find.byKey(const Key('mis_reportes_reintentar')));
      await tester.pumpAndSettle();
      expect(find.text('INC-2026-0005'), findsOneWidget);
    });

    testWidgets('si falla al deslizar conserva la lista y avisa', (
      tester,
    ) async {
      final repo = FakeIncidenciasRepository()..reportes = [_reporte(5)];
      await montar(tester, repo, MisReportesScreen.ruta());
      repo.errorConsulta = const NetworkException();
      await deslizar(tester, find.text('INC-2026-0005'));

      expect(find.text('INC-2026-0005'), findsOneWidget);
      expect(
        find.byKey(const Key('mis_reportes_error_banner')),
        findsOneWidget,
      );
    });

    testWidgets('abre el detalle elegido y al volver actualiza la lista', (
      tester,
    ) async {
      final repo = FakeIncidenciasRepository()
        ..reportes = [_reporte(5), _reporte(6)]
        ..detalle = _reporte(6, estado: EstadoIncidencia.resuelta);
      await montar(tester, repo, MisReportesScreen.ruta());

      await tester.tap(find.text('INC-2026-0006'));
      await tester.pumpAndSettle();
      expect(find.byType(DetalleReporteScreen), findsOneWidget);
      expect(repo.detallesPedidos, [6]);

      repo.reportes = [_reporte(6, estado: EstadoIncidencia.resuelta)];
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(repo.consultasLista, 2);
      expect(find.text('Resuelta'), findsOneWidget);
    });

    for (final rol in [Rol.soporteTecnico, Rol.administrador]) {
      testWidgets('$rol no accede a la lista ni al detalle', (tester) async {
        for (final ruta in [
          MisReportesScreen.ruta,
          () => DetalleReporteScreen.ruta(_reporte(5)),
        ]) {
          final repo = FakeIncidenciasRepository();
          await montar(tester, repo, ruta(), rol: rol);
          expect(find.text('Acceso restringido'), findsOneWidget);
          expect(repo.consultasLista, 0);
          expect(repo.detallesPedidos, isEmpty);
          await tester.pumpWidget(const SizedBox());
        }
      });
    }

    testWidgets('con otra cuenta se descartan los reportes anteriores', (
      tester,
    ) async {
      final repo = FakeIncidenciasRepository()..reportes = [_reporte(5)];
      final auth = await montar(tester, repo, MisReportesScreen.ruta());
      expect(find.text('INC-2026-0005'), findsOneWidget);

      await auth.cerrarSesion();
      await tester.pumpAndSettle();
      expect(find.text('INC-2026-0005'), findsNothing);

      repo.reportes = [];
      await auth.login('alumno2', 'Password123!');
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('mis_reportes_vacio')), findsOneWidget);
      expect(repo.consultasLista, 2);
    });

    for (final (nombre, ruta, texto) in [
      ('la lista', MisReportesScreen.ruta, 'INC-2026-0005'),
      (
        'el detalle',
        () => DetalleReporteScreen.ruta(_reporte(5)),
        'El ratón no responde',
      ),
    ]) {
      testWidgets('cambiar de cuenta sin cerrar sesión reinicia $nombre', (
        tester,
      ) async {
        final repo = FakeIncidenciasRepository()
          ..reportes = [_reporte(5)]
          ..detalle = _reporte(5);
        final sesiones = FakeAuthRepository(
          alLogin: (usuario, _) async =>
              sesionAlumno(usuario == 'alumno1' ? 1 : 2),
        );
        final auth = AuthProvider(
          loginUseCase: LoginUseCase(sesiones),
          restoreSessionUseCase: RestoreSessionUseCase(sesiones),
          cerrarSesionUseCase: CerrarSesionUseCase(sesiones),
        );
        await auth.login('alumno1', 'Password123!');
        await tester.pumpWidget(
          MultiProvider(
            providers: [
              Provider<IncidenciasRepository>.value(value: repo),
              ChangeNotifierProvider.value(value: auth),
            ],
            child: MaterialApp(onGenerateRoute: (_) => ruta()),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text(texto), findsOneWidget);

        repo.errorConsulta = const NetworkException();
        await auth.login('alumno2', 'Password123!');
        await tester.pumpAndSettle();
        expect(find.text(const NetworkException().message), findsOneWidget);
        expect(find.byType(Card), findsNothing);
        expect(find.text('El ratón no responde'), findsNothing);
      });
    }
  });

  group('DetalleReporteScreen', () {
    testWidgets('muestra descripción, solución e historial en orden', (
      tester,
    ) async {
      final repo = FakeIncidenciasRepository()
        ..detalle = _reporte(
          5,
          estado: EstadoIncidencia.resuelta,
          solucion: 'Ratón reemplazado',
          historial: _historial,
        );
      await montar(tester, repo, DetalleReporteScreen.ruta(_reporte(5)));

      for (final texto in [
        'INC-2026-0005',
        'Equipo: LAB-PC-001',
        'Ubicación: Fila A',
        'Tipo: Periféricos',
        'Fecha: 01/12/2026 09:05',
        'El ratón no responde',
        'Ratón reemplazado',
        'Reporte creado: Pendiente',
        '01/12/2026 09:05 · Lucía Fernández',
        'Pendiente → En atención',
        '02/12/2026 14:30 · Carlos Mena',
        'En atención → Resuelta',
        '03/12/2026 07:08',
      ]) {
        expect(find.text(texto), findsOneWidget, reason: texto);
      }
      double y(String texto) => tester.getTopLeft(find.text(texto)).dy;
      expect(
        y('Reporte creado: Pendiente'),
        lessThan(y('Pendiente → En atención')),
      );
      expect(
        y('Pendiente → En atención'),
        lessThan(y('En atención → Resuelta')),
      );
      // El estado es el del detalle, no el que tenía la lista.
      expect(
        find.descendant(
          of: find.byKey(const Key('detalle_reporte_estado')),
          matching: find.text('Resuelta'),
        ),
        findsOneWidget,
      );
      expect(find.text('Foto'), findsNothing);
      expect(repo.fotosPedidas, isEmpty);
    });

    testWidgets('sin solución ni historial omite o avisa', (tester) async {
      final repo = FakeIncidenciasRepository()..detalle = _reporte(5);
      await montar(tester, repo, DetalleReporteScreen.ruta(_reporte(5)));
      expect(find.text('Solución'), findsNothing);
      expect(
        find.byKey(const Key('detalle_reporte_sin_historial')),
        findsOneWidget,
      );
    });

    testWidgets('con foto la muestra', (tester) async {
      final repo = FakeIncidenciasRepository()
        ..detalle = _reporte(5, tieneFoto: true);
      await montar(tester, repo, DetalleReporteScreen.ruta(_reporte(5)));
      expect(find.byKey(const Key('foto_incidencia')), findsOneWidget);
      expect(repo.fotosPedidas, [5]);
    });

    testWidgets('al deslizar muestra la solución nueva', (tester) async {
      final repo = FakeIncidenciasRepository()..detalle = _reporte(5);
      await montar(tester, repo, DetalleReporteScreen.ruta(_reporte(5)));
      repo.detalle = _reporte(
        5,
        estado: EstadoIncidencia.resuelta,
        solucion: 'Listo',
        historial: _historial,
      );
      await deslizar(tester, find.text('El ratón no responde'));

      expect(find.byKey(const Key('detalle_reporte_solucion')), findsOneWidget);
      expect(find.text('En atención → Resuelta'), findsOneWidget);
    });

    testWidgets('error inicial con reintento, y error al deslizar conserva', (
      tester,
    ) async {
      final repo = FakeIncidenciasRepository()
        ..errorConsulta = const NetworkException();
      await montar(tester, repo, DetalleReporteScreen.ruta(_reporte(5)));
      expect(find.byKey(const Key('detalle_reporte_error')), findsOneWidget);

      repo
        ..errorConsulta = null
        ..detalle = _reporte(5);
      await tester.tap(find.byKey(const Key('detalle_reporte_reintentar')));
      await tester.pumpAndSettle();
      expect(find.text('El ratón no responde'), findsOneWidget);

      repo.errorConsulta = const NetworkException();
      await deslizar(tester, find.text('El ratón no responde'));
      expect(find.text('El ratón no responde'), findsOneWidget);
      expect(
        find.byKey(const Key('detalle_reporte_error_banner')),
        findsOneWidget,
      );
    });
  });

  testWidgets('desde el inicio abre Mis reportes y consulta cada vez', (
    tester,
  ) async {
    final repo = FakeIncidenciasRepository();
    await montar(
      tester,
      repo,
      MaterialPageRoute<void>(builder: (_) => const AlumnoHome()),
    );

    await tester.tap(find.byKey(const Key('alumno_mis_reportes')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('mis_reportes_vacio')), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();

    // Un reporte enviado entre tanto aparece al volver a entrar.
    repo.reportes = [_reporte(8)];
    await tester.tap(find.byKey(const Key('alumno_mis_reportes')));
    await tester.pumpAndSettle();
    expect(find.text('INC-2026-0008'), findsOneWidget);
  });

  for (final rol in [Rol.soporteTecnico, Rol.administrador]) {
    testWidgets('$rol no ve la opción', (tester) async {
      await montar(
        tester,
        FakeIncidenciasRepository(),
        MaterialPageRoute<void>(builder: (_) => const AlumnoHome()),
        rol: rol,
      );
      expect(find.byKey(const Key('alumno_mis_reportes')), findsNothing);
    });
  }
}

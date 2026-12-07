// HU-ST-01, HU-ST-02 y HU-ST-03: inicio, listado y detalle de soporte técnico.
import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:scei_qr/core/errors/app_exception.dart';
import 'package:scei_qr/dominio/filtro_incidencias.dart';
import 'package:scei_qr/dominio/incidencia.dart';
import 'package:scei_qr/dominio/rol.dart';
import 'package:scei_qr/dominio/sesion.dart';
import 'package:scei_qr/features/auth/domain/usecases/cerrar_sesion_usecase.dart';
import 'package:scei_qr/features/auth/domain/usecases/login_usecase.dart';
import 'package:scei_qr/features/auth/domain/usecases/restore_session_usecase.dart';
import 'package:scei_qr/features/auth/presentation/providers/auth_provider.dart';
import 'package:scei_qr/features/auth/presentation/screens/home_screen.dart';
import 'package:scei_qr/features/incidencias/data/datasources/http_incidencias_data_source.dart';
import 'package:scei_qr/features/incidencias/data/repositories/incidencias_repository_impl.dart';
import 'package:scei_qr/features/incidencias/domain/repositories/incidencias_repository.dart';
import 'package:scei_qr/features/incidencias/domain/usecases/listar_incidencias_usecase.dart';
import 'package:scei_qr/features/incidencias/domain/usecases/listar_laboratorios_usecase.dart';
import 'package:scei_qr/features/incidencias/presentation/providers/consulta_provider.dart';
import 'package:scei_qr/features/incidencias/presentation/providers/incidencias_soporte_provider.dart';
import 'package:scei_qr/features/incidencias/presentation/screens/detalle_incidencia_screen.dart';
import 'package:scei_qr/features/incidencias/presentation/widgets/filtros_incidencias.dart';
import 'package:scei_qr/features/incidencias/presentation/widgets/listado_soporte.dart';
import 'package:scei_qr/features/usos/domain/repositories/usos_repository.dart';

import 'fakes_auth.dart';
import 'fakes_incidencias.dart';

// Horas locales fijas, en UTC como las envía la API.
final _creada = DateTime(2026, 12, 1, 9, 5).toUtc();
final _tomada = DateTime(2026, 12, 2, 14, 30).toUtc();

Incidencia _incidencia(
  int id, {
  EstadoIncidencia estado = EstadoIncidencia.pendiente,
  DateTime? fecha,
  String? laboratorio = 'Laboratorio Cómputo 1',
  String? alumno = 'Lucía Fernández',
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
  fechaReporte: fecha ?? _creada,
  equipoIdentificador: 'LAB-PC-001',
  equipoUbicacion: 'Fila A, Mesa 3',
  laboratorio: laboratorio,
  alumnoNombre: alumno,
  solucion: solucion,
  tieneFoto: tieneFoto,
  historial: historial,
);

Sesion _sesion(int id, Rol rol) => Sesion(
  token: 'jwt-$id',
  rol: rol,
  expiraEn: DateTime.now().add(const Duration(hours: 8)),
  usuarioId: id,
  username: 'usuario$id',
  nombreCompleto: 'Persona $id',
);

/// Sin uso activo: solo hace falta para el inicio del alumno.
class _Usos implements UsosRepository {
  @override
  dynamic noSuchMethod(Invocation invocation) =>
      invocation.memberName == #obtenerUsoActivo
      ? Future<Never?>.value()
      : throw UnimplementedError();
}

/// Los filtros secundarios están plegados: se despliegan si hace falta.
Future<void> abrirFiltros(WidgetTester tester) async {
  final toggle = find.byKey(const Key('incidencias_filtros_toggle'));
  if (find
      .byKey(const Key('incidencias_filtro_fechas'))
      .hitTestable()
      .evaluate()
      .isNotEmpty) {
    return;
  }
  await tester.tap(toggle.hitTestable());
  await tester.pumpAndSettle();
}

void main() {
  group('FiltroIncidencias', () {
    test('los límites son el día local, con el último incluido', () {
      final filtro = const FiltroIncidencias().conFechas(
        DateTime(2026, 12, 30, 18, 45),
        DateTime(2026, 12, 31, 7),
      );
      expect(filtro.inicio, DateTime(2026, 12, 30));
      expect(filtro.fin, DateTime(2027));
    });

    test('cambiar un filtro conserva los demás y permite quitarlo', () {
      final completo = const FiltroIncidencias()
          .conEstado(EstadoIncidencia.resuelta)
          .conLaboratorio('Lab')
          .conFechas(DateTime(2026), DateTime(2026, 2));
      expect(const FiltroIncidencias().vacio, isTrue);
      expect(completo.vacio, isFalse);

      final sinEstado = completo.conEstado(null);
      expect(
        (sinEstado.estado, sinEstado.laboratorio, sinEstado.desde),
        (null, 'Lab', DateTime(2026)),
      );
      final sinNada = sinEstado.conLaboratorio(null).conFechas(null, null);
      expect(sinNada.vacio, isTrue);
    });
  });

  group('HttpIncidenciasDataSource — HU-ST-02', () {
    late http.Request peticion;

    IncidenciasRepositoryImpl repo(Object? cuerpo, {int status = 200}) =>
        IncidenciasRepositoryImpl(
          HttpIncidenciasDataSource(
            baseUrl: 'http://localhost:3000/api/v1',
            tokenProvider: () async => 'jwt-soporte',
            client: MockClient((r) async {
              peticion = r;
              return http.Response.bytes(
                utf8.encode(jsonEncode(cuerpo)),
                status,
                headers: {'content-type': 'application/json'},
              );
            }),
          ),
        );

    Map<String, dynamic> json(int id, {Object? equipo, Object? alumno}) => {
      'id': id,
      'folio': 'INC-2026-000$id',
      'tipo': 'RED',
      'equipoId': 12,
      'reportadaPorId': 9,
      'descripcion': 'Sin señal',
      'estado': 'PENDIENTE',
      'creadaEn': '2026-12-01T10:30:00.000Z',
      'equipo':
          equipo ??
          {
            'codigo': 'LAB-PC-001',
            'ubicacion': 'Fila A',
            'laboratorio': ' Cómputo 1 ',
          },
      'reportadaPor': alumno ?? {'id': 9, 'fullName': ' Lucía Ñ '},
    };

    test('sin filtros no envía parámetros y conserva el orden', () async {
      final lista = await repo([json(1), json(3), json(2)])
          .listarIncidencias(const FiltroIncidencias());

      expect(
        peticion.url.toString(),
        'http://localhost:3000/api/v1/incidencias',
      );
      expect(peticion.headers['Authorization'], 'Bearer jwt-soporte');
      expect([for (final i in lista) i.id], [1, 3, 2]);
      expect(lista.first.laboratorio, 'Cómputo 1');
      expect(lista.first.alumnoNombre, 'Lucía Ñ');
    });

    test('envía exactamente los filtros elegidos, en UTC', () async {
      await repo(<Object>[]).listarIncidencias(
        FiltroIncidencias(
          estado: EstadoIncidencia.enAtencion,
          laboratorio: 'Cómputo & Ñ',
          desde: DateTime(2026, 12),
          hasta: DateTime(2026, 12, 3),
        ),
      );

      final enviados = peticion.url.queryParameters;
      expect(enviados.keys.toSet(), {
        'estado',
        'laboratorio',
        'desde',
        'hasta',
      });
      expect(enviados['estado'], 'EN_ATENCION');
      expect(enviados['laboratorio'], 'Cómputo & Ñ');
      expect(enviados['desde'], endsWith('Z'));
      expect(DateTime.parse(enviados['desde']!), DateTime(2026, 12).toUtc());
      expect(DateTime.parse(enviados['hasta']!), DateTime(2026, 12, 4).toUtc());
    });

    test('sin laboratorio ni alumno quedan nulos', () async {
      final [incidencia] = await repo([
        json(
          1,
          equipo: {'codigo': 'X', 'ubicacion': 'Y', 'laboratorio': null},
          alumno: {'id': 9},
        ),
      ]).listarIncidencias(const FiltroIncidencias());
      expect(incidencia.laboratorio, isNull);
      expect(incidencia.alumnoNombre, isNull);
    });

    test('lee los laboratorios', () async {
      expect(await repo(['A', 'Cómputo Ñ']).listarLaboratorios(), [
        'A',
        'Cómputo Ñ',
      ]);
      expect(
        peticion.url.toString(),
        'http://localhost:3000/api/v1/incidencias/laboratorios',
      );
    });

    test('respuestas inválidas producen ServerException', () async {
      for (final cuerpo in [
        {'x': 1},
        [1],
        ['x', null],
      ]) {
        await expectLater(
          repo(cuerpo).listarLaboratorios(),
          throwsA(isA<ServerException>()),
        );
        await expectLater(
          repo(cuerpo).listarIncidencias(const FiltroIncidencias()),
          throwsA(isA<ServerException>()),
        );
      }
    });

    for (final (status, tipo) in [
      (400, isA<ValidationException>()),
      (401, isA<AuthException>()),
      (403, isA<ForbiddenException>()),
      (500, isA<ServerException>()),
    ]) {
      test('$status produce su error', () async {
        final r = repo('', status: status);
        await expectLater(
          r.listarIncidencias(const FiltroIncidencias()),
          throwsA(tipo),
        );
        await expectLater(r.listarLaboratorios(), throwsA(tipo));
      });
    }
  });

  group('IncidenciasSoporteProvider', () {
    IncidenciasSoporteProvider provider(IncidenciasRepository repo) =>
        IncidenciasSoporteProvider(
          listarIncidencias: ListarIncidenciasUseCase(repo),
          listarLaboratorios: ListarLaboratoriosUseCase(repo),
        );

    test('actualizar conserva los filtros; limpiar los quita', () async {
      final repo = FakeIncidenciasRepository();
      final p = provider(repo);
      await p.cargar();
      await p.filtrar(p.filtro.conEstado(EstadoIncidencia.resuelta));
      await p.filtrar(p.filtro.conLaboratorio('A'));
      await p.cargar();
      await p.limpiarFiltros();

      expect(
        [for (final f in repo.filtros) (f.estado, f.laboratorio)],
        [
          (null, null),
          (EstadoIncidencia.resuelta, null),
          (EstadoIncidencia.resuelta, 'A'),
          (EstadoIncidencia.resuelta, 'A'),
          (null, null),
        ],
      );
    });

    test('al cambiar rápido de filtro gana el último', () async {
      final repo = _Lento();
      final p = provider(repo);
      final a = p.filtrar(p.filtro.conEstado(EstadoIncidencia.pendiente));
      final b = p.filtrar(p.filtro.conEstado(EstadoIncidencia.resuelta));
      repo.esperas[1].complete([_incidencia(2)]);
      await b;
      repo.esperas[0].complete([_incidencia(1)]);
      await a;

      expect([for (final i in p.datos!) i.id], [2]);
      expect(p.filtro.estado, EstadoIncidencia.resuelta);
    });

    test('al filtrar no se muestra el resultado del filtro anterior', () async {
      final repo = FakeIncidenciasRepository()..incidencias = [_incidencia(1)];
      final p = provider(repo);
      await p.cargar();
      repo.errorConsulta = const NetworkException();
      await p.filtrar(p.filtro.conEstado(EstadoIncidencia.resuelta));

      expect(p.datos, isNull);
      expect(p.status, ConsultaStatus.error);
    });

    test(
      'sin laboratorios el listado funciona, y se piden al actualizar',
      () async {
        final repo = FakeIncidenciasRepository()
          ..incidencias = [_incidencia(1)]
          ..errorLaboratorios = const NetworkException();
        final p = provider(repo);
        await p.cargar();
        expect(p.status, ConsultaStatus.listo);
        expect(p.mensaje, isNull);
        expect(p.laboratorios, isEmpty);

        repo
          ..errorLaboratorios = null
          ..laboratorios = ['A'];
        await p.cargar();
        expect(p.laboratorios, ['A']);
      },
    );

    test('conserva el laboratorio elegido aunque ya no venga', () async {
      final repo = FakeIncidenciasRepository()..laboratorios = ['A', 'B'];
      final p = provider(repo);
      await p.cargar();
      await p.filtrar(p.filtro.conLaboratorio('B'));
      repo.laboratorios = ['A'];
      await p.cargar();
      expect(p.laboratorios, ['A', 'B']);
    });
  });

  Future<AuthProvider> montar(
    WidgetTester tester,
    FakeIncidenciasRepository repo,
    Widget home, {
    Rol rol = Rol.soporteTecnico,
  }) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final sesiones = FakeAuthRepository(
      alLogin: (usuario, _) async => _sesion(int.parse(usuario), rol),
    );
    final auth = AuthProvider(
      loginUseCase: LoginUseCase(sesiones),
      restoreSessionUseCase: RestoreSessionUseCase(sesiones),
      cerrarSesionUseCase: CerrarSesionUseCase(sesiones),
    );
    await auth.login('1', 'Password123!');
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          Provider<IncidenciasRepository>.value(value: repo),
          Provider<UsosRepository>.value(value: _Usos()),
          ChangeNotifierProvider.value(value: auth),
        ],
        child: MaterialApp(
          home: home,
          routes: {'/login': (_) => const Text('pantalla de login')},
        ),
      ),
    );
    await tester.pumpAndSettle();
    return auth;
  }

  Future<void> deslizar(WidgetTester tester, Finder finder) async {
    await tester.fling(finder, const Offset(0, 1200), 1500);
    await tester.pumpAndSettle();
  }

  Future<void> elegir(WidgetTester tester, String key, String opcion) async {
    await abrirFiltros(tester);
    await tester.tap(find.byKey(Key(key)));
    await tester.pumpAndSettle();
    await tester.tap(find.text(opcion).last);
    await tester.pumpAndSettle();
  }

  group('Inicio de soporte', () {
    testWidgets(
      'muestra las incidencias con sus datos y en el orden recibido',
      (tester) async {
        final repo = FakeIncidenciasRepository()
          ..incidencias = [
            _incidencia(5),
            _incidencia(
              2,
              estado: EstadoIncidencia.enAtencion,
              fecha: _tomada,
              laboratorio: null,
            ),
            _incidencia(9, estado: EstadoIncidencia.resuelta),
          ];
        await montar(tester, repo, const HomeScreen());

        expect(find.text('Incidencias reportadas'), findsOneWidget);
        expect(find.text('Persona 1'), findsOneWidget);
        expect(find.byKey(const Key('logout_button')), findsOneWidget);
        for (final (id, laboratorio, fecha, estado) in [
          (5, 'Laboratorio Cómputo 1', '01/12/2026 09:05', 'Pendiente'),
          (2, 'Sin laboratorio', '02/12/2026 14:30', 'En atención'),
          (9, 'Laboratorio Cómputo 1', '01/12/2026 09:05', 'Resuelta'),
        ]) {
          final card = find.byKey(ValueKey('incidencias_card_$id'));
          for (final texto in [
            'INC-2026-000$id',
            'Equipo: LAB-PC-001',
            'Laboratorio: $laboratorio',
            'Tipo: Periféricos',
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
            tester.getTopLeft(find.byKey(ValueKey('incidencias_card_$id'))).dy;
        expect(y(5), lessThan(y(2)));
        expect(y(2), lessThan(y(9)));
      },
    );

    testWidgets('sin incidencias avisa y al deslizar aparece la nueva', (
      tester,
    ) async {
      final repo = FakeIncidenciasRepository();
      await montar(tester, repo, const HomeScreen());
      expect(find.byKey(const Key('incidencias_vacio')), findsOneWidget);

      repo.incidencias = [_incidencia(5)];
      await deslizar(tester, find.text('No hay incidencias reportadas'));
      expect(find.text('INC-2026-0005'), findsOneWidget);
    });

    testWidgets('filtra por estado y laboratorio, y limpia', (tester) async {
      final repo = FakeIncidenciasRepository()
        ..incidencias = [_incidencia(5)]
        ..laboratorios = ['Lab A', 'Lab B'];
      await montar(tester, repo, const HomeScreen());
      expect(
        find.byKey(const Key('incidencias_limpiar_filtros')),
        findsNothing,
      );

      await elegir(tester, 'incidencias_filtro_estado', 'En atención');
      await elegir(tester, 'incidencias_filtro_laboratorio', 'Lab B');
      expect(repo.filtros.last.estado, EstadoIncidencia.enAtencion);
      expect(repo.filtros.last.laboratorio, 'Lab B');

      await elegir(tester, 'incidencias_filtro_estado', 'Todos');
      expect(repo.filtros.last.estado, isNull);
      expect(repo.filtros.last.laboratorio, 'Lab B');

      // Deslizar conserva el filtro.
      await deslizar(tester, find.text('INC-2026-0005'));
      expect(repo.filtros.last.laboratorio, 'Lab B');

      await tester.tap(find.byKey(const Key('incidencias_limpiar_filtros')));
      await tester.pumpAndSettle();
      expect(repo.filtros.last.vacio, isTrue);
    });

    testWidgets('sin resultados con filtros ofrece limpiarlos', (tester) async {
      final repo = FakeIncidenciasRepository()..laboratorios = ['Lab A'];
      await montar(tester, repo, const HomeScreen());
      await elegir(tester, 'incidencias_filtro_laboratorio', 'Lab A');
      expect(
        find.byKey(const Key('incidencias_sin_resultados')),
        findsOneWidget,
      );
      expect(find.byKey(const Key('incidencias_vacio')), findsNothing);

      await tester.tap(find.text('Limpiar filtros'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('incidencias_vacio')), findsOneWidget);
    });

    testWidgets('filtra por fechas y cancelar no cambia nada', (tester) async {
      DateTimeRange? respuesta = DateTimeRange(
        start: DateTime(2026, 12),
        end: DateTime(2026, 12, 3),
      );
      final recibidos = <DateTimeRange?>[];
      final repo = FakeIncidenciasRepository();
      await montar(
        tester,
        repo,
        Scaffold(
          body: BandejaSoporte(
            selectorRango: (_, actual) async {
              recibidos.add(actual);
              return respuesta;
            },
          ),
        ),
      );
      await abrirFiltros(tester);
      final boton = find.byKey(const Key('incidencias_filtro_fechas'));
      expect(find.text('Cualquier fecha'), findsOneWidget);

      await tester.tap(boton);
      await tester.pumpAndSettle();
      expect(find.text('01/12/2026 - 03/12/2026'), findsOneWidget);
      expect(repo.filtros.last.inicio, DateTime(2026, 12));
      expect(repo.filtros.last.fin, DateTime(2026, 12, 4));

      respuesta = null;
      final consultas = repo.filtros.length;
      await tester.tap(boton);
      await tester.pumpAndSettle();
      expect(repo.filtros.length, consultas);
      expect(recibidos.last!.end, DateTime(2026, 12, 3));

      respuesta = DateTimeRange(
        start: DateTime(2026, 12, 5),
        end: DateTime(2026, 12, 5),
      );
      await tester.tap(boton);
      await tester.pumpAndSettle();
      expect(find.text('05/12/2026'), findsOneWidget);
    });

    testWidgets('el calendario real se muestra en español', (tester) async {
      await montar(
        tester,
        FakeIncidenciasRepository(),
        Builder(
          builder: (context) => TextButton(
            onPressed: () => elegirRango(context, null),
            child: const Text('abrir'),
          ),
        ),
      );
      await tester.tap(find.text('abrir'));
      await tester.pumpAndSettle();

      expect(find.byType(DateRangePickerDialog), findsOneWidget);
      expect(find.textContaining('Guardar'), findsOneWidget);
      expect(find.textContaining('Save'), findsNothing);
    });

    testWidgets('sin conexión muestra error y permite reintentar', (
      tester,
    ) async {
      final repo = FakeIncidenciasRepository()
        ..errorConsulta = const NetworkException();
      await montar(tester, repo, const HomeScreen());
      expect(find.byKey(const Key('incidencias_error')), findsOneWidget);
      // Los filtros siguen disponibles.
      await abrirFiltros(tester);
      expect(
        find.byKey(const Key('incidencias_filtro_estado')),
        findsOneWidget,
      );

      repo
        ..errorConsulta = null
        ..incidencias = [_incidencia(5)];
      await tester.tap(find.byKey(const Key('incidencias_reintentar')));
      await tester.pumpAndSettle();
      expect(find.text('INC-2026-0005'), findsOneWidget);

      repo.errorConsulta = const NetworkException();
      await deslizar(tester, find.text('INC-2026-0005'));
      expect(find.text('INC-2026-0005'), findsOneWidget);
      expect(find.byKey(const Key('incidencias_error_banner')), findsOneWidget);
    });

    testWidgets('con la cuenta desactivada se retiran las incidencias', (
      tester,
    ) async {
      final repo = FakeIncidenciasRepository()..incidencias = [_incidencia(5)];
      await montar(tester, repo, const HomeScreen());
      repo.errorConsulta = const AuthException('Tu sesión expiró.');
      await deslizar(tester, find.text('INC-2026-0005'));

      expect(find.text('INC-2026-0005'), findsNothing);
      expect(find.text('Tu sesión expiró.'), findsOneWidget);
    });

    testWidgets('abre el detalle elegido y al volver actualiza', (
      tester,
    ) async {
      final repo = FakeIncidenciasRepository()
        ..incidencias = [_incidencia(5), _incidencia(6)]
        ..detalle = _incidencia(6);
      await montar(tester, repo, const HomeScreen());
      await tester.tap(find.text('INC-2026-0006'));
      await tester.pumpAndSettle();
      expect(find.byType(DetalleIncidenciaScreen), findsOneWidget);
      expect(repo.detallesPedidos, [6]);

      final consultas = repo.filtros.length;
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(repo.filtros.length, consultas + 1);
    });

    testWidgets('otra cuenta empieza sin incidencias ni filtros', (
      tester,
    ) async {
      final repo = FakeIncidenciasRepository()..incidencias = [_incidencia(5)];
      final auth = await montar(tester, repo, const HomeScreen());
      await elegir(tester, 'incidencias_filtro_estado', 'Resuelta');
      expect(repo.filtros.last.vacio, isFalse);

      repo.errorConsulta = const NetworkException();
      await auth.login('2', 'Password123!');
      await tester.pumpAndSettle();
      expect(find.text('Persona 2'), findsOneWidget);
      expect(find.text('INC-2026-0005'), findsNothing);
      expect(repo.filtros.last.vacio, isTrue);
    });

    testWidgets('cerrar sesión lleva al login', (tester) async {
      await montar(tester, FakeIncidenciasRepository(), const HomeScreen());
      await tester.tap(find.byKey(const Key('logout_button')));
      await tester.pumpAndSettle();
      // HU-GEN-02: primero confirma.
      await tester.tap(find.byKey(const Key('confirmar_cierre_aceptar')));
      await tester.pumpAndSettle();
      expect(find.text('pantalla de login'), findsOneWidget);
    });

    for (final rol in [Rol.alumno, Rol.administrador]) {
      testWidgets('$rol no ve el listado de soporte', (tester) async {
        final repo = FakeIncidenciasRepository();
        await montar(tester, repo, const HomeScreen(), rol: rol);
        expect(find.byType(BandejaSoporte), findsNothing);
        expect(repo.filtros, isEmpty);
      });
    }
  });

  group('DetalleIncidenciaScreen', () {
    Future<void> abrir(
      WidgetTester tester,
      FakeIncidenciasRepository repo, {
      Rol rol = Rol.soporteTecnico,
    }) async {
      await montar(
        tester,
        repo,
        Builder(
          builder: (context) => TextButton(
            onPressed: () =>
                Navigator.of(context)
                    .push(DetalleIncidenciaScreen.ruta(_incidencia(5))),
            child: const Text('abrir'),
          ),
        ),
        rol: rol,
      );
      await tester.tap(find.text('abrir'));
      await tester.pumpAndSettle();
    }

    testWidgets('muestra reporte, equipo, ubicación, alumno e historial', (
      tester,
    ) async {
      final repo = FakeIncidenciasRepository()
        ..detalle = _incidencia(
          5,
          estado: EstadoIncidencia.resuelta,
          solucion: 'Ratón reemplazado',
          tieneFoto: true,
          historial: [
            CambioEstado(
              nuevo: EstadoIncidencia.pendiente,
              fecha: _creada,
              autor: 'Lucía Fernández',
            ),
            CambioEstado(
              anterior: EstadoIncidencia.pendiente,
              nuevo: EstadoIncidencia.enAtencion,
              fecha: _tomada,
              autor: 'Carlos Mena',
            ),
          ],
        );
      await abrir(tester, repo);

      for (final texto in [
        'INC-2026-0005',
        'Resuelta',
        'Equipo: LAB-PC-001',
        'Laboratorio: Laboratorio Cómputo 1',
        'Ubicación: Fila A, Mesa 3',
        'Tipo: Periféricos',
        'Fecha: 01/12/2026 09:05',
        'Reportó: Lucía Fernández',
        'El ratón no responde',
        'Ratón reemplazado',
        'Reporte creado: Pendiente',
        'Pendiente → En atención',
        '02/12/2026 14:30 · Carlos Mena',
      ]) {
        expect(find.text(texto), findsOneWidget, reason: texto);
      }
      expect(find.byKey(const Key('foto_incidencia')), findsOneWidget);
      expect(repo.fotosPedidas, [5]);
    });

    testWidgets('sin foto, solución, laboratorio ni alumno', (tester) async {
      final repo = FakeIncidenciasRepository()
        ..detalle = _incidencia(5, laboratorio: null, alumno: null);
      await abrir(tester, repo);

      expect(find.text('Laboratorio: Sin laboratorio'), findsOneWidget);
      expect(find.text('Reportó: No disponible'), findsOneWidget);
      expect(find.text('Foto'), findsNothing);
      expect(find.text('Solución'), findsNothing);
      expect(repo.fotosPedidas, isEmpty);
    });

    testWidgets('un error se puede reintentar', (tester) async {
      final repo = FakeIncidenciasRepository()
        ..errorConsulta = const NetworkException();
      await abrir(tester, repo);
      expect(find.byKey(const Key('detalle_incidencia_error')), findsOneWidget);

      repo
        ..errorConsulta = null
        ..detalle = _incidencia(5);
      await tester.tap(find.byKey(const Key('detalle_incidencia_reintentar')));
      await tester.pumpAndSettle();
      expect(find.text('El ratón no responde'), findsOneWidget);
    });

    testWidgets('un alumno no accede', (tester) async {
      final repo = FakeIncidenciasRepository();
      await abrir(tester, repo, rol: Rol.alumno);
      expect(find.text('Acceso restringido'), findsOneWidget);
      expect(repo.detallesPedidos, isEmpty);
    });
  });
}

class _Lento extends FakeIncidenciasRepository {
  final List<Completer<List<Incidencia>>> esperas = [];

  @override
  Future<List<Incidencia>> listarIncidencias(FiltroIncidencias filtro) {
    esperas.add(Completer());
    return esperas.last.future;
  }
}

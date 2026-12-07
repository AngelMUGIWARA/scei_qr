// HU-ST-04: tomar incidencias, asignación y "Mis incidencias".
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
import 'package:scei_qr/features/incidencias/domain/usecases/agregar_nota_usecase.dart';
import 'package:scei_qr/features/incidencias/domain/usecases/obtener_detalle_reporte_usecase.dart';
import 'package:scei_qr/features/incidencias/domain/usecases/resolver_incidencia_usecase.dart';
import 'package:scei_qr/features/incidencias/domain/usecases/tomar_incidencia_usecase.dart';
import 'package:scei_qr/features/incidencias/presentation/providers/consulta_provider.dart';
import 'package:scei_qr/features/incidencias/presentation/providers/detalle_incidencia_provider.dart';
import 'package:scei_qr/features/incidencias/presentation/screens/detalle_incidencia_screen.dart';

import 'fakes_auth.dart';
import 'fakes_incidencias.dart';

Incidencia _incidencia(
  int id, {
  EstadoIncidencia estado = EstadoIncidencia.pendiente,
  int? tecnicoId,
  String? tecnico,
  List<CambioEstado> historial = const [],
}) => Incidencia(
  id: id,
  folio: 'INC-2026-${'$id'.padLeft(4, '0')}',
  equipoId: 12,
  alumnoId: 9,
  tipo: TipoProblema.red,
  descripcion: 'Sin red',
  estado: estado,
  fechaReporte: DateTime(2026, 12, 1, 9, 5).toUtc(),
  equipoIdentificador: 'LAB-PC-001',
  equipoUbicacion: 'Fila A',
  tecnicoId: tecnicoId,
  tecnicoNombre: tecnico,
  historial: historial,
);

final _mia = _incidencia(
  5,
  estado: EstadoIncidencia.enAtencion,
  tecnicoId: 1,
  tecnico: 'Persona 1',
);
final _ajena = _incidencia(
  5,
  estado: EstadoIncidencia.enAtencion,
  tecnicoId: 2,
  tecnico: 'Carlos Mena',
);

class _Lento extends FakeIncidenciasRepository {
  final Completer<Incidencia> espera = Completer();

  @override
  Future<Incidencia> tomarIncidencia(int incidenciaId) {
    tomadas.add(incidenciaId);
    return espera.future;
  }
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
  group('Incidencia.sePuedeTomar', () {
    for (final (estado, tecnico, esperado) in [
      (EstadoIncidencia.pendiente, null, true),
      (EstadoIncidencia.enAtencion, null, true),
      (EstadoIncidencia.enAtencion, 2, false),
      (EstadoIncidencia.resuelta, null, false),
      (EstadoIncidencia.resuelta, 2, false),
    ]) {
      test('$estado con técnico $tecnico: $esperado', () {
        expect(
          _incidencia(1, estado: estado, tecnicoId: tecnico).sePuedeTomar,
          esperado,
        );
      });
    }
  });

  group('HttpIncidenciasDataSource — HU-ST-04', () {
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

    final json = {
      'id': 5,
      'folio': 'INC-2026-0005',
      'tipo': 'RED',
      'equipoId': 12,
      'reportadaPorId': 9,
      'descripcion': 'Sin red',
      'estado': 'EN_ATENCION',
      'creadaEn': '2026-12-01T10:30:00.000Z',
      'atendidaPorId': 2,
      'atendidaPor': {'id': 2, 'fullName': ' Carlos Ñ '},
    };

    test('toma con la sesión, sin enviar ningún técnico', () async {
      final tomada = await repo(json).tomarIncidencia(5);

      expect(peticion.method, 'PATCH');
      expect(
        peticion.url.toString(),
        'http://localhost:3000/api/v1/incidencias/5/tomar',
      );
      expect(peticion.headers['Authorization'], 'Bearer jwt-soporte');
      expect(peticion.body, isEmpty);
      expect(tomada.tecnicoId, 2);
      expect(tomada.tecnicoNombre, 'Carlos Ñ');
    });

    test('409 conserva el mensaje del servidor', () async {
      for (final (cuerpo, mensaje) in [
        (
          {'message': 'La incidencia ya la tomó Carlos Mena'},
          'La incidencia ya la tomó Carlos Mena',
        ),
        (<String, Object>{}, 'La incidencia ya no está disponible.'),
      ]) {
        await expectLater(
          repo(cuerpo, status: 409).tomarIncidencia(5),
          throwsA(
            isA<ConflictException>().having(
              (e) => e.message,
              'mensaje',
              mensaje,
            ),
          ),
        );
      }
    });

    for (final (status, tipo) in [
      (401, isA<AuthException>()),
      (403, isA<ForbiddenException>()),
      (404, isA<NotFoundException>()),
      (500, isA<ServerException>()),
    ]) {
      test('$status produce su error', () async {
        await expectLater(
          repo('', status: status).tomarIncidencia(5),
          throwsA(tipo),
        );
      });
    }

    test(
      'Mis incidencias envía asignadas=mias junto con los filtros',
      () async {
        await repo(<Object>[]).listarIncidencias(
          const FiltroIncidencias(seccion: SeccionIncidencias.mias)
              .conEstado(EstadoIncidencia.enAtencion)
              .conLaboratorio('A'),
        );
        expect(peticion.url.queryParameters, {
          'asignadas': 'mias',
          // HU-ST-07: las resueltas pasan al historial.
          'abiertas': 'true',
          'estado': 'EN_ATENCION',
          'laboratorio': 'A',
        });

        await repo(<Object>[]).listarIncidencias(const FiltroIncidencias());
        expect(peticion.url.hasQuery, isFalse);
      },
    );

    test('cambiar cualquier filtro conserva la sección', () {
      const mias = FiltroIncidencias(seccion: SeccionIncidencias.mias);
      expect(mias.vacio, isTrue);
      expect(mias.conEstado(null).mias, isTrue);
      expect(mias.conLaboratorio(null).mias, isTrue);
      expect(mias.conFechas(null, null).mias, isTrue);
    });
  });

  group('DetalleIncidenciaProvider', () {
    DetalleIncidenciaProvider provider(IncidenciasRepository repo) =>
        DetalleIncidenciaProvider(
          incidenciaId: 5,
          obtenerDetalle: ObtenerDetalleReporteUseCase(repo),
          tomar: TomarIncidenciaUseCase(repo),
          resolver: ResolverIncidenciaUseCase(repo),
          agregarNota: AgregarNotaUseCase(repo),
        );

    test('al tomarla consulta cómo quedó', () async {
      final repo = FakeIncidenciasRepository()
        ..detalle = _incidencia(5)
        ..tomada = _mia;
      final p = provider(repo);
      await p.cargar();
      repo.detalle = _mia;
      await p.tomar();

      expect(p.tomada, isTrue);
      expect(p.aviso, isNull);
      expect(p.datos, same(_mia));
      expect(repo.detallesPedidos, [5, 5]);
    });

    test('si falla la consulta posterior ya no se ve pendiente', () async {
      final repo = FakeIncidenciasRepository()
        ..detalle = _incidencia(5)
        ..tomada = _mia;
      final p = provider(repo);
      await p.cargar();
      repo.errorConsulta = const NetworkException();
      await p.tomar();

      expect(p.tomada, isTrue);
      expect(p.datos!.estado, EstadoIncidencia.enAtencion);
      expect(p.status, ConsultaStatus.listo);
    });

    test('doble toque hace una sola petición, también después', () async {
      final repo = _Lento()..detalle = _incidencia(5);
      final p = provider(repo);
      await p.cargar();
      final primero = p.tomar();
      await p.tomar();
      expect(p.tomando, isTrue);
      repo.espera.complete(_mia);
      await primero;
      await p.tomar();
      expect(repo.tomadas, [5]);
      expect(p.tomando, isFalse);
    });

    test('si otro la tomó avisa y muestra cómo quedó', () async {
      final repo = FakeIncidenciasRepository()
        ..detalle = _incidencia(5)
        ..errorTomar = const ConflictException(
          'La incidencia ya la tomó Carlos Mena',
        );
      final p = provider(repo);
      await p.cargar();
      repo.detalle = _ajena;
      await p.tomar();

      expect(p.tomada, isFalse);
      expect(p.aviso, 'La incidencia ya la tomó Carlos Mena');
      expect(p.datos, same(_ajena));
    });

    for (final error in [const NetworkException(), const ServerException()]) {
      test(
        '${error.runtimeType} conserva el detalle y permite reintentar',
        () async {
          final repo = FakeIncidenciasRepository()
            ..detalle = _incidencia(5)
            ..errorTomar = error
            ..tomada = _mia;
          final p = provider(repo);
          await p.cargar();
          await p.tomar();
          expect(p.aviso, error.message);
          expect(p.datos!.sePuedeTomar, isTrue);
          expect(repo.detallesPedidos, [5]);

          repo
            ..errorTomar = null
            ..detalle = _mia;
          await p.tomar();
          expect(p.tomada, isTrue);
          expect(p.aviso, isNull);
          expect(repo.tomadas, [5, 5]);
        },
      );
    }

    test('sin sesión se retira el detalle', () async {
      final repo = FakeIncidenciasRepository()
        ..detalle = _incidencia(5)
        ..errorTomar = const AuthException('Tu sesión expiró.');
      final p = provider(repo);
      await p.cargar();
      repo.errorConsulta = const AuthException('Tu sesión expiró.');
      await p.tomar();
      expect(p.datos, isNull);
      expect(p.aviso, 'Tu sesión expiró.');
    });

    test('un error inesperado no muestra detalles internos', () async {
      final repo = FakeIncidenciasRepository()
        ..detalle = _incidencia(5)
        ..errorTomar = StateError('interno');
      final p = provider(repo);
      await p.cargar();
      await p.tomar();
      expect(p.aviso, 'No se pudo completar la acción. Inténtalo de nuevo.');
      expect(p.tomando, isFalse);
    });

    test('una consulta anterior no deshace lo tomado', () async {
      final lenta = Completer<Incidencia>();
      var llamadas = 0;
      final repo = _Detalle(() {
        llamadas++;
        return llamadas == 1
            ? lenta.future
            : Future<Incidencia>.error(const NetworkException());
      })..tomada = _mia;
      final p = provider(repo);
      final consulta = p.cargar();
      await p.tomar();
      lenta.complete(_incidencia(5));
      await consulta;
      expect(p.datos!.estado, EstadoIncidencia.enAtencion);
    });

    test('salir durante el envío no falla', () async {
      final repo = _Lento()..detalle = _incidencia(5);
      final p = provider(repo);
      await p.cargar();
      final envio = p.tomar();
      p.dispose();
      repo.espera.complete(_mia);
      await expectLater(envio, completes);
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
      alLogin: (usuario, _) async => Sesion(
        token: 'jwt-$usuario',
        rol: rol,
        expiraEn: DateTime.now().add(const Duration(hours: 8)),
        usuarioId: int.parse(usuario),
        username: usuario,
        nombreCompleto: 'Persona $usuario',
      ),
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
          ChangeNotifierProvider.value(value: auth),
        ],
        child: MaterialApp(home: home),
      ),
    );
    await tester.pumpAndSettle();
    return auth;
  }

  Future<void> abrirDetalle(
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

  final boton = find.byKey(const Key('tomar_boton'));
  Future<void> tocar(WidgetTester tester, String key) async {
    await tester.tap(find.byKey(Key(key)));
    await tester.pumpAndSettle();
  }

  group('Detalle', () {
    for (final (nombre, detalle, visible, atiende) in [
      ('pendiente', _incidencia(5), true, 'Sin asignar'),
      (
        'en atención sin técnico',
        _incidencia(5, estado: EstadoIncidencia.enAtencion),
        true,
        'Sin asignar',
      ),
      ('de otro técnico', _ajena, false, 'Carlos Mena'),
      ('mía', _mia, false, 'Persona 1'),
      (
        'resuelta',
        _incidencia(5, estado: EstadoIncidencia.resuelta, tecnicoId: 7),
        false,
        'Técnico #7',
      ),
    ]) {
      testWidgets('$nombre: ${visible ? 'se puede' : 'no se puede'} tomar', (
        tester,
      ) async {
        await abrirDetalle(
          tester,
          FakeIncidenciasRepository()..detalle = detalle,
        );
        expect(boton, visible ? findsOneWidget : findsNothing);
        expect(find.text('Atiende: $atiende'), findsOneWidget);
      });
    }

    testWidgets('el administrador ve el detalle, pero no puede tomarla', (
      tester,
    ) async {
      await abrirDetalle(
        tester,
        FakeIncidenciasRepository()..detalle = _incidencia(5),
        rol: Rol.administrador,
      );
      expect(find.text('Sin red'), findsOneWidget);
      expect(boton, findsNothing);
    });

    testWidgets('cancelar no la toma', (tester) async {
      final repo = FakeIncidenciasRepository()..detalle = _incidencia(5);
      await abrirDetalle(tester, repo);
      await tocar(tester, 'tomar_boton');
      expect(find.text('¿Tomar la incidencia?'), findsOneWidget);
      await tocar(tester, 'tomar_cancelar');
      expect(repo.tomadas, isEmpty);

      // Tocar fuera del diálogo también cancela.
      await tocar(tester, 'tomar_boton');
      await tester.tapAt(const Offset(5, 5));
      await tester.pumpAndSettle();
      expect(repo.tomadas, isEmpty);
      expect(boton, findsOneWidget);
    });

    testWidgets('confirmar la asigna y muestra el técnico', (tester) async {
      final repo = FakeIncidenciasRepository()
        ..detalle = _incidencia(5)
        ..tomada = _mia;
      await abrirDetalle(tester, repo);
      repo.detalle = _incidencia(
        5,
        estado: EstadoIncidencia.enAtencion,
        tecnicoId: 1,
        tecnico: 'Persona 1',
        historial: [
          CambioEstado(
            anterior: EstadoIncidencia.pendiente,
            nuevo: EstadoIncidencia.enAtencion,
            fecha: DateTime(2026, 12, 2, 14, 30).toUtc(),
            autor: 'Persona 1',
          ),
        ],
      );
      await tocar(tester, 'tomar_boton');
      await tocar(tester, 'tomar_confirmar');

      expect(repo.tomadas, [5]);
      expect(boton, findsNothing);
      expect(find.text('En atención'), findsOneWidget);
      expect(find.text('Atiende: Persona 1'), findsOneWidget);
      expect(find.text('Pendiente → En atención'), findsOneWidget);
      expect(find.text('02/12/2026 14:30 · Persona 1'), findsOneWidget);
      expect(find.byKey(const Key('tomar_confirmacion')), findsOneWidget);
    });

    testWidgets('mientras se envía el botón queda bloqueado', (tester) async {
      final repo = _Lento()..detalle = _incidencia(5);
      await abrirDetalle(tester, repo);
      await tocar(tester, 'tomar_boton');
      await tester.tap(find.byKey(const Key('tomar_confirmar')));
      await tester.pump(const Duration(seconds: 1));

      expect(tester.widget<FilledButton>(boton).onPressed, isNull);
      repo.espera.complete(_mia);
      await tester.pumpAndSettle();
      expect(repo.tomadas, [5]);
    });

    testWidgets('si otro la tomó avisa quién y ya no se ofrece', (
      tester,
    ) async {
      final repo = FakeIncidenciasRepository()
        ..detalle = _incidencia(5)
        ..errorTomar = const ConflictException(
          'La incidencia ya la tomó Carlos Mena',
        );
      await abrirDetalle(tester, repo);
      repo.detalle = _ajena;
      await tocar(tester, 'tomar_boton');
      await tocar(tester, 'tomar_confirmar');

      expect(find.text('La incidencia ya la tomó Carlos Mena'), findsOneWidget);
      expect(find.text('Atiende: Carlos Mena'), findsOneWidget);
      expect(boton, findsNothing);
      expect(find.byKey(const Key('tomar_confirmacion')), findsNothing);
    });

    testWidgets('sin red se puede reintentar', (tester) async {
      final repo = FakeIncidenciasRepository()
        ..detalle = _incidencia(5)
        ..errorTomar = const NetworkException()
        ..tomada = _mia;
      await abrirDetalle(tester, repo);
      await tocar(tester, 'tomar_boton');
      await tocar(tester, 'tomar_confirmar');
      expect(find.byKey(const Key('acciones_aviso')), findsOneWidget);

      repo
        ..errorTomar = null
        ..detalle = _mia;
      await tocar(tester, 'tomar_boton');
      await tocar(tester, 'tomar_confirmar');
      expect(find.byKey(const Key('acciones_aviso')), findsNothing);
      expect(find.byKey(const Key('tomar_confirmacion')), findsOneWidget);
    });

    testWidgets('asignar una sin técnico se distingue en el historial', (
      tester,
    ) async {
      final repo = FakeIncidenciasRepository()
        ..detalle = _incidencia(
          5,
          estado: EstadoIncidencia.enAtencion,
          tecnicoId: 1,
          historial: [
            CambioEstado(
              anterior: EstadoIncidencia.enAtencion,
              nuevo: EstadoIncidencia.enAtencion,
              fecha: DateTime(2026, 12, 2).toUtc(),
            ),
          ],
        );
      await abrirDetalle(tester, repo);
      expect(find.text('Asignada: En atención'), findsOneWidget);
    });
  });

  group('Mis incidencias', () {
    Future<void> elegirEstado(WidgetTester tester, String opcion) async {
      await abrirFiltros(tester);
      await tester.tap(find.byKey(const Key('incidencias_filtro_estado')));
      await tester.pumpAndSettle();
      await tester.tap(find.text(opcion).last);
      await tester.pumpAndSettle();
    }

    Future<void> elegirLaboratorio(WidgetTester tester, String opcion) async {
      await abrirFiltros(tester);
      await tester.tap(
        find.byKey(const Key('incidencias_filtro_laboratorio')).hitTestable(),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text(opcion).last);
      await tester.pumpAndSettle();
    }

    testWidgets('consulta solo las mías, al abrirla y cada vez que se entra', (
      tester,
    ) async {
      final repo = _PorSeccion(todas: [_incidencia(3)], mias: [_mia]);
      await montar(tester, repo, const HomeScreen());
      expect([for (final f in repo.filtros) f.mias], [false]);
      expect(find.text('INC-2026-0003'), findsOneWidget);

      await tocar(tester, 'bandeja_mias');
      expect(find.text('INC-2026-0005'), findsOneWidget);
      expect(find.text('INC-2026-0003'), findsNothing);
      expect(find.text('Atiende: Persona 1'), findsOneWidget);

      await tocar(tester, 'bandeja_todas');
      await tocar(tester, 'bandeja_mias');
      expect(
        [for (final f in repo.filtros) f.mias],
        [false, true, false, true],
      );
    });

    testWidgets('vacía, y sin resultados con filtros', (tester) async {
      final repo = _PorSeccion(todas: [_incidencia(3)], mias: [])
        ..laboratorios = ['Lab A'];
      await montar(tester, repo, const HomeScreen());
      await tocar(tester, 'bandeja_mias');
      expect(find.byKey(const Key('mis_incidencias_vacio')), findsOneWidget);
      // HU-ST-07: son las abiertas; el estado no se elige.
      expect(
        find.byKey(const Key('incidencias_filtro_estado')).hitTestable(),
        findsNothing,
      );

      await elegirLaboratorio(tester, 'Lab A');
      expect(
        find.byKey(const Key('incidencias_sin_resultados')),
        findsOneWidget,
      );
      await tester.tap(find.text('Limpiar filtros'));
      await tester.pumpAndSettle();
      // Limpiar no saca de la sección.
      expect(repo.filtros.last.mias, isTrue);
      expect(find.byKey(const Key('mis_incidencias_vacio')), findsOneWidget);
    });

    testWidgets('cada sección conserva sus propios filtros', (tester) async {
      final repo = _PorSeccion(todas: [_incidencia(3)], mias: [_mia])
        ..laboratorios = ['Lab A'];
      await montar(tester, repo, const HomeScreen());
      await elegirEstado(tester, 'Pendiente');
      await tocar(tester, 'bandeja_mias');
      expect(repo.filtros.last.mias, isTrue);
      expect(repo.filtros.last.estado, isNull);

      await elegirLaboratorio(tester, 'Lab A');
      await tocar(tester, 'bandeja_todas');
      expect(repo.filtros.last.mias, isFalse);
      expect(repo.filtros.last.estado, EstadoIncidencia.pendiente);
      expect(repo.filtros.last.laboratorio, isNull);
    });

    testWidgets('deslizar y error conservan la lista', (tester) async {
      final repo = _PorSeccion(todas: [], mias: [_mia]);
      await montar(tester, repo, const HomeScreen());
      await tocar(tester, 'bandeja_mias');
      repo.errorConsulta = const NetworkException();
      await tester.fling(
        find.text('INC-2026-0005'),
        const Offset(0, 1200),
        1500,
      );
      await tester.pumpAndSettle();
      expect(find.text('INC-2026-0005'), findsOneWidget);
      expect(
        find.byKey(const Key('mis_incidencias_error_banner')),
        findsOneWidget,
      );
    });

    testWidgets('al tomar una y volver se actualizan las secciones abiertas', (
      tester,
    ) async {
      final repo = _PorSeccion(todas: [_incidencia(5)], mias: [])
        ..detalle = _incidencia(5)
        ..tomada = _mia;
      await montar(tester, repo, const HomeScreen());
      await tocar(tester, 'bandeja_mias');
      await tocar(tester, 'bandeja_todas');
      await tester.tap(find.text('INC-2026-0005'));
      await tester.pumpAndSettle();
      repo
        ..detalle = _mia
        ..todas = [_mia]
        ..mias = [_mia];
      await tocar(tester, 'tomar_boton');
      await tocar(tester, 'tomar_confirmar');

      final antes = repo.filtros.length;
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect({for (final f in repo.filtros.skip(antes)) f.mias}, {false, true});
      expect(find.text('Atiende: Persona 1'), findsOneWidget);
      await tocar(tester, 'bandeja_mias');
      expect(find.text('INC-2026-0005'), findsOneWidget);
    });

    testWidgets('otro técnico empieza sin las del anterior', (tester) async {
      final repo = _PorSeccion(todas: [_incidencia(3)], mias: [_mia]);
      final auth = await montar(tester, repo, const HomeScreen());
      await tocar(tester, 'bandeja_mias');
      expect(find.text('INC-2026-0005'), findsOneWidget);

      repo.errorConsulta = const NetworkException();
      await auth.login('2', 'Password123!');
      await tester.pumpAndSettle();
      expect(find.text('INC-2026-0005'), findsNothing);
      expect(repo.filtros.last.mias, isFalse);
    });
  });
}

class _PorSeccion extends FakeIncidenciasRepository {
  _PorSeccion({required this.todas, required this.mias});

  List<Incidencia> todas;
  List<Incidencia> mias;

  @override
  Future<List<Incidencia>> listarIncidencias(FiltroIncidencias filtro) async {
    filtros.add(filtro);
    final fallo = errorConsulta;
    if (fallo != null) throw fallo;
    return filtro.mias ? mias : todas;
  }
}

class _Detalle extends FakeIncidenciasRepository {
  _Detalle(this.responder);

  final Future<Incidencia> Function() responder;

  @override
  Future<Incidencia> obtenerDetalle(int incidenciaId) => responder();
}

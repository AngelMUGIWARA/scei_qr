// HU-ST-05 y HU-ST-06: el técnico asignado resuelve la incidencia con la
// solución aplicada.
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
import 'package:scei_qr/dominio/sesion.dart';
import 'package:scei_qr/dominio/solucion.dart';
import 'package:scei_qr/features/auth/domain/usecases/cerrar_sesion_usecase.dart';
import 'package:scei_qr/features/auth/domain/usecases/login_usecase.dart';
import 'package:scei_qr/features/auth/domain/usecases/restore_session_usecase.dart';
import 'package:scei_qr/features/auth/presentation/providers/auth_provider.dart';
import 'package:scei_qr/features/incidencias/data/datasources/http_incidencias_data_source.dart';
import 'package:scei_qr/features/incidencias/data/repositories/incidencias_repository_impl.dart';
import 'package:scei_qr/features/incidencias/domain/repositories/incidencias_repository.dart';
import 'package:scei_qr/features/incidencias/domain/usecases/agregar_nota_usecase.dart';
import 'package:scei_qr/features/incidencias/domain/usecases/obtener_detalle_reporte_usecase.dart';
import 'package:scei_qr/features/incidencias/domain/usecases/resolver_incidencia_usecase.dart';
import 'package:scei_qr/features/incidencias/domain/usecases/tomar_incidencia_usecase.dart';
import 'package:scei_qr/features/incidencias/presentation/providers/detalle_incidencia_provider.dart';
import 'package:scei_qr/features/incidencias/presentation/screens/detalle_incidencia_screen.dart';

import 'fakes_auth.dart';
import 'fakes_incidencias.dart';

final _resolucion = DateTime(2026, 12, 3, 7, 8).toUtc();

Incidencia _incidencia({
  EstadoIncidencia estado = EstadoIncidencia.enAtencion,
  int? tecnicoId = 1,
  String? solucion,
  List<CambioEstado> historial = const [],
}) => Incidencia(
  id: 5,
  folio: 'INC-2026-0005',
  equipoId: 12,
  alumnoId: 9,
  tipo: TipoProblema.red,
  descripcion: 'Sin red',
  estado: estado,
  fechaReporte: DateTime(2026, 12, 1, 9, 5).toUtc(),
  equipoIdentificador: 'LAB-PC-001',
  tecnicoId: tecnicoId,
  tecnicoNombre: tecnicoId == null ? null : 'Persona $tecnicoId',
  solucion: solucion,
  historial: historial,
);

final _resuelta = _incidencia(
  estado: EstadoIncidencia.resuelta,
  solucion: 'Cable cambiado',
  historial: [
    CambioEstado(
      anterior: EstadoIncidencia.enAtencion,
      nuevo: EstadoIncidencia.resuelta,
      fecha: _resolucion,
      autor: 'Persona 1',
    ),
  ],
);

class _Lento extends FakeIncidenciasRepository {
  final Completer<Incidencia> espera = Completer();

  @override
  Future<Incidencia> resolverIncidencia(int incidenciaId, String solucion) {
    resoluciones.add((incidenciaId, solucion));
    return espera.future;
  }
}

void main() {
  group('Solucion.validar', () {
    for (final (texto, error) in [
      ('', 'Escribe la solución aplicada.'),
      ('  \n\t ', 'Escribe la solución aplicada.'),
      ('x' * 2001, 'La solución admite hasta 2000 caracteres.'),
      // Cada uno cuenta 7 para el servidor aunque se vea como uno.
      ('👨‍👩‍👧‍👦' * 286, 'La solución admite hasta 2000 caracteres.'),
      ('  ${'ñ' * 2000}  ', null),
      ('Listo', null),
    ]) {
      test('"${texto.length > 20 ? '${texto.length} car.' : texto}"', () {
        expect(Solucion.validar(texto), error);
      });
    }

    test('el caso de uso no llama a la API con una inválida', () async {
      final repo = FakeIncidenciasRepository();
      await expectLater(
        ResolverIncidenciaUseCase(repo)(5, '   '),
        throwsA(isA<ValidationException>()),
      );
      expect(repo.resoluciones, isEmpty);
    });

    test('el caso de uso envía la solución recortada', () async {
      final repo = FakeIncidenciasRepository()..resuelta = _resuelta;
      await ResolverIncidenciaUseCase(repo)(5, '  Cable cambiado \n');
      expect(repo.resoluciones, [(5, 'Cable cambiado')]);
    });
  });

  group('Incidencia', () {
    test('solo el asignado puede resolverla, y solo en atención', () {
      expect(_incidencia().sePuedeResolver(1), isTrue);
      expect(_incidencia().sePuedeResolver(2), isFalse);
      expect(_incidencia(tecnicoId: null).sePuedeResolver(1), isFalse);
      for (final estado in [
        EstadoIncidencia.pendiente,
        EstadoIncidencia.resuelta,
      ]) {
        expect(_incidencia(estado: estado).sePuedeResolver(1), isFalse);
      }
    });

    test('la fecha de resolución sale del último cambio a resuelta', () {
      expect(_incidencia().fechaResolucion, isNull);
      // Con historial, pero sin resolver.
      expect(
        _incidencia(
          historial: [
            CambioEstado(
              anterior: EstadoIncidencia.pendiente,
              nuevo: EstadoIncidencia.enAtencion,
              fecha: _resolucion,
            ),
          ],
        ).fechaResolucion,
        isNull,
      );
      expect(_resuelta.fechaResolucion, _resolucion);
    });
  });

  group('HttpIncidenciasDataSource — HU-ST-05', () {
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
      'estado': 'RESUELTA',
      'solucion': 'Cable ñ',
      'creadaEn': '2026-12-01T10:30:00.000Z',
      'atendidaPorId': 1,
    };

    test('envía solo la solución, con la sesión', () async {
      final resuelta = await repo(json).resolverIncidencia(5, '  Cable ñ  ');

      expect(peticion.method, 'PATCH');
      expect(
        peticion.url.toString(),
        'http://localhost:3000/api/v1/incidencias/5/solucion',
      );
      expect(peticion.headers['Authorization'], 'Bearer jwt-soporte');
      expect(peticion.headers['Content-Type'], startsWith('application/json'));
      expect(jsonDecode(peticion.body), {'solucion': 'Cable ñ'});
      expect(resuelta.estado, EstadoIncidencia.resuelta);
      expect(resuelta.solucion, 'Cable ñ');
    });

    test('403 explica que no es el técnico asignado', () async {
      await expectLater(
        repo({
          'message': 'Solo el técnico asignado puede resolver la incidencia',
        }, status: 403).resolverIncidencia(5, 'x'),
        throwsA(
          isA<ForbiddenException>().having(
            (e) => e.message,
            'mensaje',
            'Solo el técnico asignado puede resolver la incidencia',
          ),
        ),
      );
    });

    test('tomar conserva el mensaje genérico de 403', () async {
      await expectLater(
        repo({'message': 'interno'}, status: 403).tomarIncidencia(5),
        throwsA(
          isA<ForbiddenException>().having(
            (e) => e.message,
            'mensaje',
            const ForbiddenException().message,
          ),
        ),
      );
    });

    for (final (status, tipo) in [
      (400, isA<ValidationException>()),
      (401, isA<AuthException>()),
      (404, isA<NotFoundException>()),
      (409, isA<ConflictException>()),
      (500, isA<ServerException>()),
    ]) {
      test('$status produce su error', () async {
        await expectLater(
          repo({'message': 'x'}, status: status).resolverIncidencia(5, 'x'),
          throwsA(tipo),
        );
      });
    }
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

    test('sin solución avisa y no envía nada', () async {
      final repo = FakeIncidenciasRepository()..detalle = _incidencia();
      final p = provider(repo);
      await p.cargar();
      p.solucion = '   ';
      await p.resolver();
      expect(p.aviso, 'Escribe la solución aplicada.');
      expect(repo.resoluciones, isEmpty);
    });

    test('al resolverla consulta cómo quedó', () async {
      final repo = FakeIncidenciasRepository()
        ..detalle = _incidencia()
        ..resuelta = _resuelta;
      final p = provider(repo);
      await p.cargar();
      repo.detalle = _resuelta;
      p.solucion = 'Cable cambiado';
      await p.resolver();

      expect(p.resuelta, isTrue);
      expect(p.aviso, isNull);
      expect(p.datos, same(_resuelta));
      expect(repo.detallesPedidos, [5, 5]);
    });

    test('doble toque hace una sola petición, también después', () async {
      final repo = _Lento()..detalle = _incidencia();
      final p = provider(repo);
      await p.cargar();
      p.solucion = 'Listo';
      final primero = p.resolver();
      await p.resolver();
      await p.tomar();
      expect(p.resolviendo, isTrue);
      expect(p.enviando, isTrue);
      repo.espera.complete(_resuelta);
      await primero;
      await p.resolver();
      expect(repo.resoluciones, [(5, 'Listo')]);
      expect(repo.tomadas, isEmpty);
      expect(p.enviando, isFalse);
    });

    test('sin red conserva la solución y el reintento la usa', () async {
      final repo = FakeIncidenciasRepository()
        ..detalle = _incidencia()
        ..errorResolver = const NetworkException()
        ..resuelta = _resuelta;
      final p = provider(repo);
      await p.cargar();
      p.solucion = 'Cable cambiado';
      await p.resolver();
      expect(p.aviso, const NetworkException().message);
      expect(p.resuelta, isFalse);
      expect(repo.detallesPedidos, [5]);

      repo.errorResolver = null;
      await p.resolver();
      expect(repo.resoluciones, [(5, 'Cable cambiado'), (5, 'Cable cambiado')]);
      expect(p.resuelta, isTrue);
    });

    for (final error in [
      const ForbiddenException(
        'Solo el técnico asignado puede resolver la incidencia',
      ),
      const ConflictException('La incidencia ya fue resuelta'),
      const NotFoundException('El reporte ya no existe.'),
    ]) {
      test('${error.runtimeType} avisa y muestra cómo quedó', () async {
        final otro = _incidencia(tecnicoId: 2);
        final repo = FakeIncidenciasRepository()
          ..detalle = _incidencia()
          ..errorResolver = error;
        final p = provider(repo);
        await p.cargar();
        repo.detalle = otro;
        p.solucion = 'x';
        await p.resolver();
        expect(p.aviso, error.message);
        expect(p.datos, same(otro));
        expect(p.resuelta, isFalse);
      });
    }

    test('si el servidor rechaza la solución no recarga', () async {
      final repo = FakeIncidenciasRepository()
        ..detalle = _incidencia()
        ..errorResolver = const ValidationException(
          'La solución es obligatoria',
        );
      final p = provider(repo);
      await p.cargar();
      p.solucion = 'x';
      await p.resolver();
      expect(p.aviso, 'La solución es obligatoria');
      expect(repo.detallesPedidos, [5]);
    });
  });

  group('Detalle', () {
    Future<void> abrir(
      WidgetTester tester,
      FakeIncidenciasRepository repo, {
      Rol rol = Rol.soporteTecnico,
      int usuario = 1,
    }) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final sesiones = FakeAuthRepository(
        alLogin: (_, _) async => Sesion(
          token: 'jwt',
          rol: rol,
          expiraEn: DateTime.now().add(const Duration(hours: 8)),
          usuarioId: usuario,
          username: 'u$usuario',
          nombreCompleto: 'Persona $usuario',
        ),
      );
      final auth = AuthProvider(
        loginUseCase: LoginUseCase(sesiones),
        restoreSessionUseCase: RestoreSessionUseCase(sesiones),
        cerrarSesionUseCase: CerrarSesionUseCase(sesiones),
      );
      await auth.login('u', 'Password123!');
      await tester.pumpWidget(
        MultiProvider(
          providers: [
            Provider<IncidenciasRepository>.value(value: repo),
            ChangeNotifierProvider.value(value: auth),
          ],
          child: MaterialApp(
            home: Builder(
              builder: (context) => TextButton(
                onPressed: () =>
                    Navigator.of(context)
                        .push(DetalleIncidenciaScreen.ruta(_incidencia())),
                child: const Text('abrir'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('abrir'));
      await tester.pumpAndSettle();
    }

    final boton = find.byKey(const Key('resolver_boton'));
    Future<void> tocar(WidgetTester tester, String key) async {
      await tester.tap(find.byKey(Key(key)));
      await tester.pumpAndSettle();
    }

    Future<void> escribir(WidgetTester tester, String texto) async {
      await tester.enterText(find.byKey(const Key('resolver_solucion')), texto);
      await tester.pump();
    }

    for (final (nombre, detalle, rol, usuario, visible) in [
      ('asignada a mí', _incidencia(), Rol.soporteTecnico, 1, true),
      ('de otro técnico', _incidencia(), Rol.soporteTecnico, 2, false),
      (
        'sin técnico',
        _incidencia(tecnicoId: null),
        Rol.soporteTecnico,
        1,
        false,
      ),
      (
        'pendiente',
        _incidencia(estado: EstadoIncidencia.pendiente, tecnicoId: null),
        Rol.soporteTecnico,
        1,
        false,
      ),
      ('resuelta', _resuelta, Rol.soporteTecnico, 1, false),
      ('administrador', _incidencia(), Rol.administrador, 1, false),
    ]) {
      testWidgets('$nombre: ${visible ? 'puede' : 'no puede'} resolverla', (
        tester,
      ) async {
        await abrir(
          tester,
          FakeIncidenciasRepository()..detalle = detalle,
          rol: rol,
          usuario: usuario,
        );
        expect(boton, visible ? findsOneWidget : findsNothing);
      });
    }

    testWidgets('sin solución no se envía y avisa', (tester) async {
      final repo = FakeIncidenciasRepository()..detalle = _incidencia();
      await abrir(tester, repo);
      await tocar(tester, 'resolver_boton');
      await tocar(tester, 'resolver_confirmar');
      expect(find.text('Escribe la solución aplicada.'), findsOneWidget);

      await escribir(tester, '   ');
      await tocar(tester, 'resolver_confirmar');
      expect(find.text('Escribe la solución aplicada.'), findsOneWidget);
      expect(repo.resoluciones, isEmpty);
    });

    testWidgets('cancelar no la resuelve y conserva lo escrito', (
      tester,
    ) async {
      final repo = FakeIncidenciasRepository()..detalle = _incidencia();
      await abrir(tester, repo);
      await tocar(tester, 'resolver_boton');
      await escribir(tester, 'Cable cambiado');
      await tocar(tester, 'resolver_cancelar');
      expect(repo.resoluciones, isEmpty);

      await tocar(tester, 'resolver_boton');
      expect(find.text('Cable cambiado'), findsOneWidget);
      await tester.tapAt(const Offset(5, 5));
      await tester.pumpAndSettle();
      expect(repo.resoluciones, isEmpty);
      expect(boton, findsOneWidget);
    });

    testWidgets('confirmar la resuelve y muestra solución y fecha', (
      tester,
    ) async {
      final repo = FakeIncidenciasRepository()
        ..detalle = _incidencia()
        ..resuelta = _resuelta;
      await abrir(tester, repo);
      repo.detalle = _resuelta;
      await tocar(tester, 'resolver_boton');
      await escribir(tester, '  Cable cambiado  ');
      await tocar(tester, 'resolver_confirmar');

      expect(repo.resoluciones, [(5, 'Cable cambiado')]);
      expect(boton, findsNothing);
      expect(find.byKey(const Key('resolver_confirmacion')), findsOneWidget);
      expect(find.text('Resuelta'), findsOneWidget);
      expect(find.text('Cable cambiado'), findsOneWidget);
      expect(find.text('Resuelta el 03/12/2026 07:08'), findsOneWidget);
      expect(find.text('En atención → Resuelta'), findsOneWidget);
    });

    testWidgets('mientras se envía el botón queda bloqueado', (tester) async {
      final repo = _Lento()..detalle = _incidencia();
      await abrir(tester, repo);
      await tocar(tester, 'resolver_boton');
      await escribir(tester, 'Listo');
      await tester.tap(find.byKey(const Key('resolver_confirmar')));
      await tester.pump(const Duration(seconds: 1));

      expect(tester.widget<FilledButton>(boton).onPressed, isNull);
      repo.espera.complete(_resuelta);
      await tester.pumpAndSettle();
      expect(repo.resoluciones, [(5, 'Listo')]);
    });

    testWidgets('si otro técnico la tiene, avisa y deja de ofrecerla', (
      tester,
    ) async {
      final repo = FakeIncidenciasRepository()
        ..detalle = _incidencia()
        ..errorResolver = const ForbiddenException(
          'Solo el técnico asignado puede resolver la incidencia',
        );
      await abrir(tester, repo);
      repo.detalle = _incidencia(tecnicoId: 2);
      await tocar(tester, 'resolver_boton');
      await escribir(tester, 'Listo');
      await tocar(tester, 'resolver_confirmar');

      expect(
        find.text('Solo el técnico asignado puede resolver la incidencia'),
        findsOneWidget,
      );
      expect(find.text('Atiende: Persona 2'), findsOneWidget);
      expect(boton, findsNothing);
    });

    testWidgets('sin red avisa, conserva el texto y el reintento funciona', (
      tester,
    ) async {
      final repo = FakeIncidenciasRepository()
        ..detalle = _incidencia()
        ..errorResolver = const NetworkException()
        ..resuelta = _resuelta;
      await abrir(tester, repo);
      await tocar(tester, 'resolver_boton');
      await escribir(tester, 'Cable cambiado');
      await tocar(tester, 'resolver_confirmar');
      expect(find.byKey(const Key('acciones_aviso')), findsOneWidget);
      expect(boton, findsOneWidget);

      repo
        ..errorResolver = null
        ..detalle = _resuelta;
      await tocar(tester, 'resolver_boton');
      expect(find.text('Cable cambiado'), findsOneWidget);
      await tocar(tester, 'resolver_confirmar');
      expect(find.byKey(const Key('acciones_aviso')), findsNothing);
      expect(find.byKey(const Key('resolver_confirmacion')), findsOneWidget);
    });

    testWidgets('al tomarla puede resolverla de inmediato', (tester) async {
      final repo = FakeIncidenciasRepository()
        ..detalle = _incidencia(
          estado: EstadoIncidencia.pendiente,
          tecnicoId: null,
        )
        ..tomada = _incidencia();
      await abrir(tester, repo);
      expect(boton, findsNothing);
      repo.detalle = _incidencia();
      await tocar(tester, 'tomar_boton');
      await tocar(tester, 'tomar_confirmar');
      expect(find.byKey(const Key('tomar_boton')), findsNothing);
      expect(boton, findsOneWidget);
    });
  });
}

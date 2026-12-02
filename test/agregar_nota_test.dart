// HU-ST-06: la solución no se edita; después de resolver se agregan notas.
import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:scei_qr/core/errors/app_exception.dart';
import 'package:scei_qr/dominio/incidencia.dart';
import 'package:scei_qr/dominio/nota.dart';
import 'package:scei_qr/dominio/rol.dart';
import 'package:scei_qr/dominio/sesion.dart';
import 'package:scei_qr/features/auth/domain/usecases/cerrar_sesion_usecase.dart';
import 'package:scei_qr/features/auth/domain/usecases/login_usecase.dart';
import 'package:scei_qr/features/auth/domain/usecases/restore_session_usecase.dart';
import 'package:scei_qr/features/auth/presentation/providers/auth_provider.dart';
import 'package:scei_qr/features/incidencias/data/datasources/http_incidencias_data_source.dart';
import 'package:scei_qr/features/incidencias/data/models/incidencia_model.dart';
import 'package:scei_qr/features/incidencias/data/repositories/incidencias_repository_impl.dart';
import 'package:scei_qr/features/incidencias/domain/repositories/incidencias_repository.dart';
import 'package:scei_qr/features/incidencias/domain/usecases/agregar_nota_usecase.dart';
import 'package:scei_qr/features/incidencias/domain/usecases/obtener_detalle_reporte_usecase.dart';
import 'package:scei_qr/features/incidencias/domain/usecases/resolver_incidencia_usecase.dart';
import 'package:scei_qr/features/incidencias/domain/usecases/tomar_incidencia_usecase.dart';
import 'package:scei_qr/features/incidencias/presentation/providers/detalle_incidencia_provider.dart';
import 'package:scei_qr/features/incidencias/presentation/screens/detalle_incidencia_screen.dart';
import 'package:scei_qr/features/incidencias/presentation/screens/detalle_reporte_screen.dart';

import 'fakes_auth.dart';
import 'fakes_incidencias.dart';

final _fecha1 = DateTime(2026, 12, 3, 7, 8).toUtc();
final _fecha2 = DateTime(2026, 12, 4, 18, 30).toUtc();

Incidencia _incidencia({
  EstadoIncidencia estado = EstadoIncidencia.resuelta,
  int? tecnicoId = 1,
  List<NotaIncidencia> notas = const [],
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
  solucion: estado == EstadoIncidencia.resuelta ? 'Cable cambiado' : null,
  notas: notas,
);

final _conNota = _incidencia(
  notas: [
    NotaIncidencia(
      texto: 'Switch revisado',
      fecha: _fecha1,
      autor: 'Persona 2',
    ),
  ],
);

class _Lento extends FakeIncidenciasRepository {
  final Completer<Incidencia> espera = Completer();

  @override
  Future<Incidencia> agregarNota(
    int incidenciaId,
    String texto, {
    required String idempotencyKey,
  }) {
    notas.add((incidenciaId, texto, idempotencyKey));
    return espera.future;
  }
}

void main() {
  group('Nota.validar', () {
    for (final (texto, error) in [
      ('', 'Escribe la nota.'),
      ('  \n\t ', 'Escribe la nota.'),
      ('x' * 1001, 'La nota admite hasta 1000 caracteres.'),
      // Cada uno cuenta 7 para el servidor aunque se vea como uno.
      ('👨‍👩‍👧‍👦' * 143, 'La nota admite hasta 1000 caracteres.'),
      ('  ${'ñ' * 1000}  ', null),
      // Para el servidor son 1000, aunque Dart los guarde como 2000.
      ('😀' * 1000, null),
      ('Revisado', null),
    ]) {
      test('"${texto.length > 20 ? '${texto.length} car.' : texto}"', () {
        expect(Nota.validar(texto), error);
      });
    }

    test('el caso de uso no llama a la API con una inválida', () async {
      final repo = FakeIncidenciasRepository();
      await expectLater(
        AgregarNotaUseCase(repo)(5, '   ', idempotencyKey: 'k'),
        throwsA(isA<ValidationException>()),
      );
      expect(repo.notas, isEmpty);
    });

    test('el caso de uso envía la nota recortada con su clave', () async {
      final repo = FakeIncidenciasRepository()..conNota = _conNota;
      await AgregarNotaUseCase(repo)(5, '  Revisado \n', idempotencyKey: 'k1');
      expect(repo.notas, [(5, 'Revisado', 'k1')]);
    });
  });

  test('solo una resuelta admite notas', () {
    expect(_incidencia().admiteNotas, isTrue);
    expect(
      _incidencia(estado: EstadoIncidencia.enAtencion).admiteNotas,
      isFalse,
    );
    expect(
      _incidencia(
        estado: EstadoIncidencia.pendiente,
        tecnicoId: null,
      ).admiteNotas,
      isFalse,
    );
  });

  group('IncidenciaModel — notas', () {
    final base = {
      'id': 5,
      'folio': 'INC-2026-0005',
      'tipo': 'RED',
      'equipoId': 12,
      'reportadaPorId': 9,
      'descripcion': 'Sin red',
      'estado': 'RESUELTA',
      'creadaEn': '2026-12-01T10:30:00.000Z',
    };

    test('lee las notas en orden, con autor y fecha', () {
      final incidencia = IncidenciaModel.fromJson({
        ...base,
        'notas': [
          {
            'id': 1,
            'texto': 'Primera',
            'fecha': '2026-12-03T13:08:00.000Z',
            'autor': {'id': 2, 'username': 't2', 'fullName': ' Persona 2 '},
          },
          {
            'id': 2,
            'texto': 'Segunda',
            'fecha': '2026-12-05T00:30:00.000Z',
            'autor': null,
          },
        ],
      }).toEntity();

      expect(
        [for (final n in incidencia.notas) n.texto],
        ['Primera', 'Segunda'],
      );
      expect(incidencia.notas[0].autor, 'Persona 2');
      expect(incidencia.notas[0].fecha, DateTime.utc(2026, 12, 3, 13, 8));
      // La cuenta del autor se borró: la nota se conserva.
      expect(incidencia.notas[1].autor, isNull);
    });

    test('sin notas (listas y respuestas anteriores) queda vacía', () {
      expect(IncidenciaModel.fromJson(base).toEntity().notas, isEmpty);
    });

    test('una nota mal formada es una respuesta inválida', () {
      expect(
        () => IncidenciaModel.fromJson({
          ...base,
          'notas': ['x'],
        }),
        throwsFormatException,
      );
    });
  });

  group('HttpIncidenciasDataSource — HU-ST-06', () {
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

    final detalle = {
      'id': 5,
      'folio': 'INC-2026-0005',
      'tipo': 'RED',
      'equipoId': 12,
      'reportadaPorId': 9,
      'descripcion': 'Sin red',
      'estado': 'RESUELTA',
      'solucion': 'Cable',
      'creadaEn': '2026-12-01T10:30:00.000Z',
      'historial': <Object>[],
      'notas': [
        {
          'id': 1,
          'texto': 'Revisado ñ',
          'fecha': '2026-12-03T13:08:00.000Z',
          'autor': {'id': 1, 'username': 't1', 'fullName': 'Persona 1'},
        },
      ],
    };

    test('envía el texto y la clave, con la sesión', () async {
      final incidencia = await repo(detalle)
          .agregarNota(5, '  Revisado ñ  ', idempotencyKey: 'k1');

      expect(peticion.method, 'POST');
      expect(
        peticion.url.toString(),
        'http://localhost:3000/api/v1/incidencias/5/notas',
      );
      expect(peticion.headers['Authorization'], 'Bearer jwt-soporte');
      expect(peticion.headers['Content-Type'], startsWith('application/json'));
      expect(jsonDecode(peticion.body), {
        'texto': 'Revisado ñ',
        'idempotencyKey': 'k1',
      });
      expect(incidencia.solucion, 'Cable');
      expect([for (final n in incidencia.notas) n.texto], ['Revisado ñ']);
    });

    test('409 conserva el motivo del servidor', () async {
      await expectLater(
        repo({
          'message': 'Solo se pueden agregar notas a incidencias resueltas',
        }, status: 409).agregarNota(5, 'x', idempotencyKey: 'k'),
        throwsA(
          isA<ConflictException>().having(
            (e) => e.message,
            'mensaje',
            'Solo se pueden agregar notas a incidencias resueltas',
          ),
        ),
      );
    });

    for (final (status, tipo) in [
      (400, isA<ValidationException>()),
      (401, isA<AuthException>()),
      (403, isA<ForbiddenException>()),
      (404, isA<NotFoundException>()),
      (500, isA<ServerException>()),
    ]) {
      test('$status produce su error', () async {
        await expectLater(
          repo({
            'message': 'x',
          }, status: status).agregarNota(5, 'x', idempotencyKey: 'k'),
          throwsA(tipo),
        );
      });
    }

    test('una respuesta sin detalle válido es error del servidor', () async {
      await expectLater(
        repo({'ok': true}).agregarNota(5, 'x', idempotencyKey: 'k'),
        throwsA(isA<ServerException>()),
      );
    });
  });

  group('DetalleIncidenciaProvider — notas', () {
    DetalleIncidenciaProvider provider(IncidenciasRepository repo) =>
        DetalleIncidenciaProvider(
          incidenciaId: 5,
          obtenerDetalle: ObtenerDetalleReporteUseCase(repo),
          tomar: TomarIncidenciaUseCase(repo),
          resolver: ResolverIncidenciaUseCase(repo),
          agregarNota: AgregarNotaUseCase(repo),
        );

    test('sin texto avisa y no envía nada', () async {
      final repo = FakeIncidenciasRepository()..detalle = _incidencia();
      final p = provider(repo);
      await p.cargar();
      p.nota = '   ';
      await p.agregarNota();
      expect(p.aviso, 'Escribe la nota.');
      expect(p.notaAgregada, isFalse);
      expect(repo.notas, isEmpty);
    });

    test('al agregarla muestra el detalle y limpia el texto', () async {
      final repo = FakeIncidenciasRepository()
        ..detalle = _incidencia()
        ..conNota = _conNota;
      final p = provider(repo);
      await p.cargar();
      repo.detalle = _conNota;
      p.nota = ' Switch revisado ';
      await p.agregarNota();

      expect(p.notaAgregada, isTrue);
      expect(p.aviso, isNull);
      expect(p.nota, '');
      expect(p.datos, same(_conNota));
      expect(repo.notas.single.$2, 'Switch revisado');
      expect(repo.detallesPedidos, [5, 5]);
    });

    test('el reintento del mismo texto reusa la clave; otro no', () async {
      final repo = FakeIncidenciasRepository()
        ..detalle = _incidencia()
        ..errorNota = const NetworkException()
        ..conNota = _conNota;
      final p = provider(repo);
      await p.cargar();
      p.nota = 'Revisado';
      await p.agregarNota();
      expect(p.aviso, const NetworkException().message);
      expect(p.nota, 'Revisado');
      expect(p.notaAgregada, isFalse);
      expect(repo.detallesPedidos, [5]);

      // Espacios de más no cambian la nota.
      p.nota = ' Revisado ';
      await p.agregarNota();
      p.nota = 'Revisado otra vez';
      await p.agregarNota();
      final [primera, segunda, tercera] = repo.notas;
      expect(segunda.$3, primera.$3);
      expect(tercera.$3, isNot(primera.$3));

      repo.errorNota = null;
      p.nota = 'Revisado';
      await p.agregarNota();
      expect(repo.notas.last.$3, primera.$3);
      expect(p.notaAgregada, isTrue);
    });

    test('después de guardarla, la siguiente nota usa otra clave', () async {
      final repo = FakeIncidenciasRepository()
        ..detalle = _incidencia()
        ..conNota = _conNota;
      final p = provider(repo);
      await p.cargar();
      for (var i = 0; i < 2; i++) {
        p.nota = 'Igual';
        await p.agregarNota();
      }
      expect(repo.notas[0].$3, isNot(repo.notas[1].$3));
    });

    test('doble toque hace una sola petición', () async {
      final repo = _Lento()..detalle = _incidencia();
      final p = provider(repo);
      await p.cargar();
      p.nota = 'Listo';
      final primero = p.agregarNota();
      await p.agregarNota();
      await p.tomar();
      expect(p.agregandoNota, isTrue);
      expect(p.enviando, isTrue);
      repo.espera.complete(_conNota);
      await primero;
      expect(repo.notas, hasLength(1));
      expect(repo.tomadas, isEmpty);
      expect(p.enviando, isFalse);
      expect(p.agregandoNota, isFalse);
    });

    for (final error in [
      const ConflictException(
        'Solo se pueden agregar notas a incidencias resueltas',
      ),
      const NotFoundException('El reporte ya no existe.'),
      const ForbiddenException(),
    ]) {
      test('${error.runtimeType} avisa y muestra cómo quedó', () async {
        final otro = _incidencia(estado: EstadoIncidencia.enAtencion);
        final repo = FakeIncidenciasRepository()
          ..detalle = _incidencia()
          ..errorNota = error;
        final p = provider(repo);
        await p.cargar();
        repo.detalle = otro;
        p.nota = 'x';
        await p.agregarNota();
        expect(p.aviso, error.message);
        expect(p.datos, same(otro));
        expect(p.notaAgregada, isFalse);
        // El texto se conserva para no perderlo.
        expect(p.nota, 'x');
      });
    }

    test('un nuevo intento quita la confirmación anterior', () async {
      final repo = FakeIncidenciasRepository()
        ..detalle = _incidencia()
        ..conNota = _conNota;
      final p = provider(repo);
      await p.cargar();
      p.nota = 'Una';
      await p.agregarNota();
      expect(p.notaAgregada, isTrue);
      repo.errorNota = const NetworkException();
      p.nota = 'Dos';
      await p.agregarNota();
      expect(p.notaAgregada, isFalse);
    });
  });

  group('Pantallas', () {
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
                onPressed: () => Navigator.of(context).push(
                  rol == Rol.alumno
                      ? DetalleReporteScreen.ruta(_incidencia())
                      : DetalleIncidenciaScreen.ruta(_incidencia()),
                ),
                child: const Text('abrir'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('abrir'));
      await tester.pumpAndSettle();
    }

    final boton = find.byKey(const Key('nota_boton'));
    Future<void> tocar(WidgetTester tester, String key) async {
      await tester.tap(find.byKey(Key(key)));
      await tester.pumpAndSettle();
    }

    Future<void> escribir(WidgetTester tester, String texto) async {
      await tester.enterText(find.byKey(const Key('nota_texto')), texto);
      await tester.pump();
    }

    for (final (nombre, detalle, rol, usuario, visible) in [
      ('resuelta por mí', _incidencia(), Rol.soporteTecnico, 1, true),
      ('resuelta por otro técnico', _incidencia(), Rol.soporteTecnico, 2, true),
      (
        'en atención',
        _incidencia(estado: EstadoIncidencia.enAtencion),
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
      ('administrador', _incidencia(), Rol.administrador, 1, false),
      ('alumno', _incidencia(), Rol.alumno, 9, false),
    ]) {
      testWidgets('$nombre: ${visible ? 'puede' : 'no puede'} agregar notas', (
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

    for (final rol in [Rol.soporteTecnico, Rol.administrador, Rol.alumno]) {
      testWidgets('${rol.name} ve las notas en orden con autor y fecha', (
        tester,
      ) async {
        final repo = FakeIncidenciasRepository()
          ..detalle = _incidencia(
            notas: [
              NotaIncidencia(texto: 'Primera', fecha: _fecha1, autor: 'Ana'),
              NotaIncidencia(texto: 'Segunda', fecha: _fecha2),
            ],
          );
        await abrir(tester, repo, rol: rol, usuario: 9);

        expect(find.byKey(const Key('detalle_notas')), findsOneWidget);
        expect(find.text('Cable cambiado'), findsOneWidget);
        final primera = find.byKey(const Key('detalle_nota_0'));
        final segunda = find.byKey(const Key('detalle_nota_1'));
        expect(
          find.descendant(of: primera, matching: find.text('Primera')),
          findsOneWidget,
        );
        expect(
          find.descendant(
            of: primera,
            matching: find.text('03/12/2026 07:08 · Ana'),
          ),
          findsOneWidget,
        );
        expect(
          find.descendant(of: segunda, matching: find.text('04/12/2026 18:30')),
          findsOneWidget,
        );
        expect(
          tester.getTopLeft(primera).dy,
          lessThan(tester.getTopLeft(segunda).dy),
        );
      });
    }

    testWidgets('sin notas no aparece la sección', (tester) async {
      await abrir(tester, FakeIncidenciasRepository()..detalle = _incidencia());
      expect(find.byKey(const Key('detalle_notas')), findsNothing);
    });

    testWidgets('sin texto no se envía y avisa', (tester) async {
      final repo = FakeIncidenciasRepository()..detalle = _incidencia();
      await abrir(tester, repo);
      await tocar(tester, 'nota_boton');
      await tocar(tester, 'nota_confirmar');
      expect(find.text('Escribe la nota.'), findsOneWidget);

      await escribir(tester, '   ');
      await tocar(tester, 'nota_confirmar');
      expect(find.text('Escribe la nota.'), findsOneWidget);
      expect(repo.notas, isEmpty);
    });

    testWidgets('cancelar no la envía y conserva lo escrito', (tester) async {
      final repo = FakeIncidenciasRepository()..detalle = _incidencia();
      await abrir(tester, repo);
      await tocar(tester, 'nota_boton');
      await escribir(tester, 'Switch revisado');
      await tocar(tester, 'nota_cancelar');
      expect(repo.notas, isEmpty);

      await tocar(tester, 'nota_boton');
      expect(find.text('Switch revisado'), findsOneWidget);
      await tester.tapAt(const Offset(5, 5));
      await tester.pumpAndSettle();
      expect(repo.notas, isEmpty);
    });

    testWidgets('confirmar la agrega y la muestra sin tocar la solución', (
      tester,
    ) async {
      final repo = FakeIncidenciasRepository()
        ..detalle = _incidencia()
        ..conNota = _conNota;
      await abrir(tester, repo, usuario: 2);
      repo.detalle = _conNota;
      await tocar(tester, 'nota_boton');
      await escribir(tester, '  Switch revisado  ');
      await tocar(tester, 'nota_confirmar');

      expect(repo.notas.single.$2, 'Switch revisado');
      expect(find.byKey(const Key('nota_confirmacion')), findsOneWidget);
      expect(find.text('Cable cambiado'), findsOneWidget);
      expect(find.text('Switch revisado'), findsOneWidget);
      // Se pueden agregar más.
      expect(boton, findsOneWidget);
      await tocar(tester, 'nota_boton');
      expect(
        tester
            .widget<TextField>(find.byKey(const Key('nota_texto')))
            .controller!
            .text,
        isEmpty,
      );
    });

    testWidgets('mientras se envía el botón queda bloqueado', (tester) async {
      final repo = _Lento()..detalle = _incidencia();
      await abrir(tester, repo);
      await tocar(tester, 'nota_boton');
      await escribir(tester, 'Listo');
      await tester.tap(find.byKey(const Key('nota_confirmar')));
      await tester.pump(const Duration(seconds: 1));

      expect(tester.widget<FilledButton>(boton).onPressed, isNull);
      repo.espera.complete(_conNota);
      await tester.pumpAndSettle();
      expect(repo.notas, hasLength(1));
      expect(tester.widget<FilledButton>(boton).onPressed, isNotNull);
    });

    testWidgets('sin red avisa, conserva el texto y el reintento no duplica', (
      tester,
    ) async {
      final repo = FakeIncidenciasRepository()
        ..detalle = _incidencia()
        ..errorNota = const NetworkException()
        ..conNota = _conNota;
      await abrir(tester, repo);
      await tocar(tester, 'nota_boton');
      await escribir(tester, 'Switch revisado');
      await tocar(tester, 'nota_confirmar');
      expect(find.byKey(const Key('acciones_aviso')), findsOneWidget);
      expect(find.byKey(const Key('nota_confirmacion')), findsNothing);

      repo
        ..errorNota = null
        ..detalle = _conNota;
      await tocar(tester, 'nota_boton');
      expect(find.text('Switch revisado'), findsOneWidget);
      await tocar(tester, 'nota_confirmar');
      expect(find.byKey(const Key('acciones_aviso')), findsNothing);
      expect(find.byKey(const Key('nota_confirmacion')), findsOneWidget);
      expect(repo.notas[0].$3, repo.notas[1].$3);
    });

    testWidgets('al resolverla puede agregar una nota enseguida', (
      tester,
    ) async {
      final repo = FakeIncidenciasRepository()
        ..detalle = _incidencia(estado: EstadoIncidencia.enAtencion)
        ..resuelta = _incidencia();
      await abrir(tester, repo);
      expect(boton, findsNothing);
      repo.detalle = _incidencia();
      await tocar(tester, 'resolver_boton');
      await tester.enterText(
        find.byKey(const Key('resolver_solucion')),
        'Cable cambiado',
      );
      await tocar(tester, 'resolver_confirmar');
      expect(find.byKey(const Key('resolver_confirmacion')), findsOneWidget);
      expect(boton, findsOneWidget);
    });
  });
}

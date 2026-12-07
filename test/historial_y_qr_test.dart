// HU-ST-07 (historial del técnico) y HU-ST-09 (consulta rápida por QR).
import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:scei_qr/core/errors/app_exception.dart';
import 'package:scei_qr/dominio/equipo.dart';
import 'package:scei_qr/dominio/equipo_en_sitio.dart';
import 'package:scei_qr/dominio/filtro_incidencias.dart';
import 'package:scei_qr/dominio/incidencia.dart';
import 'package:scei_qr/dominio/rol.dart';
import 'package:scei_qr/dominio/sesion.dart';
import 'package:scei_qr/features/auth/domain/usecases/cerrar_sesion_usecase.dart';
import 'package:scei_qr/features/auth/domain/usecases/login_usecase.dart';
import 'package:scei_qr/features/auth/domain/usecases/restore_session_usecase.dart';
import 'package:scei_qr/features/auth/presentation/providers/auth_provider.dart';
import 'package:scei_qr/features/auth/presentation/screens/home_screen.dart';
import 'package:scei_qr/features/equipos/domain/repositories/equipos_repository.dart';
import 'package:scei_qr/features/equipos/domain/usecases/validar_qr_usecase.dart';
import 'package:scei_qr/features/escaneo/domain/permiso_camara.dart';
import 'package:scei_qr/features/escaneo/presentation/screens/escanear_qr_screen.dart';
import 'package:scei_qr/features/incidencias/data/datasources/http_incidencias_data_source.dart';
import 'package:scei_qr/features/incidencias/data/models/incidencia_model.dart';
import 'package:scei_qr/features/incidencias/data/repositories/incidencias_repository_impl.dart';
import 'package:scei_qr/features/incidencias/domain/repositories/incidencias_repository.dart';
import 'package:scei_qr/features/incidencias/domain/usecases/consultar_equipo_en_sitio_usecase.dart';
import 'package:scei_qr/features/incidencias/domain/usecases/tomar_incidencia_usecase.dart';
import 'package:scei_qr/features/incidencias/presentation/providers/equipo_en_sitio_provider.dart';
import 'package:scei_qr/features/incidencias/presentation/screens/equipo_en_sitio_screen.dart';

import 'fakes_auth.dart';
import 'fakes_incidencias.dart';

final _resuelta = DateTime(2026, 12, 3, 7, 8).toUtc();

Incidencia _incidencia(
  int id, {
  EstadoIncidencia estado = EstadoIncidencia.resuelta,
  int? tecnicoId = 1,
  String? solucion = 'Cable cambiado',
  DateTime? resueltaEn,
}) => Incidencia(
  id: id,
  folio: 'INC-2026-${id.toString().padLeft(4, '0')}',
  equipoId: 12,
  alumnoId: 9,
  tipo: TipoProblema.red,
  descripcion: 'Sin red $id',
  estado: estado,
  fechaReporte: DateTime(2026, 12, 1, 9, 5).toUtc(),
  equipoIdentificador: 'LAB-PC-001',
  laboratorio: 'Lab A',
  tecnicoId: tecnicoId,
  tecnicoNombre: tecnicoId == null ? null : 'Persona $tecnicoId',
  solucion: estado == EstadoIncidencia.resuelta ? solucion : null,
  resueltaEn: estado == EstadoIncidencia.resuelta
      ? resueltaEn ?? _resuelta
      : null,
);

const _equipo = Equipo(
  id: 12,
  identificador: 'LAB-PC-001',
  nombre: 'PC de la fila A',
  ubicacion: 'Fila A, Mesa 3',
  laboratorio: 'Lab A',
  activo: true,
);

final _pendiente = _incidencia(
  7,
  estado: EstadoIncidencia.pendiente,
  tecnicoId: null,
);
final _ajena = _incidencia(
  8,
  estado: EstadoIncidencia.enAtencion,
  tecnicoId: 2,
);
final _tomada = _incidencia(7, estado: EstadoIncidencia.enAtencion);

/// Devuelve lo de cada sección y registra los filtros.
class _PorSeccion extends FakeIncidenciasRepository {
  _PorSeccion({this.historial = const []});

  List<Incidencia> historial;

  @override
  Future<List<Incidencia>> listarIncidencias(FiltroIncidencias filtro) async {
    filtros.add(filtro);
    final fallo = errorConsulta;
    if (fallo != null) throw fallo;
    if (!filtro.historial) return const [];
    final buscado = filtro.busqueda;
    return buscado == null
        ? historial
        : [
            for (final i in historial)
              if (i.folio.contains(buscado)) i,
          ];
  }
}

class _Lento extends FakeIncidenciasRepository {
  final Completer<Incidencia> espera = Completer();

  @override
  Future<Incidencia> tomarIncidencia(int incidenciaId) {
    tomadas.add(incidenciaId);
    return espera.future;
  }
}

class _Equipos implements EquiposRepository {
  _Equipos(this.equipo);

  final Equipo equipo;

  @override
  Future<Equipo> resolverQr(String qrToken) async => equipo;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Permiso implements PermisoCamara {
  @override
  Future<bool> estaConcedido() async => true;

  @override
  Future<bool> solicitar() async => true;

  @override
  Future<bool> abrirAjustes() async => true;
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
  group('FiltroIncidencias — HU-ST-07', () {
    test('la búsqueda se recorta y vacía es sin búsqueda', () {
      const base = FiltroIncidencias(seccion: SeccionIncidencias.historial);
      expect(base.conBusqueda('  INC-2026-0005 ').busqueda, 'INC-2026-0005');
      expect(base.conBusqueda('   ').busqueda, isNull);
      expect(base.conBusqueda(null).busqueda, isNull);
      expect(base.conBusqueda('x').vacio, isFalse);
      expect(base.vacio, isTrue);
    });

    test('cambiar un filtro conserva la sección y la búsqueda', () {
      final filtro = const FiltroIncidencias(
        seccion: SeccionIncidencias.historial,
      ).conBusqueda('PC');
      for (final otro in [
        filtro.conLaboratorio('Lab A'),
        filtro.conFechas(DateTime(2026, 12), DateTime(2026, 12, 2)),
        filtro.conEstado(null),
      ]) {
        expect(otro.historial, isTrue);
        expect(otro.busqueda, 'PC');
      }
      expect(
        filtro.conBusqueda(null).conLaboratorio('Lab A').laboratorio,
        'Lab A',
      );
    });
  });

  group('Incidencia — fecha de resolución', () {
    test('usa la del servidor; sin ella, la del historial', () {
      expect(_incidencia(1).fechaResolucion, _resuelta);
      final otra = DateTime.utc(2026, 1, 2);
      final sinDato = Incidencia(
        id: 1,
        folio: 'INC-2026-0001',
        equipoId: 1,
        alumnoId: 1,
        tipo: TipoProblema.red,
        descripcion: 'x',
        estado: EstadoIncidencia.resuelta,
        fechaReporte: DateTime.utc(2026),
        historial: [
          CambioEstado(
            anterior: EstadoIncidencia.enAtencion,
            nuevo: EstadoIncidencia.resuelta,
            fecha: otra,
          ),
        ],
      );
      expect(sinDato.fechaResolucion, otra);
    });

    test('el modelo lee resueltaEn', () {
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
      expect(
        IncidenciaModel.fromJson({
          ...base,
          'resueltaEn': '2026-12-03T13:08:00.000Z',
        }).toEntity().resueltaEn,
        DateTime.utc(2026, 12, 3, 13, 8),
      );
      expect(IncidenciaModel.fromJson(base).toEntity().resueltaEn, isNull);
    });
  });

  group('HttpIncidenciasDataSource — HU-ST-07 y HU-ST-09', () {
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

    test('el historial pide mis resueltas por fecha de resolución', () async {
      final filtro = const FiltroIncidencias(
        seccion: SeccionIncidencias.historial,
      ).conBusqueda('PC-01').conLaboratorio('Lab A');
      await repo(<Object>[]).listarIncidencias(filtro);

      expect(peticion.url.path, '/api/v1/incidencias');
      expect(peticion.url.queryParameters, {
        'asignadas': 'mias',
        'estado': 'RESUELTA',
        'fechaDe': 'resolucion',
        'laboratorio': 'Lab A',
        'q': 'PC-01',
      });
    });

    test('el historial ignora un estado elegido antes', () async {
      final filtro = const FiltroIncidencias(
        seccion: SeccionIncidencias.historial,
      ).conEstado(EstadoIncidencia.pendiente);
      await repo(<Object>[]).listarIncidencias(filtro);
      expect(peticion.url.queryParameters['estado'], 'RESUELTA');
    });

    test('las fechas del historial son días locales completos', () async {
      final filtro = const FiltroIncidencias(
        seccion: SeccionIncidencias.historial,
      ).conFechas(DateTime(2026, 12, 1), DateTime(2026, 12, 3));
      await repo(<Object>[]).listarIncidencias(filtro);
      expect(
        peticion.url.queryParameters['desde'],
        DateTime(2026, 12, 1).toUtc().toIso8601String(),
      );
      expect(
        peticion.url.queryParameters['hasta'],
        DateTime(2026, 12, 4).toUtc().toIso8601String(),
      );
    });

    test('Todas no se limita a mis incidencias', () async {
      await repo(<Object>[])
          .listarIncidencias(const FiltroIncidencias().conBusqueda('5'));
      expect(peticion.url.queryParameters, {'q': '5'});
    });

    test('el QR trae el equipo y sus abiertas en una consulta', () async {
      final resultado = await repo({
        'equipo': {
          'id': 12,
          'codigo': 'LAB-PC-001',
          'nombre': 'PC A',
          'ubicacion': 'Fila A',
          'laboratorio': 'Lab A',
          'activo': true,
        },
        'incidencias': [
          {
            'id': 7,
            'folio': 'INC-2026-0007',
            'tipo': 'RED',
            'equipoId': 12,
            'reportadaPorId': 9,
            'descripcion': 'Sin red',
            'estado': 'PENDIENTE',
            'creadaEn': '2026-12-01T10:30:00.000Z',
          },
        ],
      }).consultarPorQr('token con/espacio');

      expect(peticion.method, 'GET');
      expect(
        peticion.url.toString(),
        'http://localhost:3000/api/v1/incidencias/qr/token%20con%2Fespacio',
      );
      expect(peticion.headers['Authorization'], 'Bearer jwt-soporte');
      expect(resultado.equipo.identificador, 'LAB-PC-001');
      expect(resultado.equipo.laboratorio, 'Lab A');
      expect([for (final i in resultado.abiertas) i.folio], ['INC-2026-0007']);
    });

    test('QR inválido conserva el motivo del servidor', () async {
      await expectLater(
        repo({
          'message': 'QR no válido o equipo inactivo',
        }, status: 404).consultarPorQr('x'),
        throwsA(
          isA<NotFoundException>().having(
            (e) => e.message,
            'mensaje',
            'QR no válido o equipo inactivo',
          ),
        ),
      );
    });

    for (final (status, tipo) in [
      (401, isA<AuthException>()),
      (403, isA<ForbiddenException>()),
      (500, isA<ServerException>()),
    ]) {
      test('QR: $status produce su error', () async {
        await expectLater(
          repo({'message': 'x'}, status: status).consultarPorQr('x'),
          throwsA(tipo),
        );
      });
    }

    test('QR: una respuesta mal formada es error del servidor', () async {
      await expectLater(
        repo({'equipo': null}).consultarPorQr('x'),
        throwsA(isA<ServerException>()),
      );
    });

    test('el caso de uso recorta el token', () async {
      final fake = FakeIncidenciasRepository()
        ..enSitio = const EquipoEnSitio(equipo: _equipo, abiertas: []);
      await ConsultarEquipoEnSitioUseCase(fake)('  tok \n');
      expect(fake.qrConsultados, ['tok']);
    });
  });

  group('EquipoEnSitioProvider', () {
    EquipoEnSitioProvider provider(FakeIncidenciasRepository repo) =>
        EquipoEnSitioProvider(
          qrToken: 'tok',
          consultar: ConsultarEquipoEnSitioUseCase(repo),
          tomar: TomarIncidenciaUseCase(repo),
        );

    test('al tomarla avisa y consulta cómo quedó', () async {
      final repo = FakeIncidenciasRepository()
        ..enSitio = EquipoEnSitio(equipo: _equipo, abiertas: [_pendiente])
        ..tomada = _tomada;
      final p = provider(repo);
      await p.cargar();
      repo.enSitio = EquipoEnSitio(equipo: _equipo, abiertas: [_tomada]);
      await p.tomar(7);

      expect(repo.tomadas, [7]);
      expect(p.tomada, 7);
      expect(p.aviso, isNull);
      expect(p.datos!.abiertas.single.tecnicoId, 1);
      expect(repo.qrConsultados, ['tok', 'tok']);
    });

    test('doble toque hace una sola petición', () async {
      final repo = _Lento()
        ..enSitio = EquipoEnSitio(equipo: _equipo, abiertas: [_pendiente]);
      final p = provider(repo);
      await p.cargar();
      final primero = p.tomar(7);
      await p.tomar(7);
      expect(p.enviando, isTrue);
      expect(p.tomando, 7);
      repo.espera.complete(_tomada);
      await primero;
      expect(repo.tomadas, [7]);
      expect(p.enviando, isFalse);
    });

    test('sin red avisa y no vuelve a consultar', () async {
      final repo = FakeIncidenciasRepository()
        ..enSitio = EquipoEnSitio(equipo: _equipo, abiertas: [_pendiente])
        ..errorTomar = const NetworkException();
      final p = provider(repo);
      await p.cargar();
      await p.tomar(7);
      expect(p.aviso, const NetworkException().message);
      expect(p.tomada, isNull);
      expect(repo.qrConsultados, ['tok']);
    });

    test('si otro la tomó, avisa y muestra cómo quedó', () async {
      final repo = FakeIncidenciasRepository()
        ..enSitio = EquipoEnSitio(equipo: _equipo, abiertas: [_pendiente])
        ..errorTomar = const ConflictException(
          'La incidencia ya la tomó Persona 2',
        );
      final p = provider(repo);
      await p.cargar();
      repo.enSitio = EquipoEnSitio(equipo: _equipo, abiertas: [_ajena]);
      await p.tomar(7);
      expect(p.aviso, 'La incidencia ya la tomó Persona 2');
      expect(p.tomada, isNull);
      expect(p.datos!.abiertas.single.id, 8);
    });

    test('un nuevo intento quita la confirmación anterior', () async {
      final repo = FakeIncidenciasRepository()
        ..enSitio = EquipoEnSitio(equipo: _equipo, abiertas: [_pendiente])
        ..tomada = _tomada;
      final p = provider(repo);
      await p.cargar();
      await p.tomar(7);
      repo.errorTomar = const NetworkException();
      await p.tomar(7);
      expect(p.tomada, isNull);
    });
  });

  Future<AuthProvider> montar(
    WidgetTester tester,
    FakeIncidenciasRepository repo,
    Widget home, {
    Rol rol = Rol.soporteTecnico,
    EquiposRepository? equipos,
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
          Provider<EquiposRepository>.value(
            value: equipos ?? _Equipos(_equipo),
          ),
          ChangeNotifierProvider.value(value: auth),
        ],
        child: MaterialApp(home: home),
      ),
    );
    await tester.pumpAndSettle();
    return auth;
  }

  Future<void> tocar(WidgetTester tester, String key) async {
    await tester.tap(find.byKey(Key(key)));
    await tester.pumpAndSettle();
  }

  group('Pestaña Historial', () {
    testWidgets('muestra mis resueltas con fecha, equipo y solución', (
      tester,
    ) async {
      final repo = _PorSeccion(
        historial: [_incidencia(5, solucion: 'Se cambió el cable de red')],
      );
      await montar(tester, repo, const HomeScreen());
      await tocar(tester, 'bandeja_historial');

      expect(repo.filtros.last.historial, isTrue);
      expect(find.text('INC-2026-0005'), findsOneWidget);
      expect(find.text('Equipo: LAB-PC-001'), findsOneWidget);
      expect(find.text('Resuelta: 03/12/2026 07:08'), findsOneWidget);
      expect(find.text('Solución: Se cambió el cable de red'), findsOneWidget);
      // Ya están resueltas: no se filtra por estado.
      expect(
        find.byKey(const Key('incidencias_filtro_estado')).hitTestable(),
        findsNothing,
      );
      await abrirFiltros(tester);
      expect(find.textContaining('Resueltas: '), findsOneWidget);
    });

    testWidgets('la solución larga se recorta', (tester) async {
      final repo = _PorSeccion(
        historial: [_incidencia(5, solucion: 'Muy larga ' * 80)],
      );
      await montar(tester, repo, const HomeScreen());
      await tocar(tester, 'bandeja_historial');
      final texto = tester.widget<Text>(
        find.byKey(const ValueKey('historial_solucion_5')),
      );
      expect(texto.maxLines, 2);
      expect(texto.overflow, TextOverflow.ellipsis);
    });

    testWidgets('buscar envía el texto y quitarla vuelve a todo', (
      tester,
    ) async {
      final repo = _PorSeccion(historial: [_incidencia(5), _incidencia(6)]);
      await montar(tester, repo, const HomeScreen());
      await tocar(tester, 'bandeja_historial');
      expect(find.text('INC-2026-0006'), findsOneWidget);

      await tester.enterText(
        find.byKey(const Key('historial_buscar')),
        '  0005 ',
      );
      await tester.testTextInput.receiveAction(TextInputAction.search);
      await tester.pumpAndSettle();
      expect(repo.filtros.last.busqueda, '0005');
      expect(find.text('INC-2026-0006'), findsNothing);
      expect(find.text('INC-2026-0005'), findsOneWidget);

      await tocar(tester, 'historial_buscar_limpiar');
      expect(repo.filtros.last.busqueda, isNull);
      expect(find.text('INC-2026-0006'), findsOneWidget);
    });

    testWidgets('sin resultados se explica y Limpiar vacía la búsqueda', (
      tester,
    ) async {
      final repo = _PorSeccion(historial: [_incidencia(5)]);
      await montar(tester, repo, const HomeScreen());
      await tocar(tester, 'bandeja_historial');
      await tester.enterText(find.byKey(const Key('historial_buscar')), 'nada');
      await tester.testTextInput.receiveAction(TextInputAction.search);
      await tester.pumpAndSettle();
      expect(
        find.byKey(const Key('incidencias_sin_resultados')),
        findsOneWidget,
      );

      await tester.tap(find.text('Limpiar filtros'));
      await tester.pumpAndSettle();
      expect(repo.filtros.last.busqueda, isNull);
      expect(repo.filtros.last.historial, isTrue);
      final campo = tester.widget<TextField>(
        find.byKey(const Key('historial_buscar')),
      );
      expect(campo.controller!.text, isEmpty);
      expect(find.text('INC-2026-0005'), findsOneWidget);
    });

    testWidgets('sin resueltas muestra su propio aviso', (tester) async {
      await montar(tester, _PorSeccion(), const HomeScreen());
      await tocar(tester, 'bandeja_historial');
      expect(find.byKey(const Key('historial_vacio')), findsOneWidget);
    });

    testWidgets('al tocar una se abre su detalle completo', (tester) async {
      final detalle = Incidencia(
        id: 5,
        folio: 'INC-2026-0005',
        equipoId: 12,
        alumnoId: 9,
        tipo: TipoProblema.red,
        descripcion: 'Sin red',
        estado: EstadoIncidencia.resuelta,
        fechaReporte: DateTime(2026, 12, 1, 9, 5).toUtc(),
        solucion: 'Cable cambiado',
        tecnicoId: 1,
        notas: [NotaIncidencia(texto: 'Switch revisado', fecha: _resuelta)],
      );
      final repo = _PorSeccion(historial: [_incidencia(5)])..detalle = detalle;
      await montar(tester, repo, const HomeScreen());
      await tocar(tester, 'bandeja_historial');
      await tester.tap(find.text('INC-2026-0005'));
      await tester.pumpAndSettle();

      expect(repo.detallesPedidos, [5]);
      expect(find.byKey(const Key('detalle_reporte_solucion')), findsOneWidget);
      expect(find.text('Switch revisado'), findsOneWidget);
    });
  });

  group('Escaneo en sitio', () {
    testWidgets('soporte tiene el botón de escanear', (tester) async {
      await montar(tester, _PorSeccion(), const HomeScreen());
      expect(find.byKey(const Key('soporte_escanear_qr')), findsOneWidget);
    });

    testWidgets('el escáner de soporte lleva a las incidencias del equipo', (
      tester,
    ) async {
      final repo = FakeIncidenciasRepository()
        ..enSitio = EquipoEnSitio(equipo: _equipo, abiertas: [_pendiente]);
      void Function(String)? detectar;
      await montar(
        tester,
        repo,
        EscanearQrScreen(
          validarQrUseCase: ValidarQrUseCase(_Equipos(_equipo)),
          permisoCamara: _Permiso(),
          camaraBuilder: (context, alDetectar) {
            detectar = alDetectar;
            return const SizedBox(key: Key('camara_fake'));
          },
          modoSoporte: true,
        ),
      );
      detectar!('tok-1');
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('escaneo_confirmar_uso')), findsNothing);
      expect(
        find.byKey(const Key('escaneo_reportar_incidencia')),
        findsNothing,
      );
      await tocar(tester, 'escaneo_ver_incidencias');
      expect(repo.qrConsultados, ['tok-1']);
      expect(find.byKey(const Key('en_sitio_equipo')), findsOneWidget);
      expect(find.text('INC-2026-0007'), findsOneWidget);
    });

    Widget pantalla() =>
        const EquipoEnSitioScreen(qrToken: 'tok', equipo: _equipo);

    testWidgets('muestra el equipo y solo ofrece tomar las pendientes', (
      tester,
    ) async {
      final repo = FakeIncidenciasRepository()
        ..enSitio = EquipoEnSitio(
          equipo: _equipo,
          abiertas: [_pendiente, _ajena],
        );
      await montar(tester, repo, pantalla());

      expect(find.text('LAB-PC-001'), findsWidgets);
      expect(find.text('Laboratorio: Lab A'), findsOneWidget);
      expect(find.text('Ubicación: Fila A, Mesa 3'), findsOneWidget);
      expect(find.byKey(const ValueKey('en_sitio_tomar_7')), findsOneWidget);
      expect(find.byKey(const ValueKey('en_sitio_tomar_8')), findsNothing);
      expect(find.text('Atiende: Persona 2'), findsOneWidget);
    });

    testWidgets('cancelar no la toma; confirmar sí', (tester) async {
      final repo = FakeIncidenciasRepository()
        ..enSitio = EquipoEnSitio(equipo: _equipo, abiertas: [_pendiente])
        ..tomada = _tomada;
      await montar(tester, repo, pantalla());
      await tocar(tester, 'en_sitio_tomar_7');
      await tocar(tester, 'en_sitio_tomar_cancelar');
      expect(repo.tomadas, isEmpty);

      repo.enSitio = EquipoEnSitio(equipo: _equipo, abiertas: [_tomada]);
      await tocar(tester, 'en_sitio_tomar_7');
      await tocar(tester, 'en_sitio_tomar_confirmar');
      expect(repo.tomadas, [7]);
      expect(find.byKey(const Key('en_sitio_tomada')), findsOneWidget);
      expect(find.byKey(const ValueKey('en_sitio_tomar_7')), findsNothing);
      expect(find.text('Atiende: Persona 1'), findsOneWidget);
    });

    testWidgets('mientras se toma los botones quedan bloqueados', (
      tester,
    ) async {
      final otra = _incidencia(
        9,
        estado: EstadoIncidencia.pendiente,
        tecnicoId: null,
      );
      final repo = _Lento()
        ..enSitio = EquipoEnSitio(
          equipo: _equipo,
          abiertas: [_pendiente, otra],
        );
      await montar(tester, repo, pantalla());
      await tocar(tester, 'en_sitio_tomar_7');
      await tester.tap(find.byKey(const Key('en_sitio_tomar_confirmar')));
      await tester.pump(const Duration(seconds: 1));

      for (final id in [7, 9]) {
        expect(
          tester
              .widget<ButtonStyleButton>(
                find.byKey(ValueKey('en_sitio_tomar_$id')),
              )
              .onPressed,
          isNull,
        );
      }
      repo.espera.complete(_tomada);
      await tester.pumpAndSettle();
      expect(repo.tomadas, [7]);
    });

    testWidgets('si otro la tomó, avisa y la deja de ofrecer', (tester) async {
      final repo = FakeIncidenciasRepository()
        ..enSitio = EquipoEnSitio(equipo: _equipo, abiertas: [_pendiente])
        ..errorTomar = const ConflictException(
          'La incidencia ya la tomó Persona 2',
        );
      await montar(tester, repo, pantalla());
      repo.enSitio = EquipoEnSitio(
        equipo: _equipo,
        abiertas: [
          _incidencia(7, estado: EstadoIncidencia.enAtencion, tecnicoId: 2),
        ],
      );
      await tocar(tester, 'en_sitio_tomar_7');
      await tocar(tester, 'en_sitio_tomar_confirmar');

      expect(find.text('La incidencia ya la tomó Persona 2'), findsOneWidget);
      expect(find.byKey(const ValueKey('en_sitio_tomar_7')), findsNothing);
    });

    testWidgets('sin abiertas lo dice', (tester) async {
      final repo = FakeIncidenciasRepository()
        ..enSitio = const EquipoEnSitio(equipo: _equipo, abiertas: []);
      await montar(tester, repo, pantalla());
      expect(find.byKey(const Key('en_sitio_sin_abiertas')), findsOneWidget);
    });

    testWidgets('QR inválido o sin red muestra el error y permite reintentar', (
      tester,
    ) async {
      final repo = FakeIncidenciasRepository()
        ..errorQr = const NotFoundException('QR no válido o equipo inactivo');
      await montar(tester, repo, pantalla());
      expect(find.text('QR no válido o equipo inactivo'), findsOneWidget);

      repo
        ..errorQr = null
        ..enSitio = EquipoEnSitio(equipo: _equipo, abiertas: [_pendiente]);
      await tester.tap(find.text('Reintentar'));
      await tester.pumpAndSettle();
      expect(find.text('INC-2026-0007'), findsOneWidget);
    });

    testWidgets('al tocar una se abre su detalle y al volver se actualiza', (
      tester,
    ) async {
      final repo = FakeIncidenciasRepository()
        ..enSitio = EquipoEnSitio(equipo: _equipo, abiertas: [_pendiente])
        ..detalle = _pendiente;
      await montar(tester, repo, pantalla());
      await tester.tap(find.text('INC-2026-0007'));
      await tester.pumpAndSettle();
      expect(repo.detallesPedidos, [7]);

      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(repo.qrConsultados, ['tok', 'tok']);
    });

    testWidgets('el administrador no entra a la consulta en sitio', (
      tester,
    ) async {
      final repo = FakeIncidenciasRepository()
        ..enSitio = EquipoEnSitio(equipo: _equipo, abiertas: [_pendiente]);
      await montar(
        tester,
        repo,
        Builder(
          builder: (context) => TextButton(
            onPressed: () =>
                Navigator.of(context)
                    .push(EquipoEnSitioScreen.ruta('tok', _equipo)),
            child: const Text('abrir'),
          ),
        ),
        rol: Rol.administrador,
      );
      await tester.tap(find.text('abrir'));
      await tester.pumpAndSettle();
      expect(repo.qrConsultados, isEmpty);
      expect(find.byKey(const Key('en_sitio_equipo')), findsNothing);
    });
  });
}

// HU-AD-10: estadísticas del administrador por periodo.
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:scei_qr/core/errors/app_exception.dart';
import 'package:scei_qr/dominio/estadisticas.dart';
import 'package:scei_qr/dominio/periodo_estadisticas.dart';
import 'package:scei_qr/dominio/rol.dart';
import 'package:scei_qr/dominio/sesion.dart';
import 'package:scei_qr/features/auth/domain/usecases/cerrar_sesion_usecase.dart';
import 'package:scei_qr/features/auth/domain/usecases/login_usecase.dart';
import 'package:scei_qr/features/auth/domain/usecases/restore_session_usecase.dart';
import 'package:scei_qr/features/auth/presentation/providers/auth_provider.dart';
import 'package:scei_qr/features/auth/presentation/screens/home_screen.dart';
import 'package:scei_qr/features/estadisticas/data/datasources/http_estadisticas_data_source.dart';
import 'package:scei_qr/features/estadisticas/data/models/dashboard_model.dart';
import 'package:scei_qr/features/estadisticas/data/repositories/estadisticas_repository_impl.dart';
import 'package:scei_qr/features/estadisticas/domain/repositories/estadisticas_repository.dart';
import 'package:scei_qr/features/estadisticas/domain/usecases/consultar_dashboard_usecase.dart';
import 'package:scei_qr/features/estadisticas/presentation/providers/estadisticas_provider.dart';
import 'package:scei_qr/features/estadisticas/presentation/screens/estadisticas_screen.dart';
import 'package:scei_qr/features/incidencias/presentation/widgets/filtros_incidencias.dart'
    show SelectorRango;

import 'fakes_auth.dart';

/// Hora fija de las pruebas, en hora local.
final _ahora = DateTime(2026, 3, 3, 15, 30);

Map<String, dynamic> _equipoJson(
  int id, {
  String? lab = 'Lab 1',
  bool? activo,
}) => {
  'id': id,
  'codigo': 'PC-$id',
  'nombre': 'Equipo $id',
  'laboratorio': lab,
  'activo': ?activo,
};

Map<String, dynamic> _json() => {
  'desde': '2026-02-02T06:00:00.000Z',
  'hasta': '2026-03-04T06:00:00.000Z',
  'incidencias': {
    'total': 14,
    'pendientes': 7,
    'enAtencion': 3,
    'resueltas': 4,
    'porLaboratorio': [
      {
        'laboratorio': 'Lab 1',
        'total': 8,
        'pendientes': 4,
        'enAtencion': 1,
        'resueltas': 3,
      },
      {
        'laboratorio': null,
        'total': 4,
        'pendientes': 2,
        'enAtencion': 1,
        'resueltas': 1,
      },
      {
        'laboratorio': '  ',
        'total': 2,
        'pendientes': 1,
        'enAtencion': 1,
        'resueltas': 0,
      },
    ],
    'resolucion': {'promedioSegundos': 12000, 'resueltas': 4},
    'equiposConMas': [
      {'equipo': _equipoJson(1), 'total': 4},
      {'equipo': _equipoJson(5, lab: null, activo: false), 'total': 1},
    ],
  },
  'usos': {
    'total': 11,
    'enCurso': 1,
    'segundos': 452 * 60,
    'equiposMasUsados': [
      {'equipo': _equipoJson(3, activo: true), 'total': 3, 'segundos': 1800},
      {'equipo': _equipoJson(4), 'total': 1, 'segundos': 0},
    ],
  },
};

Dashboard _dashboard() => dashboardDesdeJson(_json());

class _Repo implements EstadisticasRepository {
  _Repo([this.respuesta]);

  Dashboard? respuesta;
  Object? error;
  final List<PeriodoEstadisticas> periodos = [];

  @override
  Future<Dashboard> consultar(PeriodoEstadisticas periodo) async {
    periodos.add(periodo);
    final fallo = error;
    if (fallo != null) throw fallo;
    return respuesta ?? _dashboard();
  }
}

void main() {
  group('PeriodoEstadisticas', () {
    PeriodoEstadisticas de(TipoPeriodo tipo, [DateTime? ahora]) =>
        PeriodoEstadisticas.de(tipo, ahora ?? _ahora);

    test('cada periodo termina al empezar mañana', () {
      final manana = DateTime(2026, 3, 4);
      expect(de(TipoPeriodo.hoy).desde, DateTime(2026, 3, 3));
      expect(de(TipoPeriodo.semana).desde, DateTime(2026, 2, 25));
      expect(de(TipoPeriodo.treintaDias).desde, DateTime(2026, 2, 2));
      expect(de(TipoPeriodo.esteMes).desde, DateTime(2026, 3));
      for (final tipo in TipoPeriodo.values) {
        expect(de(tipo).hasta, manana, reason: '$tipo');
        expect(de(tipo).tipo, tipo);
      }
    });

    test('los días cuentan bien al cambiar de mes y de año', () {
      final enero = DateTime(2026, 1, 2, 9);
      expect(de(TipoPeriodo.semana, enero).desde, DateTime(2025, 12, 27));
      expect(de(TipoPeriodo.treintaDias, enero).desde, DateTime(2025, 12, 4));
      expect(
        de(TipoPeriodo.hoy, DateTime(2026, 12, 31, 23)).hasta,
        DateTime(2027),
      );
    });

    test('por defecto, los últimos 30 días', () {
      final p = PeriodoEstadisticas.inicial(_ahora);
      expect(p.tipo, TipoPeriodo.treintaDias);
      expect(p.desde, DateTime(2026, 2, 2));
    });

    test('personalizado: días completos, en cualquier orden', () {
      final p = PeriodoEstadisticas.personalizado(
        DateTime(2026, 2, 28, 18),
        DateTime(2026, 2, 10, 7),
      );
      expect(p.tipo, TipoPeriodo.personalizado);
      expect(p.desde, DateTime(2026, 2, 10));
      expect(p.hasta, DateTime(2026, 3, 1));
      expect(p.ultimoDia, DateTime(2026, 2, 28));
      expect(p.rango, '10/02/2026 – 28/02/2026');
    });

    test('un solo día se muestra una vez', () {
      expect(de(TipoPeriodo.hoy).rango, '03/03/2026');
      expect(de(TipoPeriodo.semana).rango, '25/02/2026 – 03/03/2026');
      expect(TipoPeriodo.values.map((t) => t.etiqueta), [
        'Hoy',
        '7 días',
        '30 días',
        'Este mes',
        'Personalizado',
      ]);
    });
  });

  group('Formato', () {
    test('duraciones con días', () {
      expect(formatearDuracion(Duration.zero), '0 min');
      expect(formatearDuracion(const Duration(minutes: 59)), '59 min');
      expect(formatearDuracion(const Duration(hours: 3)), '3 h');
      expect(formatearDuracion(const Duration(minutes: 200)), '3 h 20 min');
      expect(formatearDuracion(const Duration(hours: 24)), '1 d');
      expect(
        formatearDuracion(const Duration(hours: 52, minutes: 5)),
        '2 d 4 h',
      );
      expect(formatearDuracion(const Duration(minutes: -3)), '0 min');
    });

    test('horas de uso sin días', () {
      expect(formatearHoras(const Duration(minutes: 45)), '45 min');
      expect(formatearHoras(const Duration(hours: 3)), '3 h');
      expect(formatearHoras(const Duration(minutes: 7530)), '125 h 30 min');
      expect(formatearHoras(const Duration(minutes: -1)), '0 min');
    });

    test('conteo de estados', () {
      const c = ConteoEstados(pendientes: 2, enAtencion: 3, resueltas: 4);
      expect((c.total, c.abiertas), (9, 5));
      expect(ConteoEstados.cero.total, 0);
    });
  });

  group('dashboardDesdeJson', () {
    test('lee todo el dashboard', () {
      final d = _dashboard();
      expect(
        (
          d.incidencias.pendientes,
          d.incidencias.enAtencion,
          d.incidencias.resueltas,
        ),
        (7, 3, 4),
      );
      expect(d.porLaboratorio.map((f) => f.laboratorio), ['Lab 1', null, null]);
      expect(d.porLaboratorio.first.conteo.total, 8);
      expect(d.promedioResolucion, const Duration(seconds: 12000));
      expect(d.resueltasConTiempo, 4);
      final top = d.equiposConMasIncidencias;
      expect(top.map((f) => (f.equipo.codigo, f.total)), [
        ('PC-1', 4),
        ('PC-5', 1),
      ]);
      expect(top.first.equipo.activo, isTrue);
      expect(top.last.equipo.activo, isFalse);
      expect(top.last.equipo.laboratorio, isNull);
      expect((d.usos, d.usosEnCurso), (11, 1));
      expect(d.tiempoDeUso, const Duration(minutes: 452));
      expect(d.equiposMasUsados.first.tiempo, const Duration(minutes: 30));
      expect(d.equiposMasUsados.first.usos, 3);
      expect(d.equiposMasUsados.first.equipo.nombre, 'Equipo 3');
      expect(d.vacio, isFalse);
    });

    test('sin resueltas no hay promedio', () {
      final json = _json();
      (json['incidencias'] as Map)['resolucion'] = {
        'promedioSegundos': null,
        'resueltas': 0,
      };
      expect(dashboardDesdeJson(json).promedioResolucion, isNull);
    });

    test('vacío sin incidencias ni usos', () {
      expect(const Dashboard(incidencias: ConteoEstados.cero).vacio, isTrue);
      expect(
        const Dashboard(incidencias: ConteoEstados.cero, usos: 1).vacio,
        isFalse,
      );
      expect(
        const Dashboard(
          incidencias: ConteoEstados(
            pendientes: 0,
            enAtencion: 1,
            resueltas: 0,
          ),
        ).vacio,
        isFalse,
      );
    });

    final rotos = <String, void Function(Map<String, dynamic>)>{
      'sin incidencias': (j) => j.remove('incidencias'),
      'sin usos': (j) => j.remove('usos'),
      'conteo de texto': (j) => (j['incidencias'] as Map)['pendientes'] = '7',
      'conteo negativo': (j) => (j['usos'] as Map)['total'] = -1,
      'promedio de texto': (j) =>
          ((j['incidencias'] as Map)['resolucion'] as Map)['promedioSegundos'] =
              'x',
      'laboratorios no lista': (j) =>
          (j['incidencias'] as Map)['porLaboratorio'] = {},
      'equipo sin código': (j) =>
          (((j['usos'] as Map)['equiposMasUsados'] as List).first
              as Map)['equipo'] = {
            'id': 1,
            'nombre': 'x',
          },
      'segundos faltantes': (j) =>
          (((j['usos'] as Map)['equiposMasUsados'] as List).first as Map)
              .remove('segundos'),
    };
    for (final MapEntry(key: nombre, value: romper) in rotos.entries) {
      test('mal formado: $nombre', () {
        final json = jsonDecode(jsonEncode(_json())) as Map<String, dynamic>;
        romper(json);
        expect(() => dashboardDesdeJson(json), throwsFormatException);
      });
    }
  });

  group('HttpEstadisticasDataSource', () {
    late http.Request peticion;

    EstadisticasRepositoryImpl repo(
      Object? cuerpo, {
      int status = 200,
      String? token = 'jwt-admin',
      bool falla = false,
    }) => EstadisticasRepositoryImpl(
      HttpEstadisticasDataSource(
        baseUrl: 'http://localhost:3000/api/v1/',
        tokenProvider: () async => token,
        client: MockClient((r) async {
          peticion = r;
          if (falla) throw http.ClientException('sin red');
          return http.Response.bytes(
            utf8.encode(cuerpo is String ? cuerpo : jsonEncode(cuerpo)),
            status,
            headers: {'content-type': 'application/json'},
          );
        }),
      ),
    );

    final periodo = PeriodoEstadisticas.de(TipoPeriodo.semana, _ahora);

    test('pide el periodo en UTC con la sesión', () async {
      final d = await repo(_json()).consultar(periodo);
      expect(peticion.method, 'GET');
      expect(peticion.url.path, '/api/v1/reportes/dashboard');
      expect(peticion.headers['Authorization'], 'Bearer jwt-admin');
      expect(peticion.url.queryParameters, {
        'desde': DateTime(2026, 2, 25).toUtc().toIso8601String(),
        'hasta': DateTime(2026, 3, 4).toUtc().toIso8601String(),
      });
      expect(d.usos, 11);
    });

    test('400 conserva el motivo del servidor', () async {
      await expectLater(
        repo({
          'message': 'El rango de fechas no es válido',
        }, status: 400).consultar(periodo),
        throwsA(
          isA<ValidationException>().having(
            (e) => e.message,
            'mensaje',
            'El rango de fechas no es válido',
          ),
        ),
      );
      await expectLater(
        repo('', status: 422).consultar(periodo),
        throwsA(
          isA<ValidationException>().having(
            (e) => e.message,
            'mensaje',
            'El periodo elegido no es válido.',
          ),
        ),
      );
    });

    test('403 explica que es solo del administrador', () async {
      await expectLater(
        repo({}, status: 403).consultar(periodo),
        throwsA(
          isA<ForbiddenException>().having(
            (e) => e.message,
            'mensaje',
            'Solo el administrador consulta las estadísticas.',
          ),
        ),
      );
    });

    for (final (nombre, status, cuerpo, tipo) in [
      ('401', 401, <String, Object>{}, isA<AuthException>()),
      ('500', 500, <String, Object>{}, isA<ServerException>()),
      ('lista', 200, <Object>[], isA<ServerException>()),
      ('json roto', 200, '{', isA<ServerException>()),
      ('incompleto', 200, {'incidencias': {}}, isA<ServerException>()),
    ]) {
      test('$nombre produce su error', () async {
        await expectLater(
          repo(cuerpo, status: status).consultar(periodo),
          throwsA(tipo),
        );
      });
    }

    test('sin red', () async {
      await expectLater(
        repo(null, falla: true).consultar(periodo),
        throwsA(isA<NetworkException>()),
      );
    });

    test('sin sesión no pide nada', () async {
      var pedido = false;
      final ds = HttpEstadisticasDataSource(
        baseUrl: 'http://localhost:3000/api/v1',
        tokenProvider: () async => '',
        client: MockClient((_) async {
          pedido = true;
          return http.Response('{}', 200);
        }),
      );
      await expectLater(ds.dashboard(periodo), throwsA(isA<AuthException>()));
      expect(pedido, isFalse);
    });
  });

  group('EstadisticasProvider', () {
    test('empieza con 30 días y cambia de periodo', () async {
      final repo = _Repo();
      final p = EstadisticasProvider(
        consultar: ConsultarDashboardUseCase(repo),
        reloj: () => _ahora,
      );
      await p.cargar();
      expect(repo.periodos.single.tipo, TipoPeriodo.treintaDias);
      await p.elegir(TipoPeriodo.hoy);
      expect(repo.periodos.last.desde, DateTime(2026, 3, 3));
      await p.elegirRango(DateTime(2026, 1, 5), DateTime(2026, 1, 9));
      expect(repo.periodos.last.desde, DateTime(2026, 1, 5));
      expect(p.periodo.tipo, TipoPeriodo.personalizado);
    });

    test(
      'actualizar recalcula los relativos y conserva el personalizado',
      () async {
        final repo = _Repo();
        var ahora = _ahora;
        final p = EstadisticasProvider(
          consultar: ConsultarDashboardUseCase(repo),
          reloj: () => ahora,
        );
        await p.elegir(TipoPeriodo.hoy);
        ahora = DateTime(2026, 3, 4, 8);
        await p.cargar();
        expect(repo.periodos.last.desde, DateTime(2026, 3, 4));
        await p.elegirRango(DateTime(2026, 1, 5), DateTime(2026, 1, 9));
        ahora = DateTime(2026, 3, 9);
        await p.cargar();
        expect(repo.periodos.last.desde, DateTime(2026, 1, 5));
        expect(repo.periodos.last.hasta, DateTime(2026, 1, 10));
      },
    );

    test('cambiar de periodo retira los datos anteriores', () async {
      final repo = _Repo();
      final p = EstadisticasProvider(
        consultar: ConsultarDashboardUseCase(repo),
        reloj: () => _ahora,
      );
      await p.cargar();
      repo.error = const NetworkException();
      await p.elegir(TipoPeriodo.semana);
      expect(p.datos, isNull);
      expect(p.status.name, 'error');
    });
  });

  Future<void> montar(
    WidgetTester tester,
    _Repo repo,
    Widget home, {
    Rol rol = Rol.administrador,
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
          Provider<EstadisticasRepository>.value(value: repo),
          ChangeNotifierProvider.value(value: auth),
        ],
        child: MaterialApp(home: home),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> tocar(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder);
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  Widget pantalla({SelectorRango? selectorRango}) => EstadisticasScreen(
    reloj: () => _ahora,
    selectorRango: selectorRango ?? (_, _) async => null,
  );

  Finder enTarjeta(String clave, String texto) => find.descendant(
    of: find.byKey(ValueKey('estadisticas_tarjeta_$clave')),
    matching: find.text(texto),
  );

  double ancho(WidgetTester tester, String clave) => tester
      .widget<FractionallySizedBox>(
        find.byKey(ValueKey('estadisticas_barra_$clave')),
      )
      .widthFactor!;

  group('Pantalla', () {
    testWidgets('el administrador la abre desde su menú', (tester) async {
      final repo = _Repo();
      await montar(tester, repo, const HomeScreen());
      await tocar(tester, find.text('Consultar estadísticas'));
      expect(find.text('Estadísticas'), findsOneWidget);
      expect(repo.periodos, hasLength(1));
    });

    testWidgets('soporte no puede entrar', (tester) async {
      final repo = _Repo();
      await montar(
        tester,
        repo,
        Builder(
          builder: (context) => TextButton(
            onPressed: () =>
                Navigator.of(context).push(EstadisticasScreen.ruta()),
            child: const Text('abrir'),
          ),
        ),
        rol: Rol.soporteTecnico,
      );
      await tocar(tester, find.text('abrir'));
      expect(repo.periodos, isEmpty);
    });

    testWidgets('tarjetas con los totales del periodo', (tester) async {
      await montar(tester, _Repo(), pantalla());
      expect(find.text('02/02/2026 – 03/03/2026'), findsOneWidget);
      expect(enTarjeta('incidencias', '14'), findsOneWidget);
      expect(enTarjeta('abiertas', '10'), findsOneWidget);
      expect(enTarjeta('resueltas', '4'), findsOneWidget);
      expect(enTarjeta('promedio', '3 h 20 min'), findsOneWidget);
      expect(enTarjeta('promedio', '4 resueltas'), findsOneWidget);
      expect(enTarjeta('usos', '11'), findsOneWidget);
      expect(enTarjeta('usos', '1 en curso'), findsOneWidget);
      expect(enTarjeta('tiempo_uso', '7 h 32 min'), findsOneWidget);
    });

    testWidgets('sin resueltas ni usos en curso', (tester) async {
      final json = _json();
      (json['incidencias'] as Map)['resolucion'] = {
        'promedioSegundos': null,
        'resueltas': 0,
      };
      (json['usos'] as Map)['enCurso'] = 0;
      await montar(tester, _Repo(dashboardDesdeJson(json)), pantalla());
      expect(enTarjeta('promedio', '—'), findsOneWidget);
      expect(
        enTarjeta('promedio', 'Sin incidencias resueltas'),
        findsOneWidget,
      );
      expect(find.textContaining('en curso'), findsNothing);
    });

    testWidgets('una sola resuelta en singular', (tester) async {
      final json = _json();
      (json['incidencias'] as Map)['resolucion'] = {
        'promedioSegundos': 60,
        'resueltas': 1,
      };
      await montar(tester, _Repo(dashboardDesdeJson(json)), pantalla());
      expect(enTarjeta('promedio', '1 resuelta'), findsOneWidget);
    });

    testWidgets('barras por estado proporcionales al mayor', (tester) async {
      await montar(tester, _Repo(), pantalla());
      expect(ancho(tester, 'estado_pendientes'), 1);
      expect(ancho(tester, 'estado_en_atencion'), closeTo(3 / 7, 1e-9));
      expect(ancho(tester, 'estado_resueltas'), closeTo(4 / 7, 1e-9));
      expect(
        tester
            .widget<Text>(
              find.byKey(
                const ValueKey('estadisticas_valor_estado_en_atencion'),
              ),
            )
            .data,
        '3',
      );
    });

    testWidgets('el mayor puede ser cualquier estado', (tester) async {
      await montar(
        tester,
        _Repo(
          const Dashboard(
            incidencias: ConteoEstados(
              pendientes: 1,
              enAtencion: 2,
              resueltas: 4,
            ),
          ),
        ),
        pantalla(),
      );
      expect(ancho(tester, 'estado_pendientes'), 0.25);
      expect(ancho(tester, 'estado_en_atencion'), 0.5);
      expect(ancho(tester, 'estado_resueltas'), 1);
    });

    testWidgets('sin incidencias las barras quedan vacías', (tester) async {
      await montar(
        tester,
        _Repo(const Dashboard(incidencias: ConteoEstados.cero, usos: 2)),
        pantalla(),
      );
      expect(ancho(tester, 'estado_pendientes'), 0);
      expect(find.text('Sin incidencias en este periodo'), findsNWidgets(2));
      expect(find.text('Sin usos en este periodo'), findsOneWidget);
    });

    testWidgets('laboratorios en orden, con su desglose', (tester) async {
      await montar(tester, _Repo(), pantalla());
      Finder en(int i, String texto) => find.descendant(
        of: find.byKey(ValueKey('estadisticas_laboratorio_$i')),
        matching: find.text(texto),
      );
      expect(en(0, 'Lab 1'), findsOneWidget);
      expect(en(0, '8 en total'), findsOneWidget);
      expect(
        en(0, '4 pendientes · 1 en atención · 3 resueltas'),
        findsOneWidget,
      );
      expect(en(1, 'Sin laboratorio'), findsOneWidget);
      expect(en(2, '2 en total'), findsOneWidget);
      expect(
        en(2, '1 pendiente · 1 en atención · 0 resueltas'),
        findsOneWidget,
      );
      double barra(int i) => tester
          .widget<FractionallySizedBox>(
            find.descendant(
              of: find.byKey(ValueKey('estadisticas_laboratorio_$i')),
              matching: find.byType(FractionallySizedBox),
            ),
          )
          .widthFactor!;
      expect(barra(0), 1);
      expect(barra(1), 0.5);
      expect(barra(2), 0.25);
      // Sin el segmento de resueltas cuando no hay.
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('estadisticas_laboratorio_2')),
          matching: find.byType(ColoredBox),
        ),
        findsNWidgets(2),
      );
      // Cada segmento se dibuja con el alto de la barra.
      for (final segmento in tester.renderObjectList<RenderBox>(
        find.descendant(
          of: find.byKey(const ValueKey('estadisticas_laboratorio_0')),
          matching: find.byType(ColoredBox),
        ),
      )) {
        expect(segmento.size.height, 16);
      }
    });

    testWidgets('equipos con más incidencias y más usados', (tester) async {
      await montar(tester, _Repo(), pantalla());
      Finder en(String clave, String texto) => find.descendant(
        of: find.byKey(ValueKey(clave)),
        matching: find.text(texto),
      );
      expect(en('estadisticas_mas_incidencias_1', 'PC-1'), findsOneWidget);
      expect(
        en('estadisticas_mas_incidencias_1', '4 incidencias'),
        findsOneWidget,
      );
      expect(
        en('estadisticas_mas_incidencias_1', 'Equipo 1 · Lab 1'),
        findsOneWidget,
      );
      expect(
        en('estadisticas_mas_incidencias_5', '1 incidencia'),
        findsOneWidget,
      );
      expect(
        en(
          'estadisticas_mas_incidencias_5',
          'Equipo 5 · Sin laboratorio · Dado de baja',
        ),
        findsOneWidget,
      );
      expect(en('estadisticas_mas_incidencias_5', '2'), findsOneWidget);
      expect(
        en('estadisticas_mas_usados_3', '3 usos · 30 min'),
        findsOneWidget,
      );
      expect(en('estadisticas_mas_usados_4', '1 uso · 0 min'), findsOneWidget);
    });

    testWidgets('sin datos en el periodo', (tester) async {
      await montar(
        tester,
        _Repo(const Dashboard(incidencias: ConteoEstados.cero)),
        pantalla(),
      );
      expect(find.byKey(const Key('estadisticas_vacio')), findsOneWidget);
      expect(
        find.byKey(const ValueKey('estadisticas_tarjeta_usos')),
        findsNothing,
      );
    });

    testWidgets('cambiar de periodo vuelve a consultar', (tester) async {
      final repo = _Repo();
      await montar(tester, repo, pantalla());
      ChoiceChip chip(TipoPeriodo tipo) => tester.widget<ChoiceChip>(
        find.byKey(ValueKey('estadisticas_periodo_${tipo.name}')),
      );
      expect(chip(TipoPeriodo.treintaDias).selected, isTrue);

      await tocar(
        tester,
        find.byKey(const ValueKey('estadisticas_periodo_hoy')),
      );
      expect(repo.periodos.last.tipo, TipoPeriodo.hoy);
      expect(chip(TipoPeriodo.hoy).selected, isTrue);
      expect(chip(TipoPeriodo.treintaDias).selected, isFalse);
      expect(find.text('03/03/2026'), findsOneWidget);

      await tocar(
        tester,
        find.byKey(const ValueKey('estadisticas_periodo_esteMes')),
      );
      expect(repo.periodos.last.desde, DateTime(2026, 3));
      await tocar(
        tester,
        find.byKey(const ValueKey('estadisticas_periodo_semana')),
      );
      expect(repo.periodos.last.desde, DateTime(2026, 2, 25));
    });

    testWidgets('personalizado: elegir y cancelar', (tester) async {
      final repo = _Repo();
      DateTimeRange? respuesta = DateTimeRange(
        start: DateTime(2026, 1, 10),
        end: DateTime(2026, 1, 20),
      );
      DateTimeRange? recibido;
      await montar(
        tester,
        repo,
        pantalla(
          selectorRango: (_, actual) async {
            recibido = actual;
            return respuesta;
          },
        ),
      );
      await tocar(
        tester,
        find.byKey(const ValueKey('estadisticas_periodo_personalizado')),
      );
      // Empieza con el periodo que se está viendo.
      expect(recibido!.start, DateTime(2026, 2, 2));
      expect(recibido!.end, DateTime(2026, 3, 3));
      expect(repo.periodos.last.tipo, TipoPeriodo.personalizado);
      expect(repo.periodos.last.hasta, DateTime(2026, 1, 21));
      expect(find.text('10/01/2026 – 20/01/2026'), findsOneWidget);

      final antes = repo.periodos.length;
      respuesta = null;
      await tocar(
        tester,
        find.byKey(const ValueKey('estadisticas_periodo_personalizado')),
      );
      expect(repo.periodos, hasLength(antes));
      expect(find.text('10/01/2026 – 20/01/2026'), findsOneWidget);
    });

    testWidgets('error: reintentar; al actualizar conserva los datos', (
      tester,
    ) async {
      final repo = _Repo()..error = const NetworkException();
      await montar(tester, repo, pantalla());
      expect(find.byKey(const Key('estadisticas_error')), findsOneWidget);

      repo.error = null;
      await tocar(tester, find.byKey(const Key('estadisticas_reintentar')));
      expect(enTarjeta('incidencias', '14'), findsOneWidget);

      repo.error = const NetworkException();
      await tester.fling(find.byType(ListView), const Offset(0, 800), 1500);
      await tester.pumpAndSettle();
      expect(enTarjeta('incidencias', '14'), findsOneWidget);
      expect(
        find.byKey(const Key('estadisticas_error_banner')),
        findsOneWidget,
      );
    });
  });
}

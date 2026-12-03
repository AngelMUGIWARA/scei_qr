// HU-AD-11: exportar a PDF o CSV lo filtrado, con la fecha de generación.
import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:scei_qr/core/compartir/compartir_archivo.dart';
import 'package:scei_qr/core/errors/app_exception.dart';
import 'package:scei_qr/dominio/exportacion.dart';
import 'package:scei_qr/dominio/filtro_historial_uso.dart';
import 'package:scei_qr/dominio/filtro_supervision.dart';
import 'package:scei_qr/dominio/incidencia.dart';
import 'package:scei_qr/dominio/rol.dart';
import 'package:scei_qr/dominio/sesion.dart';
import 'package:scei_qr/features/auth/domain/usecases/cerrar_sesion_usecase.dart';
import 'package:scei_qr/features/auth/domain/usecases/login_usecase.dart';
import 'package:scei_qr/features/auth/domain/usecases/restore_session_usecase.dart';
import 'package:scei_qr/features/auth/presentation/providers/auth_provider.dart';
import 'package:scei_qr/features/auth/presentation/screens/home_screen.dart';
import 'package:scei_qr/features/exportacion/data/http_exportacion_repository.dart';
import 'package:scei_qr/features/exportacion/domain/usecases/exportar_usecases.dart';
import 'package:scei_qr/features/exportacion/presentation/screens/exportar_reportes_screen.dart';
import 'package:scei_qr/features/exportacion/presentation/widgets/boton_exportar.dart';
import 'package:scei_qr/features/incidencias/data/datasources/http_incidencias_data_source.dart';
import 'package:scei_qr/features/usos/data/datasources/http_usos_data_source.dart';

import 'fakes_auth.dart';
import 'fakes_exportacion.dart';

const _base = 'https://api.test/api/v1';

void main() {
  group('Parámetros compartidos con la tabla', () {
    test('historial: filtros, orden y días locales, sin página', () {
      final filtro = FiltroHistorialUso(
        desde: DateTime(2026, 3, 1, 15),
        hasta: DateTime(2026, 3, 9),
        laboratorio: 'Lab A',
        equipoId: 7,
        alumno: 'ana',
        orden: ColumnaUso.duracion,
        descendente: false,
        pagina: 3,
      );
      expect(parametrosHistorialUso(filtro), {
        'desde': DateTime(2026, 3, 1).toUtc().toIso8601String(),
        'hasta': DateTime(2026, 3, 10).toUtc().toIso8601String(),
        'laboratorio': 'Lab A',
        'equipoId': '7',
        'alumno': 'ana',
        'orden': 'duracion',
        'dir': 'asc',
      });
      expect(parametrosHistorialUso(const FiltroHistorialUso()), {
        'orden': 'inicio',
        'dir': 'desc',
      });
    });

    test('supervisión: filtros y orden; sin orden no manda dirección', () {
      final filtro = FiltroSupervision(
        estado: EstadoIncidencia.enAtencion,
        laboratorio: 'Lab B',
        tecnicoId: 4,
        atrasadas: true,
        desde: DateTime(2026, 3, 1),
        hasta: DateTime(2026, 3, 1),
        orden: ColumnaIncidencia.antiguedad,
        descendente: true,
        pagina: 2,
      );
      expect(parametrosSupervision(filtro), {
        'estado': 'EN_ATENCION',
        'laboratorio': 'Lab B',
        'tecnicoId': '4',
        'atrasadas': 'true',
        'desde': DateTime(2026, 3, 1).toUtc().toIso8601String(),
        'hasta': DateTime(2026, 3, 2).toUtc().toIso8601String(),
        'orden': 'antiguedad',
        'dir': 'desc',
      });
      expect(parametrosSupervision(const FiltroSupervision(sinAsignar: true)), {
        'sinAsignar': 'true',
      });
    });
  });

  group('HttpExportacionRepository', () {
    late http.Request pedido;

    HttpExportacionRepository repo(
      http.Response respuesta, {
      String? token = 'jwt',
    }) => HttpExportacionRepository(
      baseUrl: '$_base/',
      tokenProvider: () async => token,
      client: MockClient((request) async {
        pedido = request;
        return respuesta;
      }),
    );

    http.Response archivo({
      Map<String, String> headers = const {
        'content-type': 'application/pdf',
        'content-disposition':
            'attachment; filename="historial-uso-2026-12-03-1015.pdf"',
      },
    }) => http.Response.bytes([37, 80, 68, 70], 200, headers: headers);

    test('historial: ruta, filtros, formato, zona y token', () async {
      final r = await repo(archivo()).exportarHistorialUso(
        const FiltroHistorialUso(laboratorio: 'Lab A', pagina: 4),
        FormatoExportacion.pdf,
        zonaMinutos: -360,
      );
      expect(pedido.method, 'GET');
      expect(pedido.url.path, '/api/v1/usos/historial/exportar');
      expect(pedido.url.queryParameters, {
        'laboratorio': 'Lab A',
        'orden': 'inicio',
        'dir': 'desc',
        'formato': 'pdf',
        'zona': '-360',
      });
      expect(pedido.headers['Authorization'], 'Bearer jwt');
      expect(r.bytes, [37, 80, 68, 70]);
      expect(r.nombre, 'historial-uso-2026-12-03-1015.pdf');
      expect(r.tipo, 'application/pdf');
    });

    test('supervisión: ruta, parámetros y tipo del servidor', () async {
      final r =
          await repo(
            archivo(headers: const {'content-type': 'text/csv; charset=utf-8'}),
          ).exportarSupervision(
            const FiltroSupervision(estado: EstadoIncidencia.pendiente),
            FormatoExportacion.csv,
            zonaMinutos: 330,
          );
      expect(pedido.url.path, '/api/v1/incidencias/supervision/exportar');
      expect(pedido.url.queryParameters, {
        'estado': 'PENDIENTE',
        'formato': 'csv',
        'zona': '330',
      });
      expect(r.tipo, 'text/csv; charset=utf-8');
    });

    test('sin nombre ni tipo del servidor usa los propios', () async {
      final r = await repo(archivo(headers: const {})).exportarSupervision(
        const FiltroSupervision(),
        FormatoExportacion.csv,
        zonaMinutos: 0,
      );
      expect(r.nombre, 'incidencias.csv');
      expect(r.tipo, 'text/csv');
      final excel = await repo(archivo(headers: const {})).exportarHistorialUso(
        const FiltroHistorialUso(),
        FormatoExportacion.xlsx,
        zonaMinutos: 0,
      );
      expect(pedido.url.queryParameters['formato'], 'xlsx');
      expect(excel.nombre, 'historial-uso.xlsx');
      expect(excel.tipo, FormatoExportacion.xlsx.tipo);
    });

    test('un nombre con ruta no se acepta', () async {
      final r =
          await repo(
            archivo(
              headers: const {
                'content-disposition': 'attachment; filename="../x.pdf"',
              },
            ),
          ).exportarHistorialUso(
            const FiltroHistorialUso(),
            FormatoExportacion.pdf,
            zonaMinutos: 0,
          );
      expect(r.nombre, 'historial-uso.pdf');
    });

    Future<Object?> fallo(http.Response respuesta, {String? token = 'jwt'}) =>
        repo(respuesta, token: token)
            .exportarHistorialUso(
              const FiltroHistorialUso(),
              FormatoExportacion.csv,
              zonaMinutos: 0,
            )
            .then<Object?>((_) => null, onError: (Object e) => e);

    test(
      '400 muestra el mensaje del servidor (demasiados registros)',
      () async {
        const mensaje =
            'Son demasiados registros (6000). Acota los filtros para exportar '
            'hasta 5000.';
        final e = await fallo(
          http.Response(jsonEncode({'message': mensaje}), 400),
        );
        expect(e, isA<ValidationException>());
        expect((e! as AppException).message, mensaje);
      },
    );

    test('422 con lista de mensajes los une', () async {
      final e = await fallo(
        http.Response(
          jsonEncode({
            'message': ['uno', 2, 'dos'],
          }),
          422,
        ),
      );
      expect((e! as ValidationException).message, 'uno dos');
    });

    test('400 sin mensaje legible usa uno genérico', () async {
      final e = await fallo(http.Response('<html>', 400));
      expect(
        (e! as ValidationException).message,
        'Revisa los filtros e inténtalo de nuevo.',
      );
    });

    test('401, 403, 500, vacío, red y sin sesión', () async {
      expect(await fallo(http.Response('', 401)), isA<AuthException>());
      final prohibido = await fallo(http.Response('', 403));
      expect(prohibido, isA<ForbiddenException>());
      expect(
        (prohibido! as AppException).message,
        'Solo el administrador exporta reportes.',
      );
      expect(await fallo(http.Response('', 500)), isA<ServerException>());
      expect(await fallo(http.Response('', 200)), isA<ServerException>());
      expect(await fallo(archivo(), token: null), isA<AuthException>());
      expect(await fallo(archivo(), token: ''), isA<AuthException>());
      final red = HttpExportacionRepository(
        baseUrl: _base,
        tokenProvider: () async => 'jwt',
        client: MockClient((_) async => throw http.ClientException('x')),
      );
      expect(
        await red
            .exportarHistorialUso(
              const FiltroHistorialUso(),
              FormatoExportacion.pdf,
              zonaMinutos: 0,
            )
            .then<Object?>((_) => null, onError: (Object e) => e),
        isA<NetworkException>(),
      );
    });

    test('espera hasta un minuto: el archivo puede ser grande', () {
      expect(HttpExportacionRepository.timeout, const Duration(seconds: 60));
    });
  });

  group('Casos de uso', () {
    test('mandan el desfase de la hora local del dispositivo', () async {
      final repo = FakeExportacion();
      final reloj = DateTime.now;
      const filtro = FiltroHistorialUso(laboratorio: 'Lab A');
      await ExportarHistorialUsoUseCase(repo, reloj: reloj)(
        filtro,
        FormatoExportacion.csv,
      );
      await ExportarSupervisionUseCase(repo, reloj: reloj)(
        const FiltroSupervision(),
        FormatoExportacion.pdf,
      );
      final zona = DateTime.now().timeZoneOffset.inMinutes;
      expect(repo.pedidos[0], (filtro, FormatoExportacion.csv, zona));
      expect(repo.pedidos[1].$2, FormatoExportacion.pdf);
      expect(repo.pedidos[1].$3, zona);
    });
  });

  group('Formato', () {
    test('valor de la API, etiqueta y tipo', () {
      expect(FormatoExportacion.pdf.valorApi, 'pdf');
      expect(FormatoExportacion.csv.valorApi, 'csv');
      expect(FormatoExportacion.pdf.tipo, 'application/pdf');
      expect(FormatoExportacion.csv.tipo, 'text/csv');
      expect(FormatoExportacion.csv.etiqueta, 'CSV');
      expect(FormatoExportacion.xlsx.valorApi, 'xlsx');
      expect(FormatoExportacion.xlsx.etiqueta, 'Excel');
      expect(
        FormatoExportacion.xlsx.tipo,
        'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
      );
      // Así se ofrecen en la hoja.
      expect(FormatoExportacion.values, [
        FormatoExportacion.pdf,
        FormatoExportacion.xlsx,
        FormatoExportacion.csv,
      ]);
    });
  });

  group('BotonExportar', () {
    late FakeCompartir compartir;
    late List<FormatoExportacion> pedidos;

    Future<void> montar(
      WidgetTester tester, {
      bool habilitado = true,
      Future<ArchivoExportado> Function(FormatoExportacion)? exportar,
    }) async {
      compartir = FakeCompartir();
      pedidos = [];
      await tester.pumpWidget(
        Provider<CompartirArchivo>.value(
          value: compartir,
          child: MaterialApp(
            home: Scaffold(
              appBar: AppBar(
                actions: [
                  BotonExportar(
                    prefijo: 'p',
                    habilitado: habilitado,
                    exportar:
                        exportar ??
                        (formato) async {
                          pedidos.add(formato);
                          return ArchivoExportado(
                            bytes: Uint8List(1),
                            nombre: 'r.${formato.valorApi}',
                            tipo: formato.tipo,
                          );
                        },
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    Future<void> elegir(WidgetTester tester, String formato) async {
      await tester.tap(find.byKey(const ValueKey('p_exportar')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(ValueKey('p_exportar_$formato')));
      await tester.pumpAndSettle();
    }

    testWidgets('pregunta el formato y comparte el archivo', (tester) async {
      await montar(tester);
      await tester.tap(find.byKey(const ValueKey('p_exportar')));
      await tester.pumpAndSettle();
      expect(find.text('Exportar lo filtrado'), findsOneWidget);
      expect(find.textContaining('no solo esta página'), findsOneWidget);
      expect(find.text('Excel'), findsOneWidget);
      expect(find.textContaining('Datos sin formato'), findsOneWidget);
      // PDF, Excel y CSV, en ese orden.
      final arriba = [
        for (final f in ['pdf', 'xlsx', 'csv'])
          tester.getTopLeft(find.byKey(ValueKey('p_exportar_$f'))).dy,
      ];
      expect(arriba, orderedEquals([...arriba]..sort()));
      await tester.tap(find.byKey(const ValueKey('p_exportar_csv')));
      await tester.pumpAndSettle();
      expect(pedidos, [FormatoExportacion.csv]);
      expect(compartir.archivos.single.nombre, 'r.csv');
      await elegir(tester, 'pdf');
      expect(pedidos.last, FormatoExportacion.pdf);
      expect(compartir.archivos.last.nombre, 'r.pdf');
      await elegir(tester, 'xlsx');
      expect(pedidos.last, FormatoExportacion.xlsx);
      expect(compartir.archivos.last.nombre, 'r.xlsx');
    });

    testWidgets('cerrar la hoja no exporta', (tester) async {
      await montar(tester);
      await tester.tap(find.byKey(const ValueKey('p_exportar')));
      await tester.pumpAndSettle();
      await tester.tapAt(const Offset(10, 10));
      await tester.pumpAndSettle();
      expect(pedidos, isEmpty);
      expect(compartir.archivos, isEmpty);
    });

    testWidgets('sin registros está deshabilitado', (tester) async {
      await montar(tester, habilitado: false);
      final boton = tester.widget<IconButton>(
        find.byKey(const ValueKey('p_exportar')),
      );
      expect(boton.onPressed, isNull);
      expect(boton.tooltip, 'Exportar a PDF o CSV');
    });

    testWidgets('mientras genera muestra el avance y no repite', (
      tester,
    ) async {
      final espera = Completer<ArchivoExportado>();
      await montar(tester, exportar: (_) => espera.future);
      await tester.tap(find.byKey(const ValueKey('p_exportar')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('p_exportar_pdf')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.byKey(const ValueKey('p_exportando')), findsOneWidget);
      expect(find.byKey(const ValueKey('p_exportar')), findsNothing);
      espera.complete(
        ArchivoExportado(bytes: Uint8List(1), nombre: 'x.pdf', tipo: 'a'),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('p_exportando')), findsNothing);
      expect(find.byKey(const ValueKey('p_exportar')), findsOneWidget);
      expect(compartir.archivos, hasLength(1));
    });

    testWidgets('un error del servidor se avisa con su mensaje', (
      tester,
    ) async {
      await montar(
        tester,
        exportar: (_) async =>
            throw const ValidationException('Son demasiados registros (9).'),
      );
      await elegir(tester, 'csv');
      expect(find.byKey(const ValueKey('p_exportar_error')), findsOneWidget);
      expect(find.text('Son demasiados registros (9).'), findsOneWidget);
      expect(compartir.archivos, isEmpty);
      expect(find.byKey(const ValueKey('p_exportar')), findsOneWidget);
    });

    testWidgets('un error inesperado o al compartir avisa genérico', (
      tester,
    ) async {
      await montar(tester);
      compartir.error = StateError('sin app');
      await elegir(tester, 'pdf');
      expect(
        find.text('No se pudo exportar. Inténtalo de nuevo.'),
        findsOneWidget,
      );
      expect(find.byKey(const ValueKey('p_exportar')), findsOneWidget);
    });
  });

  group('Pantalla Exportar reportes', () {
    Future<void> montar(WidgetTester tester, Rol rol) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final sesiones = FakeAuthRepository(
        alLogin: (usuario, _) async => Sesion(
          token: 'jwt',
          rol: rol,
          expiraEn: DateTime.now().add(const Duration(hours: 8)),
          usuarioId: 1,
          username: usuario,
          nombreCompleto: 'Persona',
        ),
      );
      final auth = AuthProvider(
        loginUseCase: LoginUseCase(sesiones),
        restoreSessionUseCase: RestoreSessionUseCase(sesiones),
        cerrarSesionUseCase: CerrarSesionUseCase(sesiones),
      );
      await auth.login('1', 'Password123!');
      await tester.pumpWidget(
        ChangeNotifierProvider.value(
          value: auth,
          child: MaterialApp(
            home: rol == Rol.administrador
                ? const HomeScreen()
                : Builder(
                    builder: (context) => TextButton(
                      onPressed: () =>
                          Navigator.of(context)
                              .push(ExportarReportesScreen.ruta()),
                      child: const Text('abrir'),
                    ),
                  ),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('el administrador la abre desde su menú', (tester) async {
      await montar(tester, Rol.administrador);
      await tester.ensureVisible(find.text('Exportar reportes'));
      await tester.tap(find.text('Exportar reportes'));
      await tester.pumpAndSettle();
      expect(find.byType(ExportarReportesScreen), findsOneWidget);
      expect(find.byKey(const Key('exportar_historial_uso')), findsOneWidget);
      expect(find.byKey(const Key('exportar_incidencias')), findsOneWidget);
      expect(find.textContaining('fecha de generación'), findsOneWidget);
    });

    for (final rol in [Rol.soporteTecnico, Rol.alumno]) {
      testWidgets('${rol.name} no puede entrar', (tester) async {
        await montar(tester, rol);
        await tester.tap(find.text('abrir'));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('exportar_historial_uso')), findsNothing);
      });
    }
  });
}

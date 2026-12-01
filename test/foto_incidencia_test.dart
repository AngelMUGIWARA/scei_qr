// HU-AL-08: foto opcional del reporte de incidencia.
import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';
import 'package:scei_qr/core/errors/app_exception.dart';
import 'package:scei_qr/dominio/foto_adjunta.dart';
import 'package:scei_qr/dominio/incidencia.dart';
import 'package:scei_qr/dominio/nueva_incidencia.dart';
import 'package:scei_qr/features/escaneo/domain/permiso_camara.dart';
import 'package:scei_qr/features/incidencias/data/datasources/http_incidencias_data_source.dart';
import 'package:scei_qr/features/incidencias/data/image_picker_selector_foto.dart';
import 'package:scei_qr/features/incidencias/data/models/incidencia_model.dart';
import 'package:scei_qr/features/incidencias/domain/repositories/incidencias_repository.dart';
import 'package:scei_qr/features/incidencias/domain/selector_foto.dart';
import 'package:scei_qr/features/incidencias/domain/usecases/obtener_foto_incidencia_usecase.dart';
import 'package:scei_qr/features/incidencias/domain/usecases/reportar_incidencia_usecase.dart';
import 'package:scei_qr/features/incidencias/presentation/providers/reportar_incidencia_provider.dart';
import 'package:scei_qr/features/incidencias/presentation/screens/reportar_incidencia_screen.dart';
import 'package:scei_qr/features/incidencias/presentation/widgets/foto_incidencia.dart';

import 'fakes_incidencias.dart';

const _jpg = [0xFF, 0xD8, 0xFF, 0xE0];
final _webp = [...ascii.encode('RIFF'), 1, 2, 3, 4, ...ascii.encode('WEBP')];

Uint8List _bytes(List<int> inicio, {int? total}) {
  final bytes = Uint8List(total ?? inicio.length);
  bytes.setAll(0, inicio);
  return bytes;
}

FotoAdjunta _foto() => FotoAdjunta(Uint8List.fromList(pngDePrueba));
FotoAdjunta _invalida() => FotoAdjunta(_bytes(ascii.encode('GIF89a....')));

ReportarIncidenciaProvider _provider(
  FakeIncidenciasRepository repo,
  SelectorFoto selector,
) =>
    ReportarIncidenciaProvider(
        ReportarIncidenciaUseCase(repo),
        equipoDePrueba,
        selector,
      )
      ..cambiarTipo(TipoProblema.hardware)
      ..cambiarDescripcion('La pantalla parpadea');

class _Permiso implements PermisoCamara {
  _Permiso({this.concedido = false, this.alSolicitar = false});

  final bool concedido;
  final bool alSolicitar;
  int solicitudes = 0;

  @override
  Future<bool> estaConcedido() async => concedido;

  @override
  Future<bool> solicitar() async {
    solicitudes++;
    return alSolicitar;
  }

  @override
  Future<bool> abrirAjustes() async => true;
}

class _Picker extends ImagePicker {
  XFile? archivo;
  Object? error;
  LostDataResponse perdida = LostDataResponse.empty();
  final List<(ImageSource, double?, double?, bool)> pedidos = [];

  @override
  Future<XFile?> pickImage({
    required ImageSource source,
    double? maxWidth,
    double? maxHeight,
    int? imageQuality,
    CameraDevice preferredCameraDevice = CameraDevice.rear,
    bool requestFullMetadata = true,
  }) async {
    pedidos.add((source, maxWidth, maxHeight, requestFullMetadata));
    final fallo = error;
    if (fallo != null) throw fallo;
    return archivo;
  }

  @override
  Future<LostDataResponse> retrieveLostData() async => perdida;
}

void main() {
  group('FotoAdjunta', () {
    for (final (nombre, inicio, formato) in [
      ('jpg', _jpg, FormatoFoto.jpg),
      ('png', pngDePrueba, FormatoFoto.png),
      ('webp', _webp, FormatoFoto.webp),
    ]) {
      test('reconoce $nombre por su contenido', () {
        final foto = FotoAdjunta(_bytes(inicio));
        expect(foto.formato, formato);
        expect(foto.error, isNull);
      });
    }

    for (final (nombre, inicio) in [
      ('gif', ascii.encode('GIF89a....')),
      ('texto', ascii.encode('no soy una imagen')),
      ('svg', ascii.encode('<svg></svg>')),
      ('heic', [0, 0, 0, 24, ...ascii.encode('ftypheic')]),
      (
        'audio RIFF',
        [...ascii.encode('RIFF'), 1, 2, 3, 4, ...ascii.encode('WAVE')],
      ),
      ('firma incompleta', [0xFF, 0xD8]),
    ]) {
      test('rechaza $nombre', () {
        expect(
          FotoAdjunta(_bytes(inicio)).error,
          'Formato no permitido. Usa JPG, PNG o WEBP.',
        );
      });
    }

    test('rechaza una imagen vacía', () {
      expect(FotoAdjunta(Uint8List(0)).error, 'La imagen está vacía.');
    });

    test('acepta 5 MB exactos y rechaza un byte más', () {
      const limite = 5 * 1024 * 1024;
      expect(FotoAdjunta(_bytes(_jpg, total: limite)).error, isNull);
      expect(
        FotoAdjunta(_bytes(_jpg, total: limite + 1)).error,
        'La imagen supera el máximo de 5 MB.',
      );
    });

    test('el caso de uso no envía una foto inválida', () async {
      final repo = FakeIncidenciasRepository();
      await expectLater(
        ReportarIncidenciaUseCase(repo)(
          NuevaIncidencia(
            equipoId: 12,
            tipo: TipoProblema.red,
            descripcion: 'Sin red',
            idempotencyKey: 'clave',
            foto: _invalida(),
          ),
        ),
        throwsA(isA<ValidationException>()),
      );
      expect(repo.llamadas, 0);
    });
  });

  group('HttpIncidenciasDataSource', () {
    Map<String, dynamic> cuerpo() => {
      'id': 42,
      'folio': 'INC-2026-0042',
      'tipo': 'HARDWARE',
      'equipoId': 12,
      'reportadaPorId': 9,
      'descripcion': 'falla',
      'fotoUrl': '/api/v1/incidencias/42/foto',
      'estado': 'PENDIENTE',
      'creadaEn': '2026-12-01T10:30:00.000Z',
    };

    HttpIncidenciasDataSource fuente(MockClientHandler responder) =>
        HttpIncidenciasDataSource(
          baseUrl: 'http://localhost:3000/api/v1',
          tokenProvider: () async => 'jwt-alumno',
          client: MockClient(responder),
        );

    Future<IncidenciaModel> reportar(
      HttpIncidenciasDataSource ds, {
      FotoAdjunta? foto,
    }) => ds.reportarIncidencia(
      equipoId: 12,
      tipo: TipoProblema.hardware,
      descripcion: 'falla',
      idempotencyKey: 'clave',
      foto: foto,
    );

    test('envía los bytes exactos de la foto', () async {
      late http.Request peticion;
      final ds = fuente((r) async {
        peticion = r;
        return http.Response(jsonEncode(cuerpo()), 200);
      });

      final model = await reportar(ds, foto: _foto());

      final texto = latin1.decode(peticion.bodyBytes);
      expect(texto, contains('name="foto"; filename="foto.png"'));
      expect(texto, contains('\r\n\r\n${latin1.decode(pngDePrueba)}\r\n'));
      expect(model.toEntity().tieneFoto, isTrue);
    });

    test('sin foto no envía el archivo', () async {
      late http.Request peticion;
      final ds = fuente((r) async {
        peticion = r;
        return http.Response(jsonEncode(cuerpo()..['fotoUrl'] = null), 200);
      });

      final model = await reportar(ds);

      expect(latin1.decode(peticion.bodyBytes), isNot(contains('filename')));
      expect(model.tieneFoto, isFalse);
    });

    test('413 muestra un mensaje claro', () async {
      final ds = fuente((_) async => http.Response('', 413));
      await expectLater(
        reportar(ds, foto: _foto()),
        throwsA(
          isA<ValidationException>().having(
            (e) => e.message,
            'mensaje',
            'La imagen supera el máximo de 5 MB.',
          ),
        ),
      );
    });

    test('descarga la foto con la sesión', () async {
      late http.Request peticion;
      final ds = fuente((r) async {
        peticion = r;
        return http.Response.bytes(pngDePrueba, 200);
      });

      expect(await ds.obtenerFoto(42), pngDePrueba);
      expect(
        peticion.url.toString(),
        'http://localhost:3000/api/v1/incidencias/42/foto',
      );
      expect(peticion.method, 'GET');
      expect(peticion.headers['Authorization'], 'Bearer jwt-alumno');
    });

    for (final (codigo, tipo) in [
      (401, isA<AuthException>()),
      (403, isA<ForbiddenException>()),
      (500, isA<ServerException>()),
    ]) {
      test('descargar con $codigo produce su error', () async {
        final ds = fuente((_) async => http.Response('', codigo));
        await expectLater(ds.obtenerFoto(42), throwsA(tipo));
      });
    }

    test('descargar con 404 no habla del equipo', () async {
      final ds = fuente((_) async => http.Response('', 404));
      await expectLater(
        ds.obtenerFoto(42),
        throwsA(
          isA<NotFoundException>().having(
            (e) => e.message,
            'mensaje',
            'La foto ya no está disponible.',
          ),
        ),
      );
    });

    test('una foto vacía es un error', () async {
      final ds = fuente((_) async => http.Response('', 200));
      await expectLater(ds.obtenerFoto(42), throwsA(isA<ServerException>()));
    });
  });

  group('ImagePickerSelectorFoto', () {
    XFile archivo() => XFile.fromData(pngDePrueba, name: 'x.png');

    test('la galería no pide permiso de cámara y reduce la imagen', () async {
      final picker = _Picker()..archivo = archivo();
      final permiso = _Permiso();
      final selector = ImagePickerSelectorFoto(
        picker: picker,
        permisoCamara: permiso,
      );

      final foto = await selector.obtener(OrigenFoto.galeria);

      expect(foto!.bytes, pngDePrueba);
      expect(permiso.solicitudes, 0);
      expect(picker.pedidos, [(ImageSource.gallery, 1920.0, 1920.0, false)]);
    });

    test('la cámara pide el permiso solo si falta', () async {
      for (final (permiso, solicitudes) in [
        (_Permiso(concedido: true), 0),
        (_Permiso(alSolicitar: true), 1),
      ]) {
        final picker = _Picker()..archivo = archivo();
        final foto = await ImagePickerSelectorFoto(
          picker: picker,
          permisoCamara: permiso,
        ).obtener(OrigenFoto.camara);

        expect(foto, isNotNull);
        expect(permiso.solicitudes, solicitudes);
        expect(picker.pedidos.single.$1, ImageSource.camera);
      }
    });

    test('sin permiso no abre la cámara', () async {
      final picker = _Picker();
      await expectLater(
        ImagePickerSelectorFoto(
          picker: picker,
          permisoCamara: _Permiso(),
        ).obtener(OrigenFoto.camara),
        throwsA(isA<PermisoCamaraNegadoException>()),
      );
      expect(picker.pedidos, isEmpty);
    });

    test('traduce el rechazo que detecta el plugin', () async {
      final picker = _Picker()
        ..error = PlatformException(code: 'camera_access_denied');
      await expectLater(
        ImagePickerSelectorFoto(
          picker: picker,
          permisoCamara: _Permiso(concedido: true),
        ).obtener(OrigenFoto.camara),
        throwsA(isA<PermisoCamaraNegadoException>()),
      );
    });

    test('cancelar devuelve null', () async {
      final selector = ImagePickerSelectorFoto(
        picker: _Picker(),
        permisoCamara: _Permiso(),
      );
      expect(await selector.obtener(OrigenFoto.galeria), isNull);
      expect(await selector.recuperar(), isNull);
    });

    test('recupera la foto pendiente', () async {
      final picker = _Picker()
        ..perdida = LostDataResponse(
          file: archivo(),
          type: RetrieveType.image,
          files: [archivo()],
        );
      final foto = await ImagePickerSelectorFoto(
        picker: picker,
        permisoCamara: _Permiso(),
      ).recuperar();
      expect(foto!.bytes, pngDePrueba);
    });
  });

  group('ReportarIncidenciaProvider', () {
    test('sin foto envía el reporte igual que antes', () async {
      final repo = FakeIncidenciasRepository();
      await _provider(repo, FakeSelectorFoto()).enviar();
      expect(repo.ultimoEnvio!.foto, isNull);
    });

    test('adjunta, reemplaza y quita', () async {
      final primera = _foto();
      final segunda = _foto();
      final selector = FakeSelectorFoto(foto: primera);
      final repo = FakeIncidenciasRepository(error: const NetworkException());
      final provider = _provider(repo, selector);

      await provider.adjuntarFoto(OrigenFoto.camara);
      expect(provider.foto, same(primera));
      selector.foto = segunda;
      await provider.adjuntarFoto(OrigenFoto.galeria);
      await provider.enviar();
      expect(repo.ultimoEnvio!.foto, same(segunda));
      expect(selector.origenes, [OrigenFoto.camara, OrigenFoto.galeria]);

      provider
        ..volverAlFormulario()
        ..quitarFoto();
      await provider.enviar();
      expect(repo.ultimoEnvio!.foto, isNull);
    });

    test(
      'cancelar, fallar o elegir una inválida conserva la anterior',
      () async {
        final buena = _foto();
        final selector = FakeSelectorFoto(foto: buena);
        final provider = _provider(FakeIncidenciasRepository(), selector);
        await provider.adjuntarFoto(OrigenFoto.galeria);

        selector.foto = null;
        await provider.adjuntarFoto(OrigenFoto.galeria);
        expect(provider.foto, same(buena));
        expect(provider.errorFoto, isNull);

        selector.foto = _invalida();
        await provider.adjuntarFoto(OrigenFoto.galeria);
        expect(provider.foto, same(buena));
        expect(provider.errorFoto, contains('Formato no permitido'));

        selector.error = StateError('interno');
        await provider.adjuntarFoto(OrigenFoto.galeria);
        expect(provider.foto, same(buena));
        expect(
          provider.errorFoto,
          'No se pudo obtener la foto. Inténtalo de nuevo.',
        );
        expect(provider.obteniendoFoto, isFalse);
      },
    );

    test(
      'permiso negado ofrece Ajustes y se limpia al usar la galería',
      () async {
        final selector = FakeSelectorFoto(
          error: const PermisoCamaraNegadoException(),
        );
        final provider = _provider(FakeIncidenciasRepository(), selector);

        await provider.adjuntarFoto(OrigenFoto.camara);
        expect(provider.permisoCamaraNegado, isTrue);
        await provider.abrirAjustes();
        expect(selector.ajustesAbiertos, 1);

        selector
          ..error = null
          ..foto = _foto();
        await provider.adjuntarFoto(OrigenFoto.galeria);
        expect(provider.permisoCamaraNegado, isFalse);
        expect(provider.errorFoto, isNull);
        expect(provider.foto, isNotNull);
      },
    );

    test('reintentar conserva la foto y la clave', () async {
      final foto = _foto();
      final repo = FakeIncidenciasRepository(error: const NetworkException());
      final provider = _provider(repo, FakeSelectorFoto(foto: foto));
      await provider.adjuntarFoto(OrigenFoto.camara);

      await provider.enviar();
      await provider.reintentar();

      expect(repo.ultimoEnvio!.foto, same(foto));
      expect(repo.claves, hasLength(2));
      expect(repo.claves.toSet(), hasLength(1));
    });

    test('agregar, cambiar o quitar la foto usa otra clave', () async {
      final selector = FakeSelectorFoto(foto: _foto());
      final repo = FakeIncidenciasRepository(error: const NetworkException());
      final provider = _provider(repo, selector);

      await provider.enviar();
      provider.volverAlFormulario();
      await provider.adjuntarFoto(OrigenFoto.galeria);
      await provider.enviar();
      provider.volverAlFormulario();
      selector.foto = _foto();
      await provider.adjuntarFoto(OrigenFoto.galeria);
      await provider.enviar();
      provider
        ..volverAlFormulario()
        ..quitarFoto();
      await provider.enviar();

      final [sin, con, otra, quitada] = repo.claves;
      expect({sin, con, otra}, hasLength(3));
      // Quitarla vuelve a ser el reporte original, sin foto.
      expect(quitada, sin);
    });

    test('no envía ni abre otra cámara mientras se elige la foto', () async {
      final espera = Completer<FotoAdjunta?>();
      final selector = _SelectorLento(espera.future);
      final repo = FakeIncidenciasRepository();
      final provider = _provider(repo, selector);

      final eleccion = provider.adjuntarFoto(OrigenFoto.camara);
      await provider.adjuntarFoto(OrigenFoto.galeria);
      await provider.enviar();
      expect(selector.origenes, [OrigenFoto.camara]);
      expect(repo.llamadas, 0);

      espera.complete(_foto());
      await eleccion;
      await provider.enviar();
      expect(repo.ultimoEnvio!.foto, isNotNull);
    });

    test('recupera la foto pendiente sin reemplazar una elegida', () async {
      final perdida = _foto();
      final provider = _provider(
        FakeIncidenciasRepository(),
        FakeSelectorFoto(perdida: perdida),
      );
      await provider.recuperarFoto();
      expect(provider.foto, same(perdida));

      final elegida = _foto();
      final otro = _provider(
        FakeIncidenciasRepository(),
        FakeSelectorFoto(foto: elegida, perdida: perdida),
      );
      await otro.adjuntarFoto(OrigenFoto.camara);
      await otro.recuperarFoto();
      expect(otro.foto, same(elegida));
    });

    test('ignora una foto pendiente inválida', () async {
      final provider = _provider(
        FakeIncidenciasRepository(),
        FakeSelectorFoto(perdida: _invalida()),
      );
      await provider.recuperarFoto();
      expect(provider.foto, isNull);
      expect(provider.errorFoto, isNull);
    });

    test('cerrar la pantalla mientras se elige no falla', () async {
      final espera = Completer<FotoAdjunta?>();
      final provider = _provider(
        FakeIncidenciasRepository(),
        _SelectorLento(espera.future),
      );
      final eleccion = provider.adjuntarFoto(OrigenFoto.camara);
      provider.dispose();
      espera.complete(_foto());
      await expectLater(eleccion, completes);
    });
  });

  group('ReportarIncidenciaScreen', () {
    Future<void> pantalla(
      WidgetTester tester,
      FakeIncidenciasRepository repo,
      FakeSelectorFoto selector,
    ) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          home: ReportarIncidenciaScreen(
            equipo: equipoDePrueba,
            useCase: ReportarIncidenciaUseCase(repo),
            selectorFoto: selector,
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    final miniatura = find.byKey(const Key('reporte_foto_miniatura'));
    Future<void> tocar(WidgetTester tester, String key) async {
      await tester.tap(find.byKey(Key(key)));
      await tester.pumpAndSettle();
    }

    for (final (key, origen) in [
      ('reporte_foto_camara', OrigenFoto.camara),
      ('reporte_foto_galeria', OrigenFoto.galeria),
    ]) {
      testWidgets('$key muestra la miniatura y se puede quitar', (
        tester,
      ) async {
        final selector = FakeSelectorFoto(foto: _foto());
        await pantalla(tester, FakeIncidenciasRepository(), selector);
        expect(find.text('Foto (opcional)'), findsOneWidget);
        expect(miniatura, findsNothing);

        await tocar(tester, key);
        expect(miniatura, findsOneWidget);
        expect(selector.origenes, [origen]);

        await tocar(tester, 'reporte_foto_quitar');
        expect(miniatura, findsNothing);
        expect(find.byKey(const Key('reporte_foto_quitar')), findsNothing);
      });
    }

    testWidgets('una imagen inválida avisa y no se adjunta', (tester) async {
      await pantalla(
        tester,
        FakeIncidenciasRepository(),
        FakeSelectorFoto(foto: _invalida()),
      );
      await tocar(tester, 'reporte_foto_galeria');

      expect(miniatura, findsNothing);
      expect(
        find.text('Formato no permitido. Usa JPG, PNG o WEBP.'),
        findsOneWidget,
      );
    });

    testWidgets('sin permiso ofrece Ajustes y deja usar la galería', (
      tester,
    ) async {
      final selector = FakeSelectorFoto(
        error: const PermisoCamaraNegadoException(),
      );
      await pantalla(tester, FakeIncidenciasRepository(), selector);
      await tocar(tester, 'reporte_foto_camara');
      await tocar(tester, 'reporte_foto_ajustes');
      expect(selector.ajustesAbiertos, 1);

      selector
        ..error = null
        ..foto = _foto();
      await tocar(tester, 'reporte_foto_galeria');
      expect(miniatura, findsOneWidget);
      expect(find.byKey(const Key('reporte_foto_ajustes')), findsNothing);
    });

    testWidgets('muestra la foto recuperada', (tester) async {
      await pantalla(
        tester,
        FakeIncidenciasRepository(),
        FakeSelectorFoto(perdida: _foto()),
      );
      expect(miniatura, findsOneWidget);
    });

    testWidgets('tras un error conserva la miniatura al editar', (
      tester,
    ) async {
      final repo = FakeIncidenciasRepository(error: const NetworkException());
      await pantalla(tester, repo, FakeSelectorFoto(foto: _foto()));
      await tocar(tester, 'reporte_foto_camara');
      await tester.enterText(
        find.byKey(const Key('reporte_descripcion')),
        'falla',
      );
      await tocar(tester, 'reporte_tipo_red');
      await tocar(tester, 'reporte_boton_enviar');
      await tocar(tester, 'reporte_boton_volver_formulario');

      expect(miniatura, findsOneWidget);
      expect(repo.ultimoEnvio!.foto, isNotNull);
    });

    for (final tieneFoto in [true, false]) {
      testWidgets(
        'la confirmación ${tieneFoto ? 'muestra' : 'omite'} la foto',
        (tester) async {
          tester.view.physicalSize = const Size(1080, 2400);
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.reset);
          final repo = FakeIncidenciasRepository()
            ..incidencia = incidenciaDePrueba(id: 77, tieneFoto: tieneFoto);
          await tester.pumpWidget(
            Provider<IncidenciasRepository>.value(
              value: repo,
              child: MaterialApp(
                home: ReportarIncidenciaScreen(
                  equipo: equipoDePrueba,
                  selectorFoto: FakeSelectorFoto(),
                ),
              ),
            ),
          );
          await tester.enterText(
            find.byKey(const Key('reporte_descripcion')),
            'falla',
          );
          await tocar(tester, 'reporte_tipo_red');
          await tocar(tester, 'reporte_boton_enviar');

          expect(find.byKey(const Key('reporte_confirmacion')), findsOneWidget);
          expect(
            find.byKey(const Key('foto_incidencia')),
            tieneFoto ? findsOneWidget : findsNothing,
          );
          expect(repo.fotosPedidas, tieneFoto ? [77] : isEmpty);
        },
      );
    }
  });

  group('FotoIncidencia', () {
    Widget widget(FakeIncidenciasRepository repo, {int id = 42}) => MaterialApp(
      home: Scaffold(
        body: FotoIncidencia(
          incidenciaId: id,
          obtenerFotoUseCase: ObtenerFotoIncidenciaUseCase(repo),
        ),
      ),
    );

    testWidgets('muestra la carga y después la foto', (tester) async {
      final repo = FakeIncidenciasRepository();
      await tester.pumpWidget(widget(repo));
      expect(find.byKey(const Key('foto_incidencia_cargando')), findsOneWidget);
      await tester.pump();

      expect(find.byKey(const Key('foto_incidencia')), findsOneWidget);
      expect(repo.fotosPedidas, [42]);
    });

    testWidgets('un error se puede reintentar', (tester) async {
      final repo = FakeIncidenciasRepository()
        ..errorFoto = const NetworkException();
      await tester.pumpWidget(widget(repo));
      await tester.pump();
      expect(find.text(const NetworkException().message), findsOneWidget);

      repo.errorFoto = null;
      await tester.tap(find.byKey(const Key('foto_incidencia_reintentar')));
      await tester.pump();
      await tester.pump();
      expect(find.byKey(const Key('foto_incidencia')), findsOneWidget);
      expect(repo.fotosPedidas, [42, 42]);
    });

    testWidgets('un error inesperado no muestra detalles internos', (
      tester,
    ) async {
      final repo = FakeIncidenciasRepository()
        ..errorFoto = StateError('interno');
      await tester.pumpWidget(widget(repo));
      await tester.pump();
      expect(find.text('No se pudo cargar la foto.'), findsOneWidget);
    });

    testWidgets('bytes que no son imagen muestran un aviso', (tester) async {
      final repo = FakeIncidenciasRepository()
        ..foto = _bytes(ascii.encode('no soy imagen'));
      await tester.pumpWidget(widget(repo));
      await tester.runAsync(() async {
        await tester.pump();
        await Future<void>.delayed(const Duration(milliseconds: 200));
      });
      await tester.pump();
      expect(find.text('No se pudo mostrar la foto.'), findsOneWidget);
    });

    testWidgets('al cambiar de reporte pide la otra foto', (tester) async {
      final repo = FakeIncidenciasRepository();
      await tester.pumpWidget(widget(repo));
      await tester.pump();
      await tester.pumpWidget(widget(repo, id: 43));
      expect(find.byKey(const Key('foto_incidencia')), findsNothing);
      await tester.pump();
      expect(repo.fotosPedidas, [42, 43]);
    });
  });
}

class _SelectorLento extends FakeSelectorFoto {
  _SelectorLento(this.espera);

  final Future<FotoAdjunta?> espera;

  @override
  Future<FotoAdjunta?> obtener(OrigenFoto origen) {
    origenes.add(origen);
    return espera;
  }
}

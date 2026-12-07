import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:scei_qr/dominio/alta_equipo.dart';
import 'package:scei_qr/dominio/edicion_equipo.dart';
import 'package:scei_qr/dominio/equipo.dart';
import 'package:scei_qr/features/equipos/domain/repositories/equipos_repository.dart';
import 'package:scei_qr/features/equipos/domain/usecases/cambiar_estado_equipo_usecase.dart';
import 'package:scei_qr/features/equipos/domain/usecases/listar_equipos_usecase.dart';
import 'package:scei_qr/features/equipos/presentation/screens/listar_equipos_screen.dart';

class FakeEquiposRepository implements EquiposRepository {
  FakeEquiposRepository(this.equipos);

  List<Equipo> equipos;
  String? ultimaQ;
  String? ultimaUbicacion;
  bool? ultimoActivo;
  bool? ultimoEstadoSolicitado;
  int listados = 0;

  @override
  Future<List<Equipo>> listarEquipos({
    String? q,
    String? ubicacion,
    String? laboratorio,
    bool? activo,
  }) async {
    listados++;
    ultimaQ = q;
    ultimaUbicacion = ubicacion;
    ultimoActivo = activo;
    final texto = q?.trim().toLowerCase() ?? '';
    final lugar = ubicacion?.trim().toLowerCase() ?? '';
    return equipos
        .where((equipo) {
          final coincideTexto =
              texto.isEmpty ||
              equipo.identificador.toLowerCase().contains(texto) ||
              equipo.nombreVisible.toLowerCase().contains(texto) ||
              (equipo.descripcion ?? '').toLowerCase().contains(texto);
          final coincideUbicacion =
              lugar.isEmpty || equipo.ubicacion.toLowerCase().contains(lugar);
          final coincideEstado = activo == null || equipo.activo == activo;
          return coincideTexto && coincideUbicacion && coincideEstado;
        })
        .toList(growable: false);
  }

  @override
  Future<Equipo> cambiarEstadoEquipo(int id, {required bool activo}) async {
    ultimoEstadoSolicitado = activo;
    final actual = equipos.firstWhere((equipo) => equipo.id == id);
    final actualizado = actual.copyWith(activo: activo);
    equipos = [
      for (final equipo in equipos)
        if (equipo.id == id) actualizado else equipo,
    ];
    return actualizado;
  }

  @override
  Future<Equipo> obtenerEquipoPorId(int id) async =>
      equipos.firstWhere((equipo) => equipo.id == id);

  @override
  Future<Equipo> actualizarEquipo(
    int id,
    SolicitudEdicionEquipo solicitud,
  ) async {
    final actual = equipos.firstWhere((equipo) => equipo.id == id);
    final actualizado = actual.copyWith(
      identificador: solicitud.codigoNormalizado,
      nombre: solicitud.nombreEfectivo,
      descripcion: solicitud.descripcionNormalizada.isEmpty
          ? null
          : solicitud.descripcionNormalizada,
      ubicacion: solicitud.ubicacionNormalizada,
    );
    equipos = [
      for (final equipo in equipos)
        if (equipo.id == id) actualizado else equipo,
    ];
    return actualizado;
  }

  @override
  Future<Equipo> registrarEquipo(SolicitudAltaEquipo solicitud) async =>
      throw UnimplementedError();

  @override
  Future<Equipo> regenerarQr(int id) async => throw UnimplementedError();

  @override
  Future<Uint8List> obtenerImagenQr(int id) async => _pngDetalle;

  @override
  Future<Uint8List> descargarEtiquetaQrPdf(int id) async =>
      throw UnimplementedError();

  @override
  Future<Uint8List> descargarEtiquetasLote({
    String? laboratorio,
    String? ubicacion,
    bool? activo,
  }) async => throw UnimplementedError();

  @override
  Future<Equipo> resolverQr(String qrToken) async => throw UnimplementedError();
}

/// PNG 1x1 válido para Image.memory en el detalle (HU-AD-06).
final Uint8List _pngDetalle = base64.decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk'
  'YPhfDwAChwGA60e6kgAAAABJRU5ErkJggg==',
);

const activo = Equipo(
  id: 1,
  identificador: 'PC-001',
  nombre: 'Equipo de laboratorio',
  descripcion: 'Dell OptiPlex',
  laboratorio: 'Lab de Redes',
  ubicacion: 'Fila A',
  activo: true,
);

const inactivo = Equipo(
  id: 2,
  identificador: 'PC-002',
  nombre: 'Equipo de diseño',
  laboratorio: 'Lab de Cómputo',
  ubicacion: 'Fila B',
  activo: false,
);

// Dado de alta antes de que el laboratorio fuera obligatorio.
const sinLab = Equipo(
  id: 3,
  identificador: 'PC-003',
  ubicacion: 'Fila C',
  activo: true,
);

/// Los filtros secundarios están plegados: se despliegan si hace falta.
Future<void> abrirFiltros(WidgetTester tester) async {
  if (find
      .byKey(const Key('equipos_laboratorio_filtro'))
      .evaluate()
      .isNotEmpty) {
    return;
  }
  await tester.tap(find.byKey(const Key('equipos_filtros_toggle')));
  await tester.pumpAndSettle();
}

Future<void> elegirLaboratorio(WidgetTester tester, String opcion) async {
  await abrirFiltros(tester);
  await tester.tap(find.byKey(const Key('equipos_laboratorio_filtro')));
  await tester.pumpAndSettle();
  await tester.tap(find.text(opcion).last);
  await tester.pumpAndSettle();
}

String? laboratorioElegido(WidgetTester tester) => tester
    .widget<DropdownButton<String?>>(
      find.descendant(
        of: find.byKey(const Key('equipos_laboratorio_filtro')),
        matching: find.byType(DropdownButton<String?>),
      ),
    )
    .value;

List<int> tarjetas(WidgetTester tester) => [
  for (final id in [1, 2, 3])
    if (find.byKey(ValueKey('equipo_card_$id')).evaluate().isNotEmpty) id,
];

void main() {
  Future<FakeEquiposRepository> pumpPantalla(
    WidgetTester tester, {
    List<Equipo>? equipos,
  }) async {
    final repo = FakeEquiposRepository(equipos ?? [activo, inactivo]);
    await tester.pumpWidget(
      Provider<EquiposRepository>.value(
        value: repo,
        child: MaterialApp(
          home: ListarEquiposScreen(
            listarEquiposUseCase: ListarEquiposUseCase(repo),
            cambiarEstadoEquipoUseCase: CambiarEstadoEquipoUseCase(repo),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return repo;
  }

  group('ListarEquiposScreen - filtro por laboratorio (HU-AD-05)', () {
    testWidgets('la tarjeta muestra el laboratorio', (tester) async {
      await pumpPantalla(tester, equipos: [activo, sinLab]);

      expect(
        find.descendant(
          of: find.byKey(const ValueKey('equipo_card_1')),
          matching: find.text('Laboratorio: Lab de Redes'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('equipo_card_3')),
          matching: find.text('Laboratorio: Sin laboratorio'),
        ),
        findsOneWidget,
      );
    });

    testWidgets('filtra por laboratorio y limpia el filtro', (tester) async {
      // Con filtros y tres tarjetas, la tercera queda fuera de la vista.
      tester.view.physicalSize = const Size(800, 2400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final repo = await pumpPantalla(
        tester,
        equipos: [activo, inactivo, sinLab],
      );
      final listados = repo.listados;

      await abrirFiltros(tester);
      await tester.tap(find.byKey(const Key('equipos_laboratorio_filtro')));
      await tester.pumpAndSettle();
      expect(find.text('Lab de Cómputo').last, findsOneWidget);
      expect(find.text('Sin laboratorio').last, findsOneWidget);
      await tester.tap(find.text('Lab de Redes').last);
      await tester.pumpAndSettle();

      expect(tarjetas(tester), [1]);
      expect(laboratorioElegido(tester), 'Lab de Redes');
      expect(repo.listados, listados);

      await tester.tap(find.byKey(const Key('equipos_limpiar_filtros')));
      await tester.pumpAndSettle();

      expect(tarjetas(tester), [1, 2, 3]);
      // El desplegable vuelve a "Todos" (dibuja todas sus opciones, así que
      // se revisa el valor elegido y no el texto).
      expect(laboratorioElegido(tester), isNull);
    });

    testWidgets('"Sin laboratorio" muestra los equipos que no tienen uno', (
      tester,
    ) async {
      await pumpPantalla(tester, equipos: [activo, sinLab]);

      await elegirLaboratorio(tester, 'Sin laboratorio');

      expect(tarjetas(tester), [3]);
    });

    testWidgets('sin equipos sin laboratorio no ofrece esa opción', (
      tester,
    ) async {
      await pumpPantalla(tester);

      await abrirFiltros(tester);
      await tester.tap(find.byKey(const Key('equipos_laboratorio_filtro')));
      await tester.pumpAndSettle();

      expect(find.text('Sin laboratorio'), findsNothing);
    });

    testWidgets('un laboratorio sin equipos muestra el estado vacío', (
      tester,
    ) async {
      await pumpPantalla(tester);

      await elegirLaboratorio(tester, 'Lab de Cómputo');
      expect(tarjetas(tester), [2]);
      await tester.tap(find.text('Activos'));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('equipos_vacio')), findsOneWidget);
      expect(find.text('No hay equipos que coincidan'), findsOneWidget);
    });
  });

  group('ListarEquiposScreen - HU-AD-05', () {
    testWidgets('muestra identificación, ubicación y estado de los equipos', (
      tester,
    ) async {
      await pumpPantalla(tester);

      expect(find.text('Administrar equipos'), findsOneWidget);
      expect(find.text('PC-001'), findsOneWidget);
      expect(find.text('Equipo de laboratorio'), findsOneWidget);
      expect(find.textContaining('Fila A'), findsOneWidget);
      expect(find.text('Activo'), findsOneWidget);
      expect(find.text('Inactivo'), findsOneWidget);
      expect(find.byKey(const Key('equipos_lista')), findsOneWidget);
    });

    testWidgets('busca por texto y filtra por ubicación y estado', (
      tester,
    ) async {
      final repo = await pumpPantalla(tester);

      await tester.enterText(
        find.byKey(const Key('equipos_busqueda_field')),
        'PC-001',
      );
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pumpAndSettle();

      expect(repo.ultimaQ, 'PC-001');
      expect(find.text('PC-002'), findsNothing);

      await abrirFiltros(tester);
      await tester.enterText(
        find.byKey(const Key('equipos_ubicacion_field')),
        'Fila A',
      );
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pumpAndSettle();

      expect(repo.ultimaUbicacion, 'Fila A');
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('equipo_card_1')),
          matching: find.text('PC-001'),
        ),
        findsOneWidget,
      );

      await tester.tap(find.text('Inactivos'));
      await tester.pumpAndSettle();

      expect(repo.ultimoActivo, isFalse);
      expect(find.byKey(const Key('equipos_vacio')), findsOneWidget);
    });

    testWidgets('muestra el estado vacío sin equipos registrados', (
      tester,
    ) async {
      await pumpPantalla(tester, equipos: []);

      expect(find.byKey(const Key('equipos_vacio')), findsOneWidget);
      expect(find.text('Aún no hay equipos registrados'), findsOneWidget);
    });

    testWidgets('da de baja un equipo activo tras confirmar', (tester) async {
      final repo = await pumpPantalla(tester);

      await tester.tap(find.byKey(const ValueKey('equipo_cambiar_estado_1')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('cambiar_estado_dialog')), findsOneWidget);
      expect(find.text('Dar de baja equipo'), findsOneWidget);

      await tester.tap(find.byKey(const Key('cambiar_estado_confirmar')));
      await tester.pumpAndSettle();

      expect(repo.ultimoEstadoSolicitado, isFalse);
      expect(find.text('Inactivo'), findsNWidgets(2));
      expect(find.textContaining('dado de baja'), findsOneWidget);
    });

    testWidgets('cancela la baja sin llamar al repositorio', (tester) async {
      final repo = await pumpPantalla(tester);

      await tester.tap(find.byKey(const ValueKey('equipo_cambiar_estado_1')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('cambiar_estado_cancelar')));
      await tester.pumpAndSettle();

      expect(repo.ultimoEstadoSolicitado, isNull);
      expect(find.text('Activo'), findsOneWidget);
    });

    testWidgets('al tocar la tarjeta abre el detalle con el QR (HU-AD-06)', (
      tester,
    ) async {
      await pumpPantalla(tester);

      await tester.tap(find.byKey(const ValueKey('equipo_card_1')));
      await tester.pumpAndSettle();

      expect(find.text('Detalle del equipo'), findsOneWidget);
      expect(find.byKey(const Key('detalle_equipo_qr_imagen')), findsOneWidget);
      expect(
        find.byKey(const Key('detalle_equipo_regenerar_qr')),
        findsOneWidget,
      );
    });
  });

  group('ListarEquiposScreen - botón Registrar equipo', () {
    testWidgets('abre el registro y recarga la lista al volver', (
      tester,
    ) async {
      final repo = await pumpPantalla(tester);

      final fab = find.byKey(const Key('registrar_equipo_fab'));
      expect(fab, findsOneWidget);
      expect(
        find.descendant(of: fab, matching: find.text('Registrar equipo')),
        findsOneWidget,
      );
      final listadosAntes = repo.listados;

      await tester.tap(fab);
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('registrar_equipo_button')), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(AppBar),
          matching: find.text('Registrar equipo'),
        ),
        findsOneWidget,
      );

      await tester.pageBack();
      await tester.pumpAndSettle();

      expect(repo.listados, greaterThan(listadosAntes));
      expect(find.byKey(const Key('equipos_lista')), findsOneWidget);
    });

    testWidgets('los datos de la tarjeta no se recortan', (tester) async {
      const largo =
          'Edificio de Docencia 4, planta alta, segundo pasillo a la '
          'derecha, junto al almacén de redes';
      await pumpPantalla(
        tester,
        equipos: [
          Equipo(
            id: 1,
            identificador: 'PC-001',
            nombre: 'Equipo de laboratorio',
            ubicacion: largo,
            activo: true,
          ),
        ],
      );

      final texto = tester.widget<Text>(find.text('Ubicación: $largo'));
      expect(texto.maxLines, isNull);
      expect(texto.overflow, isNot(TextOverflow.ellipsis));
    });
  });
}

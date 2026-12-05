import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scei_qr/dominio/alta_equipo.dart';
import 'package:scei_qr/dominio/edicion_equipo.dart';
import 'package:scei_qr/dominio/equipo.dart';
import 'package:scei_qr/features/equipos/domain/repositories/equipos_repository.dart';
import 'package:scei_qr/features/equipos/domain/usecases/actualizar_equipo_usecase.dart';
import 'package:scei_qr/features/equipos/domain/usecases/obtener_equipo_usecase.dart';
import 'package:scei_qr/features/equipos/presentation/screens/editar_equipo_screen.dart';

class FakeEquiposRepository implements EquiposRepository {
  FakeEquiposRepository(this.equipo);

  Equipo equipo;
  int actualizaciones = 0;
  SolicitudEdicionEquipo? ultimaSolicitud;

  @override
  Future<Equipo> obtenerEquipoPorId(int id) async => equipo;

  @override
  Future<Equipo> actualizarEquipo(
    int id,
    SolicitudEdicionEquipo solicitud,
  ) async {
    actualizaciones++;
    ultimaSolicitud = solicitud;
    equipo = equipo.copyWith(
      identificador: solicitud.codigoNormalizado,
      nombre: solicitud.nombreEfectivo,
      descripcion: solicitud.descripcionNormalizada.isEmpty
          ? null
          : solicitud.descripcionNormalizada,
      laboratorio: solicitud.laboratorioNormalizado,
      ubicacion: solicitud.ubicacionNormalizada,
    );
    return equipo;
  }

  @override
  Future<List<Equipo>> listarEquipos({
    String? q,
    String? ubicacion,
    String? laboratorio,
    bool? activo,
  }) async => throw UnimplementedError();

  @override
  Future<Equipo> cambiarEstadoEquipo(int id, {required bool activo}) async =>
      throw UnimplementedError();

  @override
  Future<Equipo> registrarEquipo(SolicitudAltaEquipo solicitud) async =>
      throw UnimplementedError();

  @override
  Future<Equipo> regenerarQr(int id) async => throw UnimplementedError();

  @override
  Future<Uint8List> obtenerImagenQr(int id) async => throw UnimplementedError();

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

const equipo = Equipo(
  id: 1,
  identificador: 'PC-001',
  nombre: 'Equipo de laboratorio',
  descripcion: 'Dell OptiPlex',
  laboratorio: 'Lab de Redes',
  ubicacion: 'Fila A',
  activo: true,
);

// Equipo dado de alta antes de que el laboratorio fuera obligatorio.
const equipoSinLaboratorio = Equipo(
  id: 2,
  identificador: 'PC-002',
  ubicacion: 'Fila C',
  activo: true,
);

// El botón queda debajo del pliegue con todos los campos.
Future<void> guardar(WidgetTester tester) async {
  final boton = find.byKey(const Key('editar_equipo_guardar'));
  await tester.ensureVisible(boton);
  await tester.pumpAndSettle();
  await tester.tap(boton);
}

String? textoDe(WidgetTester tester, String clave) =>
    tester.widget<TextFormField>(find.byKey(Key(clave))).controller?.text;

void main() {
  Future<FakeEquiposRepository> abrirPantalla(
    WidgetTester tester, {
    Equipo inicial = equipo,
  }) async {
    final repo = FakeEquiposRepository(inicial);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => Center(
              child: ElevatedButton(
                key: const Key('abrir_editar'),
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<bool>(
                    builder: (_) => EditarEquipoScreen(
                      equipoId: inicial.id,
                      equipoInicial: inicial,
                      obtenerEquipoUseCase: ObtenerEquipoUseCase(repo),
                      actualizarEquipoUseCase: ActualizarEquipoUseCase(repo),
                    ),
                  ),
                ),
                child: const Text('Abrir'),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.byKey(const Key('abrir_editar')));
    await tester.pumpAndSettle();
    return repo;
  }

  group('EditarEquipoScreen - HU-AD-05', () {
    testWidgets('precarga los datos actuales del equipo', (tester) async {
      await abrirPantalla(tester);

      expect(find.text('Editar equipo'), findsOneWidget);
      expect(
        tester
            .widget<TextFormField>(
              find.byKey(const Key('editar_equipo_codigo_field')),
            )
            .controller
            ?.text,
        'PC-001',
      );
      expect(
        tester
            .widget<TextFormField>(
              find.byKey(const Key('editar_equipo_nombre_field')),
            )
            .controller
            ?.text,
        'Equipo de laboratorio',
      );
      expect(
        tester
            .widget<TextFormField>(
              find.byKey(const Key('editar_equipo_ubicacion_field')),
            )
            .controller
            ?.text,
        'Fila A',
      );
      expect(
        textoDe(tester, 'editar_equipo_laboratorio_field'),
        'Lab de Redes',
      );
      expect(
        tester
            .widget<TextFormField>(
              find.byKey(const Key('editar_equipo_descripcion_field')),
            )
            .controller
            ?.text,
        'Dell OptiPlex',
      );
    });

    testWidgets('guarda los cambios y regresa al listado', (tester) async {
      final repo = await abrirPantalla(tester);

      await tester.enterText(
        find.byKey(const Key('editar_equipo_nombre_field')),
        'Equipo de diseño',
      );
      await tester.enterText(
        find.byKey(const Key('editar_equipo_laboratorio_field')),
        '  Lab de Diseño  ',
      );
      await tester.enterText(
        find.byKey(const Key('editar_equipo_ubicacion_field')),
        'Fila B, Mesa 1',
      );
      await tester.enterText(
        find.byKey(const Key('editar_equipo_descripcion_field')),
        'HP EliteDesk',
      );
      await guardar(tester);
      await tester.pumpAndSettle();

      expect(repo.actualizaciones, 1);
      expect(repo.ultimaSolicitud!.codigoNormalizado, 'PC-001');
      expect(repo.ultimaSolicitud!.nombreEfectivo, 'Equipo de diseño');
      expect(repo.ultimaSolicitud!.ubicacionNormalizada, 'Fila B, Mesa 1');
      expect(repo.ultimaSolicitud!.laboratorioNormalizado, 'Lab de Diseño');
      expect(
        find.byKey(const Key('equipo_actualizado_dialog')),
        findsOneWidget,
      );

      await tester.tap(find.byKey(const Key('equipo_actualizado_aceptar')));
      await tester.pumpAndSettle();

      expect(find.text('Editar equipo'), findsNothing);
      expect(find.byKey(const Key('abrir_editar')), findsOneWidget);
    });

    testWidgets('valida identificador y ubicación obligatorios', (
      tester,
    ) async {
      final repo = await abrirPantalla(tester);

      await tester.enterText(
        find.byKey(const Key('editar_equipo_codigo_field')),
        '',
      );
      await tester.enterText(
        find.byKey(const Key('editar_equipo_ubicacion_field')),
        '',
      );
      await guardar(tester);
      await tester.pumpAndSettle();

      expect(repo.actualizaciones, 0);
      expect(
        find.text('El identificador del equipo es obligatorio'),
        findsOneWidget,
      );
      expect(
        find.text('La ubicación dentro del laboratorio es obligatoria'),
        findsOneWidget,
      );
    });

    testWidgets('no deja quitar el laboratorio', (tester) async {
      final repo = await abrirPantalla(tester);

      await tester.enterText(
        find.byKey(const Key('editar_equipo_laboratorio_field')),
        '   ',
      );
      await guardar(tester);
      await tester.pumpAndSettle();

      expect(repo.actualizaciones, 0);
      // Debajo del campo, no solo en el aviso general del formulario.
      expect(
        find.descendant(
          of: find.byKey(const Key('editar_equipo_laboratorio_field')),
          matching: find.text('El laboratorio es obligatorio'),
        ),
        findsOneWidget,
      );
    });

    testWidgets('a un equipo sin laboratorio se le pide capturarlo', (
      tester,
    ) async {
      final repo = await abrirPantalla(tester, inicial: equipoSinLaboratorio);

      expect(textoDe(tester, 'editar_equipo_laboratorio_field'), '');
      await guardar(tester);
      await tester.pumpAndSettle();
      expect(repo.actualizaciones, 0);
      expect(find.text('El laboratorio es obligatorio'), findsOneWidget);

      await tester.enterText(
        find.byKey(const Key('editar_equipo_laboratorio_field')),
        'Lab de Redes',
      );
      await guardar(tester);
      await tester.pumpAndSettle();
      expect(repo.actualizaciones, 1);
      expect(repo.ultimaSolicitud!.laboratorioNormalizado, 'Lab de Redes');
    });

    testWidgets('el laboratorio admite hasta 120 caracteres', (tester) async {
      await abrirPantalla(tester);

      await tester.enterText(
        find.byKey(const Key('editar_equipo_laboratorio_field')),
        'L' * 130,
      );
      await tester.pump();

      expect(textoDe(tester, 'editar_equipo_laboratorio_field'), 'L' * 120);
    });
  });
}

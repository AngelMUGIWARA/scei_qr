import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scei_qr/features/usuarios/domain/usecases/cambiar_estado_tecnico_usecase.dart';
import 'package:scei_qr/features/usuarios/domain/usecases/editar_tecnico_usecase.dart';
import 'package:scei_qr/features/usuarios/domain/usecases/listar_tecnicos_usecase.dart';
import 'package:scei_qr/features/usuarios/presentation/screens/administrar_tecnicos_screen.dart';
import 'package:provider/provider.dart';
import 'package:scei_qr/features/usuarios/domain/repositories/usuarios_repository.dart';

import 'fakes_usuarios.dart';

void main() {
  Widget app(FakeUsuariosRepository repo) {
    return MaterialApp(
      home: AdministrarTecnicosScreen(
        listarUseCase: ListarTecnicosUseCase(repo),
        cambiarEstadoUseCase: CambiarEstadoTecnicoUseCase(repo),
        editarUseCase: EditarTecnicoUseCase(repo),
      ),
    );
  }

  Future<void> pumpScreen(
    WidgetTester tester,
    FakeUsuariosRepository repo,
  ) async {
    await tester.pumpWidget(app(repo));
    await tester.pump();
    await tester.pumpAndSettle();
  }

  group('AdministrarTecnicosScreen - restablecer cierra sesiones', () {
    Future<void> editar(
      WidgetTester tester,
      FakeUsuariosRepository repo, {
      String? contrasena,
    }) async {
      await pumpScreen(tester, repo);
      final id = repo.tecnicos.first.id;
      await tester.tap(find.byKey(Key('tecnico_editar_$id')));
      await tester.pumpAndSettle();
      if (contrasena != null) {
        await tester.enterText(
          find.byKey(const Key('editar_tecnico_password_field')),
          contrasena,
        );
        await tester.enterText(
          find.byKey(const Key('editar_tecnico_confirmacion_field')),
          contrasena,
        );
      }
      final boton = find.byKey(const Key('editar_tecnico_button'));
      await tester.ensureVisible(boton);
      await tester.pumpAndSettle();
      await tester.tap(boton);
      await tester.pumpAndSettle();
    }

    testWidgets('avisa que se cerraron sus sesiones al restablecer', (
      tester,
    ) async {
      final repo = FakeUsuariosRepository(tecnicos: tecnicosDePrueba());

      await editar(tester, repo, contrasena: 'NuevaPassword123!');

      expect(
        find.text('Técnico actualizado. Se cerraron sus sesiones abiertas.'),
        findsOneWidget,
      );
    });

    testWidgets('sin contraseña nueva conserva el mensaje de siempre', (
      tester,
    ) async {
      final repo = FakeUsuariosRepository(tecnicos: tecnicosDePrueba());

      await editar(tester, repo);

      expect(find.text('Técnico actualizado correctamente'), findsOneWidget);
      expect(find.textContaining('sesiones'), findsNothing);
    });
  });

  group('AdministrarTecnicosScreen - HU-AD-03', () {
    testWidgets('muestra el listado con el estado de cada técnico', (
      tester,
    ) async {
      final repo = FakeUsuariosRepository(tecnicos: tecnicosDePrueba());

      await pumpScreen(tester, repo);

      expect(find.text('Carlos Mena'), findsOneWidget);
      expect(find.text('Lucía López'), findsOneWidget);
      expect(find.text('carlos.mena@utez.edu.mx'), findsOneWidget);
      expect(find.text('Usuario: cmena'), findsOneWidget);
      expect(find.text('Activo'), findsOneWidget);
      expect(find.text('Inactivo'), findsOneWidget);
      expect(repo.listarLlamadas, 1);
    });

    testWidgets('busca técnicos por nombre', (tester) async {
      final repo = FakeUsuariosRepository(tecnicos: tecnicosDePrueba());
      await pumpScreen(tester, repo);

      await tester.enterText(
        find.byKey(const Key('buscar_tecnicos_field')),
        'Lucía',
      );
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pumpAndSettle();

      expect(repo.ultimaBusqueda, 'Lucía');
      expect(find.text('Lucía López'), findsOneWidget);
      expect(find.text('Carlos Mena'), findsNothing);
    });

    testWidgets('filtra por técnicos activos e inactivos', (tester) async {
      final repo = FakeUsuariosRepository(tecnicos: tecnicosDePrueba());
      await pumpScreen(tester, repo);

      await tester.tap(find.byKey(const Key('filtro_tecnicos_activos')));
      await tester.pumpAndSettle();

      expect(repo.ultimoFiltroActivo, isTrue);
      expect(find.text('Carlos Mena'), findsOneWidget);
      expect(find.text('Lucía López'), findsNothing);

      await tester.tap(find.byKey(const Key('filtro_tecnicos_inactivos')));
      await tester.pumpAndSettle();

      expect(repo.ultimoFiltroActivo, isFalse);
      expect(find.text('Carlos Mena'), findsNothing);
      expect(find.text('Lucía López'), findsOneWidget);
    });

    testWidgets('muestra el estado vacío cuando no hay técnicos', (
      tester,
    ) async {
      final repo = FakeUsuariosRepository();

      await pumpScreen(tester, repo);

      expect(find.byKey(const Key('tecnicos_vacio')), findsOneWidget);
      expect(find.text('Aún no hay técnicos registrados'), findsOneWidget);
    });

    testWidgets('desactiva un técnico después de confirmar', (tester) async {
      final repo = FakeUsuariosRepository(tecnicos: tecnicosDePrueba());
      await pumpScreen(tester, repo);

      await tester.tap(find.byKey(const Key('tecnico_switch_7')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('confirmar_estado_dialog')), findsOneWidget);
      expect(find.text('Desactivar técnico'), findsOneWidget);
      expect(
        find.textContaining('incidencias resueltas se conservarán'),
        findsOneWidget,
      );

      await tester.tap(find.byKey(const Key('confirmar_estado_aceptar')));
      await tester.pumpAndSettle();

      expect(repo.cambiarEstadoLlamadas, 1);
      expect(repo.ultimoId, 7);
      expect(repo.ultimoActivo, isFalse);
      expect(
        tester.widget<Switch>(find.byKey(const Key('tecnico_switch_7'))).value,
        isFalse,
      );

      await tester.pump(const Duration(seconds: 5));
    });

    testWidgets('reactiva un técnico inactivo después de confirmar', (
      tester,
    ) async {
      final repo = FakeUsuariosRepository(tecnicos: tecnicosDePrueba());
      await pumpScreen(tester, repo);

      await tester.tap(find.byKey(const Key('tecnico_switch_8')));
      await tester.pumpAndSettle();

      expect(find.text('Reactivar técnico'), findsOneWidget);

      await tester.tap(find.byKey(const Key('confirmar_estado_aceptar')));
      await tester.pumpAndSettle();

      expect(repo.ultimoId, 8);
      expect(repo.ultimoActivo, isTrue);
      expect(
        tester.widget<Switch>(find.byKey(const Key('tecnico_switch_8'))).value,
        isTrue,
      );

      await tester.pump(const Duration(seconds: 5));
    });

    testWidgets('cancelar la confirmación no cambia el estado', (tester) async {
      final repo = FakeUsuariosRepository(tecnicos: tecnicosDePrueba());
      await pumpScreen(tester, repo);

      await tester.tap(find.byKey(const Key('tecnico_switch_7')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('confirmar_estado_cancelar')));
      await tester.pumpAndSettle();

      expect(repo.cambiarEstadoLlamadas, 0);
      expect(
        tester.widget<Switch>(find.byKey(const Key('tecnico_switch_7'))).value,
        isTrue,
      );
    });
  });

  group('AdministrarTecnicosScreen - botón Registrar técnico', () {
    testWidgets('abre el registro y recarga la lista al volver', (
      tester,
    ) async {
      final repo = FakeUsuariosRepository(tecnicos: tecnicosDePrueba());
      // El registro lee el repositorio del contexto, como en la app.
      await tester.pumpWidget(
        Provider<UsuariosRepository>.value(value: repo, child: app(repo)),
      );
      await tester.pump();
      await tester.pumpAndSettle();

      final fab = find.byKey(const Key('registrar_tecnico_fab'));
      expect(fab, findsOneWidget);
      expect(
        find.descendant(of: fab, matching: find.text('Registrar técnico')),
        findsOneWidget,
      );
      final listadosAntes = repo.listarLlamadas;

      await tester.tap(fab);
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('registrar_tecnico_button')), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(AppBar),
          matching: find.text('Registrar técnico'),
        ),
        findsOneWidget,
      );

      // Se agrega un técnico mientras se está en el registro.
      repo.tecnicos = [
        ...repo.tecnicos,
        tecnicoDePrueba(id: 9, nombreCompleto: 'Nora Ruiz', usuario: 'nruiz'),
      ];
      await tester.pageBack();
      await tester.pumpAndSettle();

      expect(repo.listarLlamadas, greaterThan(listadosAntes));
      expect(find.text('Nora Ruiz'), findsOneWidget);
    });
  });
}

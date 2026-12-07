// PR3 del plan de UI: FilaDato, EstadoVacio, filtros plegables, botón de
// escaneo de soporte, filtro de estado compartido y botón de editar.
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:scei_qr/dominio/equipo.dart';
import 'package:scei_qr/dominio/rol.dart';
import 'package:scei_qr/features/alumnos/domain/repositories/alumnos_repository.dart';
import 'package:scei_qr/features/alumnos/domain/usecases/cambiar_estado_alumno_usecase.dart';
import 'package:scei_qr/features/alumnos/domain/usecases/listar_alumnos_usecase.dart';
import 'package:scei_qr/features/alumnos/presentation/screens/gestion_alumnos_screen.dart';
import 'package:scei_qr/features/auth/presentation/providers/auth_provider.dart';
import 'package:scei_qr/features/auth/presentation/screens/homes/soporte_home.dart';
import 'package:scei_qr/features/equipos/domain/usecases/cambiar_estado_equipo_usecase.dart';
import 'package:scei_qr/features/equipos/domain/usecases/listar_equipos_usecase.dart';
import 'package:scei_qr/features/equipos/presentation/screens/listar_equipos_screen.dart';
import 'package:scei_qr/features/incidencias/domain/repositories/incidencias_repository.dart';
import 'package:scei_qr/features/incidencias/presentation/widgets/listado_soporte.dart';
import 'package:scei_qr/features/usuarios/domain/usecases/cambiar_estado_tecnico_usecase.dart';
import 'package:scei_qr/features/usuarios/domain/usecases/editar_tecnico_usecase.dart';
import 'package:scei_qr/features/usuarios/domain/usecases/listar_tecnicos_usecase.dart';
import 'package:scei_qr/features/usuarios/presentation/screens/administrar_tecnicos_screen.dart';
import 'package:scei_qr/presentacion/widgets/boton_editar.dart';
import 'package:scei_qr/presentacion/widgets/estado_vacio.dart';
import 'package:scei_qr/presentacion/widgets/fila_dato.dart';
import 'package:scei_qr/presentacion/widgets/filtro_estado_activo.dart';
import 'package:scei_qr/presentacion/widgets/panel_filtros.dart';

import 'fakes_auth.dart';
import 'fakes_incidencias.dart';
import 'fakes_usuarios.dart';
import 'gestion_alumnos_screen_test.dart' show FakeAlumnosRepository;
import 'listar_equipos_screen_test.dart' show FakeEquiposRepository;

Future<void> _montar(WidgetTester tester, Widget hijo) =>
    tester.pumpWidget(MaterialApp(home: Scaffold(body: hijo)));

void main() {
  group('FilaDato', () {
    testWidgets('muestra «Etiqueta: valor» en un solo texto', (tester) async {
      await _montar(
        tester,
        const FilaDato(
          etiqueta: 'Equipo',
          valor: 'LAB-PC-001',
          icono: Icons.computer_outlined,
          textoKey: Key('dato_equipo'),
        ),
      );

      expect(find.text('Equipo: LAB-PC-001'), findsOneWidget);
      expect(
        tester.widget<Text>(find.byKey(const Key('dato_equipo'))).data,
        'Equipo: LAB-PC-001',
      );
      expect(find.byIcon(Icons.computer_outlined), findsOneWidget);
    });

    testWidgets('sin icono solo muestra el texto', (tester) async {
      await _montar(tester, const FilaDato(etiqueta: 'Tipo', valor: 'Red'));

      expect(find.text('Tipo: Red'), findsOneWidget);
      expect(find.byType(Icon), findsNothing);
    });

    testWidgets('un valor largo se ajusta sin desbordar', (tester) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await _montar(
        tester,
        FilaDato(
          etiqueta: 'Ubicación',
          valor: 'Fila A, mesa 3, junto a la ventana ' * 3,
          icono: Icons.place_outlined,
        ),
      );

      expect(tester.takeException(), isNull);
    });
  });

  group('EstadoVacio', () {
    testWidgets('muestra icono, título, mensaje y acción', (tester) async {
      var tocado = false;
      await _montar(
        tester,
        EstadoVacio(
          key: const Key('vacio'),
          icono: Icons.inbox_outlined,
          titulo: 'No hay incidencias reportadas',
          mensaje: 'Cuando un alumno reporte una falla, aparecerá aquí.',
          accion: TextButton(
            onPressed: () => tocado = true,
            child: const Text('Reintentar'),
          ),
        ),
      );

      expect(find.byIcon(Icons.inbox_outlined), findsOneWidget);
      expect(find.text('No hay incidencias reportadas'), findsOneWidget);
      expect(
        find.text('Cuando un alumno reporte una falla, aparecerá aquí.'),
        findsOneWidget,
      );
      await tester.tap(find.text('Reintentar'));
      expect(tocado, isTrue);
    });

    testWidgets('desplazable permite deslizar para actualizar', (tester) async {
      var actualizado = false;
      await _montar(
        tester,
        RefreshIndicator(
          onRefresh: () async => actualizado = true,
          child: const EstadoVacio(
            desplazable: true,
            icono: Icons.history,
            titulo: 'Aún no has resuelto incidencias',
            mensaje: 'Las que resuelvas aparecerán aquí como referencia.',
          ),
        ),
      );

      await tester.fling(
        find.text('Aún no has resuelto incidencias'),
        const Offset(0, 300),
        1000,
      );
      await tester.pumpAndSettle();
      expect(actualizado, isTrue);
    });

    testWidgets('en línea solo muestra el texto', (tester) async {
      await _montar(
        tester,
        const EstadoVacio.enLinea('Sin usos en este periodo'),
      );

      expect(find.text('Sin usos en este periodo'), findsOneWidget);
      expect(find.byType(Icon), findsNothing);
    });
  });

  group('PanelFiltros', () {
    Widget panel({int activos = 0}) => PanelFiltros(
      botonKey: const Key('filtros'),
      activos: activos,
      acciones: [TextButton(onPressed: () {}, child: const Text('Limpiar'))],
      child: const Text('Contenido del panel'),
    );

    testWidgets('empieza plegado y se abre y cierra con el botón', (
      tester,
    ) async {
      await _montar(tester, panel());

      expect(find.text('Filtros'), findsOneWidget);
      expect(find.text('Contenido del panel'), findsNothing);
      // Las acciones quedan a la vista aunque esté plegado.
      expect(find.text('Limpiar'), findsOneWidget);

      await tester.tap(find.byKey(const Key('filtros')));
      await tester.pumpAndSettle();
      expect(find.text('Contenido del panel'), findsOneWidget);

      await tester.tap(find.byKey(const Key('filtros')));
      await tester.pumpAndSettle();
      expect(find.text('Contenido del panel'), findsNothing);
    });

    testWidgets('indica cuántos filtros hay aplicados', (tester) async {
      await _montar(tester, panel(activos: 2));
      expect(find.text('Filtros (2)'), findsOneWidget);
    });
  });

  group('Filtros plegables en Administrar equipos', () {
    const equipo = Equipo(
      id: 1,
      identificador: 'PC-001',
      nombre: 'PC-001',
      laboratorio: 'Lab de Redes',
      ubicacion: 'Fila A',
      activo: true,
    );

    testWidgets('la búsqueda se ve siempre; el resto, al desplegar', (
      tester,
    ) async {
      final repo = FakeEquiposRepository([equipo]);
      await tester.pumpWidget(
        MaterialApp(
          home: ListarEquiposScreen(
            listarEquiposUseCase: ListarEquiposUseCase(repo),
            cambiarEstadoEquipoUseCase: CambiarEstadoEquipoUseCase(repo),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('equipos_busqueda_field')), findsOneWidget);
      for (final key in [
        'equipos_ubicacion_field',
        'equipos_laboratorio_filtro',
        'equipos_estado_filtro',
      ]) {
        expect(find.byKey(Key(key)), findsNothing, reason: key);
      }

      await tester.tap(find.byKey(const Key('equipos_filtros_toggle')));
      await tester.pumpAndSettle();

      expect(find.text('Filtrar por ubicación'), findsOneWidget);
      for (final key in [
        'equipos_ubicacion_field',
        'equipos_laboratorio_filtro',
        'equipos_estado_filtro',
      ]) {
        expect(find.byKey(Key(key)), findsOneWidget, reason: key);
      }

      // Un filtro aplicado se cuenta y se conserva al plegar.
      await tester.enterText(
        find.byKey(const Key('equipos_ubicacion_field')),
        'Fila',
      );
      await tester.pumpAndSettle(const Duration(seconds: 1));
      await tester.tap(find.byKey(const Key('equipos_filtros_toggle')));
      await tester.pumpAndSettle();
      expect(find.text('Filtros (1)'), findsOneWidget);
      expect(find.byKey(const Key('equipos_limpiar_filtros')), findsOneWidget);
      expect(repo.ultimaUbicacion, 'Fila');
    });
  });

  group('Bandeja de soporte', () {
    Future<void> montarBandeja(WidgetTester tester) async {
      await tester.pumpWidget(
        Provider<IncidenciasRepository>.value(
          value: FakeIncidenciasRepository(),
          child: const MaterialApp(home: Scaffold(body: BandejaSoporte())),
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('los filtros se pliegan y se despliegan', (tester) async {
      await montarBandeja(tester);

      expect(find.byKey(const Key('incidencias_filtro_estado')), findsNothing);
      expect(find.byKey(const Key('incidencias_filtro_fechas')), findsNothing);

      await tester.tap(find.byKey(const Key('incidencias_filtros_toggle')));
      await tester.pumpAndSettle();

      expect(
        find.byKey(const Key('incidencias_filtro_estado')),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('incidencias_filtro_laboratorio')),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('incidencias_filtro_fechas')),
        findsOneWidget,
      );
    });

    testWidgets('en el historial la búsqueda queda siempre visible', (
      tester,
    ) async {
      await montarBandeja(tester);
      await tester.tap(find.byKey(const Key('bandeja_historial')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('historial_buscar')), findsOneWidget);
      expect(find.byKey(const Key('incidencias_filtro_fechas')), findsNothing);
    });

    testWidgets('«Mis incidencias» no se corta en pantallas angostas', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await montarBandeja(tester);

      final texto = tester.renderObject<RenderParagraph>(
        find.text('Mis incidencias'),
      );
      expect(
        texto.size.width,
        greaterThanOrEqualTo(texto.getMaxIntrinsicWidth(double.infinity)),
      );
    });
  });

  group('Inicio de soporte', () {
    testWidgets('muestra el botón «Escanear QR» como acción flotante', (
      tester,
    ) async {
      final auth = await authConSesion(rol: Rol.soporteTecnico);
      await tester.pumpWidget(
        MultiProvider(
          providers: [
            Provider<IncidenciasRepository>.value(
              value: FakeIncidenciasRepository(),
            ),
            ChangeNotifierProvider<AuthProvider>.value(value: auth),
          ],
          child: const MaterialApp(home: SoporteHome()),
        ),
      );
      await tester.pumpAndSettle();

      final boton = find.byKey(const Key('soporte_escanear_qr'));
      expect(boton, findsOneWidget);
      expect(tester.widget(boton), isA<FloatingActionButton>());
      expect(
        find.descendant(of: boton, matching: find.text('Escanear QR')),
        findsOneWidget,
      );
      // Una sola entrada al escáner: ya no está repetida en la barra.
      expect(find.byIcon(Icons.qr_code_scanner), findsOneWidget);
    });
  });

  group('FiltroEstadoActivo', () {
    testWidgets('es un control segmentado que avisa el valor elegido', (
      tester,
    ) async {
      final elegidos = <bool?>[];
      await _montar(
        tester,
        FiltroEstadoActivo(
          activo: null,
          alCambiar: elegidos.add,
          claveOpcion: (opcion) => Key('opcion_${opcion.name}'),
        ),
      );

      expect(find.byType(SegmentedButton<OpcionEstadoActivo>), findsOneWidget);
      for (final texto in ['Todos', 'Activos', 'Inactivos']) {
        expect(find.text(texto), findsOneWidget, reason: texto);
      }
      await tester.tap(find.byKey(const Key('opcion_activos')));
      await tester.tap(find.byKey(const Key('opcion_inactivos')));
      expect(elegidos, [true, false]);
    });

    testWidgets('marca la opción del valor actual', (tester) async {
      await _montar(
        tester,
        FiltroEstadoActivo(activo: false, alCambiar: (_) {}),
      );
      final control = tester.widget<SegmentedButton<OpcionEstadoActivo>>(
        find.byType(SegmentedButton<OpcionEstadoActivo>),
      );
      expect(control.selected, {OpcionEstadoActivo.inactivos});
    });
  });

  group('BotonEditar', () {
    testWidgets('usa el color primario, también dentro de un ListTile', (
      tester,
    ) async {
      final tema = ThemeData(
        colorSchemeSeed: Colors.teal,
        listTileTheme: const ListTileThemeData(iconColor: Colors.red),
      );
      await tester.pumpWidget(
        MaterialApp(
          theme: tema,
          home: Scaffold(
            body: Column(
              children: [
                BotonEditar(
                  key: const Key('suelto'),
                  tooltip: 'Editar',
                  onPressed: () {},
                ),
                ListTile(
                  trailing: BotonEditar(
                    key: const Key('en_lista'),
                    tooltip: 'Editar',
                    onPressed: () {},
                  ),
                ),
              ],
            ),
          ),
        ),
      );

      final primario = tema.colorScheme.primary;
      for (final key in ['suelto', 'en_lista']) {
        final icono = tester.renderObject<RenderParagraph>(
          find.descendant(
            of: find.byKey(Key(key)),
            matching: find.byType(RichText),
          ),
        );
        // El color con que se dibuja el icono.
        expect(icono.text.style?.color, primario, reason: key);
      }
    });
  });

  group('Administrar técnicos', () {
    Future<void> montarTecnicos(
      WidgetTester tester,
      FakeUsuariosRepository repo,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          home: AdministrarTecnicosScreen(
            listarUseCase: ListarTecnicosUseCase(repo),
            cambiarEstadoUseCase: CambiarEstadoTecnicoUseCase(repo),
            editarUseCase: EditarTecnicoUseCase(repo),
          ),
        ),
      );
      await tester.pump();
      await tester.pumpAndSettle();
    }

    testWidgets('usa el filtro de estado compartido', (tester) async {
      await montarTecnicos(
        tester,
        FakeUsuariosRepository(tecnicos: tecnicosDePrueba()),
      );
      expect(find.byType(FiltroEstadoActivo), findsOneWidget);
      expect(find.byType(ChoiceChip), findsNothing);
    });

    testWidgets('con un filtro sin resultados avisa que no hay coincidencias', (
      tester,
    ) async {
      final repo = FakeUsuariosRepository(tecnicos: [tecnicoDePrueba()]);
      await montarTecnicos(tester, repo);

      await tester.tap(find.byKey(const Key('filtro_tecnicos_inactivos')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('tecnicos_vacio')), findsOneWidget);
      expect(find.text('No hay técnicos que coincidan'), findsOneWidget);
      expect(find.text('Aún no hay técnicos registrados'), findsNothing);
      // Los filtros están a la vista: no se ofrece limpiarlos.
      expect(find.text('Limpiar filtros'), findsNothing);
    });

    testWidgets('con una búsqueda sin resultados avisa lo mismo', (
      tester,
    ) async {
      final repo = FakeUsuariosRepository(tecnicos: [tecnicoDePrueba()]);
      await montarTecnicos(tester, repo);

      await tester.enterText(
        find.byKey(const Key('buscar_tecnicos_field')),
        'Nadie',
      );
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pumpAndSettle();

      expect(find.text('No hay técnicos que coincidan'), findsOneWidget);
      expect(find.text('Aún no hay técnicos registrados'), findsNothing);
    });
  });

  group('Gestionar alumnos', () {
    Future<void> montarAlumnos(
      WidgetTester tester,
      FakeAlumnosRepository repo,
    ) async {
      await tester.pumpWidget(
        Provider<AlumnosRepository>.value(
          value: repo,
          child: MaterialApp(
            home: GestionAlumnosScreen(
              listarUseCase: ListarAlumnosUseCase(repo),
              cambiarUseCase: CambiarEstadoAlumnoUseCase(repo),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('sin alumnos ni búsqueda invita a registrar el primero', (
      tester,
    ) async {
      await montarAlumnos(tester, FakeAlumnosRepository());

      expect(find.byKey(const Key('gestion_alumnos_vacio')), findsOneWidget);
      expect(find.byType(EstadoVacio), findsOneWidget);
      expect(find.text('Aún no hay alumnos registrados'), findsOneWidget);
      expect(
        find.text(
          'Usa el botón «Registrar alumno» para dar de alta el primero.',
        ),
        findsOneWidget,
      );
      expect(
        find.text('No hay cuentas de alumno que coincidan con la búsqueda.'),
        findsNothing,
      );
    });

    testWidgets('una búsqueda sin resultados lo dice', (tester) async {
      await montarAlumnos(tester, FakeAlumnosRepository());

      await tester.enterText(
        find.byKey(const Key('alumno_busqueda_field')),
        'Nadie',
      );
      await tester.testTextInput.receiveAction(TextInputAction.search);
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('gestion_alumnos_vacio')), findsOneWidget);
      expect(
        find.text('No hay cuentas de alumno que coincidan con la búsqueda.'),
        findsOneWidget,
      );
      expect(find.text('Aún no hay alumnos registrados'), findsNothing);
      // Sin botones nuevos: solo los que ya tenía la pantalla.
      expect(find.text('Limpiar filtros'), findsNothing);
    });
  });
}

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scei_qr/presentacion/widgets/encabezado_seccion.dart';
import 'package:scei_qr/presentacion/widgets/tarjeta_usuario.dart';
import 'package:scei_qr/presentacion/widgets/tile_menu.dart';

Future<void> _montar(WidgetTester tester, Widget hijo) => tester.pumpWidget(
  MaterialApp(
    home: Scaffold(body: ListView(children: [hijo])),
  ),
);

void main() {
  group('TarjetaUsuario', () {
    testWidgets('muestra nombre, rol y usuario', (tester) async {
      await _montar(
        tester,
        const TarjetaUsuario(
          nombre: 'Lucía Fernández',
          rol: 'Administrador',
          usuario: 'admin',
        ),
      );

      expect(find.byKey(const Key('tarjeta_usuario')), findsOneWidget);
      expect(find.text('Lucía Fernández'), findsOneWidget);
      expect(find.text('Administrador · admin'), findsOneWidget);
      expect(find.byIcon(Icons.person), findsOneWidget);
    });

    testWidgets('muestra la acción y el icono indicados', (tester) async {
      await _montar(
        tester,
        TarjetaUsuario(
          nombre: 'Ana',
          rol: 'Alumno',
          usuario: 'A0001',
          icono: Icons.school,
          accion: TextButton(
            key: const Key('accion'),
            onPressed: () {},
            child: const Text('Acción'),
          ),
        ),
      );

      expect(find.byIcon(Icons.school), findsOneWidget);
      expect(
        find.descendant(
          of: find.byKey(const Key('tarjeta_usuario')),
          matching: find.byKey(const Key('accion')),
        ),
        findsOneWidget,
      );
    });

    testWidgets('sin acción no agrega nada al pie', (tester) async {
      await _montar(
        tester,
        const TarjetaUsuario(nombre: 'Ana', rol: 'Alumno', usuario: 'A0001'),
      );

      expect(find.byType(TextButton), findsNothing);
    });
  });

  group('TileMenu', () {
    testWidgets('es un ListTile con icono, título, chevron y acción', (
      tester,
    ) async {
      var toques = 0;
      await _montar(
        tester,
        TileMenu(
          key: const Key('opcion'),
          icono: Icons.computer,
          titulo: 'Administrar equipos',
          alSeleccionar: () => toques++,
        ),
      );

      final tile = tester.widget<ListTile>(find.byKey(const Key('opcion')));
      expect(
        tile.title,
        isA<Text>().having((t) => t.data, 'texto', 'Administrar equipos'),
      );
      expect(tile.subtitle, isNull);
      expect(find.byIcon(Icons.computer), findsOneWidget);
      expect(find.byIcon(Icons.chevron_right), findsOneWidget);

      await tester.tap(find.byKey(const Key('opcion')));
      expect(toques, 1);
    });

    testWidgets('muestra el subtítulo cuando se indica', (tester) async {
      await _montar(
        tester,
        TileMenu(
          icono: Icons.qr_code_scanner,
          titulo: 'Escanear código QR',
          subtitulo: 'Identifica el equipo con su código',
        ),
      );

      expect(find.text('Escanear código QR'), findsOneWidget);
      expect(find.text('Identifica el equipo con su código'), findsOneWidget);
    });
  });

  group('EncabezadoSeccion', () {
    testWidgets('se anuncia como encabezado', (tester) async {
      final semantica = tester.ensureSemantics();
      await _montar(tester, const EncabezadoSeccion(titulo: 'Personas'));

      expect(
        find.byKey(const ValueKey('menu_seccion_Personas')),
        findsOneWidget,
      );
      expect(
        tester.getSemantics(find.text('Personas')),
        matchesSemantics(label: 'Personas', isHeader: true),
      );
      semantica.dispose();
    });
  });
}

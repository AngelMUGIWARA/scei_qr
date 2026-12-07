import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:scei_qr/dominio/rol.dart';
import 'package:scei_qr/dominio/uso.dart';
import 'package:scei_qr/features/auth/presentation/providers/auth_provider.dart';
import 'package:scei_qr/features/auth/presentation/screens/homes/admin_home.dart';
import 'package:scei_qr/features/auth/presentation/screens/homes/alumno_home.dart';
import 'package:scei_qr/features/auth/presentation/screens/homes/boton_cerrar_sesion.dart';
import 'package:scei_qr/features/usos/domain/pagina_usos.dart';
import 'package:scei_qr/features/usos/domain/repositories/usos_repository.dart';
import 'package:scei_qr/presentacion/widgets/tarjeta_usuario.dart';

import 'fakes_auth.dart';

class _SinUsoActivo implements UsosRepository {
  @override
  Future<Uso?> obtenerUsoActivo() async => null;

  @override
  Future<Uso> finalizarUso(int usoId) async => throw UnimplementedError();

  @override
  Future<Uso> iniciarUso(
    String qrToken, {
    required String accessToken,
    String? idempotencyKey,
  }) async => throw UnimplementedError();

  @override
  Future<PaginaUsos> obtenerMisRegistros({
    required int cantidad,
    int? antesDeId,
  }) async => throw UnimplementedError();
}

Future<void> _montar(WidgetTester tester, Rol rol, Widget home) async {
  tester.view.physicalSize = const Size(1080, 2400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final auth = await authConSesion(rol: rol);
  await tester.pumpWidget(
    MultiProvider(
      providers: [
        Provider<UsosRepository>.value(value: _SinUsoActivo()),
        ChangeNotifierProvider<AuthProvider>.value(value: auth),
      ],
      child: MaterialApp(home: home),
    ),
  );
  await tester.pumpAndSettle();
}

Finder _enBarra(Finder finder) =>
    find.descendant(of: find.byType(AppBar), matching: finder);

void main() {
  group('Menú del administrador', () {
    testWidgets('agrupa las 10 opciones bajo encabezados fijos', (
      tester,
    ) async {
      await _montar(tester, Rol.administrador, const AdminHome());

      // Orden visual de arriba hacia abajo: encabezado y sus opciones.
      const esperado = [
        'Personas',
        'Administrar técnicos',
        'Gestionar alumnos',
        'Registrar técnico',
        'Equipos',
        'Registrar equipo',
        'Administrar equipos',
        'Gestionar códigos QR',
        'Seguimiento',
        'Consultar historial de uso',
        'Supervisar incidencias',
        'Reportes',
        'Consultar estadísticas',
        'Exportar reportes',
      ];
      double y(String texto) {
        final f = find.text(texto);
        expect(f, findsOneWidget, reason: texto);
        return tester.getTopLeft(f).dy;
      }

      final posiciones = esperado.map(y).toList();
      for (var i = 1; i < posiciones.length; i++) {
        expect(
          posiciones[i],
          greaterThan(posiciones[i - 1]),
          reason: '${esperado[i]} va después de ${esperado[i - 1]}',
        );
      }
      for (final seccion in [
        'Personas',
        'Equipos',
        'Seguimiento',
        'Reportes',
      ]) {
        expect(find.byKey(ValueKey('menu_seccion_$seccion')), findsOneWidget);
      }
      // Encabezados fijos: no se colapsan.
      expect(find.byType(ExpansionTile), findsNothing);
      expect(find.text('Administrar soporte'), findsNothing);
    });

    testWidgets('el nombre está en la tarjeta y no en la barra', (
      tester,
    ) async {
      await _montar(tester, Rol.administrador, const AdminHome());

      expect(find.text('Panel de administración'), findsOneWidget);
      expect(_enBarra(find.text('Lucía Fernández')), findsNothing);
      expect(
        find.descendant(
          of: find.byType(TarjetaUsuario),
          matching: find.text('Lucía Fernández'),
        ),
        findsOneWidget,
      );
      expect(find.text('Administrador · alumno1'), findsOneWidget);
    });

    testWidgets('cerrar sesión con etiqueta visible en la tarjeta', (
      tester,
    ) async {
      await _montar(tester, Rol.administrador, const AdminHome());

      final boton = find.byKey(const Key('logout_button'));
      expect(
        find.descendant(of: find.byType(TarjetaUsuario), matching: boton),
        findsOneWidget,
      );
      expect(
        find.descendant(of: boton, matching: find.text('Cerrar sesión')),
        findsOneWidget,
      );
    });
  });

  group('Home del alumno', () {
    testWidgets('tarjeta de usuario con cerrar sesión y nombre fuera de la '
        'barra', (tester) async {
      await _montar(tester, Rol.alumno, const AlumnoHome());

      expect(find.text('Alumno'), findsOneWidget);
      expect(_enBarra(find.text('Lucía Fernández')), findsNothing);
      expect(
        find.descendant(
          of: find.byType(TarjetaUsuario),
          matching: find.byKey(const Key('logout_button')),
        ),
        findsOneWidget,
      );
      expect(find.text('Escanear código QR'), findsOneWidget);
      expect(find.text('Registrar uso de un equipo'), findsOneWidget);
    });
  });

  group('BotonCerrarSesion', () {
    testWidgets('muestra la etiqueta, conserva el tooltip y confirma', (
      tester,
    ) async {
      final auth = await authConSesion();
      await tester.pumpWidget(
        ChangeNotifierProvider<AuthProvider>.value(
          value: auth,
          child: const MaterialApp(
            home: Scaffold(body: Center(child: BotonCerrarSesion())),
          ),
        ),
      );

      final boton = find.byKey(const Key('logout_button'));
      expect(
        find.descendant(of: boton, matching: find.text('Cerrar sesión')),
        findsOneWidget,
      );
      expect(find.byTooltip('Cerrar sesión'), findsOneWidget);

      await tester.tap(boton);
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('confirmar_cierre')), findsOneWidget);
      await tester.tap(find.byKey(const Key('confirmar_cierre_cancelar')));
      await tester.pumpAndSettle();
      expect(auth.session, isNotNull);
    });
  });
}

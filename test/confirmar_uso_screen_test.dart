import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:scei_qr/core/errors/app_exception.dart';
import 'package:scei_qr/dominio/equipo.dart';
import 'package:scei_qr/dominio/uso.dart';
import 'package:scei_qr/features/usos/domain/pagina_usos.dart';
import 'package:scei_qr/features/usos/domain/repositories/usos_repository.dart';
import 'package:scei_qr/features/usos/domain/usecases/registrar_uso_usecase.dart';
import 'package:scei_qr/features/usos/domain/usecases/sincronizar_usos_pendientes_usecase.dart';
import 'package:scei_qr/features/usos/presentation/providers/sincronizacion_usos_provider.dart';
import 'package:scei_qr/features/usos/presentation/screens/confirmar_uso_screen.dart';

import 'fakes_usos.dart';

class _FakeUsosRepository implements UsosRepository {
  // HU-AL-05: no se usa en estas pruebas.
  @override
  Future<PaginaUsos> obtenerMisRegistros({
    required int desde,
    required int cantidad,
  }) async => throw UnimplementedError();

  // HU-AL-04: no se usa en estas pruebas.
  @override
  Future<Uso?> obtenerUsoActivo() async => null;

  @override
  Future<Uso> finalizarUso(int usoId) async => throw UnimplementedError();

  _FakeUsosRepository({this.uso, this.error});

  Uso? uso;
  Object? error;
  void Function()? alEnviar;
  final List<String> tokens = [];

  @override
  Future<Uso> iniciarUso(
    String qrToken, {
    required String accessToken,
    String? idempotencyKey,
  }) async {
    alEnviar?.call();
    tokens.add(qrToken);
    if (error != null) throw error!;
    return uso!;
  }
}

const equipo = Equipo(
  id: 12,
  identificador: 'LAB-PC-001',
  nombre: 'LAB-PC-001',
  ubicacion: 'Fila A, Mesa 3',
  activo: true,
  qrToken: 'qr-token',
);

final usoRegistrado = Uso(
  id: 5,
  alumnoId: 9,
  equipoId: 12,
  inicio: DateTime.utc(2026, 11, 8, 15, 30),
  estado: EstadoUso.activo,
  equipo: equipo,
);

Future<FakeColaUsosPendientes> _pantalla(
  WidgetTester tester,
  _FakeUsosRepository repo,
) async {
  final cola = FakeColaUsosPendientes();
  await tester.pumpWidget(
    MaterialApp(
      home: ConfirmarUsoScreen(
        equipo: equipo,
        qrToken: 'qr-token',
        registrarUsoUseCase: RegistrarUsoUseCase(repo, cola, sesionAlumno),
      ),
    ),
  );
  return cola;
}

void main() {
  group('ConfirmarUsoScreen — HU-AL-03', () {
    testWidgets('pide confirmación antes de guardar y muestra el equipo', (
      tester,
    ) async {
      final repo = _FakeUsosRepository(uso: usoRegistrado);
      await _pantalla(tester, repo);

      expect(
        find.byKey(const Key('confirmar_uso_confirmando')),
        findsOneWidget,
      );
      expect(find.text('Equipo identificado'), findsOneWidget);
      expect(find.text('LAB-PC-001'), findsOneWidget);
      expect(find.text('Ubicación: Fila A, Mesa 3'), findsOneWidget);
      expect(find.byKey(const Key('confirmar_uso_confirmar')), findsOneWidget);
      expect(repo.tokens, isEmpty);
    });

    testWidgets('al confirmar guarda y muestra la confirmación visual', (
      tester,
    ) async {
      final repo = _FakeUsosRepository(uso: usoRegistrado);
      await _pantalla(tester, repo);

      await tester.tap(find.byKey(const Key('confirmar_uso_confirmar')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('confirmar_uso_registrado')), findsOneWidget);
      expect(find.text('Uso registrado'), findsOneWidget);
      expect(
        find.byKey(const Key('confirmar_uso_registrado_inicio')),
        findsOneWidget,
      );
      expect(find.textContaining('08/11/2026'), findsOneWidget);
      expect(repo.tokens, ['qr-token']);
    });

    testWidgets('sin conexión deja el uso pendiente y lo encola', (
      tester,
    ) async {
      final repo = _FakeUsosRepository(error: const NetworkException());
      final cola = await _pantalla(tester, repo);

      await tester.tap(find.byKey(const Key('confirmar_uso_confirmar')));
      await tester.pumpAndSettle();

      expect(
        find.byKey(const Key('confirmar_uso_pendiente')),
        findsOneWidget,
      );
      expect(find.text('Uso pendiente de sincronizar'), findsOneWidget);
      expect(
        find.byKey(const Key('confirmar_uso_pendiente_listo')),
        findsOneWidget,
      );
      expect(cola.items, hasLength(1));
      expect(cola.items.single.qrToken, 'qr-token');

      repo
        ..error = null
        ..uso = usoRegistrado;
      await tester.tap(
        find.byKey(const Key('confirmar_uso_pendiente_reintentar')),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('confirmar_uso_registrado')), findsOneWidget);
      expect(cola.items, isEmpty);
    });

    testWidgets('al quedar pendiente pide sincronizar sin otra señal', (
      tester,
    ) async {
      final repo = _FakeUsosRepository(
        uso: usoRegistrado,
        error: const NetworkException(),
      );
      final cola = FakeColaUsosPendientes();
      final sincronizacion = SincronizacionUsosProvider(
        sincronizarUseCase: SincronizarUsosPendientesUseCase(
          repo,
          cola,
          sesionAlumno,
        ),
        cola: cola,
      );
      addTearDown(sincronizacion.dispose);
      await sincronizacion.cambiarAlumno(9);
      await tester.pumpWidget(
        ChangeNotifierProvider.value(
          value: sincronizacion,
          child: MaterialApp(
            home: ConfirmarUsoScreen(
              equipo: equipo,
              qrToken: 'qr-token',
              registrarUsoUseCase: RegistrarUsoUseCase(
                repo,
                cola,
                sesionAlumno,
              ),
            ),
          ),
        ),
      );

      // La red vuelve justo después del primer intento.
      repo.alEnviar = () {
        if (repo.tokens.isNotEmpty) repo.error = null;
      };
      await tester.tap(find.byKey(const Key('confirmar_uso_confirmar')));
      await tester.pumpAndSettle();

      expect(repo.tokens, hasLength(2));
      expect(cola.items, isEmpty);
      expect(find.byKey(const Key('confirmar_uso_registrado')), findsOneWidget);
      expect(find.byKey(const Key('confirmar_uso_pendiente')), findsNothing);
    });

    testWidgets('rechazo en segundo plano: se muestra y al salir no se repite', (
      tester,
    ) async {
      final repo = _FakeUsosRepository(error: const NetworkException());
      final cola = FakeColaUsosPendientes();
      final red = StreamController<List<ConnectivityResult>>(sync: true);
      addTearDown(red.close);
      final sincronizacion = SincronizacionUsosProvider(
        sincronizarUseCase: SincronizarUsosPendientesUseCase(
          repo,
          cola,
          sesionAlumno,
        ),
        cola: cola,
        cambiosConectividad: red.stream,
      )..iniciar();
      addTearDown(sincronizacion.dispose);
      await sincronizacion.cambiarAlumno(9);
      await tester.pumpWidget(
        ChangeNotifierProvider.value(
          value: sincronizacion,
          child: MaterialApp(
            home: Builder(
              builder: (context) => Scaffold(
                body: TextButton(
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => ConfirmarUsoScreen(
                        equipo: equipo,
                        qrToken: 'qr-token',
                        registrarUsoUseCase: RegistrarUsoUseCase(
                          repo,
                          cola,
                          sesionAlumno,
                        ),
                      ),
                    ),
                  ),
                  child: const Text('abrir'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('abrir'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('confirmar_uso_confirmar')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('confirmar_uso_pendiente')), findsOneWidget);

      repo.error = const ConflictException('El equipo ya está en uso.');
      red.add([ConnectivityResult.wifi]);
      await tester.pumpAndSettle();

      expect(find.text('El equipo ya está en uso.'), findsOneWidget);
      expect(find.byKey(const Key('confirmar_uso_reintentar')), findsNothing);
      expect(sincronizacion.descartados, hasLength(1));

      await tester.tap(find.byKey(const Key('confirmar_uso_volver')));
      await tester.pumpAndSettle();

      expect(cola.rechazados, isEmpty);
      expect(sincronizacion.descartados, isEmpty);
    });

    testWidgets('conflicto 409 muestra el mensaje sin botón de reintentar', (
      tester,
    ) async {
      final repo = _FakeUsosRepository(
        error: const ConflictException(
          'El equipo ya está en uso. Finaliza el uso actual.',
        ),
      );
      await _pantalla(tester, repo);

      await tester.tap(find.byKey(const Key('confirmar_uso_confirmar')));
      await tester.pumpAndSettle();

      expect(
        find.text('El equipo ya está en uso. Finaliza el uso actual.'),
        findsOneWidget,
      );
      expect(find.byKey(const Key('confirmar_uso_reintentar')), findsNothing);
      expect(find.byKey(const Key('confirmar_uso_volver')), findsOneWidget);
    });
  });
}

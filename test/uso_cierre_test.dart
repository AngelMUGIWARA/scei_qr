// HU-AL-04: los usos olvidados se cierran solos o los cierra administración;
// el alumno ve cómo terminó y su tarjeta se actualiza con el aviso.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:scei_qr/core/errors/app_exception.dart';
import 'package:scei_qr/core/push/push_service.dart';
import 'package:scei_qr/dominio/aviso_push.dart';
import 'package:scei_qr/dominio/equipo.dart';
import 'package:scei_qr/dominio/rol.dart';
import 'package:scei_qr/dominio/sesion.dart';
import 'package:scei_qr/dominio/uso.dart';
import 'package:scei_qr/features/auth/domain/usecases/cerrar_sesion_usecase.dart';
import 'package:scei_qr/features/auth/domain/usecases/login_usecase.dart';
import 'package:scei_qr/features/auth/domain/usecases/restore_session_usecase.dart';
import 'package:scei_qr/features/auth/presentation/providers/auth_provider.dart';
import 'package:scei_qr/features/incidencias/domain/repositories/incidencias_repository.dart';
import 'package:scei_qr/features/notificaciones/domain/notificaciones_repository.dart';
import 'package:scei_qr/features/notificaciones/presentation/coordinador_push.dart';
import 'package:scei_qr/features/usos/data/models/uso_model.dart';
import 'package:scei_qr/features/usos/domain/pagina_usos.dart';
import 'package:scei_qr/features/usos/domain/repositories/usos_repository.dart';
import 'package:scei_qr/features/usos/domain/usecases/finalizar_uso_usecase.dart';
import 'package:scei_qr/features/usos/domain/usecases/obtener_mis_registros_usecase.dart';
import 'package:scei_qr/features/usos/domain/usecases/obtener_uso_activo_usecase.dart';
import 'package:scei_qr/features/usos/presentation/providers/cambios_de_uso.dart';
import 'package:scei_qr/features/usos/presentation/screens/mis_registros_screen.dart';
import 'package:scei_qr/features/usos/presentation/widgets/uso_activo_card.dart';

import 'fakes_auth.dart';
import 'fakes_incidencias.dart';

const _equipo = Equipo(
  id: 12,
  identificador: 'LAB-PC-001',
  ubicacion: 'Fila A',
  laboratorio: 'Lab 1',
  activo: true,
);

Uso _uso(int id, {CierreUso? cierre, bool activo = false}) {
  final inicio = DateTime.utc(2026, 11, 8, 15, 30);
  return Uso(
    id: id,
    alumnoId: 1,
    equipoId: 12,
    inicio: inicio,
    fin: activo ? null : inicio.add(const Duration(hours: 4)),
    estado: activo ? EstadoUso.activo : EstadoUso.finalizado,
    equipo: _equipo,
    cierre: cierre,
  );
}

class _Usos implements UsosRepository {
  List<Uso> registros = const [];
  Uso? activo;
  Object? errorFinalizar;
  int consultas = 0;

  @override
  Future<PaginaUsos> obtenerMisRegistros({
    required int cantidad,
    int? antesDeId,
  }) async => PaginaUsos(registros: registros, hayMas: false);

  @override
  Future<Uso?> obtenerUsoActivo() async {
    consultas++;
    return activo;
  }

  @override
  Future<Uso> finalizarUso(int usoId) async {
    final error = errorFinalizar;
    if (error != null) throw error;
    return _uso(usoId, cierre: CierreUso.alumno);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Push implements PushService {
  final abiertosCtl = StreamController<AvisoPush>.broadcast();
  final recibidosCtl = StreamController<AvisoPush>.broadcast();

  @override
  Future<bool> pedirPermiso() async => true;

  @override
  Future<String?> token() async => null;

  @override
  Stream<String> get tokenRenovado => const Stream.empty();

  @override
  Stream<AvisoPush> get abiertos => abiertosCtl.stream;

  @override
  Stream<AvisoPush> get recibidos => recibidosCtl.stream;

  @override
  Future<AvisoPush?> inicial() async => null;
}

class _Notificaciones implements NotificacionesRepository {
  @override
  Future<void> registrar(String tokenTelefono) async {}
}

class _Permiso implements PermisoNotificaciones {
  @override
  Future<bool> yaSePidio() async => true;

  @override
  Future<void> marcarPedido() async {}
}

class _Contador {
  int veces = 0;
}

AvisoPush _avisoUso({int usuario = 1}) => AvisoPush.deDatos(
  {'tipo': 'uso', 'usoId': '5', 'usuarioId': '$usuario'},
  titulo: 'Tu uso de LAB-PC-001 se cerró automáticamente',
  cuerpo: 'Pasaron 4 horas sin finalizarlo.',
)!;

void main() {
  group('UsoModel.cierre', () {
    Map<String, dynamic> json(Object? cierre, [Object? cerradoPor]) => {
      'id': 5,
      'alumnoId': 1,
      'equipoId': 12,
      'inicio': '2026-11-08T15:30:00.000Z',
      'fin': '2026-11-08T19:30:00.000Z',
      'estado': 'FINALIZADO',
      'cierre': cierre,
      'cerradoPor': cerradoPor,
    };

    for (final (valor, esperado) in [
      ('ALUMNO', CierreUso.alumno),
      ('ADMIN', CierreUso.admin),
      ('AUTOMATICO', CierreUso.automatico),
      (null, null),
      ('OTRO', null),
      (3, null),
    ]) {
      test('$valor → $esperado', () {
        expect(UsoModel.fromJson(json(valor)).toEntity().cierre, esperado);
      });
    }

    test('quién lo cerró: nombre, usuario o nada', () {
      String? por(Object? valor) =>
          UsoModel.fromJson(json('ADMIN', valor)).toEntity().cerradoPor;
      expect(
        por({'id': 1, 'username': 'ana', 'fullName': ' Ana Torres '}),
        'Ana Torres',
      );
      expect(por({'id': 1, 'username': 'ana', 'fullName': '  '}), 'ana');
      expect(por({'id': 1, 'username': 'ana'}), 'ana');
      expect(por({'id': 1, 'username': ''}), isNull);
      expect(por(null), isNull);
      expect(por('Ana'), isNull);
    });
  });

  test('etiquetaCierre', () {
    expect(
      etiquetaCierre(_uso(1, cierre: CierreUso.automatico)),
      'Cerrado automáticamente',
    );
    expect(
      etiquetaCierre(_uso(1, cierre: CierreUso.admin)),
      'Finalizado por administración',
    );
    expect(etiquetaCierre(_uso(1, cierre: CierreUso.alumno)), isNull);
    expect(etiquetaCierre(_uso(1)), isNull);
  });

  group('AvisoPush de uso', () {
    test('no necesita incidencia', () {
      final aviso = _avisoUso();
      expect(aviso.tipo, TipoAviso.uso);
      expect(aviso.incidenciaId, 0);
      expect(aviso.usuarioId, 1);
    });

    test('sin destinatario no sirve', () {
      expect(AvisoPush.deDatos({'tipo': 'uso', 'usoId': '5'}), isNull);
      expect(AvisoPush.deDatos({'tipo': 'uso', 'usuarioId': '0'}), isNull);
    });

    test('las de incidencia siguen pidiendo su id', () {
      expect(AvisoPush.deDatos({'tipo': 'reporte', 'usuarioId': '1'}), isNull);
      expect(
        AvisoPush.deDatos({
          'tipo': 'reporte',
          'incidenciaId': '0',
          'usuarioId': '1',
        }),
        isNull,
      );
    });
  });

  group('Mis registros', () {
    testWidgets('dice cómo terminó si no lo finalizó el alumno', (
      tester,
    ) async {
      final repo = _Usos()
        ..registros = [
          _uso(1, cierre: CierreUso.alumno),
          _uso(2, cierre: CierreUso.admin),
          _uso(3, cierre: CierreUso.automatico),
          _uso(4, activo: true),
        ];
      await tester.pumpWidget(
        MaterialApp(
          home: MisRegistrosScreen(
            obtenerMisRegistrosUseCase: ObtenerMisRegistrosUseCase(repo),
          ),
        ),
      );
      await tester.pumpAndSettle();

      Finder cierre(int id) => find.byKey(ValueKey('mis_registros_cierre_$id'));
      expect(cierre(1), findsNothing);
      expect(
        tester.widget<Text>(cierre(2)).data,
        'Finalizado por administración',
      );
      await tester.scrollUntilVisible(cierre(3), 200);
      expect(tester.widget<Text>(cierre(3)).data, 'Cerrado automáticamente');
      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('mis_registros_card_4')),
        200,
      );
      expect(cierre(4), findsNothing);
    });
  });

  group('Tarjeta del uso activo', () {
    Future<void> montar(
      WidgetTester tester,
      _Usos repo,
      CambiosDeUso cambios,
    ) async {
      await tester.pumpWidget(
        MultiProvider(
          providers: [
            Provider<IncidenciasRepository>.value(
              value: FakeIncidenciasRepository(),
            ),
            ChangeNotifierProvider.value(value: await authConSesion()),
            ChangeNotifierProvider.value(value: cambios),
          ],
          child: MaterialApp(
            home: Scaffold(
              body: ListView(
                children: [
                  UsoActivoCard(
                    obtenerUsoActivoUseCase: ObtenerUsoActivoUseCase(repo),
                    finalizarUsoUseCase: FinalizarUsoUseCase(repo),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    final boton = find.byKey(const Key('uso_activo_finalizar'));

    testWidgets('el aviso de cierre la actualiza', (tester) async {
      final repo = _Usos()..activo = _uso(5, activo: true);
      final cambios = CambiosDeUso();
      await montar(tester, repo, cambios);
      expect(boton, findsOneWidget);
      expect(repo.consultas, 1);

      repo.activo = null;
      cambios.avisar();
      await tester.pumpAndSettle();

      expect(repo.consultas, 2);
      expect(boton, findsNothing);
    });

    testWidgets('al desmontarse deja de escuchar', (tester) async {
      final repo = _Usos()..activo = _uso(5, activo: true);
      final cambios = CambiosDeUso();
      await montar(tester, repo, cambios);

      await tester.pumpWidget(const SizedBox());
      cambios.avisar();
      await tester.pump();

      expect(repo.consultas, 1);
    });

    testWidgets('si ya se cerró solo, lo dice el servidor', (tester) async {
      const mensaje = 'El uso se cerró automáticamente al cumplir 4 horas.';
      final repo = _Usos()
        ..activo = _uso(5, activo: true)
        ..errorFinalizar = const ConflictException(mensaje);
      await montar(tester, repo, CambiosDeUso());

      await tester.ensureVisible(boton);
      await tester.tap(boton);
      await tester.pumpAndSettle();

      expect(find.text(mensaje), findsOneWidget);
      expect(boton, findsNothing);
    });
  });

  group('CoordinadorPush con avisos de uso', () {
    late _Push push;
    late AuthProvider auth;
    late GlobalKey<NavigatorState> navegador;
    late GlobalKey<ScaffoldMessengerState> mensajes;
    late _Contador avisados;

    Future<void> montar(
      WidgetTester tester, {
      String usuario = 'alumno',
    }) async {
      push = _Push();
      final sesiones = FakeAuthRepository(
        alLogin: (u, _) async => Sesion(
          token: 'jwt-$u',
          rol: Rol.alumno,
          expiraEn: DateTime.now().add(const Duration(hours: 8)),
          usuarioId: u == 'alumno' ? 1 : 2,
          username: u,
          nombreCompleto: 'Persona $u',
        ),
      );
      auth = AuthProvider(
        loginUseCase: LoginUseCase(sesiones),
        restoreSessionUseCase: RestoreSessionUseCase(sesiones),
        cerrarSesionUseCase: CerrarSesionUseCase(sesiones),
      );
      await auth.login(usuario, 'Password123!');
      navegador = GlobalKey<NavigatorState>();
      mensajes = GlobalKey<ScaffoldMessengerState>();
      avisados = _Contador();
      final cambios = CambiosDeUso()..addListener(() => avisados.veces++);
      final coordinador = CoordinadorPush(
        push: push,
        notificaciones: _Notificaciones(),
        permiso: _Permiso(),
        auth: auth,
        navegador: navegador,
        mensajes: mensajes,
        cambiosDeUso: cambios,
      );
      addTearDown(coordinador.dispose);
      await tester.pumpWidget(
        MaterialApp(
          navigatorKey: navegador,
          scaffoldMessengerKey: mensajes,
          home: const Scaffold(body: Text('inicio')),
        ),
      );
      await coordinador.iniciar();
      await tester.pumpAndSettle();
    }

    testWidgets('con la app abierta avisa sin "Ver" y actualiza', (
      tester,
    ) async {
      await montar(tester);

      push.recibidosCtl.add(_avisoUso());
      await tester.pumpAndSettle();

      expect(avisados.veces, 1);
      final aviso = tester.widget<SnackBar>(
        find.byKey(const Key('aviso_push')),
      );
      expect(aviso.action, isNull);
      expect(
        find.text(
          'Tu uso de LAB-PC-001 se cerró automáticamente\n'
          'Pasaron 4 horas sin finalizarlo.',
        ),
        findsOneWidget,
      );
    });

    testWidgets('al tocarla no abre ningún detalle', (tester) async {
      await montar(tester);

      push.abiertosCtl.add(_avisoUso());
      await tester.pumpAndSettle();

      expect(avisados.veces, 1);
      expect(find.text('inicio'), findsOneWidget);
      expect(navegador.currentState!.canPop(), isFalse);
    });

    testWidgets('si es de otra cuenta no actualiza nada', (tester) async {
      await montar(tester, usuario: 'otro');

      push.recibidosCtl.add(_avisoUso());
      push.abiertosCtl.add(_avisoUso());
      await tester.pumpAndSettle();

      expect(avisados.veces, 0);
      expect(find.text(CoordinadorPush.otraCuenta), findsOneWidget);
    });
  });
}

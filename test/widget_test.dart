// Smoke test de la app con sesión restaurada por un repositorio falso.
// (La demo del contador fue reemplazada por el login real.)

import 'dart:typed_data';

import 'package:flutter/material.dart'
    show Banner, Key, MaterialPageRoute, Scaffold, Text;
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scei_qr/dominio/cambio_estado_tecnico.dart';
import 'package:scei_qr/core/config/ambiente.dart';
import 'package:scei_qr/dominio/alta_alumno.dart';
import 'package:scei_qr/dominio/alta_equipo.dart';
import 'package:scei_qr/dominio/alta_tecnico.dart';
import 'package:scei_qr/dominio/alumno.dart';
import 'package:scei_qr/dominio/edicion_equipo.dart';
import 'package:scei_qr/dominio/edicion_tecnico.dart';
import 'package:scei_qr/dominio/equipo.dart';
import 'package:scei_qr/dominio/equipo_en_sitio.dart';
import 'package:scei_qr/dominio/filtro_incidencias.dart';
import 'package:scei_qr/dominio/incidencia.dart';
import 'package:scei_qr/dominio/nueva_incidencia.dart';
import 'package:scei_qr/dominio/tecnico.dart';
import 'package:scei_qr/dominio/uso.dart';
import 'package:scei_qr/features/alumnos/domain/repositories/alumnos_repository.dart';
import 'package:scei_qr/features/equipos/domain/repositories/equipos_repository.dart';
import 'package:scei_qr/features/incidencias/domain/repositories/incidencias_repository.dart';
import 'package:scei_qr/features/usos/domain/pagina_usos.dart';
import 'package:scei_qr/dominio/filtro_historial_uso.dart';
import 'package:scei_qr/dominio/filtro_supervision.dart';
import 'package:scei_qr/dominio/estadisticas.dart';
import 'package:scei_qr/features/exportacion/domain/repositories/exportacion_repository.dart';
import 'package:scei_qr/dominio/periodo_estadisticas.dart';
import 'package:scei_qr/features/estadisticas/domain/repositories/estadisticas_repository.dart';
import 'package:scei_qr/features/incidencias/domain/pagina_supervision.dart';
import 'package:scei_qr/features/incidencias/domain/repositories/supervision_repository.dart';
import 'package:scei_qr/features/usos/domain/pagina_historial_uso.dart';
import 'package:scei_qr/features/usos/domain/repositories/historial_uso_repository.dart';
import 'package:scei_qr/features/usos/domain/repositories/usos_repository.dart';
import 'package:scei_qr/features/usos/domain/uso_pendiente.dart';
import 'package:scei_qr/features/usuarios/domain/repositories/usuarios_repository.dart';
import 'package:scei_qr/core/navegacion_raiz.dart';
import 'package:scei_qr/core/sesion/cliente_con_sesion.dart';
import 'package:scei_qr/features/auth/data/local/registro_actividad.dart';
import 'package:scei_qr/main.dart';

import 'fakes_auth.dart';
import 'fakes_usos.dart';

class _FakeEquiposRepository implements EquiposRepository {
  @override
  Future<Equipo> registrarEquipo(SolicitudAltaEquipo solicitud) async {
    return Equipo(
      id: 1,
      identificador: solicitud.identificadorNormalizado,
      ubicacion: solicitud.ubicacionNormalizada,
      descripcion: solicitud.descripcionNormalizada.isEmpty
          ? null
          : solicitud.descripcionNormalizada,
      activo: true,
    );
  }

  @override
  Future<List<Equipo>> listarEquipos({
    String? q,
    String? ubicacion,
    String? laboratorio,
    bool? activo,
  }) async => const [];

  @override
  Future<Equipo> obtenerEquipoPorId(int id) async => throw UnimplementedError();

  @override
  Future<Equipo> actualizarEquipo(
    int id,
    SolicitudEdicionEquipo solicitud,
  ) async => throw UnimplementedError();

  @override
  Future<Equipo> cambiarEstadoEquipo(int id, {required bool activo}) async =>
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

class _FakeUsuariosRepository implements UsuariosRepository {
  @override
  Future<Tecnico> registrarTecnico(SolicitudAltaTecnico solicitud) async {
    return Tecnico(
      id: 1,
      nombreCompleto: solicitud.nombreNormalizado,
      correo: solicitud.correoNormalizado,
      usuario: solicitud.usuarioNormalizado,
      activo: true,
    );
  }

  @override
  Future<List<Tecnico>> listarTecnicos({String? busqueda, bool? activo}) =>
      throw UnimplementedError();

  @override
  Future<Tecnico> editarTecnico(int id, SolicitudEdicionTecnico solicitud) =>
      throw UnimplementedError();

  @override
  Future<CambioEstadoTecnico> cambiarEstadoTecnico(
    int id, {
    required bool activo,
  }) => throw UnimplementedError();
}

class _FakeUsosRepository implements UsosRepository {
  // HU-AL-05: no se usa en estas pruebas.
  @override
  Future<PaginaUsos> obtenerMisRegistros({
    required int cantidad,
    int? antesDeId,
  }) async => throw UnimplementedError();

  // HU-AL-04: no se usa en estas pruebas.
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
}

class _FakeIncidenciasRepository implements IncidenciasRepository {
  @override
  Future<Incidencia> reportarIncidencia(NuevaIncidencia datos) async =>
      throw UnimplementedError();

  @override
  Future<Uint8List> obtenerFoto(int incidenciaId) async =>
      throw UnimplementedError();

  @override
  Future<List<Incidencia>> listarMisReportes() async =>
      throw UnimplementedError();

  @override
  Future<Incidencia> obtenerDetalle(int incidenciaId) async =>
      throw UnimplementedError();

  @override
  Future<List<Incidencia>> listarIncidencias(FiltroIncidencias filtro) async =>
      throw UnimplementedError();

  @override
  Future<List<String>> listarLaboratorios() async => throw UnimplementedError();

  @override
  Future<Incidencia> tomarIncidencia(int incidenciaId) async =>
      throw UnimplementedError();

  @override
  Future<Incidencia> resolverIncidencia(
    int incidenciaId,
    String solucion,
  ) async => throw UnimplementedError();

  @override
  Future<Incidencia> agregarNota(
    int incidenciaId,
    String texto, {
    required String idempotencyKey,
  }) async => throw UnimplementedError();

  @override
  Future<EquipoEnSitio> consultarPorQr(String qrToken) async =>
      throw UnimplementedError();
}

class _FakeAlumnosRepository implements AlumnosRepository {
  @override
  Future<Alumno> registrarAlumno(SolicitudAltaAlumno solicitud) async {
    return solicitud.aAlumno(fechaAlta: DateTime(2026, 11, 6));
  }

  @override
  Future<List<Alumno>> listarAlumnos({String? busqueda, bool? activo}) async {
    return const [];
  }

  @override
  Future<Alumno> cambiarEstado({required int id, required bool activo}) async {
    return Alumno(
      id: id,
      matricula: '20231234',
      nombre: 'Alumno de prueba',
      correoInstitucional: 'alumno@universidad.edu.mx',
      usuario: 'alumno@universidad.edu.mx',
      activo: activo,
      fechaAlta: DateTime(2026, 11, 6),
    );
  }
}

void main() {
  testWidgets('la app arranca en el splash y termina en el login', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      SceiQrApp(
        authRepository: FakeAuthRepository(),
        usuariosRepository: _FakeUsuariosRepository(),
        equiposRepository: _FakeEquiposRepository(),
        alumnosRepository: _FakeAlumnosRepository(),
        usosRepository: _FakeUsosRepository(),
        historialUsoRepository: _FakeHistorialUso(),
        supervisionRepository: _FakeSupervision(),
        estadisticasRepository: _FakeEstadisticas(),
        exportacionRepository: _FakeExportacion(),
        incidenciasRepository: _FakeIncidenciasRepository(),
        colaUsosPendientes: FakeColaUsosPendientes(),
      ),
    );

    // Splash: muestra logo y spinner mientras restaura la sesión.
    expect(find.text('SCEI QR'), findsOneWidget);

    await tester.pump();
    await tester.pumpAndSettle();

    // Sin sesión persistida → formulario de login.
    expect(find.text('Iniciar sesión'), findsOneWidget);
    expect(find.text('Usuario o matrícula'), findsOneWidget);
    expect(find.text('Contraseña'), findsOneWidget);
  });

  testWidgets('HU-AL-03: el alumno ve en su inicio solo su uso pendiente', (
    tester,
  ) async {
    UsoPendiente pendiente(String equipo, int alumnoId) => UsoPendiente(
      idempotencyKey: equipo,
      alumnoId: alumnoId,
      qrToken: 'qr',
      equipoId: 1,
      equipoIdentificador: equipo,
      creadoEn: DateTime.utc(2026, 11, 24),
    );

    await tester.pumpWidget(
      SceiQrApp(
        authRepository: FakeAuthRepository(
          alRestaurar: () async => sesionDePrueba(),
        ),
        usuariosRepository: _FakeUsuariosRepository(),
        equiposRepository: _FakeEquiposRepository(),
        alumnosRepository: _FakeAlumnosRepository(),
        usosRepository: _FakeUsosRepository(),
        historialUsoRepository: _FakeHistorialUso(),
        supervisionRepository: _FakeSupervision(),
        estadisticasRepository: _FakeEstadisticas(),
        exportacionRepository: _FakeExportacion(),
        incidenciasRepository: _FakeIncidenciasRepository(),
        colaUsosPendientes: FakeColaUsosPendientes([
          pendiente('PC-PROPIA', 1),
          pendiente('PC-AJENA', 2),
        ]),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('usos_pendientes_reintentar')), findsOneWidget);
    expect(find.text('PC-PROPIA'), findsOneWidget);
    expect(find.text('PC-AJENA'), findsNothing);
  });

  // HU-GEN-02: un 401 (token vencido o revocado) en cualquier pantalla con
  // sesión cierra la sesión, lleva al login y no se puede volver con "atrás".
  testWidgets('HU-GEN-02: un 401 lleva al login y no se puede volver', (
    tester,
  ) async {
    final repo = FakeAuthRepository(alRestaurar: () async => sesionDePrueba());
    final cliente = ClienteConSesion(
      MockClient((_) async => http.Response('{}', 401)),
    );
    await tester.pumpWidget(
      SceiQrApp(
        authRepository: repo,
        usuariosRepository: _FakeUsuariosRepository(),
        equiposRepository: _FakeEquiposRepository(),
        alumnosRepository: _FakeAlumnosRepository(),
        usosRepository: _FakeUsosRepository(),
        historialUsoRepository: _FakeHistorialUso(),
        supervisionRepository: _FakeSupervision(),
        estadisticasRepository: _FakeEstadisticas(),
        exportacionRepository: _FakeExportacion(),
        incidenciasRepository: _FakeIncidenciasRepository(),
        colaUsosPendientes: FakeColaUsosPendientes(),
        clienteSesion: cliente,
        registroActividad: _RegistroEnMemoria(),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('logout_button')), findsOneWidget);

    // Una pantalla interna encima del inicio.
    navegadorRaiz.currentState!.push(
      MaterialPageRoute<void>(
        builder: (_) => const Scaffold(body: Text('pantalla interna')),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('pantalla interna'), findsOneWidget);

    await cliente.get(
      Uri.parse('https://api.test/api/v1/usos/mis-registros'),
      headers: {'Authorization': 'Bearer ${sesionDePrueba().token}'},
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('login_button')), findsOneWidget);
    expect(
      find.text('Tu sesión expiró. Inicia sesión de nuevo.'),
      findsOneWidget,
    );
    expect(find.text('pantalla interna'), findsNothing);
    expect(repo.avisosServidor, [false]);
    expect(navegadorRaiz.currentState!.canPop(), isFalse);
  });

  // Issue #35: el banner "DEV" solo aparece cuando el ambiente lo pide.
  SceiQrApp app(Ambiente ambiente) => SceiQrApp(
    authRepository: FakeAuthRepository(),
    usuariosRepository: _FakeUsuariosRepository(),
    equiposRepository: _FakeEquiposRepository(),
    alumnosRepository: _FakeAlumnosRepository(),
    usosRepository: _FakeUsosRepository(),
    historialUsoRepository: _FakeHistorialUso(),
    supervisionRepository: _FakeSupervision(),
    estadisticasRepository: _FakeEstadisticas(),
    exportacionRepository: _FakeExportacion(),
    incidenciasRepository: _FakeIncidenciasRepository(),
    colaUsosPendientes: FakeColaUsosPendientes(),
    ambiente: ambiente,
  );

  testWidgets('en dev se muestra el banner "DEV"', (tester) async {
    await tester.pumpWidget(app(Ambiente.dev));
    await tester.pumpAndSettle();

    final banner = tester.widget<Banner>(find.byType(Banner));
    expect(banner.message, 'DEV');
  });

  testWidgets('en prod no hay banner', (tester) async {
    await tester.pumpWidget(app(Ambiente.prod));
    await tester.pumpAndSettle();

    expect(find.byType(Banner), findsNothing);
  });
}

class _FakeHistorialUso implements HistorialUsoRepository {
  @override
  Future<PaginaHistorialUso> consultarHistorial(FiltroHistorialUso filtro) =>
      throw UnimplementedError();

  @override
  Future<Uso> finalizarUso(int usoId) => throw UnimplementedError();
}

class _FakeSupervision implements SupervisionRepository {
  @override
  Future<PaginaSupervision> consultar(FiltroSupervision filtro) =>
      throw UnimplementedError();
}

class _FakeEstadisticas implements EstadisticasRepository {
  @override
  Future<Dashboard> consultar(PeriodoEstadisticas periodo) =>
      throw UnimplementedError();
}

class _FakeExportacion implements ExportacionRepository {
  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError();
}

class _RegistroEnMemoria implements RegistroActividad {
  DateTime? guardada;

  @override
  Future<DateTime?> leer() async => guardada;

  @override
  Future<void> guardar(DateTime momento) async => guardada = momento;
}

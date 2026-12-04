// HU-AD-03: un técnico dado de baja no se queda con incidencias abiertas.
import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:scei_qr/dominio/filtro_supervision.dart';
import 'package:scei_qr/dominio/incidencia.dart';
import 'package:scei_qr/features/incidencias/data/models/incidencia_model.dart';
import 'package:scei_qr/features/incidencias/domain/pagina_supervision.dart';
import 'package:scei_qr/features/incidencias/domain/repositories/supervision_repository.dart';
import 'package:scei_qr/features/incidencias/presentation/widgets/chip_estado.dart';
import 'package:scei_qr/features/incidencias/presentation/widgets/detalle_incidencia.dart';
import 'package:scei_qr/features/usuarios/data/datasources/http_usuarios_data_source.dart';
import 'package:scei_qr/features/usuarios/data/models/tecnico_model.dart';
import 'package:scei_qr/features/usuarios/data/repositories/usuarios_repository_impl.dart';
import 'package:scei_qr/features/usuarios/domain/usecases/cambiar_estado_tecnico_usecase.dart';
import 'package:scei_qr/features/usuarios/domain/usecases/editar_tecnico_usecase.dart';
import 'package:scei_qr/features/usuarios/domain/usecases/listar_tecnicos_usecase.dart';
import 'package:scei_qr/features/usuarios/presentation/providers/administrar_tecnicos_provider.dart';
import 'package:scei_qr/features/usuarios/presentation/screens/administrar_tecnicos_screen.dart';

import 'fakes_usuarios.dart';

const _motivo = 'El técnico Carlos Mena fue dado de baja';

Map<String, dynamic> _tecnicoJson({Object? liberadas}) => {
  'id': 7,
  'username': 'cmena',
  'fullName': 'Carlos Mena',
  'correo': 'carlos.mena@utez.edu.mx',
  'activo': false,
  'incidenciasLiberadas': ?liberadas,
};

class _Supervision implements SupervisionRepository {
  _Supervision({this.total = 0});

  final int total;
  final filtros = <FiltroSupervision>[];

  @override
  Future<PaginaSupervision> consultar(FiltroSupervision filtro) async {
    filtros.add(filtro);
    return PaginaSupervision(
      incidencias: const [],
      total: total,
      pagina: 1,
      tamano: FiltroSupervision.tamano,
    );
  }
}

void main() {
  group('TecnicoModel.incidenciasLiberadas', () {
    for (final (valor, esperado) in [
      (2, 2),
      (1, 1),
      (0, 0),
      (null, 0),
      (-3, 0),
      ('2', 0),
      (2.5, 0),
    ]) {
      test('$valor → $esperado', () {
        expect(
          TecnicoModel.fromJson(_tecnicoJson(liberadas: valor))
              .incidenciasLiberadas,
          esperado,
        );
      });
    }
  });

  test(
    'el repositorio entrega el técnico y lo que volvió a Pendiente',
    () async {
      final client = MockClient((request) async {
        expect(request.method, 'PATCH');
        expect(request.url.path, '/api/v1/usuarios/7');
        expect(jsonDecode(request.body), {'activo': false});
        return http.Response(jsonEncode(_tecnicoJson(liberadas: 3)), 200);
      });
      final repo = UsuariosRepositoryImpl(
        HttpUsuariosDataSource(
          baseUrl: 'http://localhost:3000/api/v1',
          tokenProvider: () async => 'jwt',
          client: client,
        ),
      );

      final cambio = await repo.cambiarEstadoTecnico(7, activo: false);

      expect(cambio.tecnico.id, 7);
      expect(cambio.tecnico.activo, isFalse);
      expect(cambio.incidenciasLiberadas, 3);
    },
  );

  group('AdministrarTecnicosProvider.incidenciasLiberadas', () {
    test(
      'guarda las de la última baja y se reinicia en la siguiente',
      () async {
        final repo = FakeUsuariosRepository(tecnicos: tecnicosDePrueba());
        final provider = AdministrarTecnicosProvider(
          listarTecnicosUseCase: ListarTecnicosUseCase(repo),
          cambiarEstadoTecnicoUseCase: CambiarEstadoTecnicoUseCase(repo),
        );
        addTearDown(provider.dispose);
        await provider.cargar();
        final tecnico = provider.tecnicos.first;

        repo.incidenciasLiberadas = 2;
        expect(await provider.cambiarEstado(tecnico, activo: false), isTrue);
        expect(provider.incidenciasLiberadas, 2);

        repo.incidenciasLiberadas = 0;
        expect(await provider.cambiarEstado(tecnico, activo: true), isTrue);
        expect(provider.incidenciasLiberadas, 0);
      },
    );

    test('si falla no se queda con el número anterior', () async {
      final repo = FakeUsuariosRepository(tecnicos: tecnicosDePrueba())
        ..incidenciasLiberadas = 2;
      final provider = AdministrarTecnicosProvider(
        listarTecnicosUseCase: ListarTecnicosUseCase(repo),
        cambiarEstadoTecnicoUseCase: CambiarEstadoTecnicoUseCase(repo),
      );
      addTearDown(provider.dispose);
      await provider.cargar();
      await provider.cambiarEstado(provider.tecnicos.first, activo: false);

      repo.alCambiarEstado = (_, _) async => throw Exception('sin red');
      final ok = await provider.cambiarEstado(
        provider.tecnicos.first,
        activo: false,
      );
      expect(ok, isFalse);
      expect(provider.incidenciasLiberadas, 0);
    });
  });

  group('textos', () {
    test('aviso antes de desactivar', () {
      expect(avisoIncidenciasEnAtencion(0), '');
      expect(
        avisoIncidenciasEnAtencion(1),
        'Tiene 1 incidencia en atención: volverá a Pendiente para que otro '
        'técnico la tome. ',
      );
      expect(
        avisoIncidenciasEnAtencion(3),
        'Tiene 3 incidencias en atención: volverán a Pendiente para que otro '
        'técnico las tome. ',
      );
      expect(
        avisoIncidenciasEnAtencion(null),
        'Si tiene incidencias en atención, volverán a Pendiente para que otro '
        'técnico las tome. ',
      );
    });

    test('complemento después de desactivar', () {
      expect(incidenciasDevueltas(0), '');
      expect(incidenciasDevueltas(-1), '');
      expect(incidenciasDevueltas(1), ' 1 incidencia volvió a Pendiente.');
      expect(incidenciasDevueltas(4), ' 4 incidencias volvieron a Pendiente.');
    });
  });

  group('AdministrarTecnicosScreen - HU-AD-03 incidencias en atención', () {
    Future<void> abrir(
      WidgetTester tester,
      FakeUsuariosRepository repo, {
      Future<int> Function(int)? contar,
      SupervisionRepository? supervision,
    }) async {
      Widget pantalla = MaterialApp(
        home: AdministrarTecnicosScreen(
          listarUseCase: ListarTecnicosUseCase(repo),
          cambiarEstadoUseCase: CambiarEstadoTecnicoUseCase(repo),
          editarUseCase: EditarTecnicoUseCase(repo),
          contarEnAtencion: contar,
        ),
      );
      if (supervision != null) {
        pantalla = Provider<SupervisionRepository>.value(
          value: supervision,
          child: pantalla,
        );
      }
      await tester.pumpWidget(pantalla);
      await tester.pump();
      await tester.pumpAndSettle();
    }

    Future<void> tocarSwitch(WidgetTester tester) async {
      await tester.tap(find.byKey(const Key('tecnico_switch_7')));
      await tester.pumpAndSettle();
    }

    String textoDialogo(WidgetTester tester) {
      final dialogo = tester.widget<AlertDialog>(
        find.byKey(const Key('confirmar_estado_dialog')),
      );
      return (dialogo.content! as Text).data!;
    }

    testWidgets('dice cuántas atiende y el resultado al confirmar', (
      tester,
    ) async {
      final repo = FakeUsuariosRepository(tecnicos: tecnicosDePrueba())
        ..incidenciasLiberadas = 2;
      final contados = <int>[];
      await abrir(
        tester,
        repo,
        contar: (id) async {
          contados.add(id);
          return 2;
        },
      );

      await tocarSwitch(tester);

      expect(contados, [7]);
      expect(
        textoDialogo(tester),
        'La cuenta de Carlos Mena ya no podrá iniciar sesión. Tiene 2 '
        'incidencias en atención: volverán a Pendiente para que otro técnico '
        'las tome. Sus incidencias resueltas se conservarán.',
      );

      await tester.tap(find.byKey(const Key('confirmar_estado_aceptar')));
      await tester.pumpAndSettle();
      expect(
        find.text('Técnico desactivado. 2 incidencias volvieron a Pendiente.'),
        findsOneWidget,
      );
      await tester.pump(const Duration(seconds: 5));
    });

    testWidgets('sin incidencias deja el texto de siempre', (tester) async {
      final repo = FakeUsuariosRepository(tecnicos: tecnicosDePrueba());
      await abrir(tester, repo, contar: (_) async => 0);

      await tocarSwitch(tester);
      expect(
        textoDialogo(tester),
        'La cuenta de Carlos Mena ya no podrá iniciar sesión. Sus incidencias '
        'resueltas se conservarán.',
      );
      await tester.tap(find.byKey(const Key('confirmar_estado_aceptar')));
      await tester.pumpAndSettle();
      expect(find.text('Técnico desactivado.'), findsOneWidget);
      await tester.pump(const Duration(seconds: 5));
    });

    testWidgets('si no se puede contar, avisa en general', (tester) async {
      final repo = FakeUsuariosRepository(tecnicos: tecnicosDePrueba());
      await abrir(tester, repo, contar: (_) async => throw Exception('red'));

      await tocarSwitch(tester);
      expect(
        textoDialogo(tester),
        contains('Si tiene incidencias en atención, volverán a Pendiente'),
      );
      await tester.tap(find.byKey(const Key('confirmar_estado_cancelar')));
      await tester.pumpAndSettle();
      expect(repo.cambiarEstadoLlamadas, 0);
    });

    testWidgets('si contar tarda más de 5 s, abre el diálogo igual', (
      tester,
    ) async {
      final repo = FakeUsuariosRepository(tecnicos: tecnicosDePrueba());
      final nunca = Completer<int>();
      await abrir(tester, repo, contar: (_) => nunca.future);

      await tester.tap(find.byKey(const Key('tecnico_switch_7')));
      await tester.pump(const Duration(seconds: 4));
      expect(find.byKey(const Key('confirmar_estado_dialog')), findsNothing);
      await tester.pump(const Duration(seconds: 2));
      await tester.pumpAndSettle();
      expect(
        textoDialogo(tester),
        contains('Si tiene incidencias en atención'),
      );
    });

    testWidgets('reactivar no cuenta nada', (tester) async {
      final repo = FakeUsuariosRepository(
        tecnicos: [tecnicoDePrueba(activo: false)],
      );
      var llamadas = 0;
      await abrir(
        tester,
        repo,
        contar: (_) async {
          llamadas++;
          return 5;
        },
      );

      await tocarSwitch(tester);
      expect(llamadas, 0);
      expect(
        textoDialogo(tester),
        'La cuenta de Carlos Mena podrá iniciar sesión nuevamente.',
      );
    });

    testWidgets('por defecto cuenta con la supervisión del administrador', (
      tester,
    ) async {
      final repo = FakeUsuariosRepository(tecnicos: tecnicosDePrueba());
      final supervision = _Supervision(total: 1);
      await abrir(tester, repo, supervision: supervision);

      await tocarSwitch(tester);

      final filtro = supervision.filtros.single;
      expect(filtro.tecnicoId, 7);
      expect(filtro.estado, EstadoIncidencia.enAtencion);
      expect(filtro.sinAsignar, isFalse);
      expect(filtro.atrasadas, isFalse);
      expect(filtro.desde, isNull);
      expect(textoDialogo(tester), contains('Tiene 1 incidencia en atención'));
    });

    testWidgets('sin supervisión disponible avisa en general', (tester) async {
      final repo = FakeUsuariosRepository(tecnicos: tecnicosDePrueba());
      await abrir(tester, repo);

      await tocarSwitch(tester);
      expect(textoDialogo(tester), contains('Si tiene incidencias'));
    });
  });

  group('historial con motivo', () {
    Map<String, dynamic> json(Object? motivo) => {
      'id': 42,
      'folio': 'INC-2026-0042',
      'tipo': 'RED',
      'equipoId': 12,
      'reportadaPorId': 9,
      'descripcion': 'Sin señal',
      'estado': 'PENDIENTE',
      'creadaEn': '2026-12-01T10:30:00.000Z',
      'historial': [
        {
          'estadoAnterior': 'EN_ATENCION',
          'estadoNuevo': 'PENDIENTE',
          'fecha': '2026-12-02T10:30:00.000Z',
          'usuario': {'id': 1, 'username': 'admin', 'fullName': 'Ana Torres'},
          'motivo': motivo,
        },
      ],
    };

    test('lee el motivo y lo limpia', () {
      expect(
        IncidenciaModel.fromJson(json('  $_motivo ')).historial.single.motivo,
        _motivo,
      );
      for (final vacio in [null, '', '   ', 3]) {
        expect(
          IncidenciaModel.fromJson(json(vacio)).historial.single.motivo,
          isNull,
        );
      }
    });

    Future<void> mostrar(WidgetTester tester, Incidencia detalle) =>
        tester.pumpWidget(
          MaterialApp(
            home: Scaffold(body: DetalleIncidencia(detalle: detalle)),
          ),
        );

    testWidgets('el detalle muestra el motivo debajo de fecha y autor', (
      tester,
    ) async {
      final detalle = IncidenciaModel.fromJson(json(_motivo)).toEntity();
      await mostrar(tester, detalle);

      final cambio = tester.widget<ListTile>(
        find.byKey(const Key('detalle_reporte_cambio_0')),
      );
      expect((cambio.title! as Text).data, 'En atención → Pendiente');
      final subtitulo = (cambio.subtitle! as Text).data!;
      expect(subtitulo.split('\n'), [
        '${fechaHoraReporte(DateTime.parse('2026-12-02T10:30:00.000Z'))}'
            ' · Ana Torres',
        _motivo,
      ]);
    });

    testWidgets('sin motivo queda en una sola línea', (tester) async {
      final detalle = IncidenciaModel.fromJson(json(null)).toEntity();
      await mostrar(tester, detalle);

      final cambio = tester.widget<ListTile>(
        find.byKey(const Key('detalle_reporte_cambio_0')),
      );
      expect((cambio.subtitle! as Text).data!.contains('\n'), isFalse);
    });
  });
}

import 'package:flutter_test/flutter_test.dart';
import 'package:scei_qr/dominio/incidencia.dart';
import 'package:scei_qr/features/incidencias/data/models/incidencia_model.dart';

void main() {
  /// Respuesta real de `POST /incidencias`.
  Map<String, dynamic> json({
    int id = 42,
    String creadaEn = '2026-11-25T10:30:00.000Z',
    Object? folio = 'INC-2026-0042',
    Object? tipo = 'HARDWARE',
    String estado = 'PENDIENTE',
    Object? equipo,
  }) => {
    'id': id,
    'equipoId': 12,
    'reportadaPorId': 9,
    'atendidaPorId': null,
    'titulo': 'Hardware',
    'descripcion': 'La pantalla parpadea',
    'fotoUrl': null,
    'estado': estado,
    'solucion': null,
    'creadaEn': creadaEn,
    'actualizadaEn': '2026-11-25T10:30:00.000Z',
    'equipo': equipo,
    'reportadaPor': {'id': 9, 'username': 'alumno1'},
    'atendidaPor': null,
    'folio': folio,
    'tipo': tipo,
  };

  group('IncidenciaModel — HU-AL-06 (folio)', () {
    test('usa el folio del servidor sin modificarlo', () {
      expect(IncidenciaModel.fromJson(json()).folio, 'INC-2026-0042');
    });

    for (final folio in [null, '', '   ', 42]) {
      test('un folio inválido ($folio) no se inventa', () {
        expect(
          () => IncidenciaModel.fromJson(json(folio: folio)),
          throwsFormatException,
        );
      });
    }

    test('la entidad de dominio conserva el folio', () {
      final entidad = IncidenciaModel.fromJson(
        json(id: 7),
      ).toEntity();

      expect(entidad.folio, 'INC-2026-0042');
    });
  });

  group('IncidenciaModel — HU-AL-06 (fecha de creación)', () {
    test('creadaEn en UTC se conserva como instante UTC', () {
      final model = IncidenciaModel.fromJson(
        json(creadaEn: '2026-11-25T10:30:00.000Z'),
      );

      expect(model.fechaReporte.isUtc, isTrue);
      expect(model.fechaReporte, DateTime.utc(2026, 11, 25, 10, 30));
    });

    test('creadaEn con offset se convierte al mismo instante', () {
      final model = IncidenciaModel.fromJson(
        json(creadaEn: '2026-11-25T04:30:00-06:00'),
      );

      expect(model.fechaReporte.toUtc(), DateTime.utc(2026, 11, 25, 10, 30));
    });

    test('creadaEn sin zona horaria se interpreta como hora local', () {
      final model = IncidenciaModel.fromJson(
        json(creadaEn: '2026-11-25T10:30:00'),
      );

      expect(model.fechaReporte.isUtc, isFalse);
      expect(model.fechaReporte, DateTime(2026, 11, 25, 10, 30));
    });

    test('creadaEn inválido produce FormatException', () {
      expect(
        () => IncidenciaModel.fromJson(
          json(creadaEn: 'ayer'),
        ),
        throwsFormatException,
      );
    });
  });

  group('IncidenciaModel — HU-AL-06 (resto del mapeo)', () {
    test('mapea los campos del serializador incident_public', () {
      final model = IncidenciaModel.fromJson(
        json(
          tipo: 'SOFTWARE',
          equipo: {'codigo': 'LAB-PC-001', 'ubicacion': 'Laboratorio 1'},
        ),
      );

      expect(model.equipoId, 12);
      expect(model.alumnoId, 9);
      expect(model.tipo, TipoProblema.software);
      expect(model.descripcion, 'La pantalla parpadea');
      expect(model.estado, EstadoIncidencia.pendiente);
      expect(model.equipoIdentificador, 'LAB-PC-001');
      expect(model.equipoUbicacion, 'Laboratorio 1');
    });

    for (final (valor, estado, etiqueta) in [
      ('PENDIENTE', EstadoIncidencia.pendiente, 'Pendiente'),
      ('EN_ATENCION', EstadoIncidencia.enAtencion, 'En atención'),
      ('RESUELTA', EstadoIncidencia.resuelta, 'Resuelta'),
    ]) {
      test('conserva el estado $valor', () {
        final model = IncidenciaModel.fromJson(json(estado: valor));

        expect(model.estado, estado);
        expect(model.estado.etiqueta, etiqueta);
      });
    }

    test('un estado desconocido no se toma como pendiente', () {
      expect(
        () => IncidenciaModel.fromJson(json(estado: 'CANCELADA')),
        throwsFormatException,
      );
    });

    test('sin equipo embebido los campos opcionales quedan nulos', () {
      final model = IncidenciaModel.fromJson(
        json(equipo: null),
      );

      expect(model.equipoIdentificador, isNull);
      expect(model.equipoUbicacion, isNull);
    });

    test('un campo obligatorio ausente produce FormatException', () {
      final roto = json()..remove('reportadaPorId');

      expect(
        () => IncidenciaModel.fromJson(roto),
        throwsFormatException,
      );
    });
  });
}

import '../../../../dominio/exportacion.dart';
import '../../../../dominio/filtro_historial_uso.dart';
import '../../../../dominio/filtro_supervision.dart';
import '../repositories/exportacion_repository.dart';

/// Desfase de la hora local en minutos (por ejemplo, -360 en UTC-06:00).
int _zona(DateTime Function() reloj) => reloj().timeZoneOffset.inMinutes;

/// HU-AD-11: el historial de uso filtrado (HU-AD-08).
class ExportarHistorialUsoUseCase {
  const ExportarHistorialUsoUseCase(
    this._repository, {
    this.reloj = DateTime.now,
  });

  final ExportacionRepository _repository;
  final DateTime Function() reloj;

  Future<ArchivoExportado> call(
    FiltroHistorialUso filtro,
    FormatoExportacion formato,
  ) => _repository.exportarHistorialUso(
    filtro,
    formato,
    zonaMinutos: _zona(reloj),
  );
}

/// HU-AD-11: las incidencias supervisadas (HU-AD-09).
class ExportarSupervisionUseCase {
  const ExportarSupervisionUseCase(
    this._repository, {
    this.reloj = DateTime.now,
  });

  final ExportacionRepository _repository;
  final DateTime Function() reloj;

  Future<ArchivoExportado> call(
    FiltroSupervision filtro,
    FormatoExportacion formato,
  ) => _repository.exportarSupervision(
    filtro,
    formato,
    zonaMinutos: _zona(reloj),
  );
}

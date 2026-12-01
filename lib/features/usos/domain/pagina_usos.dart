import '../../../dominio/uso.dart';

/// HU-AL-05: bloque del historial de usos del alumno.
class PaginaUsos {
  const PaginaUsos({required this.registros, required this.hayMas});

  final List<Uso> registros;

  /// Quedan registros más antiguos por consultar.
  final bool hayMas;
}

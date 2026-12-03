import '../../../dominio/incidencia.dart';

/// HU-AD-09: una página de incidencias y cuántas cumplen los filtros.
class PaginaSupervision {
  const PaginaSupervision({
    required this.incidencias,
    required this.total,
    required this.pagina,
    required this.tamano,
  });

  final List<Incidencia> incidencias;
  final int total;
  final int pagina;
  final int tamano;

  /// Al menos una, aunque no haya incidencias.
  int get totalPaginas => total <= 0 ? 1 : (total + tamano - 1) ~/ tamano;

  bool get hayAnterior => pagina > 1;
  bool get haySiguiente => pagina < totalPaginas;
}

import '../../../dominio/uso.dart';

/// HU-AD-08: una página del historial de uso y cuántos registros cumplen los
/// filtros.
class PaginaHistorialUso {
  const PaginaHistorialUso({
    required this.registros,
    required this.total,
    required this.pagina,
    required this.tamano,
  });

  final List<Uso> registros;
  final int total;
  final int pagina;
  final int tamano;

  /// Al menos una, aunque no haya registros.
  int get totalPaginas => total <= 0 ? 1 : (total + tamano - 1) ~/ tamano;

  bool get hayAnterior => pagina > 1;
  bool get haySiguiente => pagina < totalPaginas;
}

// CAPA: DOMINIO — Equipo de cómputo.
//
// El contrato real del backend (`scei_qr_api`, equipment_public) expone
// `codigo`, `nombre`, `descripcion`, `ubicacion`, `activo`; aquí se usa la
// terminología del HU: identificador (= codigo) y ubicación dentro del
// laboratorio (= ubicacion).
//
// HU-AD-07: `laboratorio` permite generar etiquetas por lote.
//
// HU-AD-06: el token del QR no está aquí a propósito. La API nunca lo devuelve
// (con él se podría registrar uso sin estar frente a la computadora): el
// alumno y soporte lo obtienen solo de la cámara y el QR del administrador lo
// dibuja el servidor (`GET /equipos/{id}/qr`).
class Equipo {
  const Equipo({
    required this.id,
    required this.identificador,
    required this.ubicacion,
    required this.activo,
    this.nombre,
    this.descripcion,
    this.fechaAlta,
    this.laboratorio,
  });

  final int id;

  /// Identificador único del equipo (CA HU-AD-04: "El identificador del
  /// equipo debe ser único"). Equivale a `codigo` en el backend.
  final String identificador;

  /// Nombre de visualización. El contrato del backend lo exige, pero el
  /// formulario de alta de HU-AD-04 no lo pide; en ese caso el frontend
  /// reutiliza el identificador.
  final String? nombre;

  /// Ubicación dentro del laboratorio. Equivale a `ubicacion` en el backend.
  final String ubicacion;

  /// Descripción (marca o modelo). Opcional.
  final String? descripcion;

  /// Estado inicial "Activo" que asigna el servidor al crear el equipo
  /// (CA HU-AD-04: "Al guardar, el equipo queda con estado Activo").
  final bool activo;

  final DateTime? fechaAlta;

  /// Laboratorio al que pertenece el equipo (HU-AD-07: lote de etiquetas).
  final String? laboratorio;

  /// Nombre visible para la UI, con compatibilidad para registros donde el
  /// backend no devolvió un nombre distinto al código.
  String get nombreVisible {
    final valor = nombre?.trim() ?? '';
    return valor.isEmpty ? identificador : valor;
  }

  bool get estaActivo => activo;

  Equipo copyWith({
    int? id,
    String? identificador,
    String? nombre,
    String? ubicacion,
    String? descripcion,
    bool? activo,
    DateTime? fechaAlta,
    String? laboratorio,
  }) {
    return Equipo(
      id: id ?? this.id,
      identificador: identificador ?? this.identificador,
      nombre: nombre ?? this.nombre,
      ubicacion: ubicacion ?? this.ubicacion,
      descripcion: descripcion ?? this.descripcion,
      activo: activo ?? this.activo,
      fechaAlta: fechaAlta ?? this.fechaAlta,
      laboratorio: laboratorio ?? this.laboratorio,
    );
  }
}

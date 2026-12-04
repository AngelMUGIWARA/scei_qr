import '../../../../dominio/tecnico.dart';

class TecnicoModel {
  const TecnicoModel({
    required this.id,
    required this.username,
    required this.fullName,
    required this.correo,
    required this.activo,
    this.createdAt,
    this.incidenciasLiberadas = 0,
  });

  final int id;
  final String username;
  final String fullName;
  final String? correo;
  final bool activo;
  final DateTime? createdAt;

  /// HU-AD-03: solo en la respuesta de `PATCH /usuarios/{id}`.
  final int incidenciasLiberadas;

  factory TecnicoModel.fromJson(Map<String, dynamic> json) {
    return TecnicoModel(
      id: (json['id'] as num).toInt(),
      username: json['username'] as String,
      fullName: json['fullName'] as String,
      correo: json['correo'] as String?,
      activo: json['activo'] as bool? ?? true,
      createdAt: _fecha(json['createdAt']),
      incidenciasLiberadas: switch (json['incidenciasLiberadas']) {
        final int n when n > 0 => n,
        _ => 0,
      },
    );
  }

  Tecnico toEntity() => Tecnico(
    id: id,
    nombreCompleto: fullName,
    correo: correo ?? '',
    usuario: username,
    activo: activo,
    fechaAlta: createdAt,
  );

  static DateTime? _fecha(Object? value) {
    if (value is! String) return null;
    return DateTime.tryParse(value);
  }
}

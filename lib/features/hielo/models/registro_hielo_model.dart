/// Modelos tipados para el control y registro histórico de bolsas de hielo.
class RegistroHielo {
  final String id;
  final DateTime fecha;
  final int ordenRegistro;
  final double hieloSede1;
  final double hieloSede2;
  final double aguaSede2;
  final double? bolsasCanceladas;
  final String? observaciones;
  final double totalDia;
  final DateTime? createdAt;
  final DateTime? updatedAt;

  const RegistroHielo({
    required this.id,
    required this.fecha,
    required this.ordenRegistro,
    required this.hieloSede1,
    required this.hieloSede2,
    this.aguaSede2 = 0.0,
    this.bolsasCanceladas,
    this.observaciones,
    required this.totalDia,
    this.createdAt,
    this.updatedAt,
  });

  /// Indica si el registro corresponde a un día con corte/bolsas canceladas.
  bool get tieneCorteCancelado => bolsasCanceladas != null;

  bool get tieneSede1 => hieloSede1 > 0;

  bool get tieneSede2 => hieloSede2 > 0;

  String get fechaIso =>
      '${fecha.year.toString().padLeft(4, '0')}-'
      '${fecha.month.toString().padLeft(2, '0')}-'
      '${fecha.day.toString().padLeft(2, '0')}';

  factory RegistroHielo.fromJson(Map<String, dynamic> json) {
    final sede1 = _toDouble(json['hielo_sede_1']);
    final sede2 = _toDouble(json['hielo_sede_2']);
    final rawTotal = json['total_dia'];
    final total = rawTotal != null && rawTotal.toString().trim().isNotEmpty
        ? _toDouble(rawTotal)
        : (sede1 + sede2);

    return RegistroHielo(
      id: (json['id'] ?? '').toString(),
      fecha: _parseDateOnly(json['fecha']) ?? DateTime(1970, 1, 1),
      ordenRegistro: _toInt(json['orden_registro'], defaultValue: 1),
      hieloSede1: sede1,
      hieloSede2: sede2,
      aguaSede2: _toDouble(json['agua_sede_2']),
      bolsasCanceladas: _toNullableDouble(json['bolsas_canceladas']),
      observaciones: _toNullableString(json['observaciones']),
      totalDia: total,
      createdAt: _parseDateTime(json['created_at']),
      updatedAt: _parseDateTime(json['updated_at']),
    );
  }
}

/// Resumen agregado devuelto por la RPC `get_resumen_registro_hielo`.
class ResumenRegistroHielo {
  final DateTime? fechaMin;
  final DateTime? fechaMax;
  final double totalSede1;
  final double totalSede2;
  final double totalGeneral;
  final double totalCanceladas;
  final int totalRegistros;

  const ResumenRegistroHielo({
    required this.fechaMin,
    required this.fechaMax,
    required this.totalSede1,
    required this.totalSede2,
    required this.totalGeneral,
    required this.totalCanceladas,
    required this.totalRegistros,
  });

  const ResumenRegistroHielo.empty()
    : fechaMin = null,
      fechaMax = null,
      totalSede1 = 0.0,
      totalSede2 = 0.0,
      totalGeneral = 0.0,
      totalCanceladas = 0.0,
      totalRegistros = 0;

  factory ResumenRegistroHielo.fromJson(Map<String, dynamic> json) {
    return ResumenRegistroHielo(
      fechaMin: _parseDateOnly(json['fecha_min']),
      fechaMax: _parseDateOnly(json['fecha_max']),
      totalSede1: _toDouble(json['total_sede_1']),
      totalSede2: _toDouble(json['total_sede_2']),
      totalGeneral: _toDouble(json['total_general']),
      totalCanceladas: _toDouble(json['total_canceladas']),
      totalRegistros: _toInt(json['total_registros']),
    );
  }
}

/// Respuesta tipada devuelta por la RPC `registrar_compra_hielo`.
class CompraHieloResult {
  final bool success;
  final String mensaje;
  final String registroId;
  final DateTime? fecha;
  final int ordenRegistro;
  final String sedeCodigo;
  final String sedeId;
  final String insumoId;
  final double cantidad;
  final double? bolsasCanceladas;
  final double stockActual;

  const CompraHieloResult({
    required this.success,
    required this.mensaje,
    required this.registroId,
    required this.fecha,
    required this.ordenRegistro,
    required this.sedeCodigo,
    required this.sedeId,
    required this.insumoId,
    required this.cantidad,
    required this.bolsasCanceladas,
    required this.stockActual,
  });

  factory CompraHieloResult.fromJson(Map<String, dynamic> json) {
    return CompraHieloResult(
      success: json['success'] == true,
      mensaje: (json['mensaje'] ?? '').toString(),
      registroId: (json['registro_id'] ?? '').toString(),
      fecha: _parseDateOnly(json['fecha']),
      ordenRegistro: _toInt(json['orden_registro'], defaultValue: 1),
      sedeCodigo: (json['sede_codigo'] ?? '').toString(),
      sedeId: (json['sede_id'] ?? '').toString(),
      insumoId: (json['insumo_id'] ?? '').toString(),
      cantidad: _toDouble(json['cantidad']),
      bolsasCanceladas: _toNullableDouble(json['bolsas_canceladas']),
      stockActual: _toDouble(json['stock_actual']),
    );
  }
}

/// Respuesta tipada devuelta por la RPC `editar_registro_hielo`.
class EdicionRegistroHieloResult {
  final bool success;
  final String mensaje;
  final String registroId;
  final DateTime? fecha;
  final int ordenRegistro;
  final double hieloSede1;
  final double hieloSede2;
  final double totalDia;
  final double? bolsasCanceladas;
  final String? observaciones;
  final bool stockAjustado;
  final double? stockSede1;
  final double? stockSede2;

  const EdicionRegistroHieloResult({
    required this.success,
    required this.mensaje,
    required this.registroId,
    required this.fecha,
    required this.ordenRegistro,
    required this.hieloSede1,
    required this.hieloSede2,
    required this.totalDia,
    required this.bolsasCanceladas,
    required this.observaciones,
    required this.stockAjustado,
    required this.stockSede1,
    required this.stockSede2,
  });

  factory EdicionRegistroHieloResult.fromJson(Map<String, dynamic> json) {
    final sede1 = _toDouble(json['hielo_sede_1']);
    final sede2 = _toDouble(json['hielo_sede_2']);
    final total = _toNullableDouble(json['total_dia']) ?? (sede1 + sede2);

    return EdicionRegistroHieloResult(
      success: json['success'] == true,
      mensaje: (json['mensaje'] ?? '').toString(),
      registroId: (json['registro_id'] ?? '').toString(),
      fecha: _parseDateOnly(json['fecha']),
      ordenRegistro: _toInt(json['orden_registro'], defaultValue: 1),
      hieloSede1: sede1,
      hieloSede2: sede2,
      totalDia: total,
      bolsasCanceladas: _toNullableDouble(json['bolsas_canceladas']),
      observaciones: _toNullableString(json['observaciones']),
      stockAjustado: json['stock_ajustado'] == true,
      stockSede1: _toNullableDouble(json['stock_sede_1']),
      stockSede2: _toNullableDouble(json['stock_sede_2']),
    );
  }
}

/// Respuesta tipada devuelta por la RPC `eliminar_registro_hielo`.
class EliminacionRegistroHieloResult {
  final bool success;
  final String mensaje;
  final String registroId;
  final DateTime? fecha;
  final int ordenRegistro;
  final double hieloSede1;
  final double hieloSede2;
  final double totalDia;
  final bool stockAjustado;
  final double? stockSede1;
  final double? stockSede2;

  const EliminacionRegistroHieloResult({
    required this.success,
    required this.mensaje,
    required this.registroId,
    required this.fecha,
    required this.ordenRegistro,
    required this.hieloSede1,
    required this.hieloSede2,
    required this.totalDia,
    required this.stockAjustado,
    required this.stockSede1,
    required this.stockSede2,
  });

  factory EliminacionRegistroHieloResult.fromJson(Map<String, dynamic> json) {
    final sede1 = _toDouble(json['hielo_sede_1']);
    final sede2 = _toDouble(json['hielo_sede_2']);
    final total = _toNullableDouble(json['total_dia']) ?? (sede1 + sede2);

    return EliminacionRegistroHieloResult(
      success: json['success'] == true,
      mensaje: (json['mensaje'] ?? '').toString(),
      registroId: (json['registro_id'] ?? '').toString(),
      fecha: _parseDateOnly(json['fecha']),
      ordenRegistro: _toInt(json['orden_registro'], defaultValue: 1),
      hieloSede1: sede1,
      hieloSede2: sede2,
      totalDia: total,
      stockAjustado: json['stock_ajustado'] == true,
      stockSede1: _toNullableDouble(json['stock_sede_1']),
      stockSede2: _toNullableDouble(json['stock_sede_2']),
    );
  }
}

/// Formatea cantidades de bolsas omitiendo decimales innecesarios en enteros.
String formatearCantidadHielo(double valor) {
  if ((valor - valor.roundToDouble()).abs() < 0.001) {
    return valor.round().toString();
  }
  return valor.toStringAsFixed(2).replaceFirst(RegExp(r'\.?0+$'), '');
}

double _toDouble(Object? value) {
  return _toNullableDouble(value) ?? 0.0;
}

double? _toNullableDouble(Object? value) {
  if (value == null) return null;
  if (value is num) return value.toDouble();
  final raw = value.toString().trim();
  if (raw.isEmpty) return null;
  final normalized =
      raw.contains(',') && !raw.contains('.') && ','.allMatches(raw).length == 1
      ? raw.replaceAll(',', '.')
      : raw;
  return double.tryParse(normalized);
}

int _toInt(Object? value, {int defaultValue = 0}) {
  if (value == null) return defaultValue;
  if (value is int) return value;
  if (value is num) return value.toInt();
  final raw = value.toString().trim();
  if (raw.isEmpty) return defaultValue;
  return int.tryParse(raw) ?? num.tryParse(raw)?.toInt() ?? defaultValue;
}

String? _toNullableString(Object? value) {
  if (value == null) return null;
  final text = value.toString().trim();
  return text.isEmpty ? null : text;
}

DateTime? _parseDateOnly(Object? value) {
  if (value == null) return null;
  if (value is DateTime) {
    return DateTime(value.year, value.month, value.day);
  }
  final raw = value.toString().trim();
  if (raw.isEmpty) return null;

  final match = RegExp(r'^(\d{4})-(\d{2})-(\d{2})').firstMatch(raw);
  if (match != null) {
    final year = int.tryParse(match.group(1)!);
    final month = int.tryParse(match.group(2)!);
    final day = int.tryParse(match.group(3)!);
    if (year != null && month != null && day != null) {
      final parsed = DateTime(year, month, day);
      if (parsed.year == year && parsed.month == month && parsed.day == day) {
        return parsed;
      }
      return null;
    }
  }

  final fallback = DateTime.tryParse(raw);
  if (fallback == null) return null;
  return DateTime(fallback.year, fallback.month, fallback.day);
}

DateTime? _parseDateTime(Object? value) {
  if (value == null) return null;
  if (value is DateTime) return value;
  final raw = value.toString().trim();
  if (raw.isEmpty) return null;
  return DateTime.tryParse(raw);
}

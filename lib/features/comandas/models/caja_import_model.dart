/// Modelos tipados para la importación de ventas emitidas por caja (CSV y XLSX).
class CatalogoProductoImport {
  final String id;
  final String nombre;
  final String categoria;
  final double precio;
  final double factorUnidades;
  final double? precioReferenciaBarra;
  final bool activo;

  const CatalogoProductoImport({
    required this.id,
    required this.nombre,
    required this.categoria,
    required this.precio,
    this.factorUnidades = 1.0,
    this.precioReferenciaBarra,
    this.activo = true,
  });

  /// Precio de referencia priorizando `productos_barra` sobre `productos.precio`.
  double get precioEfectivo {
    final barra = precioReferenciaBarra;
    if (barra != null && barra > 0) return barra;
    return precio;
  }

  factory CatalogoProductoImport.fromJson(
    Map<String, dynamic> json, {
    double? precioReferenciaBarra,
  }) {
    final factor = _toDouble(json['factor_unidades']);
    return CatalogoProductoImport(
      id: (json['id'] ?? '').toString().trim(),
      nombre: (json['nombre'] ?? '').toString().trim(),
      categoria: (json['categoria'] ?? 'Otros').toString().trim(),
      precio: _toDouble(json['precio']),
      factorUnidades: factor > 0 ? factor : 1.0,
      precioReferenciaBarra: precioReferenciaBarra,
      activo: json['activo'] != false,
    );
  }
}

class CajaItemParseado {
  final String textoOriginal;
  final String nombreBuscado;
  final String? productoId;
  final String? productoNombre;
  final String? categoria;
  final double cantidad;
  final double precioReferencia;
  final double precioUnitario;
  final double totalLinea;
  final bool esPromocion;

  const CajaItemParseado({
    required this.textoOriginal,
    required this.nombreBuscado,
    this.productoId,
    this.productoNombre,
    this.categoria,
    required this.cantidad,
    required this.precioReferencia,
    required this.precioUnitario,
    required this.totalLinea,
    this.esPromocion = false,
  });

  bool get estaMapeado => productoId != null && productoId!.isNotEmpty;

  CajaItemParseado copyWith({
    String? textoOriginal,
    String? nombreBuscado,
    String? productoId,
    String? productoNombre,
    String? categoria,
    double? cantidad,
    double? precioReferencia,
    double? precioUnitario,
    double? totalLinea,
    bool? esPromocion,
  }) {
    return CajaItemParseado(
      textoOriginal: textoOriginal ?? this.textoOriginal,
      nombreBuscado: nombreBuscado ?? this.nombreBuscado,
      productoId: productoId ?? this.productoId,
      productoNombre: productoNombre ?? this.productoNombre,
      categoria: categoria ?? this.categoria,
      cantidad: cantidad ?? this.cantidad,
      precioReferencia: precioReferencia ?? this.precioReferencia,
      precioUnitario: precioUnitario ?? this.precioUnitario,
      totalLinea: totalLinea ?? this.totalLinea,
      esPromocion: esPromocion ?? this.esPromocion,
    );
  }

  Map<String, dynamic> toRpcJson() {
    return <String, dynamic>{
      'producto_id': productoId,
      'cantidad': cantidad,
      'precio_unitario': precioUnitario,
      'total_linea': totalLinea,
    };
  }
}

class CajaVentaParseada {
  final int filaNumero;
  final String numeroOrden;
  final String numeroDocumento;
  final String numeroTicket;
  final DateTime? fechaHora;
  final String cliente;
  final String cajero;
  final String mesero;
  final String productosRaw;
  final double subtotal;
  final double descuento;
  final double total;
  final String metodosPagoRaw;
  final String metodoPago;
  final String canalCodigo;
  final String estadoOriginal;
  final bool esAnulada;
  final bool yaImportada;
  final String? errorFila;
  final List<CajaItemParseado> items;

  const CajaVentaParseada({
    required this.filaNumero,
    required this.numeroOrden,
    required this.numeroDocumento,
    required this.numeroTicket,
    required this.fechaHora,
    required this.cliente,
    required this.cajero,
    required this.mesero,
    required this.productosRaw,
    required this.subtotal,
    required this.descuento,
    required this.total,
    required this.metodosPagoRaw,
    required this.metodoPago,
    required this.canalCodigo,
    required this.estadoOriginal,
    required this.esAnulada,
    required this.yaImportada,
    required this.errorFila,
    required this.items,
  });

  String get fechaIso {
    final f = fechaHora;
    if (f == null) return '';
    return '${f.year.toString().padLeft(4, '0')}-'
        '${f.month.toString().padLeft(2, '0')}-'
        '${f.day.toString().padLeft(2, '0')}';
  }

  String get diaSemana {
    final f = fechaHora;
    if (f == null) return '';
    const dias = <String>[
      'Lunes',
      'Martes',
      'Miércoles',
      'Jueves',
      'Viernes',
      'Sábado',
      'Domingo',
    ];
    return dias[f.weekday - 1];
  }

  String get createdAtIso {
    final f = fechaHora;
    if (f == null) return '';
    return '${f.year.toString().padLeft(4, '0')}-'
        '${f.month.toString().padLeft(2, '0')}-'
        '${f.day.toString().padLeft(2, '0')}T'
        '${f.hour.toString().padLeft(2, '0')}:'
        '${f.minute.toString().padLeft(2, '0')}:'
        '${f.second.toString().padLeft(2, '0')}-04:00';
  }

  bool get tieneItemsSinMapear => items.any((item) => !item.estaMapeado);

  bool get esImportable =>
      !esAnulada &&
      !yaImportada &&
      errorFila == null &&
      items.isNotEmpty &&
      !tieneItemsSinMapear;

  CajaVentaParseada copyWith({
    int? filaNumero,
    String? numeroOrden,
    String? numeroDocumento,
    String? numeroTicket,
    DateTime? fechaHora,
    String? cliente,
    String? cajero,
    String? mesero,
    String? productosRaw,
    double? subtotal,
    double? descuento,
    double? total,
    String? metodosPagoRaw,
    String? metodoPago,
    String? canalCodigo,
    String? estadoOriginal,
    bool? esAnulada,
    bool? yaImportada,
    String? errorFila,
    List<CajaItemParseado>? items,
  }) {
    return CajaVentaParseada(
      filaNumero: filaNumero ?? this.filaNumero,
      numeroOrden: numeroOrden ?? this.numeroOrden,
      numeroDocumento: numeroDocumento ?? this.numeroDocumento,
      numeroTicket: numeroTicket ?? this.numeroTicket,
      fechaHora: fechaHora ?? this.fechaHora,
      cliente: cliente ?? this.cliente,
      cajero: cajero ?? this.cajero,
      mesero: mesero ?? this.mesero,
      productosRaw: productosRaw ?? this.productosRaw,
      subtotal: subtotal ?? this.subtotal,
      descuento: descuento ?? this.descuento,
      total: total ?? this.total,
      metodosPagoRaw: metodosPagoRaw ?? this.metodosPagoRaw,
      metodoPago: metodoPago ?? this.metodoPago,
      canalCodigo: canalCodigo ?? this.canalCodigo,
      estadoOriginal: estadoOriginal ?? this.estadoOriginal,
      esAnulada: esAnulada ?? this.esAnulada,
      yaImportada: yaImportada ?? this.yaImportada,
      errorFila: errorFila ?? this.errorFila,
      items: items ?? this.items,
    );
  }

  Map<String, dynamic> toRpcJson() {
    final notasParts = <String>[
      if (numeroOrden.isNotEmpty) 'Orden Caja: $numeroOrden',
      if (cajero.isNotEmpty) 'Cajero: $cajero',
      if (metodosPagoRaw.isNotEmpty) 'Pago: $metodosPagoRaw',
    ];
    return <String, dynamic>{
      'numero_ticket': numeroTicket,
      'fecha': fechaIso,
      'dia_semana': diaSemana,
      'created_at': createdAtIso,
      'cliente': cliente,
      'cajero': cajero,
      'mesero': mesero,
      'canal_codigo': canalCodigo,
      'metodo_pago': metodoPago,
      'subtotal': subtotal,
      'descuento': descuento,
      'total': total,
      'notas': notasParts.isEmpty ? null : notasParts.join(' | '),
      'items': items.map((item) => item.toRpcJson()).toList(),
    };
  }
}

class CajaArchivoParseado {
  final String nombreArchivo;
  final List<CajaVentaParseada> ventas;

  const CajaArchivoParseado({
    required this.nombreArchivo,
    required this.ventas,
  });

  int get totalFilas => ventas.length;

  List<CajaVentaParseada> get ventasImportables =>
      ventas.where((v) => v.esImportable).toList();

  List<CajaVentaParseada> get ventasAnuladas =>
      ventas.where((v) => v.esAnulada).toList();

  List<CajaVentaParseada> get ventasDuplicadas =>
      ventas.where((v) => !v.esAnulada && v.yaImportada).toList();

  List<CajaVentaParseada> get ventasConError =>
      ventas.where((v) => !v.esAnulada && v.errorFila != null).toList();

  List<CajaVentaParseada> get ventasSinMapear => ventas
      .where(
        (v) =>
            !v.esAnulada &&
            !v.yaImportada &&
            v.errorFila == null &&
            v.tieneItemsSinMapear,
      )
      .toList();

  double get montoTotalValido => ventas
      .where((v) => !v.esAnulada && v.errorFila == null)
      .fold(0.0, (sum, v) => sum + v.total);

  double get montoImportable =>
      ventasImportables.fold(0.0, (sum, v) => sum + v.total);

  Set<String> get productosSinMapear {
    final nombres = <String>{};
    for (final venta in ventas) {
      if (venta.esAnulada || venta.yaImportada) continue;
      for (final item in venta.items) {
        if (!item.estaMapeado && item.nombreBuscado.isNotEmpty) {
          nombres.add(item.nombreBuscado);
        }
      }
    }
    return nombres;
  }

  CajaArchivoParseado copyWith({
    String? nombreArchivo,
    List<CajaVentaParseada>? ventas,
  }) {
    return CajaArchivoParseado(
      nombreArchivo: nombreArchivo ?? this.nombreArchivo,
      ventas: ventas ?? this.ventas,
    );
  }
}

class CajaImportResult {
  final bool success;
  final String mensaje;
  final int totalRecibidas;
  final int importadas;
  final int omitidasDuplicadas;
  final double montoImportado;
  final List<String> ticketsImportados;
  final List<String> ticketsOmitidos;

  const CajaImportResult({
    required this.success,
    required this.mensaje,
    required this.totalRecibidas,
    required this.importadas,
    required this.omitidasDuplicadas,
    required this.montoImportado,
    required this.ticketsImportados,
    required this.ticketsOmitidos,
  });

  factory CajaImportResult.fromJson(Map<String, dynamic> json) {
    return CajaImportResult(
      success: json['success'] == true,
      mensaje: (json['mensaje'] ?? '').toString(),
      totalRecibidas: _toInt(json['total_recibidas']),
      importadas: _toInt(json['importadas']),
      omitidasDuplicadas: _toInt(json['omitidas_duplicadas']),
      montoImportado: _toDouble(json['monto_importado']),
      ticketsImportados: _toStringList(json['tickets_importados']),
      ticketsOmitidos: _toStringList(json['tickets_omitidos']),
    );
  }
}

double _toDouble(Object? value) {
  if (value == null) return 0.0;
  if (value is num) return value.toDouble();
  final raw = value.toString().trim();
  if (raw.isEmpty) return 0.0;
  final normalized =
      raw.contains(',') && !raw.contains('.') && ','.allMatches(raw).length == 1
      ? raw.replaceAll(',', '.')
      : raw;
  return double.tryParse(normalized) ?? 0.0;
}

int _toInt(Object? value) {
  if (value == null) return 0;
  if (value is int) return value;
  if (value is num) return value.toInt();
  final raw = value.toString().trim();
  if (raw.isEmpty) return 0;
  return int.tryParse(raw) ?? num.tryParse(raw)?.toInt() ?? 0;
}

List<String> _toStringList(Object? value) {
  if (value is! List) return const <String>[];
  return value
      .map((e) => e?.toString().trim() ?? '')
      .where((s) => s.isNotEmpty)
      .toList();
}

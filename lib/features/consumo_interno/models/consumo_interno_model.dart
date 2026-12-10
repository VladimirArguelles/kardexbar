class ProductoConsumoInterno {
  final String id;
  final String nombre;
  final String categoria;
  final double precio;
  final bool tieneRutaInventario;

  const ProductoConsumoInterno({
    required this.id,
    required this.nombre,
    required this.categoria,
    required this.precio,
    required this.tieneRutaInventario,
  });

  factory ProductoConsumoInterno.fromJson(Map<String, dynamic> json) {
    return ProductoConsumoInterno(
      id: json['id'] as String,
      nombre: json['nombre'] as String? ?? 'Sin nombre',
      categoria: json['categoria'] as String? ?? '',
      precio: _parseDouble(json['precio'], 'precio'),
      tieneRutaInventario: json['tiene_ruta_inventario'] as bool? ?? false,
    );
  }
}

class CanalOrigenConsumoInterno {
  final String id;
  final String codigo;

  const CanalOrigenConsumoInterno({required this.id, required this.codigo});

  factory CanalOrigenConsumoInterno.fromJson(Map<String, dynamic> json) {
    return CanalOrigenConsumoInterno(
      id: json['id'] as String,
      codigo: json['codigo'] as String,
    );
  }
}

class ComandaConsumoInterno {
  final String id;
  final DateTime fecha;
  final DateTime? createdAt;
  final String? cliente;
  final double total;
  final String canalId;

  const ComandaConsumoInterno({
    required this.id,
    required this.fecha,
    required this.createdAt,
    required this.cliente,
    required this.total,
    required this.canalId,
  });

  DateTime get fechaHistorial => createdAt ?? fecha;

  factory ComandaConsumoInterno.fromJson(Map<String, dynamic> json) {
    return ComandaConsumoInterno(
      id: json['id'] as String,
      fecha: DateTime.parse(json['fecha'].toString()),
      createdAt: json['created_at'] == null
          ? null
          : DateTime.parse(json['created_at'].toString()),
      cliente: json['cliente'] as String?,
      total: _parseDouble(json['total'], 'total'),
      canalId: json['canal_id'] as String,
    );
  }
}

class DetalleComandaConsumoInterno {
  final String comandaId;
  final String productoId;
  final double cantidad;
  final double precioUnitario;
  final double? totalLinea;

  const DetalleComandaConsumoInterno({
    required this.comandaId,
    required this.productoId,
    required this.cantidad,
    required this.precioUnitario,
    required this.totalLinea,
  });

  double get montoVenta => totalLinea ?? cantidad * precioUnitario;

  factory DetalleComandaConsumoInterno.fromJson(Map<String, dynamic> json) {
    return DetalleComandaConsumoInterno(
      comandaId: json['comanda_id'] as String,
      productoId: json['producto_id'] as String,
      cantidad: _parseDouble(json['cantidad'], 'cantidad'),
      precioUnitario: _parseDouble(json['precio_unitario'], 'precio_unitario'),
      totalLinea: json['total_linea'] == null
          ? null
          : _parseDouble(json['total_linea'], 'total_linea'),
    );
  }
}

class ProductoHistorialConsumoInterno {
  final String id;
  final String nombre;

  const ProductoHistorialConsumoInterno({
    required this.id,
    required this.nombre,
  });

  factory ProductoHistorialConsumoInterno.fromJson(Map<String, dynamic> json) {
    return ProductoHistorialConsumoInterno(
      id: json['id'] as String,
      nombre: json['nombre'] as String? ?? 'Producto no disponible',
    );
  }
}

class ConsumoInternoHistorialItem {
  final DateTime fecha;
  final String tipo;
  final String producto;
  final double cantidad;
  final double monto;
  final String beneficiario;

  const ConsumoInternoHistorialItem({
    required this.fecha,
    required this.tipo,
    required this.producto,
    required this.cantidad,
    required this.monto,
    required this.beneficiario,
  });

  factory ConsumoInternoHistorialItem.combine({
    required ComandaConsumoInterno comanda,
    required DetalleComandaConsumoInterno detalle,
    required ProductoHistorialConsumoInterno? producto,
    required String canalCodigo,
  }) {
    return ConsumoInternoHistorialItem(
      fecha: comanda.fechaHistorial,
      tipo: canalCodigo == 'T_PELUCHE' ? 'DUENO' : 'TRABAJADORES',
      producto: producto?.nombre ?? 'Producto no disponible',
      cantidad: detalle.cantidad,
      monto: detalle.montoVenta,
      beneficiario: comanda.cliente ?? '',
    );
  }
}

class ResumenConsumoInterno {
  final double totalDueno;
  final double totalTrabajadores;
  final List<ConsumoInternoHistorialItem> historial;

  const ResumenConsumoInterno({
    required this.totalDueno,
    required this.totalTrabajadores,
    required this.historial,
  });

  static const vacio = ResumenConsumoInterno(
    totalDueno: 0,
    totalTrabajadores: 0,
    historial: [],
  );
}

double _parseDouble(Object? value, String field) {
  if (value is num) return value.toDouble();
  final parsed = double.tryParse(value?.toString() ?? '');
  if (parsed == null || !parsed.isFinite) {
    throw FormatException('Valor no válido para $field: $value');
  }
  return parsed;
}

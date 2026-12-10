class ProductoBarraConsumo {
  final String id;
  final String nombre;
  final String categoria;
  final double precioVenta;
  final bool puedeConsumirse;

  const ProductoBarraConsumo({
    required this.id,
    required this.nombre,
    required this.categoria,
    required this.precioVenta,
    required this.puedeConsumirse,
  });

  factory ProductoBarraConsumo.fromJson(
    Map<String, dynamic> json, {
    required bool puedeConsumirse,
  }) {
    return ProductoBarraConsumo(
      id: json['id'] as String,
      nombre: json['nombre'] as String? ?? 'Sin nombre',
      categoria: json['categoria'] as String? ?? '',
      precioVenta:
          double.tryParse(json['precio_venta']?.toString() ?? '0') ?? 0.0,
      puedeConsumirse: puedeConsumirse,
    );
  }
}

class ConsumoInternoProducto {
  final String id;
  final DateTime fecha;
  final String nombreProducto;
  final double cantidad;
  final double precioUnitario;
  final double montoTotal;
  final String tipo;
  final String beneficiario;
  final String? motivo;

  const ConsumoInternoProducto({
    required this.id,
    required this.fecha,
    required this.nombreProducto,
    required this.cantidad,
    required this.precioUnitario,
    required this.montoTotal,
    required this.tipo,
    required this.beneficiario,
    this.motivo,
  });

  factory ConsumoInternoProducto.fromJson(Map<String, dynamic> json) {
    return ConsumoInternoProducto(
      id: json['id'] as String,
      fecha: DateTime.parse(json['fecha'] as String),
      nombreProducto: json['nombre_producto'] as String,
      cantidad: double.parse(json['cantidad'].toString()),
      precioUnitario: double.parse(json['precio_unitario'].toString()),
      montoTotal: double.parse(json['monto_total'].toString()),
      tipo: json['tipo'] as String,
      beneficiario: json['beneficiario'] as String,
      motivo: json['motivo'] as String?,
    );
  }
}

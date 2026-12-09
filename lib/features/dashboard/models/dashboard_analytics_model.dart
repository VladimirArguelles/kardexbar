/// Modelo tipado para la respuesta de la RPC `get_dashboard_analytics`.
class DashboardAnalyticsData {
  final double totalIngresos;
  final List<TopDiaVenta> top3Dias;
  final List<TopProductoVenta> top5Productos;
  final List<TopClienteVenta> top5Clientes;
  final DashboardDiferencias diferencias;

  const DashboardAnalyticsData({
    required this.totalIngresos,
    required this.top3Dias,
    required this.top5Productos,
    required this.top5Clientes,
    required this.diferencias,
  });

  factory DashboardAnalyticsData.fromJson(Map<String, dynamic> json) {
    return DashboardAnalyticsData(
      totalIngresos: _toDouble(json['total_ingresos']),
      top3Dias: _parseList(json['top_3_dias'], TopDiaVenta.fromJson),
      top5Productos: _parseList(
        json['top_5_productos'],
        TopProductoVenta.fromJson,
      ),
      top5Clientes: _parseList(
        json['top_5_clientes'],
        TopClienteVenta.fromJson,
      ),
      diferencias: DashboardDiferencias.fromJson(
        json['diferencias'] is Map<String, dynamic>
            ? json['diferencias'] as Map<String, dynamic>
            : Map<String, dynamic>.from(
                (json['diferencias'] as Map?) ?? const {},
              ),
      ),
    );
  }
}

class TopDiaVenta {
  final String fecha;
  final String diaSemana;
  final double total;

  const TopDiaVenta({
    required this.fecha,
    required this.diaSemana,
    required this.total,
  });

  factory TopDiaVenta.fromJson(Map<String, dynamic> json) {
    return TopDiaVenta(
      fecha: (json['fecha'] ?? '').toString(),
      diaSemana: (json['dia_semana'] ?? '').toString(),
      total: _toDouble(json['total']),
    );
  }
}

class TopProductoVenta {
  final String nombre;
  final double cantidadTotal;
  final double totalDinero;

  const TopProductoVenta({
    required this.nombre,
    required this.cantidadTotal,
    required this.totalDinero,
  });

  factory TopProductoVenta.fromJson(Map<String, dynamic> json) {
    return TopProductoVenta(
      nombre: (json['nombre'] ?? 'Producto').toString(),
      cantidadTotal: _toDouble(json['cantidad_total']),
      totalDinero: _toDouble(json['total_dinero']),
    );
  }
}

class TopClienteVenta {
  final String cliente;
  final double totalDinero;
  final int comandasCount;

  const TopClienteVenta({
    required this.cliente,
    required this.totalDinero,
    required this.comandasCount,
  });

  factory TopClienteVenta.fromJson(Map<String, dynamic> json) {
    return TopClienteVenta(
      cliente: (json['cliente'] ?? 'CLIENTE BARRA').toString(),
      totalDinero: _toDouble(json['total_dinero']),
      comandasCount: _toInt(json['comandas_count']),
    );
  }
}

class DashboardDiferencias {
  final double totalDiferencias;
  final List<String> meserosDisponibles;
  final List<DiferenciaDetalle> detalle;

  const DashboardDiferencias({
    required this.totalDiferencias,
    required this.meserosDisponibles,
    required this.detalle,
  });

  factory DashboardDiferencias.fromJson(Map<String, dynamic> json) {
    final rawMeseros = json['meseros_disponibles'];
    final meseros = rawMeseros is List
        ? rawMeseros.map((e) => e.toString()).toList()
        : <String>[];

    return DashboardDiferencias(
      totalDiferencias: _toDouble(json['total_diferencias']),
      meserosDisponibles: meseros,
      detalle: _parseList(json['detalle'], DiferenciaDetalle.fromJson),
    );
  }
}

class DiferenciaDetalle {
  final String fecha;
  final String mesero;
  final String cliente;
  final String producto;
  final double cantCaja;
  final double cantBarra;
  final double diferenciaUnidades;
  final double totalDiferencia;

  const DiferenciaDetalle({
    required this.fecha,
    required this.mesero,
    required this.cliente,
    required this.producto,
    required this.cantCaja,
    required this.cantBarra,
    required this.diferenciaUnidades,
    required this.totalDiferencia,
  });

  factory DiferenciaDetalle.fromJson(Map<String, dynamic> json) {
    return DiferenciaDetalle(
      fecha: (json['fecha'] ?? '').toString(),
      mesero: (json['mesero'] ?? 'SIN ASIGNAR').toString(),
      cliente: (json['cliente'] ?? 'N/A').toString(),
      producto: (json['producto'] ?? 'Producto').toString(),
      cantCaja: _toDouble(json['cant_caja']),
      cantBarra: _toDouble(json['cant_barra']),
      diferenciaUnidades: _toDouble(json['diferencia_unidades']),
      totalDiferencia: _toDouble(json['total_diferencia']),
    );
  }
}

class ProductoCatalogoItem {
  final String id;
  final String nombre;
  final String categoria;
  final double precio;
  final double factorUnidades;
  final bool activo;

  const ProductoCatalogoItem({
    required this.id,
    required this.nombre,
    required this.categoria,
    required this.precio,
    this.factorUnidades = 1.0,
    this.activo = true,
  });

  factory ProductoCatalogoItem.fromJson(Map<String, dynamic> json) {
    final factor = _toDouble(json['factor_unidades']);
    return ProductoCatalogoItem(
      id: (json['id'] ?? '').toString().trim(),
      nombre: (json['nombre'] ?? '').toString().trim(),
      categoria: (json['categoria'] ?? 'Otros').toString().trim(),
      precio: _toDouble(json['precio']),
      factorUnidades: factor > 0 ? factor : 1.0,
      activo: json['activo'] != false,
    );
  }
}

class RegistroDiferenciaResult {
  final bool success;
  final String mensaje;
  final String diferenciaId;
  final DiferenciaDetalle? detalle;

  const RegistroDiferenciaResult({
    required this.success,
    required this.mensaje,
    required this.diferenciaId,
    this.detalle,
  });

  factory RegistroDiferenciaResult.fromJson(Map<String, dynamic> json) {
    final rawDetalle = json['detalle'];
    DiferenciaDetalle? detalle;
    if (rawDetalle is Map<String, dynamic>) {
      detalle = DiferenciaDetalle.fromJson(rawDetalle);
    } else if (rawDetalle is Map) {
      detalle = DiferenciaDetalle.fromJson(
        Map<String, dynamic>.from(rawDetalle),
      );
    }

    return RegistroDiferenciaResult(
      success: json['success'] == true,
      mensaje: (json['mensaje'] ?? '').toString(),
      diferenciaId: (json['diferencia_id'] ?? '').toString().trim(),
      detalle: detalle,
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
  return int.tryParse(value.toString()) ?? 0;
}

List<T> _parseList<T>(Object? raw, T Function(Map<String, dynamic>) fromJson) {
  if (raw is! List) return <T>[];
  return raw
      .whereType<Map>()
      .map((item) => fromJson(Map<String, dynamic>.from(item)))
      .toList();
}

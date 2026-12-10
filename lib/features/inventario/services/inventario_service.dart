import '../../../core/config/supabase_config.dart';
import '../models/consumo_producto_barra_model.dart';
import '../models/insumo_model.dart';
import '../models/kardex_movimiento_model.dart';

/// Servicio para la gestión física de inventario e invocación de RPCs atómicas
class InventarioService {
  final _client = SupabaseConfig.client;

  /// Obtiene el listado de insumos y stock vivo de una sede específica
  Future<List<InsumoInventario>> getStockSede(String sedeId) async {
    final response = await _client
        .from('insumos_inventario')
        .select()
        .eq('sede_id', sedeId)
        .order('nombre', ascending: true);

    return (response as List<dynamic>)
        .map((i) => InsumoInventario.fromJson(i as Map<String, dynamic>))
        .toList();
  }

  Future<List<ProductoBarraConsumo>> getProductosBarraConsumo({
    required String sedeId,
  }) async {
    const categorias = [
      'Cocteles',
      'Sin Alcohol & Jugos',
      'Licores & Destilados',
      'Cervezas',
      'Ofertas & Servicios',
    ];
    final response = await _client
        .from('productos_barra')
        .select('id, nombre, categoria, precio_venta, es_receta')
        .eq('activo', true)
        .inFilter('categoria', categorias)
        .order('categoria', ascending: true)
        .order('nombre', ascending: true);

    final rows = (response as List<dynamic>)
        .map((row) => Map<String, dynamic>.from(row as Map))
        .toList();
    if (rows.isEmpty) return const <ProductoBarraConsumo>[];

    final productoIds = rows.map((row) => row['id'] as String).toList();
    final recetaRows = await _client
        .from('recetas_escandallo')
        .select('producto_barra_id, insumo_id')
        .inFilter('producto_barra_id', productoIds);
    final insumos = await getStockSede(sedeId);
    final insumoIdsSede = insumos.map((i) => i.id).toSet();
    final nombresInsumosSede = insumos
        .map((i) => i.nombre.trim().toLowerCase())
        .toSet();
    final insumosPorProducto = <String, Set<String>>{};
    for (final row in recetaRows as List<dynamic>) {
      final receta = Map<String, dynamic>.from(row as Map);
      insumosPorProducto
          .putIfAbsent(receta['producto_barra_id'] as String, () => <String>{})
          .add(receta['insumo_id'] as String);
    }

    return rows.map((producto) {
      final productoId = producto['id'] as String;
      final ingredientes = insumosPorProducto[productoId];
      final esReceta = producto['es_receta'] == true;
      final tieneEquivalenciaDirecta = nombresInsumosSede.contains(
        (producto['nombre'] as String).trim().toLowerCase(),
      );
      final puedeConsumirse = ingredientes != null && ingredientes.isNotEmpty
          ? ingredientes.every(insumoIdsSede.contains)
          : !esReceta && tieneEquivalenciaDirecta;

      return ProductoBarraConsumo.fromJson(
        producto,
        puedeConsumirse: puedeConsumirse,
      );
    }).toList();
  }

  Future<List<ConsumoInternoProducto>> getConsumosInternosProductos({
    required String sedeId,
    int limit = 30,
  }) async {
    final response = await _client
        .from('consumos_internos_productos')
        .select(
          'id, fecha, nombre_producto, cantidad, precio_unitario, monto_total, tipo, beneficiario, motivo',
        )
        .eq('sede_id', sedeId)
        .order('fecha', ascending: false)
        .limit(limit);

    return (response as List<dynamic>)
        .map(
          (row) => ConsumoInternoProducto.fromJson(
            Map<String, dynamic>.from(row as Map),
          ),
        )
        .toList();
  }

  Future<void> registrarConsumoProductoBarra({
    required String productoBarraId,
    required String sedeId,
    required double cantidad,
    required String tipo,
    required String beneficiario,
    String? motivo,
  }) async {
    final result = await _client.rpc(
      'registrar_consumo_producto_barra',
      params: {
        'p_producto_barra_id': productoBarraId,
        'p_sede_id': sedeId,
        'p_cantidad': cantidad,
        'p_tipo': tipo,
        'p_beneficiario': beneficiario.trim(),
        'p_motivo': motivo,
      },
    );
    if (result is! Map) {
      throw StateError(
        'Respuesta inesperada de registrar_consumo_producto_barra: ${result.runtimeType}',
      );
    }

    final response = Map<String, dynamic>.from(result);
    if (response['success'] != true) {
      throw StateError(
        response['mensaje']?.toString() ??
            'No se pudo registrar el consumo del producto',
      );
    }
  }

  /// Registra una compra/entrada de inventario mediante RPC atómica
  Future<Map<String, dynamic>> registrarEntradaCompra({
    required String insumoId,
    required String sedeId,
    required double cantidad,
    required double costoUnitario,
    required String proveedorOMotivo,
  }) async {
    final payload = {
      'p_insumo_id': insumoId,
      'p_sede_id': sedeId,
      'p_cantidad': cantidad,
      'p_costo_unitario': costoUnitario,
      'p_proveedor_o_motivo': proveedorOMotivo.trim(),
    };

    final result = await _client.rpc(
      'registrar_entrada_compra',
      params: payload,
    );
    return Map<String, dynamic>.from(result as Map);
  }

  /// Registra un traslado entre sedes mediante RPC atómica
  Future<Map<String, dynamic>> registrarTrasladoSedes({
    required String insumoNombre,
    required String sedeOrigenId,
    required String sedeDestinoId,
    required double cantidad,
    required String motivo,
  }) async {
    final payload = {
      'p_insumo_nombre': insumoNombre.trim(),
      'p_sede_origen_id': sedeOrigenId,
      'p_sede_destino_id': sedeDestinoId,
      'p_cantidad': cantidad,
      'p_motivo': motivo.trim(),
    };

    final result = await _client.rpc(
      'registrar_traslado_sedes',
      params: payload,
    );
    return Map<String, dynamic>.from(result as Map);
  }

  /// Registra una merma o rotura de barra mediante RPC atómica
  Future<Map<String, dynamic>> registrarMerma({
    required String insumoId,
    required String sedeId,
    required double cantidad,
    required String motivo,
  }) async {
    final payload = {
      'p_insumo_id': insumoId,
      'p_sede_id': sedeId,
      'p_cantidad': cantidad,
      'p_motivo': motivo.trim(),
    };

    final result = await _client.rpc('registrar_merma', params: payload);
    return Map<String, dynamic>.from(result as Map);
  }

  /// Registra consumo interno diferenciado (Dueño vs Trabajador) mediante RPC atómica
  Future<Map<String, dynamic>> registrarConsumoInterno({
    required String insumoId,
    required String sedeId,
    required double cantidad,
    required String tipo, // 'CONSUMO_DUENO' o 'CONSUMO_TRABAJADOR'
    required String beneficiario,
    String? motivo,
  }) async {
    final payload = {
      'p_insumo_id': insumoId,
      'p_sede_id': sedeId,
      'p_cantidad': cantidad,
      'p_tipo': tipo,
      'p_beneficiario': beneficiario.trim(),
      'p_motivo': motivo,
    };

    final result = await _client.rpc(
      'registrar_consumo_interno',
      params: payload,
    );
    return Map<String, dynamic>.from(result as Map);
  }

  /// Registra un movimiento específico de bolsas de hielo mediante RPC atómica
  Future<Map<String, dynamic>> registrarMovimientoHielo({
    required String sedeId,
    required String tipoMovimiento, // 'COMPRA', 'MERMA', 'TRASLADO'
    required double cantidad,
    required String motivo,
    String? sedeDestinoId,
  }) async {
    final payload = {
      'p_sede_id': sedeId,
      'p_tipo_movimiento': tipoMovimiento,
      'p_cantidad': cantidad,
      'p_motivo': motivo.trim(),
      'p_sede_destino_id': sedeDestinoId,
    };

    final result = await _client.rpc(
      'registrar_movimiento_hielo',
      params: payload,
    );
    return Map<String, dynamic>.from(result as Map);
  }

  /// Obtiene los movimientos recientes del Kardex
  Future<List<KardexMovimiento>> getMovimientosKardex({
    String? sedeId,
    String? tipoMovimiento,
    int limit = 50,
  }) async {
    var query = _client.from('kardex_movimientos').select('''
      id,
      fecha,
      insumo_id,
      sede_origen_id,
      sede_destino_id,
      tipo_movimiento,
      cantidad,
      beneficiario_o_motivo,
      referencia_id,
      insumos_inventario (
        nombre,
        costo_unitario
      )
    ''');

    if (sedeId != null) {
      query = query.eq('sede_origen_id', sedeId);
    }
    if (tipoMovimiento != null) {
      query = query.eq('tipo_movimiento', tipoMovimiento);
    }

    final response = await query.order('fecha', ascending: false).limit(limit);

    return (response as List<dynamic>)
        .map((k) => KardexMovimiento.fromJson(k as Map<String, dynamic>))
        .toList();
  }
}

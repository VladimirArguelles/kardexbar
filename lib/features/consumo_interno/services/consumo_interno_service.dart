import '../../../core/config/supabase_config.dart';
import '../models/consumo_interno_model.dart';

class ConsumoInternoService {
  static const _kpiPageSize = 1000;

  final _client = SupabaseConfig.client;

  Future<List<ProductoConsumoInterno>> getProductosCatalogo() async {
    final response = await _client
        .from('productos')
        .select(
          'id, nombre, categoria, precio, activo, insumo_id, factor_unidades',
        )
        .eq('activo', true)
        .order('categoria', ascending: true)
        .order('nombre', ascending: true);

    final productosRows = (response as List<dynamic>)
        .map((row) => Map<String, dynamic>.from(row as Map))
        .toList();
    if (productosRows.isEmpty) return const [];

    final productoIds = productosRows
        .map((producto) => producto['id'] as String)
        .toList();
    final recetaRows = await _client
        .from('recetas')
        .select('producto_id')
        .inFilter('producto_id', productoIds);
    final productosConReceta = (recetaRows as List<dynamic>)
        .map((row) => (row as Map)['producto_id'] as String)
        .toSet();

    return productosRows
        .map((producto) {
          final factorRaw = producto['factor_unidades'];
          final factor = factorRaw == null
              ? 1.0
              : factorRaw is num
              ? factorRaw.toDouble()
              : double.tryParse(factorRaw.toString());
          final tieneReceta = productosConReceta.contains(producto['id']);
          final tieneFactorDirecto =
              producto['insumo_id'] != null &&
              factor != null &&
              factor.isFinite &&
              factor > 0;
          final tieneRutaInventario = tieneReceta || tieneFactorDirecto;
          producto['tiene_ruta_inventario'] = tieneRutaInventario;
          return ProductoConsumoInterno.fromJson(producto);
        })
        .where((producto) => producto.tieneRutaInventario)
        .toList();
  }

  Future<List<PersonalInterno>> getPersonalInterno() async {
    final response = await _client
        .from('personal_interno')
        .select('id, nombre, rol, detalle')
        .eq('activo', true)
        .order('nombre', ascending: true);

    return (response as List<dynamic>)
        .map(
          (row) =>
              PersonalInterno.fromJson(Map<String, dynamic>.from(row as Map)),
        )
        .toList();
  }

  Future<ResumenConsumoInterno> getResumen() async {
    final canalRows = await _client
        .from('canales_origen')
        .select('id, codigo')
        .inFilter('codigo', ['T_PELUCHE', 'T_TRABAJADORES']);
    final canales = (canalRows as List<dynamic>)
        .map(
          (row) => CanalOrigenConsumoInterno.fromJson(
            Map<String, dynamic>.from(row as Map),
          ),
        )
        .toList();

    if (canales.isEmpty) return ResumenConsumoInterno.vacio;

    final canalesPorId = {for (final canal in canales) canal.id: canal};
    final canalIds = canalesPorId.keys.toList();
    var totalDueno = 0.0;
    var totalTrabajadores = 0.0;
    final acumuladorPorPersona = ConsumoInternoAcumuladorPorPersona();
    var offset = 0;
    while (true) {
      final totalesRows = await _client
          .from('comandas')
          .select('id, canal_id, total, cliente')
          .inFilter('canal_id', canalIds)
          .order('id', ascending: true)
          .range(offset, offset + _kpiPageSize - 1);
      final rows = totalesRows as List<dynamic>;
      for (final row in rows) {
        final comanda = Map<String, dynamic>.from(row as Map);
        final canal = canalesPorId[comanda['canal_id'] as String?];
        final total = comanda['total'];
        final monto = total is num
            ? total.toDouble()
            : double.tryParse(total?.toString() ?? '');
        if (monto == null || !monto.isFinite) {
          throw FormatException('Total de comanda no válido: $total');
        }
        if (canal?.codigo == 'T_PELUCHE') {
          totalDueno += monto;
          acumuladorPorPersona.agregar(
            tipo: 'DUENO',
            responsable: comanda['cliente'] as String?,
            monto: monto,
          );
        } else if (canal?.codigo == 'T_TRABAJADORES') {
          totalTrabajadores += monto;
          acumuladorPorPersona.agregar(
            tipo: 'TRABAJADORES',
            responsable: comanda['cliente'] as String?,
            monto: monto,
          );
        }
      }
      if (rows.length < _kpiPageSize) break;
      offset += _kpiPageSize;
    }
    final acumuladosPorPersona = acumuladorPorPersona.construir();

    final comandaRows = await _client
        .from('comandas')
        .select('id, fecha, created_at, cliente, total, canal_id')
        .inFilter('canal_id', canalIds)
        .order('fecha', ascending: false)
        .order('created_at', ascending: false)
        .limit(30);
    final comandas = (comandaRows as List<dynamic>)
        .map(
          (row) => ComandaConsumoInterno.fromJson(
            Map<String, dynamic>.from(row as Map),
          ),
        )
        .toList();

    if (comandas.isEmpty) {
      return ResumenConsumoInterno(
        totalDueno: totalDueno,
        totalTrabajadores: totalTrabajadores,
        historial: const [],
        acumuladosPorPersona: acumuladosPorPersona,
      );
    }

    final comandasPorId = {for (final comanda in comandas) comanda.id: comanda};
    final detalleRows = await _client
        .from('detalle_comandas')
        .select(
          'comanda_id, producto_id, cantidad, precio_unitario, total_linea',
        )
        .inFilter('comanda_id', comandasPorId.keys.toList());
    final detalles = (detalleRows as List<dynamic>)
        .map(
          (row) => DetalleComandaConsumoInterno.fromJson(
            Map<String, dynamic>.from(row as Map),
          ),
        )
        .toList();
    detalles.sort((a, b) {
      final comandaA = comandasPorId[a.comandaId]!;
      final comandaB = comandasPorId[b.comandaId]!;
      final fechaCompare = comandaB.fecha.compareTo(comandaA.fecha);
      if (fechaCompare != 0) return fechaCompare;

      final fechaRegistroA = comandaA.createdAt ?? comandaA.fecha;
      final fechaRegistroB = comandaB.createdAt ?? comandaB.fecha;
      final createdAtCompare = fechaRegistroB.compareTo(fechaRegistroA);
      if (createdAtCompare != 0) return createdAtCompare;

      final comandaCompare = a.comandaId.compareTo(b.comandaId);
      return comandaCompare != 0
          ? comandaCompare
          : a.productoId.compareTo(b.productoId);
    });

    final productoIds = detalles.map((detalle) => detalle.productoId).toSet();
    final productos = <String, ProductoHistorialConsumoInterno>{};
    if (productoIds.isNotEmpty) {
      final productoRows = await _client
          .from('productos')
          .select('id, nombre')
          .inFilter('id', productoIds.toList());
      for (final row in productoRows as List<dynamic>) {
        final producto = ProductoHistorialConsumoInterno.fromJson(
          Map<String, dynamic>.from(row as Map),
        );
        productos[producto.id] = producto;
      }
    }

    final historial = detalles.map((detalle) {
      final comanda = comandasPorId[detalle.comandaId]!;
      final canal = canalesPorId[comanda.canalId]!;
      return ConsumoInternoHistorialItem.combine(
        comanda: comanda,
        detalle: detalle,
        producto: productos[detalle.productoId],
        canalCodigo: canal.codigo,
      );
    }).toList();

    return ResumenConsumoInterno(
      totalDueno: totalDueno,
      totalTrabajadores: totalTrabajadores,
      historial: historial,
      acumuladosPorPersona: acumuladosPorPersona,
    );
  }

  Future<void> registrarConsumo({
    required String tipoConsumo,
    required String responsable,
    required String productoId,
    required double cantidad,
    required String fecha,
    String? observaciones,
  }) async {
    await _client.rpc(
      'registrar_consumo_interno',
      params: {
        'p_tipo_consumo': tipoConsumo,
        'p_responsable': responsable.trim(),
        'p_producto_id': productoId,
        'p_cantidad': cantidad,
        'p_fecha': fecha,
        'p_observaciones': observaciones?.trim(),
      },
    );
  }
}

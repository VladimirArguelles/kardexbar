import 'package:intl/intl.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/config/supabase_config.dart';
import '../models/dashboard_analytics_model.dart';

/// Servicio de acceso a datos analíticos del Dashboard en Supabase.
class DashboardService {
  final SupabaseClient? _clientOverride;

  DashboardService({SupabaseClient? client}) : _clientOverride = client;

  SupabaseClient get _client => _clientOverride ?? SupabaseConfig.client;

  static final DateFormat _isoDateFormat = DateFormat('yyyy-MM-dd');

  /// Invoca la función RPC `get_dashboard_analytics` en PostgreSQL.
  Future<DashboardAnalyticsData> getDashboardAnalytics({
    required DateTime fechaInicio,
    required DateTime fechaFin,
    required String categoriaFiltro,
    String meseroFiltro = 'TODOS',
  }) async {
    final params = <String, dynamic>{
      'p_fecha_inicio': _isoDateFormat.format(fechaInicio),
      'p_fecha_fin': _isoDateFormat.format(fechaFin),
      'p_categoria_filtro': categoriaFiltro,
      'p_mesero_filtro': meseroFiltro,
    };

    final result = await _client.rpc('get_dashboard_analytics', params: params);
    return DashboardAnalyticsData.fromJson(
      _parseRpcMap(result, 'get_dashboard_analytics'),
    );
  }

  /// Obtiene el catálogo activo de `public.productos` para auditoría y ventas no facturadas.
  Future<List<ProductoCatalogoItem>> getProductosCatalogo() async {
    final response = await _client
        .from('productos')
        .select('id, nombre, categoria, precio, factor_unidades, activo')
        .eq('activo', true)
        .order('categoria', ascending: true)
        .order('nombre', ascending: true);

    return (response as List<dynamic>)
        .map(
          (row) => ProductoCatalogoItem.fromJson(
            Map<String, dynamic>.from(row as Map),
          ),
        )
        .toList();
  }

  /// Registra una venta no emitida en caja (o diferencia barra vs caja) vía `registrar_diferencia_caja`.
  Future<RegistroDiferenciaResult> registrarDiferenciaVenta({
    required DateTime fecha,
    required String productoId,
    required double cantBarra,
    double cantCaja = 0,
    double? precioUnitario,
    String? mesero,
    String? cliente,
    String? observacion,
  }) async {
    final prodIdLimpio = productoId.trim();
    if (prodIdLimpio.isEmpty) {
      throw ArgumentError.value(
        productoId,
        'productoId',
        'Debe seleccionar un producto válido',
      );
    }
    if (!cantBarra.isFinite || cantBarra < 0) {
      throw ArgumentError.value(
        cantBarra,
        'cantBarra',
        'La cantidad despachada en barra no puede ser negativa',
      );
    }
    if (!cantCaja.isFinite || cantCaja < 0) {
      throw ArgumentError.value(
        cantCaja,
        'cantCaja',
        'La cantidad facturada en caja no puede ser negativa',
      );
    }

    final cantBarraRedondeada = _redondear2(cantBarra);
    final cantCajaRedondeada = _redondear2(cantCaja);

    if (cantCajaRedondeada == 0 && cantBarraRedondeada <= 0) {
      throw ArgumentError(
        'Cuando la cantidad en caja es 0, la cantidad en barra debe ser mayor a 0',
      );
    }
    if (cantBarraRedondeada == cantCajaRedondeada) {
      throw ArgumentError(
        'La cantidad en barra y la cantidad en caja deben ser diferentes',
      );
    }

    double? precioRedondeado;
    if (precioUnitario != null) {
      if (!precioUnitario.isFinite || precioUnitario < 0) {
        throw ArgumentError.value(
          precioUnitario,
          'precioUnitario',
          'El precio unitario no puede ser negativo',
        );
      }
      precioRedondeado = _redondear2(precioUnitario);
    }

    final meseroLimpio = mesero?.trim();
    final clienteLimpio = cliente?.trim();
    final obsLimpia = observacion?.trim();

    final params = <String, Object?>{
      'p_fecha': _isoDateFormat.format(fecha),
      'p_producto_id': prodIdLimpio,
      'p_cant_barra': cantBarraRedondeada,
      'p_cant_caja': cantCajaRedondeada,
      'p_precio_unitario': precioRedondeado,
      'p_mesero': (meseroLimpio == null || meseroLimpio.isEmpty)
          ? null
          : meseroLimpio,
      'p_cliente': (clienteLimpio == null || clienteLimpio.isEmpty)
          ? null
          : clienteLimpio,
      'p_observacion': (obsLimpia == null || obsLimpia.isEmpty)
          ? null
          : obsLimpia,
    };

    final result = await _client.rpc(
      'registrar_diferencia_caja',
      params: params,
    );
    final mapResult = _parseRpcMap(result, 'registrar_diferencia_caja');

    final parsed = RegistroDiferenciaResult.fromJson(mapResult);
    if (!parsed.success) {
      throw StateError(
        parsed.mensaje.isNotEmpty
            ? parsed.mensaje
            : 'No se pudo registrar la diferencia de caja',
      );
    }
    return parsed;
  }

  Map<String, dynamic> _parseRpcMap(Object? result, String rpcName) {
    if (result is Map<String, dynamic>) {
      return result;
    }
    if (result is Map) {
      return Map<String, dynamic>.from(result);
    }
    throw StateError('Respuesta inesperada de $rpcName: ${result.runtimeType}');
  }

  double _redondear2(double valor) {
    return double.parse(valor.toStringAsFixed(2));
  }
}

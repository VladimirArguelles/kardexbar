import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/config/supabase_config.dart';
import '../models/comanda_model.dart';

/// Servicio para la gestión de productos, registro de comandas atómicas e historial
class ComandasService {
  final SupabaseClient? _clientOverride;

  ComandasService({SupabaseClient? client}) : _clientOverride = client;

  SupabaseClient get _client => _clientOverride ?? SupabaseConfig.client;

  static String _formatIsoDate(DateTime date) {
    final year = date.year.toString().padLeft(4, '0');
    final month = date.month.toString().padLeft(2, '0');
    final day = date.day.toString().padLeft(2, '0');
    return '$year-$month-$day';
  }

  /// Obtiene los productos activos del catálogo de barra
  Future<List<ProductoBarra>> getProductosBarra() async {
    final response = await _client
        .from('productos_barra')
        .select()
        .eq('activo', true)
        .order('categoria', ascending: true)
        .order('nombre', ascending: true);

    return (response as List<dynamic>)
        .map((p) => ProductoBarra.fromJson(p as Map<String, dynamic>))
        .toList();
  }

  /// Registra una comanda completa ejecutando la RPC atómica en PostgreSQL
  /// Cumple la regla estricta de integridad transaccional (ACID).
  Future<Map<String, dynamic>> registrarComandaCompleta({
    required DateTime fecha,
    required String nombreCliente,
    required String sedeId,
    required List<Map<String, dynamic>> items,
    String? notas,
  }) async {
    final payload = {
      'p_fecha': fecha.toIso8601String(),
      'p_nombre_cliente': nombreCliente.trim(),
      'p_sede_id': sedeId,
      'p_items_json': items,
      'p_notas': notas,
    };

    final result = await _client.rpc(
      'registrar_comanda_completa',
      params: payload,
    );
    return Map<String, dynamic>.from(result as Map);
  }

  /// Despacha una ronda (para cuenta nueva o existente) mediante RPC atómica.
  /// Descuenta de inmediato los productos del inventario y registra kardex.
  Future<Map<String, dynamic>> despacharRonda({
    String? comandaId,
    required String nombreCliente,
    String mesa = 'BARRA',
    String mesero = 'ILARIO MEDINA',
    required String sedeId,
    required List<Map<String, dynamic>> items,
    String? notas,
    DateTime? fecha,
  }) async {
    final payload = <String, dynamic>{
      'p_comanda_id': comandaId,
      'p_nombre_cliente': nombreCliente.trim(),
      'p_mesa': mesa.trim(),
      'p_mesero': mesero.trim(),
      'p_sede_id': sedeId,
      'p_items_json': items,
      'p_notas': notas?.trim(),
      if (fecha != null) 'p_fecha': _formatIsoDate(fecha),
    };

    final result = await _client.rpc(
      'despachar_comanda_ronda',
      params: payload,
    );
    return Map<String, dynamic>.from(result as Map);
  }

  /// Cierra y registra definitivamente la comanda abierta cuando el cliente paga la cuenta.
  Future<Map<String, dynamic>> cerrarComandaAbierta({
    required String comandaId,
    String metodoPago = 'EFECTIVO_USD',
    String? notas,
  }) async {
    final payload = {
      'p_comanda_id': comandaId,
      'p_metodo_pago': metodoPago,
      'p_notas': notas?.trim(),
    };

    final result = await _client.rpc('cerrar_comanda_abierta', params: payload);
    return Map<String, dynamic>.from(result as Map);
  }

  /// Elimina una comanda abierta y revierte el stock descontado de inventario
  Future<Map<String, dynamic>> eliminarComandaAbierta(String comandaId) async {
    final result = await _client.rpc(
      'eliminar_comanda_abierta',
      params: {'p_comanda_id': comandaId},
    );
    return Map<String, dynamic>.from(result as Map);
  }

  /// Corrige la cantidad de un producto o lo cancela de una comanda abierta
  /// Si [nuevaCantidad] == 0, el ítem se cancela y se elimina del desglose.
  /// En ambos casos se repone el stock correspondiente en inventario.
  Future<Map<String, dynamic>> corregirItemComandaAbierta({
    required String detalleId,
    required double nuevaCantidad,
    String? motivo,
  }) async {
    final result = await _client.rpc(
      'corregir_item_comanda_abierta',
      params: {
        'p_detalle_id': detalleId,
        'p_nueva_cantidad': nuevaCantidad,
        'p_motivo': motivo?.trim(),
      },
    );
    return Map<String, dynamic>.from(result as Map);
  }

  /// Obtiene todas las comandas en estado ABIERTA para el widget de Mesas Abiertas
  Future<List<Comanda>> getComandasAbiertas({String? sedeId}) async {
    var query = _client
        .from('comandas')
        .select('''
      id,
      numero_ticket,
      fecha,
      created_at,
      nombre_cliente,
      cliente,
      sede_id,
      precio_total,
      total,
      notas,
      estado,
      mesa,
      mesero,
      ronda,
      updated_at,
      comanda_detalles (
        id,
        comanda_id,
        producto_barra_id,
        nombre_producto,
        categoria,
        cantidad,
        precio_unitario,
        ronda,
        productos_barra (
          nombre,
          categoria
        )
      )
    ''')
        .eq('estado', 'ABIERTA');

    if (sedeId != null && sedeId.isNotEmpty) {
      query = query.eq('sede_id', sedeId);
    }

    final response = await query.order('updated_at', ascending: false);

    return (response as List<dynamic>)
        .map((c) => Comanda.fromJson(c as Map<String, dynamic>))
        .toList();
  }

  /// Obtiene el historial de comandas con soporte para buscadores de Cliente, Producto y Mesero
  Future<List<Comanda>> getHistorialComandas({
    DateTime? fecha,
    String? filtroCliente,
    String? filtroProducto,
    String? filtroMesero,
  }) async {
    var query = _client.from('comandas').select('''
      id,
      numero_ticket,
      fecha,
      created_at,
      nombre_cliente,
      cliente,
      sede_id,
      precio_total,
      total,
      notas,
      estado,
      mesa,
      mesero,
      ronda,
      comanda_detalles (
        id,
        comanda_id,
        producto_barra_id,
        nombre_producto,
        categoria,
        cantidad,
        precio_unitario,
        ronda,
        productos_barra (
          nombre,
          categoria
        )
      ),
      detalle_comandas (
        id,
        comanda_id,
        producto_id,
        categoria_clasificada,
        cantidad,
        precio_unitario,
        productos (
          nombre,
          categoria
        )
      )
    ''');

    // Filtro por fecha si se especifica (usando formato YYYY-MM-DD para columna fecha de PostgreSQL)
    if (fecha != null) {
      query = query.eq('fecha', _formatIsoDate(fecha));
    }

    // Filtro 1: Buscador por Nombre de Cliente (soporta esquema actual y registros históricos)
    if (filtroCliente != null && filtroCliente.trim().isNotEmpty) {
      final term = filtroCliente.trim().replaceAll(',', ' ');
      query = query.or('nombre_cliente.ilike.%$term%,cliente.ilike.%$term%');
    }

    // Filtro 2: Buscador por Mesero (case-insensitive)
    if (filtroMesero != null && filtroMesero.trim().isNotEmpty) {
      final meseroTerm = filtroMesero.trim().replaceAll(',', ' ');
      query = query.ilike('mesero', '%$meseroTerm%');
    }

    final response = await query
        .order('created_at', ascending: false)
        .limit(100);

    List<Comanda> list = (response as List<dynamic>)
        .map((c) => Comanda.fromJson(c as Map<String, dynamic>))
        .toList();

    // Filtro 3: Buscador por Producto (coincidencia de todas las palabras clave para mayor flexibilidad)
    if (filtroProducto != null && filtroProducto.trim().isNotEmpty) {
      final palabras = filtroProducto
          .trim()
          .toLowerCase()
          .split(RegExp(r'\s+'))
          .where((w) => w.isNotEmpty)
          .toList();
      list = list.where((cmd) {
        return cmd.detalles.any((d) {
          final prodName = d.nombreProducto.toLowerCase();
          return palabras.every((p) => prodName.contains(p));
        });
      }).toList();
    }

    return list;
  }

  /// Obtiene opciones deduplicadas de clientes y meseros vía RPC `get_comanda_selector_options`.
  Future<ComandaSelectorOptions> getSelectorOptions() async {
    final result = await _client.rpc('get_comanda_selector_options');
    if (result is Map<String, dynamic>) {
      return ComandaSelectorOptions.fromJson(result);
    }
    if (result is Map) {
      return ComandaSelectorOptions.fromJson(Map<String, dynamic>.from(result));
    }
    throw StateError(
      'Respuesta inesperada de get_comanda_selector_options: ${result.runtimeType}',
    );
  }

  /// Consulta `public.perfiles` para el usuario autenticado actual y retorna 'Nombre Apellido' o null.
  Future<String?> getMeseroUsuarioActual() async {
    final userId = _client.auth.currentUser?.id;
    if (userId == null || userId.trim().isEmpty) {
      return null;
    }

    final row = await _client
        .from('perfiles')
        .select('nombre, apellido, activo')
        .eq('id', userId)
        .eq('activo', true)
        .maybeSingle();

    if (row == null) return null;

    final nombre = (row['nombre']?.toString() ?? '').trim();
    final apellido = (row['apellido']?.toString() ?? '').trim();
    final nombreCompleto = [nombre, apellido]
        .where((part) => part.isNotEmpty)
        .join(' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();

    return nombreCompleto.isEmpty ? null : nombreCompleto;
  }
}

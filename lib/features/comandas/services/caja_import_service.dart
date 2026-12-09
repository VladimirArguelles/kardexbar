import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/config/supabase_config.dart';
import '../models/caja_import_model.dart';
import 'caja_import_parser.dart';

/// Servicio de acceso a Supabase para previsualizar e importar ventas emitidas por caja.
class CajaImportService {
  final SupabaseClient? _clientOverride;

  CajaImportService({SupabaseClient? client}) : _clientOverride = client;

  SupabaseClient get _client => _clientOverride ?? SupabaseConfig.client;

  /// Consulta `public.productos` y `public.productos_barra` para construir el catálogo de mapeo y precios.
  Future<List<CatalogoProductoImport>> getCatalogoImportacion() async {
    final results = await Future.wait<dynamic>([
      _client
          .from('productos')
          .select('id, nombre, categoria, precio, factor_unidades, activo')
          .order('nombre', ascending: true),
      _client
          .from('productos_barra')
          .select('nombre, precio_venta, activo')
          .eq('activo', true),
    ]);

    final productosRows = results[0] as List<dynamic>;
    final barraRows = results[1] as List<dynamic>;

    final preciosBarra = <String, double>{};
    for (final raw in barraRows) {
      final row = Map<String, dynamic>.from(raw as Map);
      final nombre = CajaImportParser.normalizarNombre(
        (row['nombre'] ?? '').toString(),
      );
      final precioVenta =
          double.tryParse(row['precio_venta']?.toString() ?? '0') ?? 0.0;
      if (nombre.isNotEmpty && precioVenta > 0) {
        final previo = preciosBarra[nombre];
        if (previo == null || precioVenta > previo) {
          preciosBarra[nombre] = precioVenta;
        }
      }
    }

    return productosRows.map((raw) {
      final row = Map<String, dynamic>.from(raw as Map);
      final nombreNorm = CajaImportParser.normalizarNombre(
        (row['nombre'] ?? '').toString(),
      );
      return CatalogoProductoImport.fromJson(
        row,
        precioReferenciaBarra: preciosBarra[nombreNorm],
      );
    }).toList();
  }

  /// Obtiene todos los `numero_ticket` con prefijo `POS-` existentes en `public.comandas`.
  Future<Set<String>> getTicketsPosExistentes() async {
    final tickets = <String>{};
    const pageSize = 1000;
    var offset = 0;

    while (true) {
      final response = await _client
          .from('comandas')
          .select('numero_ticket')
          .like('numero_ticket', 'POS-%')
          .order('created_at', ascending: true)
          .range(offset, offset + pageSize - 1);

      final rows = response as List<dynamic>;
      for (final raw in rows) {
        final ticket = (raw as Map)['numero_ticket']?.toString().trim() ?? '';
        if (ticket.isNotEmpty) {
          tickets.add(ticket.toUpperCase());
        }
      }
      if (rows.length < pageSize) break;
      offset += pageSize;
    }

    return tickets;
  }

  /// Importa de forma atómica las ventas válidas de caja mediante `importar_ventas_caja`.
  Future<CajaImportResult> importarVentasCaja({
    required String nombreArchivo,
    required List<CajaVentaParseada> ventas,
  }) async {
    final invalidas = ventas
        .where(
          (v) =>
              !v.esAnulada &&
              !v.yaImportada &&
              (v.errorFila != null || v.tieneItemsSinMapear),
        )
        .toList();
    if (invalidas.isNotEmpty) {
      throw ArgumentError(
        'Existen ${invalidas.length} venta(s) con errores de fila o productos sin mapear.',
      );
    }

    final importables = ventas.where((v) => v.esImportable).toList();
    if (importables.isEmpty) {
      throw ArgumentError('No hay ventas válidas pendientes por importar.');
    }

    final archivoLimpio = nombreArchivo.trim();
    final params = <String, Object?>{
      'p_nombre_archivo': archivoLimpio.isEmpty ? null : archivoLimpio,
      'p_ventas_json': importables.map((v) => v.toRpcJson()).toList(),
    };

    final result = await _client.rpc('importar_ventas_caja', params: params);
    final mapResult = _parseRpcMap(result, 'importar_ventas_caja');
    final parsed = CajaImportResult.fromJson(mapResult);

    if (!parsed.success) {
      throw StateError(
        parsed.mensaje.isNotEmpty
            ? parsed.mensaje
            : 'No se pudo completar la importación de ventas de caja',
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
}

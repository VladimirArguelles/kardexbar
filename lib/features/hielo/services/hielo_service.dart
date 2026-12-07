import 'package:intl/intl.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/config/supabase_config.dart';
import '../models/registro_hielo_model.dart';

/// Servicio de acceso a datos de `public.registro_hielo` y sus RPCs en Supabase.
class HieloService {
  final SupabaseClient? _clientOverride;

  HieloService({SupabaseClient? client}) : _clientOverride = client;

  SupabaseClient get _client => _clientOverride ?? SupabaseConfig.client;

  static final DateFormat _isoDateFormat = DateFormat('yyyy-MM-dd');

  /// Obtiene el resumen acumulado de consumo y cortes en el rango indicado.
  Future<ResumenRegistroHielo> getResumenRegistroHielo({
    DateTime? fechaInicio,
    DateTime? fechaFin,
  }) async {
    final params = <String, Object?>{
      'p_fecha_inicio': fechaInicio != null
          ? _isoDateFormat.format(fechaInicio)
          : null,
      'p_fecha_fin': fechaFin != null ? _isoDateFormat.format(fechaFin) : null,
    };

    final result = await _client.rpc(
      'get_resumen_registro_hielo',
      params: params,
    );

    return ResumenRegistroHielo.fromJson(
      _parseRpcMap(result, 'get_resumen_registro_hielo'),
    );
  }

  /// Obtiene los registros de `registro_hielo` ordenados del más reciente al más antiguo.
  Future<List<RegistroHielo>> getRegistrosHielo({
    DateTime? fechaInicio,
    DateTime? fechaFin,
    bool soloCancelados = false,
    int limit = 1000,
  }) async {
    var query = _client.from('registro_hielo').select('''
      id,
      fecha,
      orden_registro,
      hielo_sede_1,
      hielo_sede_2,
      agua_sede_2,
      bolsas_canceladas,
      observaciones,
      total_dia,
      created_at,
      updated_at
    ''');

    if (fechaInicio != null) {
      query = query.gte('fecha', _isoDateFormat.format(fechaInicio));
    }
    if (fechaFin != null) {
      query = query.lte('fecha', _isoDateFormat.format(fechaFin));
    }
    if (soloCancelados) {
      query = query.not('bolsas_canceladas', 'is', null);
    }

    final response = await query
        .order('fecha', ascending: false)
        .order('orden_registro', ascending: false)
        .limit(limit);

    return response
        .map((row) => RegistroHielo.fromJson(Map<String, dynamic>.from(row)))
        .toList();
  }

  /// Registra una compra de bolsas de hielo de forma atómica mediante `registrar_compra_hielo`.
  Future<CompraHieloResult> registrarCompraHielo({
    DateTime? fecha,
    required String sedeCodigo,
    required double cantidad,
    double? bolsasCanceladas,
    String? observaciones,
  }) async {
    final sedeNormalizada = sedeCodigo.trim().toUpperCase();
    if (sedeNormalizada != 'SEDE_1' && sedeNormalizada != 'SEDE_2') {
      throw ArgumentError.value(
        sedeCodigo,
        'sedeCodigo',
        'El código de sede debe ser SEDE_1 o SEDE_2',
      );
    }
    if (cantidad <= 0) {
      throw ArgumentError.value(
        cantidad,
        'cantidad',
        'La cantidad de bolsas debe ser mayor a 0',
      );
    }
    if (bolsasCanceladas != null && bolsasCanceladas < 0) {
      throw ArgumentError.value(
        bolsasCanceladas,
        'bolsasCanceladas',
        'Las bolsas canceladas no pueden ser negativas',
      );
    }

    final obsLimpia = observaciones?.trim();
    final params = <String, Object?>{
      'p_fecha': fecha != null ? _isoDateFormat.format(fecha) : null,
      'p_sede_codigo': sedeNormalizada,
      'p_cantidad': cantidad,
      'p_bolsas_canceladas': bolsasCanceladas,
      'p_observaciones': (obsLimpia == null || obsLimpia.isEmpty)
          ? null
          : obsLimpia,
    };

    final result = await _client.rpc('registrar_compra_hielo', params: params);
    final mapResult = _parseRpcMap(result, 'registrar_compra_hielo');

    final parsed = CompraHieloResult.fromJson(mapResult);
    if (!parsed.success) {
      throw StateError(
        parsed.mensaje.isNotEmpty
            ? parsed.mensaje
            : 'No se pudo registrar la compra de hielo',
      );
    }
    return parsed;
  }

  /// Edita un registro diario de hielo de forma atómica mediante `editar_registro_hielo`.
  Future<EdicionRegistroHieloResult> editarRegistroHielo({
    required String registroId,
    required double hieloSede1,
    required double hieloSede2,
    double? bolsasCanceladas,
    String? observaciones,
  }) async {
    final idLimpio = registroId.trim();
    if (idLimpio.isEmpty) {
      throw ArgumentError.value(
        registroId,
        'registroId',
        'El identificador del registro es obligatorio',
      );
    }
    if (!hieloSede1.isFinite || hieloSede1 < 0) {
      throw ArgumentError.value(
        hieloSede1,
        'hieloSede1',
        'La cantidad de hielo en Sede Principal no puede ser negativa',
      );
    }
    if (!hieloSede2.isFinite || hieloSede2 < 0) {
      throw ArgumentError.value(
        hieloSede2,
        'hieloSede2',
        'La cantidad de hielo en Sede Secundaria no puede ser negativa',
      );
    }

    final sede1Redondeada = _redondear2Decimales(hieloSede1);
    final sede2Redondeada = _redondear2Decimales(hieloSede2);
    if (sede1Redondeada + sede2Redondeada <= 0) {
      throw ArgumentError(
        'El total de bolsas de hielo del registro debe ser mayor a 0',
      );
    }

    double? canceladasRedondeadas;
    if (bolsasCanceladas != null) {
      if (!bolsasCanceladas.isFinite || bolsasCanceladas < 0) {
        throw ArgumentError.value(
          bolsasCanceladas,
          'bolsasCanceladas',
          'Las bolsas canceladas no pueden ser negativas',
        );
      }
      canceladasRedondeadas = _redondear2Decimales(bolsasCanceladas);
    }

    final obsLimpia = observaciones?.trim();
    final params = <String, Object?>{
      'p_registro_id': idLimpio,
      'p_hielo_sede_1': sede1Redondeada,
      'p_hielo_sede_2': sede2Redondeada,
      'p_bolsas_canceladas': canceladasRedondeadas,
      'p_observaciones': (obsLimpia == null || obsLimpia.isEmpty)
          ? null
          : obsLimpia,
    };

    final result = await _client.rpc('editar_registro_hielo', params: params);
    final mapResult = _parseRpcMap(result, 'editar_registro_hielo');

    final parsed = EdicionRegistroHieloResult.fromJson(mapResult);
    if (!parsed.success) {
      throw StateError(
        parsed.mensaje.isNotEmpty
            ? parsed.mensaje
            : 'No se pudo actualizar el registro de hielo',
      );
    }
    return parsed;
  }

  /// Elimina un registro diario de hielo de forma atómica mediante `eliminar_registro_hielo`.
  Future<EliminacionRegistroHieloResult> eliminarRegistroHielo({
    required String registroId,
  }) async {
    final idLimpio = registroId.trim();
    if (idLimpio.isEmpty) {
      throw ArgumentError.value(
        registroId,
        'registroId',
        'El identificador del registro es obligatorio',
      );
    }

    final result = await _client.rpc(
      'eliminar_registro_hielo',
      params: <String, Object?>{'p_registro_id': idLimpio},
    );
    final mapResult = _parseRpcMap(result, 'eliminar_registro_hielo');

    final parsed = EliminacionRegistroHieloResult.fromJson(mapResult);
    if (!parsed.success) {
      throw StateError(
        parsed.mensaje.isNotEmpty
            ? parsed.mensaje
            : 'No se pudo eliminar el registro de hielo',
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

  double _redondear2Decimales(double valor) {
    return double.parse(valor.toStringAsFixed(2));
  }
}

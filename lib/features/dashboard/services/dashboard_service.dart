import 'package:intl/intl.dart';

import '../../../core/config/supabase_config.dart';
import '../models/dashboard_analytics_model.dart';

/// Servicio de acceso a datos analíticos del Dashboard en Supabase.
class DashboardService {
  final _client = SupabaseConfig.client;

  /// Invoca la función RPC `get_dashboard_analytics` en PostgreSQL.
  Future<DashboardAnalyticsData> getDashboardAnalytics({
    required DateTime fechaInicio,
    required DateTime fechaFin,
    required String categoriaFiltro,
    String meseroFiltro = 'TODOS',
  }) async {
    final formatter = DateFormat('yyyy-MM-dd');
    final params = <String, dynamic>{
      'p_fecha_inicio': formatter.format(fechaInicio),
      'p_fecha_fin': formatter.format(fechaFin),
      'p_categoria_filtro': categoriaFiltro,
      'p_mesero_filtro': meseroFiltro,
    };

    final result = await _client.rpc('get_dashboard_analytics', params: params);

    if (result is Map<String, dynamic>) {
      return DashboardAnalyticsData.fromJson(result);
    }
    if (result is Map) {
      return DashboardAnalyticsData.fromJson(Map<String, dynamic>.from(result));
    }

    throw StateError(
      'Respuesta inesperada de get_dashboard_analytics: ${result.runtimeType}',
    );
  }
}

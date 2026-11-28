import 'package:flutter_test/flutter_test.dart';
import 'package:kardexbar/features/dashboard/models/dashboard_analytics_model.dart';

void main() {
  group('DashboardAnalyticsData.fromJson', () {
    test(
      'parsea correctamente la respuesta completa de get_dashboard_analytics',
      () {
        final json = <String, dynamic>{
          'total_ingresos': 1845.5,
          'top_3_dias': [
            {'fecha': '2026-11-21', 'dia_semana': 'Sábado', 'total': 820.0},
            {'fecha': '2026-11-20', 'dia_semana': 'Viernes', 'total': 615.5},
          ],
          'top_5_productos': [
            {
              'nombre': 'Cerveza Polar',
              'cantidad_total': 120,
              'total_dinero': 360.0,
            },
          ],
          'top_5_clientes': [
            {
              'cliente': 'MESA VIP 1',
              'total_dinero': 450.0,
              'comandas_count': 4,
            },
          ],
          'diferencias': {
            'total_diferencias': -18.5,
            'meseros_disponibles': ['ILARIO MEDINA', 'CAJA PRINCIPAL'],
            'detalle': [
              {
                'fecha': '2026-11-21',
                'mesero': 'ILARIO MEDINA',
                'cliente': 'MESA 3',
                'producto': 'Whisky 12A',
                'cant_caja': 2,
                'cant_barra': 3,
                'diferencia_unidades': 1,
                'total_diferencia': -18.5,
              },
            ],
          },
        };

        final data = DashboardAnalyticsData.fromJson(json);

        expect(data.totalIngresos, 1845.5);
        expect(data.top3Dias.length, 2);
        expect(data.top3Dias.first.diaSemana, 'Sábado');
        expect(data.top5Productos.first.nombre, 'Cerveza Polar');
        expect(data.top5Productos.first.cantidadTotal, 120);
        expect(data.top5Clientes.first.comandasCount, 4);
        expect(data.diferencias.totalDiferencias, -18.5);
        expect(data.diferencias.meserosDisponibles, [
          'ILARIO MEDINA',
          'CAJA PRINCIPAL',
        ]);
        expect(data.diferencias.detalle.length, 1);
        expect(data.diferencias.detalle.first.diferenciaUnidades, 1);
      },
    );

    test('maneja listas vacías o nulas sin lanzar excepciones', () {
      final data = DashboardAnalyticsData.fromJson(<String, dynamic>{});

      expect(data.totalIngresos, 0.0);
      expect(data.top3Dias, isEmpty);
      expect(data.top5Productos, isEmpty);
      expect(data.top5Clientes, isEmpty);
      expect(data.diferencias.totalDiferencias, 0.0);
      expect(data.diferencias.meserosDisponibles, isEmpty);
      expect(data.diferencias.detalle, isEmpty);
    });
  });
}

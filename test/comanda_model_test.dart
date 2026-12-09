import 'package:flutter_test/flutter_test.dart';
import 'package:kardexbar/features/comandas/models/comanda_model.dart';

void main() {
  group('Comanda.fromJson', () {
    test('parsea detalles desde comanda_detalles (esquema actual)', () {
      final json = <String, dynamic>{
        'id': 'cmd-1',
        'numero_ticket': 'CMD-0001',
        'fecha': '2026-11-24T22:10:00Z',
        'created_at': '2026-11-24T22:15:30Z',
        'nombre_cliente': 'Carlos',
        'sede_id': 'sede-1',
        'precio_total': 10.5,
        'estado': 'REGISTRADA',
        'comanda_detalles': [
          {
            'id': 'det-1',
            'comanda_id': 'cmd-1',
            'producto_barra_id': 'pb-1',
            'nombre_producto': 'Cuba Libre',
            'categoria': 'Cocteles',
            'cantidad': 2,
            'precio_unitario': 5.25,
            'ronda': 1,
          },
        ],
      };

      final comanda = Comanda.fromJson(json);

      expect(comanda.nombreCliente, 'Carlos');
      expect(comanda.createdAt, DateTime.utc(2026, 11, 24, 22, 15, 30));
      expect(comanda.precioTotal, 10.5);
      expect(comanda.detalles.length, 1);
      expect(comanda.detalles.first.productoBarraId, 'pb-1');
      expect(comanda.detalles.first.nombreProducto, 'Cuba Libre');
      expect(comanda.detalles.first.categoria, 'Cocteles');
      expect(comanda.detalles.first.cantidad, 2.0);
      expect(comanda.detalles.first.subtotal, 10.5);
    });

    test('parsea detalles desde detalle_comandas (registros históricos)', () {
      final json = <String, dynamic>{
        'id': 'b3de8a24-3cde-4e0f-8334-2b57086141d2',
        'numero_ticket': 'CMD-HIST-02001',
        'fecha': '2026-08-01',
        'nombre_cliente': null,
        'cliente': 'GUIDO',
        'sede_id': '',
        'precio_total': '7.20',
        'estado': 'CERRADA',
        'comanda_detalles': <dynamic>[],
        'detalle_comandas': [
          {
            'id': 'c0f940e7-2b8d-486e-b485-225c6fe4374f',
            'comanda_id': 'b3de8a24-3cde-4e0f-8334-2b57086141d2',
            'producto_id': '3db1fc55-f0e1-4a99-bacd-6dbd51b355fd',
            'categoria_clasificada': 'Cervezas',
            'cantidad': '6.00',
            'precio_unitario': '1.20',
            'productos': {
              'nombre': 'Cerveza zulia/polar',
              'categoria': 'Cervezas',
            },
          },
        ],
      };

      final comanda = Comanda.fromJson(json);

      expect(comanda.nombreCliente, 'GUIDO');
      expect(comanda.createdAt, isNull);
      expect(comanda.precioTotal, 7.20);
      expect(comanda.detalles.length, 1);
      expect(
        comanda.detalles.first.productoBarraId,
        '3db1fc55-f0e1-4a99-bacd-6dbd51b355fd',
      );
      expect(comanda.detalles.first.nombreProducto, 'Cerveza zulia/polar');
      expect(comanda.detalles.first.categoria, 'Cervezas');
      expect(comanda.detalles.first.cantidad, 6.0);
      expect(comanda.detalles.first.precioUnitario, 1.20);
      expect(comanda.detalles.first.subtotal, closeTo(7.20, 0.001));
    });
  });

  group('ComandaDetalle categoría y serialización', () {
    test('respeta prioridad categoria -> productos_barra -> productos -> categoria_clasificada -> vacio', () {
      final porDirecta = ComandaDetalle.fromJson({
        'producto_barra_id': 'p-1',
        'nombre_producto': 'Promo Balde Feria',
        'categoria': 'Promociones',
        'productos_barra': {'categoria': 'Ofertas & Servicios'},
        'productos': {'categoria': 'Cervezas'},
        'categoria_clasificada': 'Otros',
        'cantidad': 1,
        'precio_unitario': 10,
      });
      expect(porDirecta.categoria, 'Promociones');

      final porBarra = ComandaDetalle.fromJson({
        'producto_barra_id': 'p-1',
        'nombre_producto': 'Promo Balde Feria',
        'categoria': '   ',
        'productos_barra': {'categoria': 'Promociones'},
        'productos': {'categoria': 'Cervezas'},
        'categoria_clasificada': 'Otros',
        'cantidad': 1,
        'precio_unitario': 10,
      });
      expect(porBarra.categoria, 'Promociones');

      final porProducto = ComandaDetalle.fromJson({
        'producto_id': 'p-2',
        'productos': {
          'nombre': 'Nestea limon',
          'categoria': 'Sin Alcohol & Jugos',
        },
        'categoria_clasificada': 'Jugos',
        'cantidad': 1,
        'precio_unitario': 3,
      });
      expect(porProducto.categoria, 'Sin Alcohol & Jugos');

      final porClasificada = ComandaDetalle.fromJson({
        'producto_id': 'p-3',
        'productos': {'nombre': 'Item histórico'},
        'categoria_clasificada': 'Jugos',
        'cantidad': 1,
        'precio_unitario': 3,
      });
      expect(porClasificada.categoria, 'Jugos');

      final sinCategoria = ComandaDetalle.fromJson({
        'producto_barra_id': 'p-4',
        'nombre_producto': 'Item sin cat',
        'cantidad': 1,
        'precio_unitario': 2,
      });
      expect(sinCategoria.categoria, '');
    });

    test('toJson incluye categoria solo cuando no está vacía', () {
      final conCat = ComandaDetalle(
        productoBarraId: 'pb-1',
        nombreProducto: 'Nestea Limon',
        categoria: 'Sin Alcohol & Jugos',
        cantidad: 2,
        precioUnitario: 3.0,
      );
      expect(conCat.toJson()['categoria'], 'Sin Alcohol & Jugos');

      final sinCat = ComandaDetalle(
        productoBarraId: 'pb-2',
        nombreProducto: 'Nestea Durazno',
        cantidad: 1,
        precioUnitario: 3.0,
      );
      expect(sinCat.toJson().containsKey('categoria'), isFalse);
    });
  });

  group('ComandaSelectorOptions.fromJson', () {
    test('parsea listas limpias e inmutables y maneja nulos', () {
      final options = ComandaSelectorOptions.fromJson({
        'clientes': [' Peluche ', '', null, 'Luis Marcano'],
        'meseros': ['Vladimir Arguelles', '  ', 'Kleiber Dales'],
      });

      expect(options.clientes, ['Peluche', 'Luis Marcano']);
      expect(options.meseros, ['Vladimir Arguelles', 'Kleiber Dales']);
      expect(() => options.clientes.add('Otro'), throwsUnsupportedError);
      expect(() => options.meseros.add('Otro'), throwsUnsupportedError);

      final vacias = ComandaSelectorOptions.fromJson(const {});
      expect(vacias.clientes, isEmpty);
      expect(vacias.meseros, isEmpty);
    });
  });
}

import 'package:flutter_test/flutter_test.dart';
import 'package:kardexbar/features/consumo_interno/models/consumo_interno_model.dart';

void main() {
  test('parsea personal interno y presenta el detalle del trabajador', () {
    final trabajador = PersonalInterno.fromJson({
      'id': 'persona-1',
      'nombre': 'Ana Pérez',
      'rol': 'TRABAJADOR',
      'detalle': 'Barra',
    });
    final dueno = PersonalInterno.fromJson({
      'id': 'persona-2',
      'nombre': 'Luis Gómez',
      'rol': 'DUENO',
      'detalle': 'Administración',
    });

    expect(trabajador.rol, RolPersonalInterno.trabajador);
    expect(trabajador.etiqueta, 'Ana Pérez (Barra)');
    expect(dueno.rol, RolPersonalInterno.dueno);
    expect(dueno.etiqueta, 'Luis Gómez');
  });

  test('acumula todas las comandas por nombre y separa los roles', () {
    final acumulador = ConsumoInternoAcumuladorPorPersona()
      ..agregar(tipo: 'DUENO', responsable: ' Luis Gómez ', monto: 10)
      ..agregar(tipo: 'DUENO', responsable: 'Luis Gómez', monto: 4.5)
      ..agregar(tipo: 'TRABAJADORES', responsable: 'Luis Gómez', monto: 3)
      ..agregar(tipo: 'TRABAJADORES', responsable: 'Ana Pérez', monto: 8)
      ..agregar(tipo: 'DUENO', responsable: ' ', monto: 100);

    final acumulados = acumulador.construir();

    expect(
      acumulados
          .map((item) => (item.tipo, item.responsable, item.total))
          .toList(),
      [
        ('DUENO', 'Luis Gómez', 14.5),
        ('TRABAJADORES', 'Ana Pérez', 8.0),
        ('TRABAJADORES', 'Luis Gómez', 3.0),
      ],
    );
  });

  test('parsea productos del catálogo público con su precio', () {
    final producto = ProductoConsumoInterno.fromJson({
      'id': 'prod-1',
      'nombre': 'Jugo',
      'categoria': 'Sin alcohol',
      'precio': '4.50',
      'activo': true,
      'tiene_ruta_inventario': true,
    });

    expect(producto.id, 'prod-1');
    expect(producto.nombre, 'Jugo');
    expect(producto.precio, 4.5);
    expect(producto.tieneRutaInventario, isTrue);
  });

  test('productos sin ruta de inventario no son elegibles', () {
    final producto = ProductoConsumoInterno.fromJson({
      'id': 'prod-2',
      'nombre': 'Producto sin ruta',
      'precio': 1,
      'tiene_ruta_inventario': false,
    });

    expect(producto.tieneRutaInventario, isFalse);
  });

  test('el historial usa total_linea y solo calcula cuando es null', () {
    final detalleConTotal = DetalleComandaConsumoInterno.fromJson({
      'comanda_id': 'cmd-1',
      'producto_id': 'prod-1',
      'cantidad': '2',
      'precio_unitario': '5',
      'total_linea': '8.25',
    });
    final detalleSinTotal = DetalleComandaConsumoInterno.fromJson({
      'comanda_id': 'cmd-1',
      'producto_id': 'prod-2',
      'cantidad': '2',
      'precio_unitario': '5',
      'total_linea': null,
    });
    final detalleTotalCero = DetalleComandaConsumoInterno.fromJson({
      'comanda_id': 'cmd-1',
      'producto_id': 'prod-3',
      'cantidad': '2',
      'precio_unitario': '5',
      'total_linea': 0,
    });

    expect(detalleConTotal.montoVenta, 8.25);
    expect(detalleSinTotal.montoVenta, 10);
    expect(detalleTotalCero.montoVenta, 0);
  });

  test('combina datos tipados según canal y cliente de la comanda', () {
    final comanda = ComandaConsumoInterno.fromJson({
      'id': 'cmd-1',
      'fecha': '2026-12-09',
      'created_at': '2026-12-09T15:30:00Z',
      'cliente': 'Mesa 4',
      'total': '8.25',
      'canal_id': 'canal-1',
    });
    final detalle = DetalleComandaConsumoInterno.fromJson({
      'comanda_id': 'cmd-1',
      'producto_id': 'prod-1',
      'cantidad': 1,
      'precio_unitario': 8.25,
      'total_linea': 8.25,
    });
    final producto = ProductoHistorialConsumoInterno.fromJson({
      'id': 'prod-1',
      'nombre': 'Café',
    });

    final historial = ConsumoInternoHistorialItem.combine(
      comanda: comanda,
      detalle: detalle,
      producto: producto,
      canalCodigo: 'T_PELUCHE',
    );

    expect(historial.tipo, 'DUENO');
    expect(historial.producto, 'Café');
    expect(historial.beneficiario, 'Mesa 4');
    expect(historial.fecha, DateTime.utc(2026, 12, 9, 15, 30));
    expect(historial.monto, 8.25);
  });
}

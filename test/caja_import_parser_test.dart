import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kardexbar/features/comandas/models/caja_import_model.dart';
import 'package:kardexbar/features/comandas/services/caja_import_parser.dart';
import 'package:kardexbar/features/comandas/services/caja_import_service.dart';
import 'package:kardexbar/features/dashboard/models/dashboard_analytics_model.dart';
import 'package:kardexbar/features/dashboard/services/dashboard_service.dart';

void main() {
  final catalogoBase = <CatalogoProductoImport>[
    const CatalogoProductoImport(
      id: 'prod-pina-colada',
      nombre: 'PIÑA COLADA',
      categoria: 'Cocteles',
      precio: 5.0,
      factorUnidades: 1.0,
      precioReferenciaBarra: 5.0,
    ),
    const CatalogoProductoImport(
      id: 'prod-daiquiri',
      nombre: 'DAIQUIRI',
      categoria: 'Cocteles',
      precio: 4.0,
      factorUnidades: 1.0,
      precioReferenciaBarra: 4.0,
    ),
    const CatalogoProductoImport(
      id: 'prod-margarita',
      nombre: 'MARGARITA',
      categoria: 'Cocteles',
      precio: 4.0,
      factorUnidades: 1.0,
      precioReferenciaBarra: 4.0,
    ),
    const CatalogoProductoImport(
      id: 'prod-sangria-cero',
      nombre: 'Sangria',
      categoria: 'Cocteles',
      precio: 0.0,
      factorUnidades: 1.0,
    ),
    const CatalogoProductoImport(
      id: 'prod-sangria-valida',
      nombre: 'Sangría',
      categoria: 'Cocteles',
      precio: 3.5,
      factorUnidades: 1.0,
    ),
    const CatalogoProductoImport(
      id: 'prod-zulia',
      nombre: 'CERVEZA ZULIA',
      categoria: 'Cervezas',
      precio: 1.2,
      factorUnidades: 1.0,
    ),
    const CatalogoProductoImport(
      id: 'prod-zulia-polar',
      nombre: 'CERVEZA ZULIA/POLAR',
      categoria: 'Cervezas',
      precio: 1.5,
      factorUnidades: 1.0,
    ),
    const CatalogoProductoImport(
      id: 'prod-zulia-lata',
      nombre: 'CERVEZA ZULIA LATA',
      categoria: 'Cervezas',
      precio: 2.0,
      factorUnidades: 1.0,
    ),
    const CatalogoProductoImport(
      id: 'prod-balde-zp',
      nombre: 'BALDE CERVEZA ZULIA/POLAR',
      categoria: 'Cervezas',
      precio: 12.0,
      factorUnidades: 10.0,
    ),
    const CatalogoProductoImport(
      id: 'prod-nestea-limon',
      nombre: 'NESTEA LIMON',
      categoria: 'Sin Alcohol & Jugos',
      precio: 3.0,
      factorUnidades: 1.0,
    ),
    const CatalogoProductoImport(
      id: 'prod-nestea-durazno',
      nombre: 'NESTEA DURAZNO',
      categoria: 'Sin Alcohol & Jugos',
      precio: 3.0,
      factorUnidades: 1.0,
    ),
    const CatalogoProductoImport(
      id: 'prod-jugo-pina',
      nombre: 'JUGO PIÑA',
      categoria: 'Sin Alcohol & Jugos',
      precio: 3.0,
      factorUnidades: 1.0,
    ),
    const CatalogoProductoImport(
      id: 'prod-michelada',
      nombre: 'MICHELADA',
      categoria: 'Cocteles',
      precio: 4.0,
      factorUnidades: 1.0,
    ),
    const CatalogoProductoImport(
      id: 'prod-grinch',
      nombre: 'GRINCH',
      categoria: 'Cocteles',
      precio: 4.0,
      factorUnidades: 1.0,
    ),
    const CatalogoProductoImport(
      id: 'prod-pantera-rosa',
      nombre: 'PANTERA ROSA',
      categoria: 'Cocteles',
      precio: 4.0,
      factorUnidades: 1.0,
    ),
    const CatalogoProductoImport(
      id: 'prod-cosmopolitan',
      nombre: 'COSMOPOLITAN',
      categoria: 'Cocteles',
      precio: 4.5,
      factorUnidades: 1.0,
    ),
    const CatalogoProductoImport(
      id: 'prod-mojito',
      nombre: 'MOJITO CUBANO',
      categoria: 'Cocteles',
      precio: 4.0,
      factorUnidades: 1.0,
    ),
    const CatalogoProductoImport(
      id: 'prod-whisky-12',
      nombre: 'WHISKY 12 AÑOS',
      categoria: 'Licores & Destilados',
      precio: 5.5,
      factorUnidades: 1.0,
    ),
    const CatalogoProductoImport(
      id: 'prod-agua-nevada',
      nombre: 'Agua nevada 1.5L',
      categoria: 'Otros',
      precio: 1.8,
      factorUnidades: 1.0,
    ),
    const CatalogoProductoImport(
      id: 'prod-descolche',
      nombre: 'DESCOLCHE',
      categoria: 'Servicios & Descorche',
      precio: 2.0,
      factorUnidades: 1.0,
    ),
  ];

  final parser = CajaImportParser();

  group('CajaImportParser CSV y reglas de caja', () {
    test('parsea CSV RFC-4180 con BOM, comillas internas, TOTALES, anulados y duplicados', () {
      const csv =
          '\uFEFFnumero_orden,numero_documento,fecha_hora,cliente,cajero,mesero,productos,subtotal,descuento,total,metodos_pago,estado\n'
          '1001,00000101,06/12/2026 07:45 PM,"Carlos, Mesa 2",Ana,Ilario,"2x CERVEZA ZULIA, 1x Agua nevada 1.5L",4.20,0.00,4.20,"Efectivo USD: 2.00 + Pago Móvil: 2.20",Cerrada\n'
          '1002,00000102,06/12/2026 08:10 PM,Cliente Anulado,Ana,Ilario,"1x PIÑA COLADA",5.00,0.00,5.00,Efectivo USD,Anulado\n'
          '1003,00000103,06/12/2026 08:20 PM,Cliente Repetido,Ana,Ilario,"1x PIÑA COLADA",5.00,0.00,5.00,Zelle,Cerrada\n'
          'TOTALES,,,,,, ,9.20,0.00,9.20,,\n';

      final resultado = parser.parsearArchivo(
        nombreArchivo: 'ventas_caja.csv',
        bytes: Uint8List.fromList(utf8.encode(csv)),
        catalogo: catalogoBase,
        ticketsExistentes: {'POS-00000103'},
      );

      expect(resultado.totalFilas, 3);
      expect(resultado.ventasImportables.length, 1);
      expect(resultado.ventasAnuladas.length, 1);
      expect(resultado.ventasDuplicadas.length, 1);
      expect(resultado.montoImportable, closeTo(4.20, 0.001));

      final v1 = resultado.ventasImportables.first;
      expect(v1.numeroTicket, 'POS-00000101');
      expect(v1.fechaHora, DateTime(2026, 12, 6, 19, 45));
      expect(v1.fechaIso, '2026-12-06');
      expect(v1.cliente, 'Carlos, Mesa 2');
      expect(v1.metodoPago, 'MIXTO');
      expect(v1.canalCodigo, 'VENTA_REGULAR');
      expect(v1.items.length, 2);
      expect(v1.items[0].productoId, 'prod-zulia');
      expect(v1.items[0].cantidad, 2.0);
      expect(v1.items[1].productoId, 'prod-agua-nevada');
      expect(v1.items[1].cantidad, 1.0);
      expect(
        v1.items.fold(0.0, (s, i) => s + i.totalLinea),
        closeTo(4.20, 0.001),
      );
    });

    test('expande Promo Cócteles 2x1 y prorratea exactamente con 4 decimales', () {
      const csv =
          'numero_orden,numero_documento,fecha_hora,cliente,cajero,mesero,productos,subtotal,descuento,total,metodos_pago,estado\n'
          '2001,00000201,06/12/2026 09:00 PM,Maria,Ana,Zulay,"Promo Cócteles 2x1 (2x PIÑA COLADA) x1",5.00,0.00,5.00,Pago Móvil,Cerrada\n'
          '2002,00000202,06/12/2026 09:15 PM,Luis,Ana,Zulay,"Promo Cócteles 2x1 (1x DAIQUIRI FRESA + 1x PIÑA COLADA) x1",5.00,0.00,5.00,Punto de Venta,Cerrada\n'
          '2003,00000203,06/12/2026 09:30 PM,Elena,Ana,Zulay,"Promo Cócteles 2x1 (1x MARGARITA BLUE + 1x PIÑA COLADA) x2",10.00,0.00,10.00,Binance,Cerrada\n';

      final resultado = parser.parsearCsvTexto(
        nombreArchivo: 'promos.csv',
        contenidoCsv: csv,
        catalogo: catalogoBase,
      );

      expect(resultado.ventasImportables.length, 3);

      final v1 = resultado.ventas[0];
      expect(v1.items.length, 1);
      expect(v1.items.first.productoId, 'prod-pina-colada');
      expect(v1.items.first.cantidad, 2.0);
      expect(v1.items.first.esPromocion, isTrue);
      expect(v1.items.first.totalLinea, 5.0);
      expect(v1.items.first.precioUnitario, 2.5);

      final v2 = resultado.ventas[1];
      expect(v2.items.length, 2);
      expect(v2.items[0].productoId, 'prod-daiquiri');
      expect(v2.items[0].cantidad, 1.0);
      expect(v2.items[0].totalLinea, closeTo(2.22, 0.001));
      expect(v2.items[1].productoId, 'prod-pina-colada');
      expect(v2.items[1].cantidad, 1.0);
      expect(v2.items[1].totalLinea, closeTo(2.78, 0.001));
      expect(
        v2.items.fold(0.0, (s, i) => s + i.totalLinea),
        closeTo(5.0, 0.001),
      );

      final v3 = resultado.ventas[2];
      expect(v3.items.length, 2);
      expect(v3.items[0].productoId, 'prod-margarita');
      expect(v3.items[0].cantidad, 2.0);
      expect(v3.items[1].productoId, 'prod-pina-colada');
      expect(v3.items[1].cantidad, 2.0);
      expect(
        v3.items.fold(0.0, (s, i) => s + i.totalLinea),
        closeTo(10.0, 0.001),
      );
      for (final item in v3.items) {
        expect(
          double.parse(
            (item.cantidad * item.precioUnitario).toStringAsFixed(2),
          ),
          closeTo(item.totalLinea, 0.01),
        );
      }
    });

    test('resuelve alias sin acentos prefiriendo precio > 0 y mapea canales y métodos de pago', () {
      const csv =
          'numero_orden,numero_documento,fecha_hora,cliente,cajero,mesero,productos,subtotal,descuento,total,metodos_pago,estado\n'
          '3001,00000301,2026-12-06 20:00,Peluche,Ana,Hector,"1x Sangria",3.50,0.00,3.50,Crédito,Cerrada\n'
          '3002,00000302,2026-12-06 20:05,Cesar (Pizzero),Ana,Hector,"1x BALDE CERVEZA ZULIA/POLAR",10.00,0.00,10.00,Credito,Cerrada\n'
          '3003,00000303,2026-12-06 20:10,Mesa 5,Ana,Hector,"1x Descorche",2.00,0.00,2.00,Cashea,Cerrada\n'
          '3004,00000304,2026-12-06 20:15,Sofia,Ana,Hector,"1x Sangria",3.50,0.00,3.50,Biopago,Cerrada\n'
          '3005,00000305,2026-12-06 20:20,Pedro,Ana,Hector,"1x Cerveza Zulia",1.20,0.00,1.20,Transferencia,Cerrada\n'
          '3006,00000306,2026-12-06 20:25,Raul,Ana,Hector,"1x Cerveza Zulia",1.20,0.00,1.20,Efectivo Bs,Cerrada\n';

      final resultado = parser.parsearCsvTexto(
        nombreArchivo: 'canales.csv',
        contenidoCsv: csv,
        catalogo: catalogoBase,
      );

      expect(resultado.ventasImportables.length, 6);
      expect(resultado.ventas[0].canalCodigo, 'T_PELUCHE');
      expect(resultado.ventas[0].metodoPago, 'CREDITO');
      expect(resultado.ventas[0].items.first.productoId, 'prod-sangria-valida');

      expect(resultado.ventas[1].canalCodigo, 'T_TRABAJADORES');
      expect(resultado.ventas[1].metodoPago, 'CREDITO');

      expect(resultado.ventas[2].canalCodigo, 'DESCOLCHE');
      expect(resultado.ventas[2].metodoPago, 'CASHEA');
      expect(resultado.ventas[2].items.first.productoId, 'prod-descolche');

      expect(resultado.ventas[3].canalCodigo, 'VENTA_REGULAR');
      expect(resultado.ventas[3].metodoPago, 'BIOPAGO');

      expect(resultado.ventas[4].metodoPago, 'TRANSFERENCIA');
      expect(resultado.ventas[5].metodoPago, 'EFECTIVO_BS');
    });

    test('marca errorFila ante fechas inválidas sin hacer fallback a DateTime.now()', () {
      const csv =
          'numero_orden,numero_documento,fecha_hora,cliente,cajero,mesero,productos,subtotal,descuento,total,metodos_pago,estado\n'
          '4001,00000401,31/02/2026 08:00 PM,Cliente,Ana,Hector,"1x PIÑA COLADA",5.00,0.00,5.00,Efectivo USD,Cerrada\n'
          '4002,00000402,fecha-invalida,Cliente,Ana,Hector,"1x PIÑA COLADA",5.00,0.00,5.00,Efectivo USD,Cerrada\n';

      final resultado = parser.parsearCsvTexto(
        nombreArchivo: 'fechas_invalidas.csv',
        contenidoCsv: csv,
        catalogo: catalogoBase,
      );

      expect(resultado.ventasImportables, isEmpty);
      expect(resultado.ventasConError.length, 2);
      expect(resultado.ventas[0].fechaHora, isNull);
      expect(resultado.ventas[0].errorFila, isNotNull);
      expect(resultado.ventas[1].fechaHora, isNull);
      expect(resultado.ventas[1].errorFila, isNotNull);
    });

    test('recalcularMapeoProducto asigna producto faltante y recalcula prorrateo', () {
      const csv =
          'numero_orden,numero_documento,fecha_hora,cliente,cajero,mesero,productos,subtotal,descuento,total,metodos_pago,estado\n'
          '5001,00000501,06/12/2026 10:00 PM,Laura,Ana,Zulay,"1x Producto Nuevo X, 1x PIÑA COLADA",7.00,0.00,7.00,Efectivo USD,Cerrada\n';

      final inicial = parser.parsearCsvTexto(
        nombreArchivo: 'sin_mapear.csv',
        contenidoCsv: csv,
        catalogo: catalogoBase,
      );

      expect(inicial.ventasImportables, isEmpty);
      expect(inicial.ventasSinMapear.length, 1);
      expect(inicial.productosSinMapear, contains('Producto Nuevo X'));

      final recalculado = parser.recalcularMapeoProducto(
        archivo: inicial,
        nombreBuscado: 'Producto Nuevo X',
        productoAsignado: const CatalogoProductoImport(
          id: 'prod-nuevo',
          nombre: 'PRODUCTO NUEVO X',
          categoria: 'Otros',
          precio: 2.0,
          factorUnidades: 1.0,
        ),
      );

      expect(recalculado.productosSinMapear, isEmpty);
      expect(recalculado.ventasImportables.length, 1);
      final v = recalculado.ventasImportables.first;
      expect(v.items[0].productoId, 'prod-nuevo');
      expect(v.items[0].totalLinea, closeTo(2.0, 0.001));
      expect(v.items[1].totalLinea, closeTo(5.0, 0.001));
    });

    test('lee archivo XLSX generado con archive y xml incluyendo sharedStrings, inlineStr y serial de fecha', () {
      final xlsxBytes = _construirXlsxPrueba();

      final resultado = parser.parsearArchivo(
        nombreArchivo: 'reporte_caja.xlsx',
        bytes: xlsxBytes,
        catalogo: catalogoBase,
      );

      expect(resultado.ventasImportables.length, 1);
      final venta = resultado.ventasImportables.first;
      expect(venta.numeroTicket, 'POS-00000777');
      expect(venta.fechaHora, isNotNull);
      expect(venta.fechaHora!.year, 2026);
      expect(venta.fechaHora!.month, 12);
      expect(venta.fechaHora!.day, 6);
      expect(venta.cliente, 'Cliente Excel');
      expect(venta.total, 6.8);
      expect(venta.metodoPago, 'PAGO_MOVIL');
      expect(venta.items.length, 2);
      expect(venta.items[0].productoId, 'prod-pina-colada');
      expect(venta.items[1].productoId, 'prod-agua-nevada');
      expect(
        venta.items.fold(0.0, (s, i) => s + i.totalLinea),
        closeTo(6.8, 0.001),
      );
    });

    test('parsea CSV real completo de 48 registros y total 505.8 sin errores ni ítems sin mapear', () {
      const csvReal = '''
numero_orden,numero_documento,fecha_hora,cliente,cajero,mesero,productos,subtotal,descuento,total,metodos_pago,estado
—,c48b5855,07/12/2026 01:20 PM,NERY CUENCAS,Joelysmar Reyes,—,CERVEZA ZULIA/POLAR x2,3,0,3,Punto de Venta,Pagado
—,ad17dd02,06/12/2026 10:06 PM,Roseinny lugo,Joelysmar Reyes,Hilario Medina,BALDE DE CERVEZA ZULIA/POLAR x1,12,0,12,Punto de Venta,Pagado
—,7c7e1096,06/12/2026 08:40 PM,EDIXON,Joelysmar Reyes,Zulay Quintero,"NESTEA DE LIMON x1, NESTEA DE DURAZNO x1",6,0,6,Punto de Venta,Pagado
—,a3413e32,06/12/2026 08:14 PM,LA CHINA,Joelysmar Reyes,Zulay Quintero,PIÑA COLADA x1,5,0,5,"Pago Móvil, Punto de Venta",Pagado
—,43affd54,06/12/2026 07:13 PM,Yelitza,Joelysmar Reyes,Zulay Quintero,"NESTEA DE LIMON x2, NESTEA DE DURAZNO x1",9,0,9,Punto de Venta,Pagado
—,492e418d,06/12/2026 12:16 AM,Maida chotto,Eduing Medina,Hilario Medina,BALDE DE CERVEZA ZULIA/POLAR x1,12,0,12,Punto de Venta,Pagado
—,6b10d9e1,05/12/2026 11:39 PM,VIOLETA,Eduing Medina,Joelysmar Reyes,BALDE DE CERVEZA ZULIA/POLAR x1,12,0,12,Crédito,Crédito
—,b430c67d,05/12/2026 11:24 PM,Luis sanches,Eduing Medina,Kleiber Dales,"PIÑA COLADA x2, CERVEZA ZULIA/POLAR x2, CERVEZA ZULIA/POLAR x4, CERVEZA ZULIA/POLAR x2, CERVEZA ZULIA/POLAR x2, CERVEZA ZULIA/POLAR x2",28,0,28,Punto de Venta,Pagado
—,f73d81b8,05/12/2026 10:56 PM,Mariana Olivero,Eduing Medina,Hilario Medina,BALDE DE CERVEZA ZULIA/POLAR x1,12,0,12,Pago Móvil,Pagado
—,c97ea8d7,05/12/2026 10:28 PM,Doriangelis García,Joelysmar Reyes,Hilario Medina,MICHELADA x1,4,0,4,Pago Móvil,Pagado
—,803557c4,05/12/2026 10:25 PM,JOHANNY,Joelysmar Reyes,—,CERVEZA ZULIA/POLAR x2,3,0,3,Punto de Venta,Pagado
—,c94f1074,05/12/2026 10:19 PM,Jhoanny leal,Joelysmar Reyes,Hilario Medina,CERVEZA ZULIA/POLAR x6,9,0,9,"Cashea, Punto de Venta",Pagado
—,b380ab99,05/12/2026 10:03 PM,Alexis Gutierrez,Joelysmar Reyes,Hilario Medina,CERVEZA ZULIA/POLAR x2,3,0,3,Punto de Venta,Pagado
—,704408ee,05/12/2026 09:11 PM,Franklin,Joelysmar Reyes,Eduing Medina,"CERVEZA ZULIA/POLAR x1, CERVEZA ZULIA/POLAR x1, CERVEZA ZULIA/POLAR x1, GRINCH x1",8.5,0,8.5,"Cashea, Pago Móvil",Pagado
—,1e729ace,05/12/2026 06:45 PM,LEVI,Joelysmar Reyes,Kleiber Dales,"CERVEZA ZULIA/POLAR x2, CERVEZA ZULIA/POLAR x1, PANTERA ROSA x1",9,0,9,Punto de Venta,Pagado
—,f099f008,05/12/2026 04:55 PM,PELUCHE,Abdiel Godoy,—,"CERVEZA ZULIA/POLAR x2, BALDE DE CERVEZA ZULIA/POLAR x1",15,0,15,Crédito,Crédito
—,34aaa726,05/12/2026 04:18 PM,MARIA,Benito,—,CERVEZA ZULIA/POLAR x1,1.5,0,1.5,Punto de Venta,Pagado
—,f2c01d37,05/12/2026 01:56 PM,JAIME,Abdiel Godoy,—,CERVEZA ZULIA/POLAR x4,6,0,6,Punto de Venta,Pagado
—,530b6318,05/12/2026 12:22 AM,Karol díaz,Diego Luzardo,Hilario Medina,Promo Cócteles 2x1 (2x PIÑA COLADA) x1,5,0,5,Pago Móvil,Pagado
—,39cd67bb,04/12/2026 11:14 PM,Lisandro covi,Diego Luzardo,Hilario Medina,Promo Cócteles 2x1 (2x PIÑA COLADA) x1,5,0,5,Efectivo USD,Pagado
—,622c177e,04/12/2026 10:57 PM,PELUCHE,Diego Luzardo,Eduing Medina,"WHISKY 12 AÑOS x11, CERVEZA ZULIA/POLAR x1",62,0,62,Crédito,Crédito
—,397ff3eb,04/12/2026 10:26 PM,Dariel,Diego Luzardo,Eduing Medina,NESTEA DE LIMON x1,3,0,3,VZLA NORBIS (Bs),Pagado
—,81fca695,04/12/2026 10:25 PM,Richart chacin,Diego Luzardo,Hilario Medina,"CERVEZA ZULIA/POLAR x2, CERVEZA ZULIA/POLAR x2, CERVEZA ZULIA/POLAR x4, CERVEZA ZULIA/POLAR x2",15,0,15,Pago Móvil,Pagado
—,ab7566d7,04/12/2026 09:57 PM,CRISTIAN,Diego Luzardo,Kleiber Dales,NESTEA DE LIMON x1,3,0,3,Pago Móvil,Pagado
—,40a05194,04/12/2026 08:10 PM,ANDREA,Diego Luzardo,Marco Climastone,Promo Cócteles 2x1 (1x DAIQUIRI FRESA + 1x PIÑA COLADA) x1,5,0,5,Punto de Venta,Pagado
—,e8cd198e,03/12/2026 11:28 PM,Ricardo González,Joelysmar Reyes,Marco Climastone,Promo Cócteles 2x1 (2x PIÑA COLADA) x1,5,0,5,Pago Móvil,Pagado
—,5475668c,03/12/2026 11:23 PM,Leonardo Gómez,Joelysmar Reyes,Marco Climastone,"BALDE DE CERVEZA ZULIA/POLAR x1, BALDE DE CERVEZA ZULIA/POLAR x1, Promo Cócteles 2x1 (1x MARGARITA BLUE + 1x PIÑA COLADA) x1, Promo Cócteles 2x1 (2x PIÑA COLADA) x1",34,0,34,Pago Móvil,Pagado
—,19a2662f,03/12/2026 08:12 PM,Emberto bolivar,Joelysmar Reyes,Hilario Medina,CERVEZA ZULIA/POLAR x4,6,0,6,Pago Móvil,Pagado
—,2cfd11df,03/12/2026 07:09 PM,YENNY LOPEZ,Joelysmar Reyes,Hilario Medina,"CERVEZA ZULIA/POLAR x2, CERVEZA ZULIA/POLAR x2, CERVEZA ZULIA/POLAR x2, CERVEZA ZULIA/POLAR x2",12,0,12,Pago Móvil,Pagado
—,2b1de3e1,02/12/2026 11:22 PM,Argenis Medina,Diego Luzardo,Zulay Quintero,JUGO DE PIÑA x2,6,0,6,Pago Móvil,Pagado
—,727cf459,02/12/2026 10:47 PM,Miguel,Diego Luzardo,Eduing Medina,GRINCH x1,4,0,4,Pago Móvil,Pagado
—,cf768e75,02/12/2026 10:29 PM,María romero,Diego Luzardo,Hilario Medina,"CERVEZA ZULIA/POLAR x1, CERVEZA ZULIA/POLAR x3, CERVEZA ZULIA/POLAR x1",7.5,0,7.5,Pago Móvil,Pagado
—,6e96b05f,02/12/2026 09:34 PM,Angel Quero,Diego Luzardo,Hilario Medina,"CERVEZA ZULIA/POLAR x1, LATA CERVEZA x1",3.5,0,3.5,Pago Móvil,Pagado
—,3f89be80,02/12/2026 09:15 PM,FELIPE,Diego Luzardo,ZULAY,"CERVEZA ZULIA/POLAR x3, CERVEZA ZULIA/POLAR x1",6,0,6,"Cashea, Punto de Venta",Pagado
—,9662d1be,02/12/2026 09:08 PM,Cristofer,Jesus Rojas,—,"BALDE DE CERVEZA ZULIA/POLAR x3, BALDE DE CERVEZA ZULIA/POLAR x1, BALDE DE CERVEZA ZULIA/POLAR x1",60,0,60,Pago Móvil,Pagado
—,0abd8d5f,02/12/2026 07:48 PM,Rosanny Carrasquero,Eduing Medina,Hilario Medina,BALDE DE CERVEZA ZULIA/POLAR x1,12,0,12,Punto de Venta,Pagado
—,364d2117,02/12/2026 01:39 PM,ELBIS ELIAS,Diego Luzardo,—,AGUA NEVADA 1.5L x1,1.8,0,1.8,Punto de Venta,Pagado
—,b99f7f95,01/12/2026 11:19 PM,Fernando leguia,Joelysmar Reyes,Hilario Medina,"CERVEZA ZULIA/POLAR x3, COSMOPOLITAN x2",13.5,0,13.5,Pago Móvil,Pagado
—,a65f672a,01/12/2026 10:52 PM,Aurimar Gómez,Joelysmar Reyes,Hilario Medina,MICHELADA x2,8,0,8,Punto de Venta,Pagado
—,3fa821c6,01/12/2026 10:24 PM,ESTEFANY,Joelysmar Reyes,Zulay Quintero,MARGARITA BLUE x1,4.5,0,4.5,"Biopago, Cashea",Pagado
—,44516c69,01/12/2026 09:03 PM,Lalo pereira,Joelysmar Reyes,Hilario Medina,BALDE DE CERVEZA ZULIA/POLAR x1,12,0,12,"Cashea, Pago Móvil",Pagado
—,d70c18da,01/12/2026 08:28 PM,Yaritza Suárez,Diego Luzardo,Hilario Medina,BALDE DE CERVEZA ZULIA/POLAR x1,12,0,12,"Biopago, Cashea",Pagado
—,fcafe753,01/12/2026 07:22 PM,Egli,Diego Luzardo,Kleiber Dales,"MOJITO CUBANO x1, PIÑA COLADA x1",9,0,9,Punto de Venta,Pagado
—,69d44a54,01/12/2026 07:20 PM,JHONATAN,Benito,—,BALDE DE CERVEZA ZULIA/POLAR x1,12,0,12,Pago Móvil,Pagado
—,1b321c85,01/12/2026 06:48 PM,Levi Quintero,Diego Luzardo,—,CERVEZA ZULIA/POLAR x2,3,0,3,Punto de Venta,Pagado
—,900a7de9,01/12/2026 06:46 PM,Levi Quintero,Diego Luzardo,Kleiber Dales,CERVEZA ZULIA/POLAR x2,3,0,3,Punto de Venta,Pagado
—,99705daa,01/12/2026 06:46 PM,Levi Quintero,Diego Luzardo,Kleiber Dales,CERVEZA ZULIA/POLAR x2,3,0,3,Punto de Venta,Pagado
—,32e6fa04,01/12/2026 05:32 PM,JHANATAN,Diego Luzardo,—,BALDE DE CERVEZA ZULIA/POLAR x1,12,0,12,Pago Móvil,Pagado
TOTALES,,,,,,48 registros (Cat: BARRA),505.8,0,505.8,,''';

      final resultado = parser.parsearCsvTexto(
        nombreArchivo: 'DETALLE_VENTAS_20261207.csv',
        contenidoCsv: csvReal,
        catalogo: catalogoBase,
      );

      expect(resultado.totalFilas, 48);
      expect(resultado.ventasConError, isEmpty);
      expect(resultado.productosSinMapear, isEmpty);
      expect(resultado.ventasAnuladas, isEmpty);
      expect(resultado.ventasDuplicadas, isEmpty);
      expect(resultado.ventasImportables.length, 48);
      expect(resultado.montoTotalValido, closeTo(505.8, 0.001));
      expect(resultado.montoImportable, closeTo(505.8, 0.001));

      // Fila 1: guion largo '—' limpiado en numeroOrden y mesero, diaSemana y createdAtIso
      final fila1 = resultado.ventas[0];
      expect(fila1.numeroTicket, 'POS-c48b5855');
      expect(fila1.numeroOrden, '');
      expect(fila1.mesero, '');
      expect(fila1.diaSemana, 'Lunes');
      expect(fila1.createdAtIso, '2026-12-07T13:20:00-04:00');
      final rpc1 = fila1.toRpcJson();
      expect(rpc1['dia_semana'], 'Lunes');
      expect(rpc1['created_at'], '2026-12-07T13:20:00-04:00');
      expect((rpc1['notas'] as String).contains('—'), isFalse);

      // Fila 16 y 21: PELUCHE en crédito -> T_PELUCHE
      expect(resultado.ventas[15].canalCodigo, 'T_PELUCHE');
      expect(resultado.ventas[20].canalCodigo, 'T_PELUCHE');

      // Fila 22: VZLA NORBIS (Bs) -> TRANSFERENCIA
      expect(resultado.ventas[21].metodoPago, 'TRANSFERENCIA');

      // Fila 27: 2x Balde + 2x Promo Cócteles 2x1 con factor 0.5x en promos
      final fila27 = resultado.ventas[26];
      expect(fila27.total, 34.0);
      expect(fila27.items.length, 5);
      expect(fila27.items[0].totalLinea, greaterThan(11.0));
      expect(fila27.items[1].totalLinea, greaterThan(11.0));
      expect(fila27.items[2].esPromocion, isTrue);
      expect(fila27.items[3].esPromocion, isTrue);
      expect(fila27.items[4].esPromocion, isTrue);
      expect(
        fila27.items.fold(0.0, (s, i) => s + i.totalLinea),
        closeTo(34.0, 0.001),
      );

      // Fila 33: LATA CERVEZA -> CERVEZA ZULIA LATA
      final fila33 = resultado.ventas[32];
      expect(fila33.items[0].productoId, 'prod-zulia-polar');
      expect(fila33.items[1].productoId, 'prod-zulia-lata');
      expect(
        fila33.items.fold(0.0, (s, i) => s + i.totalLinea),
        closeTo(3.5, 0.001),
      );

      // Fila 37: AGUA NEVADA 1.5L -> Agua nevada 1.5L
      expect(resultado.ventas[36].items.first.productoId, 'prod-agua-nevada');
    });

    test('detecta personal adicional (JOELYSMAR, KLEIBER, DIEGO, VLADIMIR) en crédito como T_TRABAJADORES', () {
      const csv =
          'numero_orden,numero_documento,fecha_hora,cliente,cajero,mesero,productos,subtotal,descuento,total,metodos_pago,estado\n'
          '—,staff1,06/12/2026 08:00 PM,Joelysmar,Ana,Hilario,CERVEZA ZULIA/POLAR x1,1.5,0,1.5,Crédito,Crédito\n'
          '—,staff2,06/12/2026 08:05 PM,Kleiber Dales,Ana,Hilario,CERVEZA ZULIA/POLAR x1,1.5,0,1.5,Crédito,Crédito\n'
          '—,staff3,06/12/2026 08:10 PM,Diego Luzardo,Ana,Hilario,CERVEZA ZULIA/POLAR x1,1.5,0,1.5,Crédito,Crédito\n'
          '—,staff4,06/12/2026 08:15 PM,Vladimir,Ana,Hilario,CERVEZA ZULIA/POLAR x1,1.5,0,1.5,Crédito,Crédito\n';

      final resultado = parser.parsearCsvTexto(
        nombreArchivo: 'personal_credito.csv',
        contenidoCsv: csv,
        catalogo: catalogoBase,
      );

      expect(resultado.ventasImportables.length, 4);
      for (final v in resultado.ventasImportables) {
        expect(v.metodoPago, 'CREDITO');
        expect(v.canalCodigo, 'T_TRABAJADORES');
      }
    });
  });

  group('Modelos y validaciones de servicios de importación y dashboard', () {
    test('CajaImportResult.fromJson parsea respuesta completa de RPC', () {
      final res = CajaImportResult.fromJson(<String, dynamic>{
        'success': true,
        'mensaje':
            'Importación completada: 2 importadas, 1 duplicadas omitidas',
        'total_recibidas': 3,
        'importadas': 2,
        'omitidas_duplicadas': 1,
        'monto_importado': '15.50',
        'tickets_importados': ['POS-001', 'POS-002'],
        'tickets_omitidos': ['POS-003'],
      });

      expect(res.success, isTrue);
      expect(res.totalRecibidas, 3);
      expect(res.importadas, 2);
      expect(res.omitidasDuplicadas, 1);
      expect(res.montoImportado, 15.5);
      expect(res.ticketsImportados, ['POS-001', 'POS-002']);
      expect(res.ticketsOmitidos, ['POS-003']);
    });

    test(
      'ProductoCatalogoItem.fromJson y RegistroDiferenciaResult.fromJson',
      () {
        final prod = ProductoCatalogoItem.fromJson(<String, dynamic>{
          'id': 'p-1',
          'nombre': 'CERVEZA ZULIA',
          'categoria': 'Cervezas',
          'precio': '1.20',
          'factor_unidades': '1',
          'activo': true,
        });
        expect(prod.id, 'p-1');
        expect(prod.nombre, 'CERVEZA ZULIA');
        expect(prod.precio, 1.2);
        expect(prod.factorUnidades, 1.0);
        expect(prod.activo, isTrue);

        final dif = RegistroDiferenciaResult.fromJson(<String, dynamic>{
          'success': true,
          'mensaje': 'Diferencia de caja registrada exitosamente',
          'diferencia_id': 'dif-1',
          'detalle': <String, dynamic>{
            'fecha': '2026-12-06',
            'mesero': 'ZULAY',
            'cliente': 'MESA 3',
            'producto': 'CERVEZA ZULIA',
            'cant_caja': 0,
            'cant_barra': 2,
            'diferencia_unidades': 2,
            'total_diferencia': 2.4,
          },
        });
        expect(dif.success, isTrue);
        expect(dif.diferenciaId, 'dif-1');
        expect(dif.detalle, isNotNull);
        expect(dif.detalle!.producto, 'CERVEZA ZULIA');
        expect(dif.detalle!.diferenciaUnidades, 2.0);
        expect(dif.detalle!.totalDiferencia, 2.4);
      },
    );

    test(
      'Validaciones previas de CajaImportService y DashboardService',
      () async {
        final importService = CajaImportService();
        await expectLater(
          importService.importarVentasCaja(
            nombreArchivo: 'vacio.csv',
            ventas: const <CajaVentaParseada>[],
          ),
          throwsArgumentError,
        );

        final dashboardService = DashboardService();
        await expectLater(
          dashboardService.registrarDiferenciaVenta(
            fecha: DateTime(2026, 12, 6),
            productoId: '   ',
            cantBarra: 2,
          ),
          throwsArgumentError,
        );
        await expectLater(
          dashboardService.registrarDiferenciaVenta(
            fecha: DateTime(2026, 12, 6),
            productoId: 'prod-1',
            cantBarra: 2,
            cantCaja: 2,
          ),
          throwsArgumentError,
        );
        await expectLater(
          dashboardService.registrarDiferenciaVenta(
            fecha: DateTime(2026, 12, 6),
            productoId: 'prod-1',
            cantBarra: -1,
            cantCaja: 0,
          ),
          throwsArgumentError,
        );
      },
    );
  });
}

Uint8List _construirXlsxPrueba() {
  final archive = Archive();

  // Serial Excel aproximado para 2026-12-06 19:30:00
  const serialFecha =
      46362.8125; // días desde 1899-12-30: 2026-12-06 19:30:00 UTC

  const workbookXml = '''<?xml version="1.0" encoding="UTF-8"?>
<workbook xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main"
          xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships">
  <sheets>
    <sheet name="Ventas" sheetId="1" r:id="rId1"/>
  </sheets>
</workbook>''';

  const relsXml = '''<?xml version="1.0" encoding="UTF-8"?>
<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">
  <Relationship Id="rId1"
                Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/worksheet"
                Target="worksheets/sheet1.xml"/>
</Relationships>''';

  const sharedStringsXml = '''<?xml version="1.0" encoding="UTF-8"?>
<sst xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" count="4" uniqueCount="4">
  <si><t>numero_orden</t></si>
  <si><t>numero_documento</t></si>
  <si><t>Cliente Excel</t></si>
  <si><t>Pago Móvil</t></si>
</sst>''';

  const stylesXml = '''<?xml version="1.0" encoding="UTF-8"?>
<styleSheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">
  <cellXfs count="2">
    <xf numFmtId="0"/>
    <xf numFmtId="22"/>
  </cellXfs>
</styleSheet>''';

  final sheetXml =
      '''<?xml version="1.0" encoding="UTF-8"?>
<worksheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">
  <sheetData>
    <row r="1">
      <c r="A1" t="s"><v>0</v></c>
      <c r="B1" t="s"><v>1</v></c>
      <c r="C1" t="inlineStr"><is><t>fecha_hora</t></is></c>
      <c r="D1" t="inlineStr"><is><t>cliente</t></is></c>
      <c r="E1" t="inlineStr"><is><t>cajero</t></is></c>
      <c r="F1" t="inlineStr"><is><t>mesero</t></is></c>
      <c r="G1" t="inlineStr"><is><t>productos</t></is></c>
      <c r="H1" t="inlineStr"><is><t>subtotal</t></is></c>
      <c r="I1" t="inlineStr"><is><t>descuento</t></is></c>
      <c r="J1" t="inlineStr"><is><t>total</t></is></c>
      <c r="K1" t="inlineStr"><is><t>metodos_pago</t></is></c>
      <c r="L1" t="inlineStr"><is><t>estado</t></is></c>
    </row>
    <row r="2">
      <c r="A2"><v>777</v></c>
      <c r="B2" t="str"><v>00000777</v></c>
      <c r="C2" s="1"><v>$serialFecha</v></c>
      <c r="D2" t="s"><v>2</v></c>
      <c r="E2" t="inlineStr"><is><t>Ana</t></is></c>
      <c r="F2" t="inlineStr"><is><t>Zulay</t></is></c>
      <c r="G2" t="inlineStr"><is><t>1x PIÑA COLADA, 1x Agua nevada 1.5L</t></is></c>
      <c r="H2"><v>6.8</v></c>
      <c r="I2"><v>0</v></c>
      <c r="J2"><v>6.8</v></c>
      <c r="K2" t="s"><v>3</v></c>
      <c r="L2" t="inlineStr"><is><t>Cerrada</t></is></c>
    </row>
  </sheetData>
</worksheet>''';

  archive.addFile(ArchiveFile.string('xl/workbook.xml', workbookXml));
  archive.addFile(ArchiveFile.string('xl/_rels/workbook.xml.rels', relsXml));
  archive.addFile(ArchiveFile.string('xl/sharedStrings.xml', sharedStringsXml));
  archive.addFile(ArchiveFile.string('xl/styles.xml', stylesXml));
  archive.addFile(ArchiveFile.string('xl/worksheets/sheet1.xml', sheetXml));

  return Uint8List.fromList(ZipEncoder().encode(archive));
}

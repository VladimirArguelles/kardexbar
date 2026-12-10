import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kardexbar/core/theme/app_theme.dart';
import 'package:kardexbar/features/comandas/models/caja_import_model.dart';
import 'package:kardexbar/features/comandas/widgets/importar_caja_dialog.dart';
import 'package:kardexbar/features/dashboard/models/dashboard_analytics_model.dart';
import 'package:kardexbar/features/dashboard/widgets/diferencias_detalle_dialog.dart';

void main() {
  final catalogoImportBase = <CatalogoProductoImport>[
    const CatalogoProductoImport(
      id: 'prod-pina-colada',
      nombre: 'PIÑA COLADA',
      categoria: 'Cocteles',
      precio: 5.0,
      precioReferenciaBarra: 5.0,
    ),
    const CatalogoProductoImport(
      id: 'prod-zulia',
      nombre: 'CERVEZA ZULIA',
      categoria: 'Cervezas',
      precio: 1.5,
      precioReferenciaBarra: 1.5,
    ),
    const CatalogoProductoImport(
      id: 'prod-agua-nevada',
      nombre: 'Agua nevada 1.5L',
      categoria: 'Otros',
      precio: 1.8,
    ),
  ];

  final productosCatalogoDashboard = <ProductoCatalogoItem>[
    const ProductoCatalogoItem(
      id: 'prod-zulia',
      nombre: 'CERVEZA ZULIA',
      categoria: 'Cervezas',
      precio: 1.5,
    ),
    const ProductoCatalogoItem(
      id: 'prod-pina-colada',
      nombre: 'PIÑA COLADA',
      categoria: 'Cocteles',
      precio: 5.0,
    ),
  ];

  group('ImportarCajaDialog', () {
    testWidgets(
      'pega CSV con filas válidas/duplicadas/anuladas/sin mapear, remapea producto y retorna CajaImportResult',
      (tester) async {
        tester.view.physicalSize = const Size(1280, 900);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        CajaImportResult? resultadoRecibido;
        String? archivoEnviado;
        List<CajaVentaParseada>? ventasEnviadas;

        const csvMuestra =
            'numero_orden,numero_documento,fecha_hora,cliente,cajero,mesero,productos,subtotal,descuento,total,metodos_pago,estado\n'
            '1001,00000101,06/12/2026 07:45 PM,Carlos,Ana,Ilario,"1x PIÑA COLADA",5.00,0.00,5.00,Pago Móvil,Pagado\n'
            '1002,00000102,06/12/2026 08:00 PM,Luis,Ana,Ilario,"1x PIÑA COLADA",5.00,0.00,5.00,Efectivo USD,Anulado\n'
            '1003,00000103,06/12/2026 08:15 PM,Maria,Ana,Ilario,"1x PIÑA COLADA",5.00,0.00,5.00,Zelle,Pagado\n'
            '1004,00000104,06/12/2026 08:30 PM,Elena,Ana,Zulay,"1x Coctel Especial X",6.00,0.00,6.00,Punto de Venta,Pagado\n';

        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.darkTheme,
            home: Scaffold(
              body: Builder(
                builder: (context) => Center(
                  child: ElevatedButton(
                    onPressed: () async {
                      resultadoRecibido = await showDialog<CajaImportResult>(
                        context: context,
                        barrierDismissible: false,
                        builder: (_) => ImportarCajaDialog(
                          onLoadCatalogo: () async => catalogoImportBase,
                          onLoadTicketsExistentes: () async => {'POS-00000103'},
                          onImportarVentas:
                              ({
                                required String nombreArchivo,
                                required List<CajaVentaParseada> ventas,
                              }) async {
                                archivoEnviado = nombreArchivo;
                                ventasEnviadas = ventas;
                                return CajaImportResult(
                                  success: true,
                                  mensaje:
                                      'Importación completada: 2 importadas',
                                  totalRecibidas: ventas.length,
                                  importadas: ventas.length,
                                  omitidasDuplicadas: 0,
                                  montoImportado: ventas.fold(
                                    0.0,
                                    (s, v) => s + v.total,
                                  ),
                                  ticketsImportados: ventas
                                      .map((v) => v.numeroTicket)
                                      .toList(),
                                  ticketsOmitidos: const <String>[],
                                );
                              },
                        ),
                      );
                    },
                    child: const Text('Abrir Importador'),
                  ),
                ),
              ),
            ),
          ),
        );

        await tester.tap(find.text('Abrir Importador'));
        await tester.pumpAndSettle();

        expect(find.text('Importar Ventas de Caja'), findsOneWidget);

        // Cambiar a modo "Pegar texto CSV"
        await tester.tap(find.text('Pegar texto CSV'));
        await tester.pumpAndSettle();

        // Pegar el CSV en el campo multilínea
        final csvField = find.widgetWithText(
          TextField,
          'Contenido CSV de caja',
        );
        await tester.enterText(csvField, csvMuestra);
        await tester.pump();

        await tester.tap(find.text('Analizar CSV'));
        await tester.pumpAndSettle();

        // Verificar KPIs y sección "Productos sin mapear"
        expect(find.text('Productos sin mapear'), findsOneWidget);
        expect(find.text('Coctel Especial X'), findsOneWidget);
        expect(find.text('POS-00000101'), findsOneWidget);
        expect(find.text('POS-00000102'), findsOneWidget);
        expect(find.text('POS-00000103'), findsOneWidget);
        expect(find.text('POS-00000104'), findsOneWidget);

        // El botón Importar debe estar deshabilitado mientras haya productos sin mapear
        final botonImportarAntes = tester.widget<ButtonStyleButton>(
          find.widgetWithText(ElevatedButton, 'Importar 1 venta'),
        );
        expect(botonImportarAntes.onPressed, isNull);

        // Remapear manualmente "Coctel Especial X" -> "PIÑA COLADA"
        final dropdownSinMapear = find.byKey(
          const ValueKey<String>('unmapped-dropdown-Coctel Especial X'),
        );
        await tester.ensureVisible(dropdownSinMapear);
        await tester.tap(dropdownSinMapear);
        await tester.pumpAndSettle();

        await tester.tap(find.textContaining('PIÑA COLADA').last);
        await tester.pumpAndSettle();

        // Ya no debe haber productos sin mapear y ahora son 2 importables
        expect(find.text('Productos sin mapear'), findsNothing);
        final botonImportarDespues = tester.widget<ButtonStyleButton>(
          find.widgetWithText(ElevatedButton, 'Importar 2 ventas'),
        );
        expect(botonImportarDespues.onPressed, isNotNull);

        // Ejecutar importación
        await tester.ensureVisible(find.text('Importar 2 ventas'));
        await tester.tap(find.text('Importar 2 ventas'));
        await tester.pumpAndSettle();

        expect(archivoEnviado, 'ventas_caja_pegadas.csv');
        expect(ventasEnviadas, isNotNull);
        expect(ventasEnviadas!.length, 2);
        expect(ventasEnviadas!.map((v) => v.numeroTicket).toList(), [
          'POS-00000101',
          'POS-00000104',
        ]);
        expect(resultadoRecibido, isNotNull);
        expect(resultadoRecibido!.importadas, 2);
        expect(resultadoRecibido!.montoImportado, closeTo(11.0, 0.001));
      },
    );

    testWidgets(
      'soporta selección de archivo, previene doble envío y muestra error sin cerrar el diálogo',
      (tester) async {
        tester.view.physicalSize = const Size(390, 844);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        var llamadasImportar = 0;
        final completer = Completer<CajaImportResult>();

        const csvValido =
            'numero_orden,numero_documento,fecha_hora,cliente,cajero,mesero,productos,subtotal,descuento,total,metodos_pago,estado\n'
            '—,c48b5855,07/12/2026 01:20 PM,NERY CUENCAS,Joelysmar Reyes,—,CERVEZA ZULIA x2,3,0,3,Punto de Venta,Pagado\n';

        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.darkTheme,
            home: Scaffold(
              body: ImportarCajaDialog(
                onLoadCatalogo: () async => catalogoImportBase,
                onLoadTicketsExistentes: () async => <String>{},
                onPickArchivo: () async => (
                  nombreArchivo: 'ventas_reales.csv',
                  bytes: Uint8List.fromList(utf8.encode(csvValido)),
                ),
                onImportarVentas:
                    ({
                      required String nombreArchivo,
                      required List<CajaVentaParseada> ventas,
                    }) {
                      llamadasImportar++;
                      return completer.future;
                    },
              ),
            ),
          ),
        );

        await tester.pumpAndSettle();

        await tester.tap(find.text('Seleccionar archivo'));
        await tester.pumpAndSettle();

        expect(find.text('ventas_reales.csv'), findsOneWidget);
        expect(find.text('POS-c48b5855'), findsOneWidget);

        // Primer tap dispara importación
        await tester.tap(find.text('Importar 1 venta'));
        await tester.pump();

        expect(find.text('Importando...'), findsOneWidget);
        expect(llamadasImportar, 1);

        // Segundo tap durante envío queda bloqueado
        await tester.tap(find.text('Importando...'));
        await tester.pump();
        expect(llamadasImportar, 1);

        // Simular fallo de backend: no cierra diálogo y muestra error visible
        completer.completeError(StateError('Error de conexión con Supabase'));
        await tester.pumpAndSettle();

        expect(find.text('Importar Ventas de Caja'), findsOneWidget);
        expect(find.text('Error de conexión con Supabase'), findsOneWidget);
        expect(find.text('Importar 1 venta'), findsOneWidget);
      },
    );

    testWidgets(
      'muestra error de carga inicial y permite reintentar exitosamente',
      (tester) async {
        var intento = 0;

        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.darkTheme,
            home: Scaffold(
              body: ImportarCajaDialog(
                onLoadCatalogo: () async {
                  intento++;
                  if (intento == 1) {
                    throw StateError('Fallo temporal de red');
                  }
                  return catalogoImportBase;
                },
                onLoadTicketsExistentes: () async => <String>{},
              ),
            ),
          ),
        );

        await tester.pumpAndSettle();

        expect(
          find.text('No se pudieron cargar los datos de importación'),
          findsOneWidget,
        );
        expect(find.text('Fallo temporal de red'), findsOneWidget);

        await tester.tap(find.text('Reintentar'));
        await tester.pumpAndSettle();

        expect(find.text('Seleccionar archivo'), findsOneWidget);
      },
    );
  });

  group('DiferenciasDetalleDialog y RegistrarDiferenciaVentaDialog', () {
    testWidgets(
      'muestra icono +, abre RegistrarDiferenciaVentaDialog, registra diferencia y actualiza tabla y dashboard',
      (tester) async {
        tester.view.physicalSize = const Size(1280, 900);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        var recargasDashboard = 0;
        DateTime? fechaEnviada;
        String? productoEnviado;
        double? cantBarraEnviada;
        double? cantCajaEnviada;
        double? precioEnviado;
        String? meseroEnviado;
        String? clienteEnviado;
        String? obsEnviada;

        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.darkTheme,
            home: Scaffold(
              body: DiferenciasDetalleDialog(
                meseroSeleccionado: 'ZULAY',
                totalDiferencias: 5.0,
                meserosDisponibles: const ['ILARIO MEDINA', 'ZULAY'],
                fechaReferencia: DateTime(2026, 12, 7),
                detalle: const [
                  DiferenciaDetalle(
                    fecha: '2026-12-06',
                    mesero: 'ZULAY',
                    cliente: 'MESA 1',
                    producto: 'PIÑA COLADA',
                    cantCaja: 0,
                    cantBarra: 1,
                    diferenciaUnidades: 1,
                    totalDiferencia: 5.0,
                  ),
                ],
                onDiferenciaRegistrada: () => recargasDashboard++,
                onLoadProductos: () async => productosCatalogoDashboard,
                onRegistrarDiferencia:
                    ({
                      required DateTime fecha,
                      required String productoId,
                      required double cantBarra,
                      double cantCaja = 0,
                      double? precioUnitario,
                      String? mesero,
                      String? cliente,
                      String? observacion,
                    }) async {
                      fechaEnviada = fecha;
                      productoEnviado = productoId;
                      cantBarraEnviada = cantBarra;
                      cantCajaEnviada = cantCaja;
                      precioEnviado = precioUnitario;
                      meseroEnviado = mesero;
                      clienteEnviado = cliente;
                      obsEnviada = observacion;

                      final diff = cantBarra - cantCaja;
                      final total = diff * (precioUnitario ?? 0.0);
                      return RegistroDiferenciaResult(
                        success: true,
                        mensaje: 'Diferencia de caja registrada exitosamente',
                        diferenciaId: 'dif-99',
                        detalle: DiferenciaDetalle(
                          fecha: '2026-12-07',
                          mesero: mesero ?? 'MESERO/CAJERO',
                          cliente: cliente ?? 'CLIENTE BARRA',
                          producto: 'CERVEZA ZULIA',
                          cantCaja: cantCaja,
                          cantBarra: cantBarra,
                          diferenciaUnidades: diff,
                          totalDiferencia: total,
                        ),
                      );
                    },
              ),
            ),
          ),
        );

        await tester.pumpAndSettle();

        expect(find.text('Filtro: ZULAY • Total: \$5.00'), findsOneWidget);

        final botonAgregar = find.byTooltip(
          'Registrar venta no registrada por caja',
        );
        expect(botonAgregar, findsOneWidget);

        await tester.tap(botonAgregar);
        await tester.pumpAndSettle();

        expect(find.text('Registrar Venta / Diferencia'), findsOneWidget);
        expect(find.text('Buscar producto (opcional)'), findsNothing);

        // Validar sin producto seleccionado
        await tester.tap(find.text('Guardar diferencia'));
        await tester.pumpAndSettle();
        expect(
          find.text('Selecciona un producto del catálogo'),
          findsOneWidget,
        );

        // Seleccionar CERVEZA ZULIA -> autocompleta precio 1.50
        final dropdownProducto = find.widgetWithText(
          DropdownButtonFormField<ProductoCatalogoItem>,
          'Producto *',
        );
        await tester.tap(dropdownProducto);
        await tester.pumpAndSettle();
        await tester.tap(find.textContaining('CERVEZA ZULIA').last);
        await tester.pumpAndSettle();

        expect(find.text('1.50'), findsOneWidget);

        // Ingresar Cantidad Barra = 2, Cliente = Mesa 7, Observación
        await tester.enterText(
          find.widgetWithText(TextFormField, 'Cantidad Barra *'),
          '2',
        );
        await tester.enterText(
          find.widgetWithText(TextFormField, 'Cliente (opcional)'),
          'Mesa 7',
        );
        await tester.enterText(
          find.widgetWithText(TextFormField, 'Observación (opcional)'),
          'Venta no registrada en caja',
        );
        await tester.pumpAndSettle();

        // Previsualización dinámica: +2 uds. y $3.00
        expect(find.text('+2 uds.'), findsOneWidget);
        expect(find.text('\$3.00'), findsOneWidget);

        // Guardar diferencia
        await tester.tap(find.text('Guardar diferencia'));
        await tester.pumpAndSettle();

        expect(fechaEnviada, DateTime(2026, 12, 7));
        expect(productoEnviado, 'prod-zulia');
        expect(cantBarraEnviada, 2.0);
        expect(cantCajaEnviada, 0.0);
        expect(precioEnviado, 1.5);
        expect(meseroEnviado, 'ZULAY');
        expect(clienteEnviado, 'Mesa 7');
        expect(obsEnviada, 'Venta no registrada en caja');

        // Tabla y total del diálogo padre actualizados inmediatamente
        expect(find.text('Filtro: ZULAY • Total: \$8.00'), findsOneWidget);
        expect(find.text('CERVEZA ZULIA'), findsOneWidget);
        expect(find.text('Mesa 7'), findsOneWidget);
        expect(recargasDashboard, 1);
      },
    );

    testWidgets(
      'valida que Cant. Barra != Cant. Caja y mantiene diálogo abierto ante fallo de RPC',
      (tester) async {
        tester.view.physicalSize = const Size(1024, 820);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        var intentosGuardar = 0;

        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.darkTheme,
            home: Scaffold(
              body: RegistrarDiferenciaVentaDialog(
                onLoadProductos: () async => productosCatalogoDashboard,
                onRegistrarDiferencia:
                    ({
                      required DateTime fecha,
                      required String productoId,
                      required double cantBarra,
                      double cantCaja = 0,
                      double? precioUnitario,
                      String? mesero,
                      String? cliente,
                      String? observacion,
                    }) async {
                      intentosGuardar++;
                      throw StateError('No autorizado para auditoría');
                    },
              ),
            ),
          ),
        );

        await tester.pumpAndSettle();

        await tester.tap(
          find.widgetWithText(
            DropdownButtonFormField<ProductoCatalogoItem>,
            'Producto *',
          ),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.textContaining('PIÑA COLADA').last);
        await tester.pumpAndSettle();

        // Caso inválido: Cant. Barra == Cant. Caja == 2
        await tester.enterText(
          find.widgetWithText(TextFormField, 'Cantidad Barra *'),
          '2',
        );
        await tester.enterText(
          find.widgetWithText(TextFormField, 'Cantidad Caja *'),
          '2',
        );
        await tester.tap(find.text('Guardar diferencia'));
        await tester.pumpAndSettle();

        expect(find.text('Debe diferir de Caja'), findsOneWidget);
        expect(intentosGuardar, 0);

        // Caso válido pero RPC falla: error inline y diálogo permanece abierto
        await tester.enterText(
          find.widgetWithText(TextFormField, 'Cantidad Caja *'),
          '0',
        );
        await tester.tap(find.text('Guardar diferencia'));
        await tester.pumpAndSettle();

        expect(intentosGuardar, 1);
        expect(find.text('No autorizado para auditoría'), findsOneWidget);
        expect(find.text('Registrar Venta / Diferencia'), findsOneWidget);
      },
    );
  });
}

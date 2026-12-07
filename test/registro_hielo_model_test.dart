import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kardexbar/core/theme/app_theme.dart';
import 'package:kardexbar/features/hielo/models/registro_hielo_model.dart';
import 'package:kardexbar/features/hielo/services/hielo_service.dart';
import 'package:kardexbar/features/hielo/widgets/hielo_widgets.dart';
import 'package:kardexbar/features/inventario/models/insumo_model.dart';

void main() {
  group('RegistroHielo.fromJson', () {
    test('parsea correctamente valores numéricos, fecha y corte cancelado', () {
      final json = <String, dynamic>{
        'id': 'reg-1',
        'fecha': '2026-11-28',
        'orden_registro': 1,
        'hielo_sede_1': 7,
        'hielo_sede_2': 2.5,
        'agua_sede_2': 0,
        'bolsas_canceladas': 52,
        'observaciones': 'Cancelado (52 bolsas)',
        'total_dia': 9.5,
      };

      final registro = RegistroHielo.fromJson(json);

      expect(registro.id, 'reg-1');
      expect(registro.fecha, DateTime(2026, 11, 28));
      expect(registro.fechaIso, '2026-11-28');
      expect(registro.ordenRegistro, 1);
      expect(registro.hieloSede1, 7.0);
      expect(registro.hieloSede2, 2.5);
      expect(registro.totalDia, 9.5);
      expect(registro.bolsasCanceladas, 52.0);
      expect(registro.tieneCorteCancelado, isTrue);
      expect(registro.observaciones, 'Cancelado (52 bolsas)');
    });

    test('parsea decimales y enteros recibidos como String', () {
      final json = <String, dynamic>{
        'id': 'reg-2',
        'fecha': '2026-08-20',
        'orden_registro': '2',
        'hielo_sede_1': ' 10.00 ',
        'hielo_sede_2': '3,5',
        'agua_sede_2': '0.00',
        'bolsas_canceladas': '40.00',
        'observaciones': '  Continuación página 3  ',
      };

      final registro = RegistroHielo.fromJson(json);

      expect(registro.ordenRegistro, 2);
      expect(registro.hieloSede1, 10.0);
      expect(registro.hieloSede2, 3.5);
      expect(registro.totalDia, 13.5);
      expect(registro.bolsasCanceladas, 40.0);
      expect(registro.observaciones, 'Continuación página 3');
    });

    test('maneja campos nulos y vacíos sin lanzar excepciones', () {
      final registro = RegistroHielo.fromJson(<String, dynamic>{
        'id': null,
        'fecha': '',
        'orden_registro': null,
        'hielo_sede_1': null,
        'hielo_sede_2': '',
        'bolsas_canceladas': '',
        'observaciones': '   ',
      });

      expect(registro.id, '');
      expect(registro.fecha, DateTime(1970, 1, 1));
      expect(registro.ordenRegistro, 1);
      expect(registro.hieloSede1, 0.0);
      expect(registro.hieloSede2, 0.0);
      expect(registro.totalDia, 0.0);
      expect(registro.bolsasCanceladas, isNull);
      expect(registro.tieneCorteCancelado, isFalse);
      expect(registro.observaciones, isNull);
    });

    test('rechaza fechas calendario inválidas usando fallback seguro', () {
      final registro = RegistroHielo.fromJson(<String, dynamic>{
        'id': 'reg-bad-date',
        'fecha': '2026-02-31',
      });

      expect(registro.fecha, DateTime(1970, 1, 1));
    });
  });

  group('ResumenRegistroHielo.fromJson', () {
    test('parsea el resumen completo del período histórico', () {
      final json = <String, dynamic>{
        'fecha_min': '2026-07-01',
        'fecha_max': '2026-11-28',
        'total_sede_1': 759,
        'total_sede_2': 153,
        'total_general': 912,
        'total_canceladas': 907,
        'total_registros': 146,
      };

      final resumen = ResumenRegistroHielo.fromJson(json);

      expect(resumen.fechaMin, DateTime(2026, 7, 1));
      expect(resumen.fechaMax, DateTime(2026, 11, 28));
      expect(resumen.totalSede1, 759.0);
      expect(resumen.totalSede2, 153.0);
      expect(resumen.totalGeneral, 912.0);
      expect(resumen.totalCanceladas, 907.0);
      expect(resumen.totalRegistros, 146);
    });

    test('parsea strings numéricos y decimales correctamente', () {
      final resumen = ResumenRegistroHielo.fromJson(<String, dynamic>{
        'fecha_min': '2026-08-01',
        'fecha_max': '2026-08-31',
        'total_sede_1': '155.50',
        'total_sede_2': '19',
        'total_general': '174.50',
        'total_canceladas': '205.00',
        'total_registros': '31',
      });

      expect(resumen.totalSede1, 155.5);
      expect(resumen.totalSede2, 19.0);
      expect(resumen.totalGeneral, 174.5);
      expect(resumen.totalCanceladas, 205.0);
      expect(resumen.totalRegistros, 31);
    });

    test('maneja mapa vacío y campos nulos sin lanzar excepciones', () {
      final resumen = ResumenRegistroHielo.fromJson(<String, dynamic>{});

      expect(resumen.fechaMin, isNull);
      expect(resumen.fechaMax, isNull);
      expect(resumen.totalSede1, 0.0);
      expect(resumen.totalSede2, 0.0);
      expect(resumen.totalGeneral, 0.0);
      expect(resumen.totalCanceladas, 0.0);
      expect(resumen.totalRegistros, 0);
    });
  });

  group('CompraHieloResult.fromJson', () {
    test('parsea respuesta válida de registrar_compra_hielo', () {
      final result = CompraHieloResult.fromJson(<String, dynamic>{
        'success': true,
        'mensaje': 'Compra de hielo registrada exitosamente',
        'registro_id': 'uuid-123',
        'fecha': '2026-11-29',
        'orden_registro': 1,
        'sede_codigo': 'SEDE_1',
        'sede_id': 'sede-1',
        'insumo_id': 'insumo-1',
        'cantidad': '10.00',
        'bolsas_canceladas': null,
        'stock_actual': 22.0,
      });

      expect(result.success, isTrue);
      expect(result.registroId, 'uuid-123');
      expect(result.fecha, DateTime(2026, 11, 29));
      expect(result.sedeCodigo, 'SEDE_1');
      expect(result.cantidad, 10.0);
      expect(result.bolsasCanceladas, isNull);
      expect(result.stockActual, 22.0);
    });
  });

  group('EdicionRegistroHieloResult.fromJson', () {
    test(
      'parsea respuesta completa de editar_registro_hielo con ajuste de stock',
      () {
        final result = EdicionRegistroHieloResult.fromJson(<String, dynamic>{
          'success': true,
          'mensaje': 'Registro de hielo actualizado exitosamente',
          'registro_id': 'uuid-edit-1',
          'fecha': '2026-12-01',
          'orden_registro': 2,
          'hielo_sede_1': 8,
          'hielo_sede_2': 4.5,
          'total_dia': 12.5,
          'bolsas_canceladas': 20,
          'observaciones': 'Ajuste por conteo físico',
          'stock_ajustado': true,
          'stock_sede_1': 18.0,
          'stock_sede_2': 9.5,
        });

        expect(result.success, isTrue);
        expect(result.mensaje, 'Registro de hielo actualizado exitosamente');
        expect(result.registroId, 'uuid-edit-1');
        expect(result.fecha, DateTime(2026, 12, 1));
        expect(result.ordenRegistro, 2);
        expect(result.hieloSede1, 8.0);
        expect(result.hieloSede2, 4.5);
        expect(result.totalDia, 12.5);
        expect(result.bolsasCanceladas, 20.0);
        expect(result.observaciones, 'Ajuste por conteo físico');
        expect(result.stockAjustado, isTrue);
        expect(result.stockSede1, 18.0);
        expect(result.stockSede2, 9.5);
      },
    );

    test('parsea strings numéricos y stocks nulos en registro histórico sin kardex', () {
      final result = EdicionRegistroHieloResult.fromJson(<String, dynamic>{
        'success': true,
        'mensaje': 'Registro de hielo actualizado exitosamente',
        'registro_id': 'uuid-hist-1',
        'fecha': '2026-07-15',
        'orden_registro': '3',
        'hielo_sede_1': '6.00',
        'hielo_sede_2': '2,5',
        'bolsas_canceladas': '15.00',
        'observaciones': '  Corrección histórica  ',
        'stock_ajustado': false,
        'stock_sede_1': null,
        'stock_sede_2': '',
      });

      expect(result.success, isTrue);
      expect(result.fecha, DateTime(2026, 7, 15));
      expect(result.ordenRegistro, 3);
      expect(result.hieloSede1, 6.0);
      expect(result.hieloSede2, 2.5);
      expect(result.totalDia, 8.5);
      expect(result.bolsasCanceladas, 15.0);
      expect(result.observaciones, 'Corrección histórica');
      expect(result.stockAjustado, isFalse);
      expect(result.stockSede1, isNull);
      expect(result.stockSede2, isNull);
    });

    test('maneja mapa vacío y campos nulos con valores seguros', () {
      final result = EdicionRegistroHieloResult.fromJson(<String, dynamic>{
        'success': null,
        'mensaje': null,
        'registro_id': null,
        'fecha': '',
        'orden_registro': null,
        'hielo_sede_1': null,
        'hielo_sede_2': '',
        'total_dia': '  ',
        'bolsas_canceladas': '',
        'observaciones': '   ',
        'stock_ajustado': null,
        'stock_sede_1': null,
        'stock_sede_2': null,
      });

      expect(result.success, isFalse);
      expect(result.mensaje, '');
      expect(result.registroId, '');
      expect(result.fecha, isNull);
      expect(result.ordenRegistro, 1);
      expect(result.hieloSede1, 0.0);
      expect(result.hieloSede2, 0.0);
      expect(result.totalDia, 0.0);
      expect(result.bolsasCanceladas, isNull);
      expect(result.observaciones, isNull);
      expect(result.stockAjustado, isFalse);
      expect(result.stockSede1, isNull);
      expect(result.stockSede2, isNull);
    });
  });

  group('HieloService.editarRegistroHielo validaciones', () {
    final service = HieloService();

    test('rechaza registroId vacío o solo espacios', () async {
      await expectLater(
        service.editarRegistroHielo(
          registroId: '   ',
          hieloSede1: 5,
          hieloSede2: 0,
        ),
        throwsArgumentError,
      );
    });

    test(
      'rechaza cantidades negativas, suma cero o valores no finitos',
      () async {
        await expectLater(
          service.editarRegistroHielo(
            registroId: 'reg-1',
            hieloSede1: -1,
            hieloSede2: 5,
          ),
          throwsArgumentError,
        );
        await expectLater(
          service.editarRegistroHielo(
            registroId: 'reg-1',
            hieloSede1: 5,
            hieloSede2: -0.5,
          ),
          throwsArgumentError,
        );
        await expectLater(
          service.editarRegistroHielo(
            registroId: 'reg-1',
            hieloSede1: 0,
            hieloSede2: 0,
          ),
          throwsArgumentError,
        );
        await expectLater(
          service.editarRegistroHielo(
            registroId: 'reg-1',
            hieloSede1: 0.004,
            hieloSede2: 0,
          ),
          throwsArgumentError,
        );
        await expectLater(
          service.editarRegistroHielo(
            registroId: 'reg-1',
            hieloSede1: double.nan,
            hieloSede2: 2,
          ),
          throwsArgumentError,
        );
        await expectLater(
          service.editarRegistroHielo(
            registroId: 'reg-1',
            hieloSede1: 2,
            hieloSede2: 1,
            bolsasCanceladas: -2,
          ),
          throwsArgumentError,
        );
      },
    );
  });

  group('EliminacionRegistroHieloResult.fromJson', () {
    test('parsea respuesta completa de eliminar_registro_hielo con ajuste de stock', () {
      final result = EliminacionRegistroHieloResult.fromJson(<String, dynamic>{
        'success': true,
        'mensaje': 'Registro de hielo eliminado exitosamente',
        'registro_id': 'uuid-del-1',
        'fecha': '2026-12-03',
        'orden_registro': 2,
        'hielo_sede_1': 6,
        'hielo_sede_2': 4,
        'total_dia': 10,
        'stock_ajustado': true,
        'stock_sede_1': 12.0,
        'stock_sede_2': 5.5,
      });

      expect(result.success, isTrue);
      expect(result.mensaje, 'Registro de hielo eliminado exitosamente');
      expect(result.registroId, 'uuid-del-1');
      expect(result.fecha, DateTime(2026, 12, 3));
      expect(result.ordenRegistro, 2);
      expect(result.hieloSede1, 6.0);
      expect(result.hieloSede2, 4.0);
      expect(result.totalDia, 10.0);
      expect(result.stockAjustado, isTrue);
      expect(result.stockSede1, 12.0);
      expect(result.stockSede2, 5.5);
    });

    test('parsea strings numéricos y stocks nulos en registro histórico sin kardex', () {
      final result = EliminacionRegistroHieloResult.fromJson(<String, dynamic>{
        'success': true,
        'mensaje': 'Registro de hielo eliminado exitosamente',
        'registro_id': 'uuid-hist-del-1',
        'fecha': '2026-08-10',
        'orden_registro': '1',
        'hielo_sede_1': '7.50',
        'hielo_sede_2': '2,5',
        'stock_ajustado': false,
        'stock_sede_1': null,
        'stock_sede_2': '',
      });

      expect(result.success, isTrue);
      expect(result.fecha, DateTime(2026, 8, 10));
      expect(result.ordenRegistro, 1);
      expect(result.hieloSede1, 7.5);
      expect(result.hieloSede2, 2.5);
      expect(result.totalDia, 10.0);
      expect(result.stockAjustado, isFalse);
      expect(result.stockSede1, isNull);
      expect(result.stockSede2, isNull);
    });

    test('maneja mapa vacío y campos nulos con valores seguros', () {
      final result = EliminacionRegistroHieloResult.fromJson(<String, dynamic>{
        'success': null,
        'mensaje': null,
        'registro_id': null,
        'fecha': '',
        'orden_registro': null,
        'hielo_sede_1': null,
        'hielo_sede_2': '',
        'total_dia': '  ',
        'stock_ajustado': null,
        'stock_sede_1': null,
        'stock_sede_2': null,
      });

      expect(result.success, isFalse);
      expect(result.mensaje, '');
      expect(result.registroId, '');
      expect(result.fecha, isNull);
      expect(result.ordenRegistro, 1);
      expect(result.hieloSede1, 0.0);
      expect(result.hieloSede2, 0.0);
      expect(result.totalDia, 0.0);
      expect(result.stockAjustado, isFalse);
      expect(result.stockSede1, isNull);
      expect(result.stockSede2, isNull);
    });
  });

  group('HieloService.eliminarRegistroHielo validaciones', () {
    final service = HieloService();

    test('rechaza registroId vacío o solo espacios', () async {
      await expectLater(
        service.eliminarRegistroHielo(registroId: ''),
        throwsArgumentError,
      );
      await expectLater(
        service.eliminarRegistroHielo(registroId: '   '),
        throwsArgumentError,
      );
    });
  });

  group('Helpers de dominio de Hielo', () {
    test('encontrarBolsaHieloEnStock ignora HIELO en gramos (7000) y elige Bolsa de Hielo', () {
      final insumos = [
        InsumoInventario(
          id: 'hielo-gr',
          sedeId: 'sede-1',
          nombre: 'HIELO',
          unidadMedida: 'gr',
          stockActual: 7000,
          stockMinimo: 500,
          costoUnitario: 0.01,
        ),
        InsumoInventario(
          id: 'bolsa-hielo',
          sedeId: 'sede-1',
          nombre: 'Bolsa de Hielo',
          unidadMedida: 'bolsa_hielo',
          stockActual: 14,
          stockMinimo: 5,
          costoUnitario: 1.5,
        ),
      ];

      final encontrado = encontrarBolsaHieloEnStock(insumos);

      expect(encontrado, isNotNull);
      expect(encontrado!.id, 'bolsa-hielo');
      expect(encontrado.stockActual, 14.0);
    });

    test(
      'encontrarBolsaHieloEnStock retorna null si solo existe HIELO en gr',
      () {
        final insumos = [
          InsumoInventario(
            id: 'hielo-gr',
            sedeId: 'sede-1',
            nombre: 'HIELO',
            unidadMedida: 'gr',
            stockActual: 7000,
            stockMinimo: 500,
            costoUnitario: 0.01,
          ),
        ];

        expect(encontrarBolsaHieloEnStock(insumos), isNull);
      },
    );

    test('resolverRangoPeriodoHielo devuelve rangos exactos de Jul a Nov', () {
      final todo = resolverRangoPeriodoHielo(PeriodoHielo.todo);
      expect(todo.fechaInicio, isNull);
      expect(todo.fechaFin, isNull);

      final julio = resolverRangoPeriodoHielo(PeriodoHielo.julio);
      expect(julio.fechaInicio, DateTime(2026, 7, 1));
      expect(julio.fechaFin, DateTime(2026, 7, 31));

      final nov = resolverRangoPeriodoHielo(PeriodoHielo.noviembre);
      expect(nov.fechaInicio, DateTime(2026, 11, 1));
      expect(nov.fechaFin, DateTime(2026, 11, 30));
    });
  });

  group('Widgets puros de Hielo', () {
    testWidgets(
      'HieloSedeResumenCard muestra total, badge ABASTECIDO, rango y stock en cava',
      (WidgetTester tester) async {
        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.darkTheme,
            home: const Scaffold(
              body: SizedBox(
                width: 240,
                child: HieloSedeResumenCard(
                  titulo: 'Sede Principal',
                  subtitulo: 'Barra Operativa Principal',
                  totalConsumido: 759,
                  rangoFechasLabel: '01/07/2026 - 28/11/2026',
                  stockActualCava: 12,
                  esPrincipal: true,
                ),
              ),
            ),
          ),
        );

        expect(find.text('Sede Principal'), findsOneWidget);
        expect(find.text('ABASTECIDO'), findsOneWidget);
        expect(find.text('759'), findsOneWidget);
        expect(find.text('Bolsas consumidas'), findsOneWidget);
        expect(find.text('01/07/2026 - 28/11/2026'), findsOneWidget);
        expect(find.text('Stock en cava: 12 bolsas'), findsOneWidget);
      },
    );

    testWidgets(
      'HieloResumenPeriodoBanner renderiza resumen sin overflow en pantalla angosta',
      (WidgetTester tester) async {
        const resumen = ResumenRegistroHielo(
          fechaMin: null,
          fechaMax: null,
          totalSede1: 759,
          totalSede2: 153,
          totalGeneral: 912,
          totalCanceladas: 907,
          totalRegistros: 146,
        );

        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.darkTheme,
            home: const Scaffold(
              body: SizedBox(
                width: 320,
                child: HieloResumenPeriodoBanner(resumen: resumen),
              ),
            ),
          ),
        );

        expect(
          find.text('Total: 912 bolsas · Canceladas en cortes: 907'),
          findsOneWidget,
        );
        expect(find.text('146 registros'), findsOneWidget);
      },
    );

    testWidgets(
      'RegistroHieloCard muestra corte cancelado y observaciones cuando existen',
      (WidgetTester tester) async {
        final registro = RegistroHielo(
          id: 'reg-corte',
          fecha: DateTime(2026, 11, 28),
          ordenRegistro: 1,
          hieloSede1: 7,
          hieloSede2: 2,
          bolsasCanceladas: 52,
          observaciones: 'Cancelado (52 bolsas)',
          totalDia: 9,
        );

        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.darkTheme,
            home: Scaffold(body: RegistroHieloCard(registro: registro)),
          ),
        );

        expect(find.text('28/11/2026'), findsOneWidget);
        expect(find.text('Total: 9 bolsas'), findsOneWidget);
        expect(find.text('Sede Principal: 7'), findsOneWidget);
        expect(find.text('Sede Secundaria: 2'), findsOneWidget);
        expect(find.text('Corte cancelado: 52'), findsOneWidget);
        expect(find.text('Cancelado (52 bolsas)'), findsOneWidget);
      },
    );

    testWidgets('HieloPeriodoFilterBar permite seleccionar períodos rápidos', (
      WidgetTester tester,
    ) async {
      PeriodoHielo? seleccionado;

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.darkTheme,
          home: Scaffold(
            body: HieloPeriodoFilterBar(
              periodoActivo: PeriodoHielo.todo,
              onPeriodoChanged: (p) => seleccionado = p,
              onSeleccionarRango: () {},
            ),
          ),
        ),
      );

      await tester.tap(find.text('Ago'));
      await tester.pump();

      expect(seleccionado, PeriodoHielo.agosto);
    });

    testWidgets('HieloErrorCard muestra error y dispara callback Reintentar', (
      WidgetTester tester,
    ) async {
      var reintentos = 0;

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.darkTheme,
          home: Scaffold(
            body: HieloErrorCard(
              mensaje: 'Fallo de red simulado',
              onReintentar: () => reintentos++,
            ),
          ),
        ),
      );

      expect(find.text('Fallo de red simulado'), findsOneWidget);
      await tester.tap(find.text('Reintentar'));
      await tester.pump();

      expect(reintentos, 1);
    });

    testWidgets(
      'HieloKpiGrid renderiza 4 KPIs sin overflow en ancho móvil (360px)',
      (WidgetTester tester) async {
        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.darkTheme,
            home: const Scaffold(
              body: SizedBox(
                width: 360,
                child: HieloKpiGrid(
                  items: [
                    HieloKpiItem(
                      titulo: 'Sede Principal',
                      valor: '759',
                      subtitulo: 'Bolsas en el filtro',
                      icono: Icons.storefront,
                      color: AppTheme.primaryAmber,
                    ),
                    HieloKpiItem(
                      titulo: 'Sede Secundaria',
                      valor: '153',
                      subtitulo: 'Bolsas en el filtro',
                      icono: Icons.warehouse_outlined,
                      color: AppTheme.secondaryCyan,
                    ),
                    HieloKpiItem(
                      titulo: 'Total Período',
                      valor: '912',
                      subtitulo: '146 registros',
                      icono: Icons.ac_unit,
                      color: AppTheme.textPrimary,
                    ),
                    HieloKpiItem(
                      titulo: 'Bolsas Canceladas',
                      valor: '907',
                      subtitulo: 'Acumulado en cortes',
                      icono: Icons.receipt_long,
                      color: AppTheme.successMint,
                    ),
                  ],
                ),
              ),
            ),
          ),
        );

        expect(find.text('759'), findsOneWidget);
        expect(find.text('153'), findsOneWidget);
        expect(find.text('912'), findsOneWidget);
        expect(find.text('907'), findsOneWidget);
      },
    );

    testWidgets(
      'ComprarHieloDialog permite elegir sede y bloquea doble envío mientras guarda',
      (WidgetTester tester) async {
        final completer = Completer<CompraHieloResult>();
        int llamadas = 0;
        String? sedeEnviada;
        double? cantidadEnviada;

        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.darkTheme,
            home: Scaffold(
              body: ComprarHieloDialog(
                onRegistrarCompra:
                    ({
                      required DateTime fecha,
                      required String sedeCodigo,
                      required double cantidad,
                      double? bolsasCanceladas,
                      String? observaciones,
                    }) {
                      llamadas++;
                      sedeEnviada = sedeCodigo;
                      cantidadEnviada = cantidad;
                      return completer.future;
                    },
              ),
            ),
          ),
        );

        await tester.tap(find.text('Sede Secundaria'));
        await tester.pump();

        await tester.enterText(find.byType(TextFormField).first, '8');
        await tester.pump();

        await tester.tap(find.text('REGISTRAR'));
        await tester.pump();

        // Mientras el future sigue pendiente, el botón se deshabilita y no permite doble envío
        expect(llamadas, 1);
        expect(sedeEnviada, 'SEDE_2');
        expect(cantidadEnviada, 8.0);
        expect(find.text('REGISTRAR'), findsNothing);
        expect(find.byType(CircularProgressIndicator), findsOneWidget);

        completer.complete(
          CompraHieloResult(
            success: true,
            mensaje: 'OK',
            registroId: 'r-1',
            fecha: DateTime(2026, 11, 29),
            ordenRegistro: 1,
            sedeCodigo: 'SEDE_2',
            sedeId: 'sede-2',
            insumoId: 'ins-1',
            cantidad: 8,
            bolsasCanceladas: null,
            stockActual: 8,
          ),
        );
        await tester.pumpAndSettle();
      },
    );

    testWidgets(
      'RegistroHieloCard sin onEditar ni onEliminar no muestra botones de acción',
      (WidgetTester tester) async {
        final registro = RegistroHielo(
          id: 'reg-sin-edit',
          fecha: DateTime(2026, 11, 28),
          ordenRegistro: 1,
          hieloSede1: 7,
          hieloSede2: 2,
          totalDia: 9,
        );

        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.darkTheme,
            home: Scaffold(body: RegistroHieloCard(registro: registro)),
          ),
        );

        expect(find.byIcon(Icons.edit_outlined), findsNothing);
        expect(find.byTooltip('Editar cantidad'), findsNothing);
        expect(find.byIcon(Icons.delete_outline), findsNothing);
        expect(find.byTooltip('Eliminar registro'), findsNothing);
      },
    );

    testWidgets(
      'RegistroHieloCard con onEditar y onEliminar muestra ambos botones, dispara callback al eliminar y no desborda en 320px',
      (WidgetTester tester) async {
        var editTaps = 0;
        var deleteTaps = 0;
        final registro = RegistroHielo(
          id: 'reg-edit-del',
          fecha: DateTime(2026, 11, 28),
          ordenRegistro: 2,
          hieloSede1: 12.5,
          hieloSede2: 4,
          bolsasCanceladas: 15,
          observaciones: 'Registro múltiple en pantalla angosta',
          totalDia: 16.5,
        );

        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.darkTheme,
            home: Scaffold(
              body: SizedBox(
                width: 320,
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: RegistroHieloCard(
                    registro: registro,
                    onEditar: () => editTaps++,
                    onEliminar: () => deleteTaps++,
                  ),
                ),
              ),
            ),
          ),
        );

        expect(tester.takeException(), isNull);
        expect(find.byIcon(Icons.edit_outlined), findsOneWidget);
        expect(find.byTooltip('Editar cantidad'), findsOneWidget);
        expect(find.byIcon(Icons.delete_outline), findsOneWidget);
        expect(find.byTooltip('Eliminar registro'), findsOneWidget);

        await tester.tap(find.byTooltip('Eliminar registro'));
        await tester.pump();

        expect(deleteTaps, 1);
        expect(editTaps, 0);
      },
    );

    testWidgets(
      'RegistroHieloCard con onEditar muestra lápiz, dispara callback y no desborda en 320px',
      (WidgetTester tester) async {
        var editTaps = 0;
        final registro = RegistroHielo(
          id: 'reg-con-edit',
          fecha: DateTime(2026, 11, 28),
          ordenRegistro: 2,
          hieloSede1: 12.5,
          hieloSede2: 4,
          bolsasCanceladas: 15,
          observaciones: 'Registro múltiple en pantalla angosta',
          totalDia: 16.5,
        );

        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.darkTheme,
            home: Scaffold(
              body: SizedBox(
                width: 320,
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: RegistroHieloCard(
                    registro: registro,
                    onEditar: () => editTaps++,
                  ),
                ),
              ),
            ),
          ),
        );

        expect(tester.takeException(), isNull);
        expect(find.byIcon(Icons.edit_outlined), findsOneWidget);
        expect(find.byTooltip('Editar cantidad'), findsOneWidget);
        expect(find.text('28/11/2026'), findsOneWidget);
        expect(find.text('#2'), findsOneWidget);

        await tester.tap(find.byTooltip('Editar cantidad'));
        await tester.pump();

        expect(editTaps, 1);
      },
    );

    testWidgets(
      'EditarRegistroHieloDialog prellena valores y actualiza total dinámico con punto o coma',
      (WidgetTester tester) async {
        final registro = RegistroHielo(
          id: 'reg-edit-1',
          fecha: DateTime(2026, 12, 1),
          ordenRegistro: 2,
          hieloSede1: 7,
          hieloSede2: 2.5,
          bolsasCanceladas: 10,
          observaciones: 'Compra inicial',
          totalDia: 9.5,
        );

        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.darkTheme,
            home: Scaffold(
              body: EditarRegistroHieloDialog(
                registro: registro,
                onEditarRegistro:
                    ({
                      required String registroId,
                      required double hieloSede1,
                      required double hieloSede2,
                      double? bolsasCanceladas,
                      String? observaciones,
                    }) async {
                      throw UnimplementedError();
                    },
              ),
            ),
          ),
        );

        expect(find.text('Editar Registro de Hielo'), findsOneWidget);
        expect(find.text('01/12/2026'), findsOneWidget);
        expect(find.text('#2'), findsOneWidget);
        expect(find.text('Total del día: 9.5 bolsas'), findsOneWidget);

        final fields = find.byType(TextFormField);
        expect(
          tester.widget<TextFormField>(fields.at(0)).controller?.text,
          '7',
        );
        expect(
          tester.widget<TextFormField>(fields.at(1)).controller?.text,
          '2.5',
        );
        expect(
          tester.widget<TextFormField>(fields.at(2)).controller?.text,
          '10',
        );
        expect(
          tester.widget<TextFormField>(fields.at(3)).controller?.text,
          'Compra inicial',
        );

        await tester.enterText(fields.at(0), '10,5');
        await tester.pump();
        expect(find.text('Total del día: 13 bolsas'), findsOneWidget);

        await tester.enterText(fields.at(1), '3,25');
        await tester.pump();
        expect(find.text('Total del día: 13.75 bolsas'), findsOneWidget);
      },
    );

    testWidgets(
      'EditarRegistroHieloDialog valida total mayor a 0 y cantidades no negativas antes de enviar',
      (WidgetTester tester) async {
        var llamadas = 0;
        final registro = RegistroHielo(
          id: 'reg-edit-val',
          fecha: DateTime(2026, 12, 2),
          ordenRegistro: 1,
          hieloSede1: 5,
          hieloSede2: 3,
          totalDia: 8,
        );

        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.darkTheme,
            home: Scaffold(
              body: EditarRegistroHieloDialog(
                registro: registro,
                onEditarRegistro:
                    ({
                      required String registroId,
                      required double hieloSede1,
                      required double hieloSede2,
                      double? bolsasCanceladas,
                      String? observaciones,
                    }) async {
                      llamadas++;
                      throw UnimplementedError();
                    },
              ),
            ),
          ),
        );

        final fields = find.byType(TextFormField);
        await tester.enterText(fields.at(0), '0');
        await tester.enterText(fields.at(1), '0');
        await tester.pump();

        expect(find.text('Total del día: 0 bolsas'), findsOneWidget);

        await tester.tap(find.text('GUARDAR CAMBIOS'));
        await tester.pump();

        expect(llamadas, 0);
        expect(
          find.text(
            'El total del día debe ser mayor a 0 bolsas entre ambas sedes.',
          ),
          findsOneWidget,
        );

        await tester.enterText(fields.at(0), '-2');
        await tester.pump();
        await tester.tap(find.text('GUARDAR CAMBIOS'));
        await tester.pump();

        expect(llamadas, 0);
        expect(
          find.text('Ingrese una cantidad válida mayor o igual a 0'),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'EditarRegistroHieloDialog bloquea doble envío mientras guarda y retorna resultado al cerrar',
      (WidgetTester tester) async {
        final completer = Completer<EdicionRegistroHieloResult>();
        var llamadas = 0;
        String? idEnviado;
        double? sede1Enviada;
        double? sede2Enviada;
        double? canceladasEnviadas;
        String? obsEnviadas;
        AccionRegistroHieloDialogResult? dialogResult;

        final registro = RegistroHielo(
          id: 'reg-edit-lock',
          fecha: DateTime(2026, 12, 3),
          ordenRegistro: 1,
          hieloSede1: 6,
          hieloSede2: 2,
          bolsasCanceladas: 12,
          observaciones: 'Original',
          totalDia: 8,
        );

        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.darkTheme,
            home: Builder(
              builder: (context) => Scaffold(
                body: ElevatedButton(
                  onPressed: () async {
                    dialogResult =
                        await showDialog<AccionRegistroHieloDialogResult>(
                          context: context,
                          barrierDismissible: false,
                          builder: (_) => EditarRegistroHieloDialog(
                            registro: registro,
                            onEditarRegistro:
                                ({
                                  required String registroId,
                                  required double hieloSede1,
                                  required double hieloSede2,
                                  double? bolsasCanceladas,
                                  String? observaciones,
                                }) {
                                  llamadas++;
                                  idEnviado = registroId;
                                  sede1Enviada = hieloSede1;
                                  sede2Enviada = hieloSede2;
                                  canceladasEnviadas = bolsasCanceladas;
                                  obsEnviadas = observaciones;
                                  return completer.future;
                                },
                          ),
                        );
                  },
                  child: const Text('Abrir'),
                ),
              ),
            ),
          ),
        );

        await tester.tap(find.text('Abrir'));
        await tester.pumpAndSettle();

        final fields = find.byType(TextFormField);
        await tester.enterText(fields.at(0), '9,5');
        await tester.enterText(fields.at(1), '1');
        await tester.enterText(fields.at(2), '14');
        await tester.enterText(fields.at(3), '  Ajuste físico  ');
        await tester.pump();

        await tester.tap(find.text('GUARDAR CAMBIOS'));
        await tester.pump();

        expect(llamadas, 1);
        expect(idEnviado, 'reg-edit-lock');
        expect(sede1Enviada, 9.5);
        expect(sede2Enviada, 1.0);
        expect(canceladasEnviadas, 14.0);
        expect(obsEnviadas, 'Ajuste físico');
        expect(find.text('GUARDAR CAMBIOS'), findsNothing);
        expect(find.byType(CircularProgressIndicator), findsOneWidget);

        final cancelarBtn = tester.widget<TextButton>(
          find.widgetWithText(TextButton, 'Cancelar'),
        );
        expect(cancelarBtn.onPressed, isNull);

        final guardarBtn = tester.widget<ElevatedButton>(
          find.byType(ElevatedButton).last,
        );
        expect(guardarBtn.onPressed, isNull);

        completer.complete(
          EdicionRegistroHieloResult(
            success: true,
            mensaje: 'Registro de hielo actualizado exitosamente',
            registroId: 'reg-edit-lock',
            fecha: DateTime(2026, 12, 3),
            ordenRegistro: 1,
            hieloSede1: 9.5,
            hieloSede2: 1.0,
            totalDia: 10.5,
            bolsasCanceladas: 14.0,
            observaciones: 'Ajuste físico',
            stockAjustado: true,
            stockSede1: 15.5,
            stockSede2: 4.0,
          ),
        );
        await tester.pumpAndSettle();

        expect(dialogResult, isA<RegistroHieloDialogEditado>());
        final editado = dialogResult! as RegistroHieloDialogEditado;
        expect(editado.edicion.totalDia, 10.5);
        expect(find.byType(EditarRegistroHieloDialog), findsNothing);
      },
    );

    testWidgets(
      'EditarRegistroHieloDialog muestra error visible ante excepción del servidor y permite reintentar',
      (WidgetTester tester) async {
        final registro = RegistroHielo(
          id: 'reg-edit-err',
          fecha: DateTime(2026, 12, 4),
          ordenRegistro: 1,
          hieloSede1: 10,
          hieloSede2: 2,
          totalDia: 12,
        );

        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.darkTheme,
            home: Scaffold(
              body: EditarRegistroHieloDialog(
                registro: registro,
                onEditarRegistro:
                    ({
                      required String registroId,
                      required double hieloSede1,
                      required double hieloSede2,
                      double? bolsasCanceladas,
                      String? observaciones,
                    }) async {
                      throw StateError(
                        'Stock insuficiente de Bolsa de Hielo en SEDE_1',
                      );
                    },
              ),
            ),
          ),
        );

        await tester.tap(find.text('GUARDAR CAMBIOS'));
        await tester.pumpAndSettle();

        expect(find.text('GUARDAR CAMBIOS'), findsOneWidget);
        expect(find.byType(CircularProgressIndicator), findsNothing);
        expect(
          find.textContaining('Stock insuficiente de Bolsa de Hielo en SEDE_1'),
          findsOneWidget,
        );
      },
    );

    test('formatearMensajeEdicionHielo incluye nuevo total y estado de stock en cava', () {
      final conAjuste = EdicionRegistroHieloResult(
        success: true,
        mensaje: 'Registro de hielo actualizado exitosamente',
        registroId: 'r1',
        fecha: DateTime(2026, 12, 5),
        ordenRegistro: 1,
        hieloSede1: 8,
        hieloSede2: 3,
        totalDia: 11,
        bolsasCanceladas: null,
        observaciones: null,
        stockAjustado: true,
        stockSede1: 14,
        stockSede2: 5,
      );
      final sinAjuste = EdicionRegistroHieloResult(
        success: true,
        mensaje: 'Registro de hielo actualizado exitosamente',
        registroId: 'r2',
        fecha: DateTime(2026, 7, 15),
        ordenRegistro: 1,
        hieloSede1: 6,
        hieloSede2: 2,
        totalDia: 8,
        bolsasCanceladas: null,
        observaciones: null,
        stockAjustado: false,
        stockSede1: null,
        stockSede2: null,
      );

      final msgConAjuste = formatearMensajeEdicionHielo(conAjuste);
      expect(msgConAjuste, contains('11 bolsas'));
      expect(msgConAjuste, contains('Stock en cava ajustado'));
      expect(msgConAjuste, contains('Sede Principal: 14'));
      expect(msgConAjuste, contains('Sede Secundaria: 5'));

      final msgSinAjuste = formatearMensajeEdicionHielo(sinAjuste);
      expect(msgSinAjuste, contains('8 bolsas'));
      expect(msgSinAjuste, contains('sin ajuste de stock en cava'));
    });

    testWidgets(
      'EditarRegistroHieloDialog oculta papelera sin callback y con callback pide confirmación antes de eliminar',
      (WidgetTester tester) async {
        final registro = RegistroHielo(
          id: 'reg-del-cancel',
          fecha: DateTime(2026, 12, 6),
          ordenRegistro: 2,
          hieloSede1: 5,
          hieloSede2: 3,
          totalDia: 8,
        );

        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.darkTheme,
            home: Scaffold(
              body: EditarRegistroHieloDialog(
                registro: registro,
                onEditarRegistro:
                    ({
                      required String registroId,
                      required double hieloSede1,
                      required double hieloSede2,
                      double? bolsasCanceladas,
                      String? observaciones,
                    }) async {
                      throw UnimplementedError();
                    },
              ),
            ),
          ),
        );

        expect(find.byIcon(Icons.delete_outline), findsNothing);

        var llamadasEliminar = 0;
        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.darkTheme,
            home: Scaffold(
              body: EditarRegistroHieloDialog(
                registro: registro,
                onEditarRegistro:
                    ({
                      required String registroId,
                      required double hieloSede1,
                      required double hieloSede2,
                      double? bolsasCanceladas,
                      String? observaciones,
                    }) async {
                      throw UnimplementedError();
                    },
                onEliminarRegistro: ({required String registroId}) async {
                  llamadasEliminar++;
                  throw UnimplementedError();
                },
              ),
            ),
          ),
        );

        expect(find.byIcon(Icons.delete_outline), findsOneWidget);
        await tester.tap(find.byTooltip('Eliminar registro'));
        await tester.pumpAndSettle();

        expect(find.text('¿Eliminar registro de hielo?'), findsOneWidget);
        expect(find.text('Fecha: 06/12/2026 (#2)'), findsOneWidget);
        expect(find.text('Total: 8 bolsas'), findsOneWidget);

        await tester.tap(find.widgetWithText(TextButton, 'Cancelar').last);
        await tester.pumpAndSettle();

        expect(llamadasEliminar, 0);
        expect(find.text('¿Eliminar registro de hielo?'), findsNothing);
        expect(find.byType(EditarRegistroHieloDialog), findsOneWidget);
      },
    );

    testWidgets(
      'EditarRegistroHieloDialog al confirmar eliminación bloquea doble envío y retorna RegistroHieloDialogEliminado',
      (WidgetTester tester) async {
        final completer = Completer<EliminacionRegistroHieloResult>();
        var llamadasEliminar = 0;
        String? idEliminado;
        AccionRegistroHieloDialogResult? dialogResult;

        final registro = RegistroHielo(
          id: 'reg-del-lock',
          fecha: DateTime(2026, 12, 6),
          ordenRegistro: 1,
          hieloSede1: 6,
          hieloSede2: 4,
          totalDia: 10,
        );

        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.darkTheme,
            home: Builder(
              builder: (context) => Scaffold(
                body: ElevatedButton(
                  onPressed: () async {
                    dialogResult =
                        await showDialog<AccionRegistroHieloDialogResult>(
                          context: context,
                          barrierDismissible: false,
                          builder: (_) => EditarRegistroHieloDialog(
                            registro: registro,
                            onEditarRegistro:
                                ({
                                  required String registroId,
                                  required double hieloSede1,
                                  required double hieloSede2,
                                  double? bolsasCanceladas,
                                  String? observaciones,
                                }) async {
                                  throw UnimplementedError();
                                },
                            onEliminarRegistro: ({required String registroId}) {
                              llamadasEliminar++;
                              idEliminado = registroId;
                              return completer.future;
                            },
                          ),
                        );
                  },
                  child: const Text('Abrir'),
                ),
              ),
            ),
          ),
        );

        await tester.tap(find.text('Abrir'));
        await tester.pumpAndSettle();

        await tester.tap(find.byTooltip('Eliminar registro'));
        await tester.pumpAndSettle();

        await tester.tap(find.widgetWithText(ElevatedButton, 'Eliminar'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));
        await tester.pump();

        expect(llamadasEliminar, 1);
        expect(idEliminado, 'reg-del-lock');
        expect(find.text('GUARDAR CAMBIOS'), findsNothing);
        expect(find.byType(CircularProgressIndicator), findsOneWidget);

        final trashBtn = tester.widget<IconButton>(
          find.widgetWithIcon(IconButton, Icons.delete_outline),
        );
        expect(trashBtn.onPressed, isNull);

        final cancelarBtn = tester.widget<TextButton>(
          find.widgetWithText(TextButton, 'Cancelar'),
        );
        expect(cancelarBtn.onPressed, isNull);

        completer.complete(
          EliminacionRegistroHieloResult(
            success: true,
            mensaje: 'Registro de hielo eliminado exitosamente',
            registroId: 'reg-del-lock',
            fecha: DateTime(2026, 12, 6),
            ordenRegistro: 1,
            hieloSede1: 6,
            hieloSede2: 4,
            totalDia: 10,
            stockAjustado: true,
            stockSede1: 12,
            stockSede2: 5,
          ),
        );
        await tester.pumpAndSettle();

        expect(dialogResult, isA<RegistroHieloDialogEliminado>());
        final eliminado = dialogResult! as RegistroHieloDialogEliminado;
        expect(eliminado.eliminacion.registroId, 'reg-del-lock');
        expect(eliminado.eliminacion.totalDia, 10.0);
        expect(find.byType(EditarRegistroHieloDialog), findsNothing);
      },
    );

    testWidgets(
      'EditarRegistroHieloDialog muestra error visible ante excepción al eliminar',
      (WidgetTester tester) async {
        final registro = RegistroHielo(
          id: 'reg-del-err',
          fecha: DateTime(2026, 12, 6),
          ordenRegistro: 1,
          hieloSede1: 8,
          hieloSede2: 2,
          totalDia: 10,
        );

        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.darkTheme,
            home: Scaffold(
              body: EditarRegistroHieloDialog(
                registro: registro,
                onEditarRegistro:
                    ({
                      required String registroId,
                      required double hieloSede1,
                      required double hieloSede2,
                      double? bolsasCanceladas,
                      String? observaciones,
                    }) async {
                      throw UnimplementedError();
                    },
                onEliminarRegistro: ({required String registroId}) async {
                  throw StateError(
                    'Stock insuficiente en SEDE_1 para revertir la eliminación',
                  );
                },
              ),
            ),
          ),
        );

        await tester.tap(find.byTooltip('Eliminar registro'));
        await tester.pumpAndSettle();

        await tester.tap(find.widgetWithText(ElevatedButton, 'Eliminar'));
        await tester.pumpAndSettle();

        expect(find.byType(EditarRegistroHieloDialog), findsOneWidget);
        expect(find.text('GUARDAR CAMBIOS'), findsOneWidget);
        expect(find.byType(CircularProgressIndicator), findsNothing);
        expect(
          find.textContaining(
            'Stock insuficiente en SEDE_1 para revertir la eliminación',
          ),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'confirmarYEliminarRegistroHielo ejecuta flujo de éxito y error con SnackBar',
      (WidgetTester tester) async {
        final registro = RegistroHielo(
          id: 'reg-direct-del',
          fecha: DateTime(2026, 12, 7),
          ordenRegistro: 1,
          hieloSede1: 4,
          hieloSede2: 2,
          totalDia: 6,
        );
        bool? resultadoExito;
        bool? resultadoError;
        var shouldFail = false;

        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.darkTheme,
            home: Builder(
              builder: (context) => Scaffold(
                body: ElevatedButton(
                  onPressed: () async {
                    final ok = await confirmarYEliminarRegistroHielo(
                      context: context,
                      registro: registro,
                      onEliminarRegistro: ({required String registroId}) async {
                        if (shouldFail) {
                          throw StateError('Fallo al revertir inventario');
                        }
                        return EliminacionRegistroHieloResult(
                          success: true,
                          mensaje: 'Registro de hielo eliminado exitosamente',
                          registroId: registroId,
                          fecha: registro.fecha,
                          ordenRegistro: 1,
                          hieloSede1: 4,
                          hieloSede2: 2,
                          totalDia: 6,
                          stockAjustado: false,
                          stockSede1: null,
                          stockSede2: null,
                        );
                      },
                    );
                    if (shouldFail) {
                      resultadoError = ok;
                    } else {
                      resultadoExito = ok;
                    }
                  },
                  child: const Text('Eliminar'),
                ),
              ),
            ),
          ),
        );

        await tester.tap(find.text('Eliminar'));
        await tester.pumpAndSettle();
        await tester.tap(find.widgetWithText(ElevatedButton, 'Eliminar').last);
        await tester.pumpAndSettle();

        expect(resultadoExito, isTrue);
        expect(
          find.textContaining('Total eliminado: 6 bolsas'),
          findsOneWidget,
        );

        shouldFail = true;
        await tester.tap(find.text('Eliminar'));
        await tester.pumpAndSettle();
        await tester.tap(find.widgetWithText(ElevatedButton, 'Eliminar').last);
        await tester.pumpAndSettle();

        expect(resultadoError, isFalse);
        expect(
          find.textContaining('Fallo al revertir inventario'),
          findsOneWidget,
        );
      },
    );

    test('formatearMensajeEliminacionHielo incluye total eliminado y estado del stock en cava', () {
      final conAjuste = EliminacionRegistroHieloResult(
        success: true,
        mensaje: 'Registro de hielo eliminado exitosamente',
        registroId: 'r-del-1',
        fecha: DateTime(2026, 12, 6),
        ordenRegistro: 1,
        hieloSede1: 6,
        hieloSede2: 4,
        totalDia: 10,
        stockAjustado: true,
        stockSede1: 8,
        stockSede2: 3,
      );
      final sinAjuste = EliminacionRegistroHieloResult(
        success: true,
        mensaje: 'Registro de hielo eliminado exitosamente',
        registroId: 'r-del-2',
        fecha: DateTime(2026, 7, 15),
        ordenRegistro: 1,
        hieloSede1: 5,
        hieloSede2: 2,
        totalDia: 7,
        stockAjustado: false,
        stockSede1: null,
        stockSede2: null,
      );

      final msgConAjuste = formatearMensajeEliminacionHielo(conAjuste);
      expect(msgConAjuste, contains('Total eliminado: 10 bolsas'));
      expect(msgConAjuste, contains('Stock en cava revertido'));
      expect(msgConAjuste, contains('Sede Principal: 8'));
      expect(msgConAjuste, contains('Sede Secundaria: 3'));

      final msgSinAjuste = formatearMensajeEliminacionHielo(sinAjuste);
      expect(msgSinAjuste, contains('Total eliminado: 7 bolsas'));
      expect(msgSinAjuste, contains('sin ajuste de stock en cava'));
    });
  });
}

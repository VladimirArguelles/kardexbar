import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kardexbar/core/theme/app_theme.dart';
import 'package:kardexbar/features/hielo/models/registro_hielo_model.dart';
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
  });
}

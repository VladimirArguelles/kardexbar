import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/intl.dart';
import 'package:kardexbar/core/theme/app_theme.dart';
import 'package:kardexbar/features/comandas/models/comanda_model.dart';
import 'package:kardexbar/features/comandas/screens/historial_comandas_screen.dart';
import 'package:kardexbar/features/comandas/screens/mesas_abiertas_screen.dart';
import 'package:kardexbar/features/comandas/screens/nueva_comanda_screen.dart';
import 'package:kardexbar/features/comandas/screens/ver_registro_screen.dart';
import 'package:kardexbar/features/comandas/services/comandas_service.dart';
import 'package:kardexbar/features/comandas/widgets/comanda_filter_selector.dart';

class DespachoRegistrado {
  final String? comandaId;
  final String nombreCliente;
  final String mesa;
  final String mesero;
  final String sedeId;
  final List<Map<String, dynamic>> items;
  final String? notas;
  final DateTime? fecha;

  DespachoRegistrado({
    required this.comandaId,
    required this.nombreCliente,
    required this.mesa,
    required this.mesero,
    required this.sedeId,
    required this.items,
    required this.notas,
    required this.fecha,
  });
}

class HistorialQuery {
  final DateTime? fecha;
  final String? filtroCliente;
  final String? filtroProducto;
  final String? filtroMesero;

  HistorialQuery({
    this.fecha,
    this.filtroCliente,
    this.filtroProducto,
    this.filtroMesero,
  });
}

class FakeComandasService extends ComandasService {
  List<ProductoBarra> productos;
  List<Comanda> comandasAbiertas;
  List<Comanda> historialComandas;
  ComandaSelectorOptions selectorOptions;
  String? meseroActual;
  bool throwSelectorOptionsError;

  final List<DespachoRegistrado> despachos = [];
  final List<HistorialQuery> historialQueries = [];

  FakeComandasService({
    required this.productos,
    this.comandasAbiertas = const [],
    this.historialComandas = const [],
    this.selectorOptions = const ComandaSelectorOptions(),
    this.meseroActual,
    this.throwSelectorOptionsError = false,
  });

  @override
  Future<List<ProductoBarra>> getProductosBarra() async => productos;

  @override
  Future<List<Comanda>> getComandasAbiertas({String? sedeId}) async =>
      comandasAbiertas;

  @override
  Future<ComandaSelectorOptions> getSelectorOptions() async {
    if (throwSelectorOptionsError) {
      throw Exception('Sin conexión a opciones');
    }
    return selectorOptions;
  }

  @override
  Future<String?> getMeseroUsuarioActual() async => meseroActual;

  @override
  Future<Map<String, dynamic>> despacharRonda({
    String? comandaId,
    required String nombreCliente,
    String mesa = 'BARRA',
    String mesero = 'ILARIO MEDINA',
    required String sedeId,
    required List<Map<String, dynamic>> items,
    String? notas,
    DateTime? fecha,
  }) async {
    despachos.add(
      DespachoRegistrado(
        comandaId: comandaId,
        nombreCliente: nombreCliente,
        mesa: mesa,
        mesero: mesero,
        sedeId: sedeId,
        items: items.map((e) => Map<String, dynamic>.from(e)).toList(),
        notas: notas,
        fecha: fecha,
      ),
    );
    return {
      'success': true,
      'comanda_id': comandaId ?? 'cmd-nueva-1',
      'numero_ticket': 'CMD-TEST-001',
    };
  }

  @override
  Future<List<Comanda>> getHistorialComandas({
    DateTime? fecha,
    String? filtroCliente,
    String? filtroProducto,
    String? filtroMesero,
  }) async {
    historialQueries.add(
      HistorialQuery(
        fecha: fecha,
        filtroCliente: filtroCliente,
        filtroProducto: filtroProducto,
        filtroMesero: filtroMesero,
      ),
    );

    return historialComandas.where((cmd) {
      if (fecha != null) {
        final sameDay =
            cmd.fecha.year == fecha.year &&
            cmd.fecha.month == fecha.month &&
            cmd.fecha.day == fecha.day;
        if (!sameDay) return false;
      }

      if (filtroCliente != null && filtroCliente.trim().isNotEmpty) {
        if (!coincideFiltroTexto(cmd.nombreCliente, filtroCliente)) {
          return false;
        }
      }

      if (filtroMesero != null && filtroMesero.trim().isNotEmpty) {
        if (!coincideFiltroTexto(cmd.mesero, filtroMesero)) {
          return false;
        }
      }

      if (filtroProducto != null && filtroProducto.trim().isNotEmpty) {
        final hasProd = cmd.detalles.any(
          (d) => coincideFiltroTexto(d.nombreProducto, filtroProducto),
        );
        if (!hasProd) return false;
      }

      return true;
    }).toList();
  }
}

List<ProductoBarra> _catalogoPrueba() => [
  ProductoBarra(
    id: 'prod-nestea-limon',
    nombre: 'Nestea Limon',
    categoria: 'Sin Alcohol & Jugos',
    precioVenta: 3.00,
  ),
  ProductoBarra(
    id: 'prod-nestea-durazno',
    nombre: 'Nestea Durazno',
    categoria: 'Sin Alcohol & Jugos',
    precioVenta: 3.00,
  ),
  ProductoBarra(
    id: 'prod-mojito',
    nombre: 'Mojito Clásico',
    categoria: 'Cocteles',
    precioVenta: 6.00,
    esReceta: true,
  ),
  ProductoBarra(
    id: 'prod-pina-colada',
    nombre: 'Piña Colada',
    categoria: 'Cocteles',
    precioVenta: 7.50,
    esReceta: true,
  ),
  ProductoBarra(
    id: 'prod-polar-negra',
    nombre: 'Cerveza Polar Negra',
    categoria: 'Cervezas',
    precioVenta: 1.50,
  ),
  ProductoBarra(
    id: 'prod-promo-balde-feria',
    nombre: 'Promo Balde Feria',
    categoria: 'Promociones',
    precioVenta: 10.00,
  ),
  ProductoBarra(
    id: 'prod-promo-cocteles',
    nombre: 'Promo Cocteles',
    categoria: 'Promociones',
    precioVenta: 0.00,
  ),
  ProductoBarra(
    id: 'prod-descolche',
    nombre: 'Servicio Descorche',
    categoria: 'Ofertas & Servicios',
    precioVenta: 5.00,
  ),
];

void main() {
  group('ComandaFiltroTextoSelector y ComandaProductoSelector', () {
    testWidgets(
      'filtra sin sensibilidad a tildes, selecciona opción existente y permite nombre nuevo',
      (tester) async {
        final controller = TextEditingController();
        addTearDown(controller.dispose);
        String? ultimoSelected;

        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.darkTheme,
            home: Scaffold(
              body: Padding(
                padding: const EdgeInsets.all(16),
                child: ComandaFiltroTextoSelector(
                  controller: controller,
                  opciones: const [
                    'José Pérez',
                    'Vladimir Argüelles',
                    'Luis Marcano',
                  ],
                  labelText: 'Cliente *',
                  hintText: 'Buscar cliente...',
                  prefixIcon: const Icon(Icons.person),
                  onSelected: (val) => ultimoSelected = val,
                ),
              ),
            ),
          ),
        );

        final fieldFinder = find.byType(TextFormField);
        await tester.tap(fieldFinder);
        await tester.pumpAndSettle();

        // Buscar sin tildes ('jose perez') debe mostrar 'José Pérez'
        await tester.enterText(fieldFinder, 'jose perez');
        await tester.pumpAndSettle();

        expect(find.text('José Pérez'), findsOneWidget);
        expect(find.text('Luis Marcano'), findsNothing);

        // Seleccionar la opción de la lista
        await tester.tap(find.text('José Pérez'));
        await tester.pumpAndSettle();

        expect(controller.text, 'José Pérez');
        expect(ultimoSelected, 'José Pérez');

        // Al abrir desde el botón desplegable con coincidencia exacta, muestra todas las opciones
        await tester.tap(find.byIcon(Icons.arrow_drop_down));
        await tester.pumpAndSettle();
        expect(find.text('Vladimir Argüelles'), findsOneWidget);
        expect(find.text('Luis Marcano'), findsOneWidget);

        // Limpiar con botón X y escribir un nombre nuevo
        await tester.tap(find.byIcon(Icons.close));
        await tester.pumpAndSettle();
        expect(controller.text, isEmpty);

        await tester.enterText(fieldFinder, 'Cliente Nuevo VIP');
        await tester.pumpAndSettle();

        expect(find.text('Usar nuevo: "Cliente Nuevo VIP"'), findsOneWidget);
        await tester.tap(find.text('Usar nuevo: "Cliente Nuevo VIP"'));
        await tester.pumpAndSettle();

        expect(controller.text, 'Cliente Nuevo VIP');
        expect(ultimoSelected, 'Cliente Nuevo VIP');
      },
    );

    testWidgets(
      'ComandaProductoSelector filtra por nombre o categoría y muestra badge y precio',
      (tester) async {
        ProductoBarra? seleccionado;
        final controller = TextEditingController();
        addTearDown(controller.dispose);

        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.darkTheme,
            home: Scaffold(
              body: Padding(
                padding: const EdgeInsets.all(16),
                child: ComandaProductoSelector(
                  productos: _catalogoPrueba(),
                  controller: controller,
                  onSelectProducto: (p) => seleccionado = p,
                ),
              ),
            ),
          ),
        );

        final fieldFinder = find.byType(TextField);
        await tester.tap(fieldFinder);
        await tester.pumpAndSettle();

        // Filtrar por categoría ('promociones')
        await tester.enterText(fieldFinder, 'promociones');
        await tester.pumpAndSettle();

        expect(find.text('Promo Balde Feria'), findsOneWidget);
        expect(find.text('Promo Cocteles'), findsOneWidget);
        expect(find.text('PROMO 2x1'), findsOneWidget);
        expect(find.text('\$10.00'), findsOneWidget);
        expect(find.text('Nestea Limon'), findsNothing);

        // Seleccionar Promo Balde Feria
        await tester.tap(find.text('Promo Balde Feria'));
        await tester.pumpAndSettle();

        expect(seleccionado?.id, 'prod-promo-balde-feria');
        expect(controller.text, 'Promo Balde Feria');

        // Botón limpiar resetea el texto
        await tester.tap(find.byIcon(Icons.close));
        await tester.pumpAndSettle();
        expect(controller.text, isEmpty);
      },
    );
  });

  group('NuevaComandaScreen', () {
    testWidgets(
      'muestra campos requeridos, categorías y productos nuevos, edita cantidad/precio y despacha payload completo',
      (tester) async {
        tester.view.physicalSize = const Size(1280, 960);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final fakeService = FakeComandasService(
          productos: _catalogoPrueba(),
          selectorOptions: const ComandaSelectorOptions(
            clientes: ['Jesús Ríos', 'María Fernández'],
            meseros: ['Vladimir Argüelles', 'Ilario Medina'],
          ),
          meseroActual: 'Vladimir Argüelles',
        );

        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.darkTheme,
            home: NuevaComandaScreen(
              service: fakeService,
              getSedeId: () async => 'sede-principal-test',
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Verifica campos principales de la orden y mesero preseleccionado del perfil
        expect(find.text('Nombre completo del Cliente *'), findsOneWidget);
        expect(find.text('Fecha de la Comanda *'), findsOneWidget);
        expect(find.text('Mesero *'), findsOneWidget);
        expect(find.text('Vladimir Argüelles'), findsOneWidget);

        // Verifica que Nestea Limon y Nestea Durazno aparecen bajo Sin Alcohol & Jugos
        await tester.tap(find.text('Todas las categorías'));
        await tester.pumpAndSettle();
        expect(find.text('Sin Alcohol & Jugos'), findsWidgets);
        expect(find.text('Promociones'), findsWidgets);
        await tester.tap(find.text('Sin Alcohol & Jugos').last);
        await tester.pumpAndSettle();

        expect(find.text('Nestea Limon'), findsOneWidget);
        expect(find.text('Nestea Durazno'), findsOneWidget);

        // Cambiar a Promociones y verificar Promo Balde Feria y Promo Cocteles
        await tester.tap(find.text('Sin Alcohol & Jugos').first);
        await tester.pumpAndSettle();
        await tester.tap(find.text('Promociones').last);
        await tester.pumpAndSettle();

        expect(find.text('Promo Balde Feria'), findsOneWidget);
        expect(find.text('Promo Cocteles'), findsOneWidget);

        // Volver a Todas las categorías y usar ComandaProductoSelector para añadir Nestea Limon
        await tester.tap(find.text('Promociones').first);
        await tester.pumpAndSettle();
        await tester.tap(find.text('Todas las categorías').last);
        await tester.pumpAndSettle();

        final prodField = find.widgetWithText(
          TextField,
          'Buscar o seleccionar producto',
        );
        await tester.tap(prodField);
        await tester.pumpAndSettle();
        await tester.enterText(prodField, 'nestea limon');
        await tester.pumpAndSettle();

        // En el desplegable debe aparecer con su badge y precio $3.00
        await tester.tap(find.text('Nestea Limon').last);
        await tester.pumpAndSettle();

        // Ahora el carrito tiene Nestea Limon con $3.00 c/u
        expect(find.text('\$3.00 c/u'), findsOneWidget);

        // Editar cantidad tocando el número '1' del carrito
        await tester.tap(find.byTooltip('Editar cantidad'));
        await tester.pumpAndSettle();
        final qtyInput = find.descendant(
          of: find.byType(AlertDialog),
          matching: find.byType(TextFormField),
        );
        await tester.enterText(qtyInput, '3');
        await tester.tap(find.text('Guardar'));
        await tester.pumpAndSettle();

        // Editar precio unitario tocando '$3.00 c/u'
        await tester.tap(find.byTooltip('Editar precio unitario'));
        await tester.pumpAndSettle();
        final priceInput = find.descendant(
          of: find.byType(AlertDialog),
          matching: find.byType(TextFormField),
        );
        await tester.enterText(priceInput, '3.50');
        await tester.tap(find.text('Actualizar'));
        await tester.pumpAndSettle();

        expect(find.text('\$3.50 c/u'), findsOneWidget);
        expect(find.text('\$10.50'), findsWidgets);

        // Seleccionar Cliente desde ComandaFiltroTextoSelector (sin tildes)
        final clienteField = find.widgetWithText(
          TextFormField,
          'Nombre completo del Cliente *',
        );
        await tester.tap(clienteField);
        await tester.pumpAndSettle();
        await tester.enterText(clienteField, 'jesus rios');
        await tester.pumpAndSettle();
        await tester.tap(find.text('Jesús Ríos'));
        await tester.pumpAndSettle();

        // Cambiar fecha con el selector de calendario (día 15 del mes actual)
        await tester.tap(find.byIcon(Icons.calendar_today_outlined));
        await tester.pumpAndSettle();
        await tester.tap(find.text('15'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('OK'));
        await tester.pumpAndSettle();

        // Despachar ronda
        await tester.tap(find.text('DESPACHAR (ABRIR CUENTA)'));
        await tester.pumpAndSettle();

        expect(fakeService.despachos.length, 1);
        final despacho = fakeService.despachos.first;
        expect(despacho.nombreCliente, 'Jesús Ríos');
        expect(despacho.mesero, 'Vladimir Argüelles');
        expect(despacho.sedeId, 'sede-principal-test');
        expect(despacho.fecha?.day, 15);
        expect(despacho.items.length, 1);
        expect(despacho.items.first['nombre_producto'], 'Nestea Limon');
        expect(despacho.items.first['categoria'], 'Sin Alcohol & Jugos');
        expect(despacho.items.first['cantidad'], 3.0);
        expect(despacho.items.first['precio_unitario'], 3.5);
      },
    );

    testWidgets(
      'soporta Promo Balde Feria, fallback sin opciones y edición en carrito móvil (BottomSheet)',
      (tester) async {
        tester.view.physicalSize = const Size(412, 892);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final fakeService = FakeComandasService(
          productos: _catalogoPrueba(),
          meseroActual: null,
          throwSelectorOptionsError: true,
        );

        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.darkTheme,
            home: NuevaComandaScreen(
              service: fakeService,
              getSedeId: () async => 'sede-movil',
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Fallback cuando no hay perfil ni opciones: mesero por defecto y aviso no bloqueante
        expect(find.text('Ilario Medina'), findsOneWidget);
        expect(
          find.textContaining('puedes escribir manualmente'),
          findsOneWidget,
        );

        // Escribir cliente nuevo manualmente
        final clienteField = find.widgetWithText(
          TextFormField,
          'Nombre completo del Cliente *',
        );
        await tester.enterText(clienteField, 'Cliente Feria');
        await tester.pumpAndSettle();

        // Desplazar hacia abajo en móvil para llegar al selector de productos
        await tester.drag(find.byType(ListView).first, const Offset(0, -350));
        await tester.pumpAndSettle();

        // Seleccionar Promo Balde Feria desde ComandaProductoSelector
        final prodField = find.widgetWithText(
          TextField,
          'Buscar o seleccionar producto',
        );
        await tester.ensureVisible(prodField);
        await tester.tap(prodField);
        await tester.pumpAndSettle();
        await tester.enterText(prodField, 'balde');
        await tester.pumpAndSettle();
        await tester.tap(find.text('Promo Balde Feria').last);
        await tester.pumpAndSettle();

        expect(find.text('Promo Balde Feria (12 Cervezas)'), findsOneWidget);
        await tester.tap(find.text('Añadir Promo Balde Feria (\$10.00)'));
        await tester.pumpAndSettle();

        // Abrir el BottomSheet del carrito en móvil
        await tester.tap(find.text('Carrito (1)'));
        await tester.pumpAndSettle();

        expect(
          find.text('Promo Balde Feria (12x Cerveza Polar Negra)'),
          findsOneWidget,
        );
        expect(find.text('Promociones'), findsWidgets);

        // Aumentar cantidad dentro del BottomSheet móvil y editar precio unitario
        await tester.tap(find.byTooltip('Aumentar cantidad'));
        await tester.pumpAndSettle();
        expect(find.text('\$20.00'), findsWidgets);

        await tester.tap(find.byTooltip('Editar precio unitario'));
        await tester.pumpAndSettle();
        final mobilePriceField = find.descendant(
          of: find.byType(AlertDialog),
          matching: find.byType(TextFormField),
        );
        await tester.enterText(mobilePriceField, '9.50');
        await tester.tap(find.text('Actualizar'));
        await tester.pumpAndSettle();
        expect(find.text('\$19.00'), findsWidgets);

        // Despachar desde el BottomSheet móvil
        await tester.tap(find.text('DESPACHAR (ABRIR CUENTA)'));
        await tester.pumpAndSettle();

        expect(fakeService.despachos.length, 1);
        final item = fakeService.despachos.first.items.first;
        expect(
          item['nombre_producto'],
          'Promo Balde Feria (12x Cerveza Polar Negra)',
        );
        expect(item['categoria'], 'Promociones');
        expect(item['precio_unitario'], 9.5);
        expect(item['cantidad'], 2.0);
      },
    );

    testWidgets(
      'Promo Cocteles 2x1 envía ambos cócteles con categoría Promociones y mayor valor',
      (tester) async {
        tester.view.physicalSize = const Size(1280, 900);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final fakeService = FakeComandasService(
          productos: _catalogoPrueba(),
          selectorOptions: const ComandaSelectorOptions(
            clientes: ['Ana Gómez'],
            meseros: ['Vladimir Argüelles'],
          ),
          meseroActual: 'Vladimir Argüelles',
        );

        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.darkTheme,
            home: NuevaComandaScreen(
              service: fakeService,
              getSedeId: () async => 'sede-1',
            ),
          ),
        );
        await tester.pumpAndSettle();

        final clienteField = find.widgetWithText(
          TextFormField,
          'Nombre completo del Cliente *',
        );
        await tester.enterText(clienteField, 'Ana Gómez');
        await tester.pumpAndSettle();

        await tester.tap(find.text('Promo Cocteles'));
        await tester.pumpAndSettle();

        expect(find.text('Promo Cócteles (2x1)'), findsOneWidget);
        expect(find.text('Añadir Promo (\$7.50)'), findsOneWidget);

        await tester.tap(find.text('Añadir Promo (\$7.50)'));
        await tester.pumpAndSettle();

        await tester.tap(find.text('DESPACHAR (ABRIR CUENTA)'));
        await tester.pumpAndSettle();

        expect(fakeService.despachos.length, 1);
        final items = fakeService.despachos.first.items;
        expect(items.length, 2);
        expect(items[0]['categoria'], 'Promociones');
        expect(items[0]['precio_unitario'], 7.50);
        expect(items[1]['categoria'], 'Promociones');
        expect(items[1]['precio_unitario'], 0.00);
      },
    );

    testWidgets(
      'soporta lista extensa de clientes (scroll) y carga fecha/mesero al abrir cuenta existente',
      (tester) async {
        tester.view.physicalSize = const Size(1280, 900);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final clientesExtensos = List<String>.generate(
          250,
          (i) => 'Cliente Frecuente #${i + 1}',
        );
        final fechaCuenta = DateTime(2026, 12, 5);
        final cuentaAbierta = Comanda(
          id: 'cmd-abierta-1',
          fecha: fechaCuenta,
          nombreCliente: 'Cliente Frecuente #240',
          sedeId: 'sede-1',
          precioTotal: 15.0,
          estado: 'ABIERTA',
          mesa: 'Mesa 7',
          mesero: 'Kleiber Dales',
          ronda: 1,
        );

        final fakeService = FakeComandasService(
          productos: _catalogoPrueba(),
          comandasAbiertas: [cuentaAbierta],
          selectorOptions: ComandaSelectorOptions(
            clientes: clientesExtensos,
            meseros: const ['Kleiber Dales', 'Vladimir Argüelles'],
          ),
          meseroActual: 'Vladimir Argüelles',
        );

        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.darkTheme,
            home: NuevaComandaScreen(
              service: fakeService,
              getSedeId: () async => 'sede-1',
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Abrir desplegable de Cliente con 250 opciones y filtrar el #240
        final clienteField = find.widgetWithText(
          TextFormField,
          'Nombre completo del Cliente *',
        );
        await tester.tap(clienteField);
        await tester.pumpAndSettle();
        await tester.enterText(clienteField, '#240');
        await tester.pumpAndSettle();
        expect(find.text('Cliente Frecuente #240'), findsWidgets);

        // Seleccionar cuenta abierta desde MesasAbiertasWidget actualiza Fecha, Cliente y Mesero
        await tester.tap(find.text('MESA 7').first);
        await tester.pumpAndSettle();

        expect(find.text('05/12/2026'), findsOneWidget);
        expect(find.text('Kleiber Dales'), findsOneWidget);
        expect(find.text('DESPACHAR RONDA 2'), findsOneWidget);
      },
    );
  });

  group('HistorialComandasScreen, VerRegistroScreen y MesasAbiertasScreen', () {
    testWidgets(
      'HistorialComandasScreen filtra por Cliente, Mesero y Producto y renderiza Categoría, Cantidad, Precio Unitario, Fecha y Mesero',
      (tester) async {
        tester.view.physicalSize = const Size(1280, 900);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final ahora = DateTime.now();
        final creado1 = DateTime(ahora.year, ahora.month, ahora.day, 20, 45);
        final creado2 = DateTime(ahora.year, ahora.month, ahora.day, 21, 15);
        final fechaSoloDia = DateTime(ahora.year, ahora.month, ahora.day);

        final comandas = [
          Comanda(
            id: 'cmd-100001',
            numeroTicket: 'CMD-101',
            fecha: fechaSoloDia,
            createdAt: creado1,
            nombreCliente: 'Jesús Ríos',
            sedeId: 'sede-1',
            precioTotal: 6.00,
            mesa: 'BARRA',
            mesero: 'Vladimir Argüelles',
            detalles: [
              ComandaDetalle(
                id: 'det-1',
                comandaId: 'cmd-100001',
                productoBarraId: 'prod-nestea-limon',
                nombreProducto: 'Nestea Limon',
                categoria: 'Sin Alcohol & Jugos',
                cantidad: 2,
                precioUnitario: 3.00,
              ),
            ],
          ),
          Comanda(
            id: 'cmd-100002',
            numeroTicket: 'CMD-102',
            fecha: fechaSoloDia,
            createdAt: creado2,
            nombreCliente: 'María Pérez',
            sedeId: 'sede-1',
            precioTotal: 10.00,
            mesa: 'Mesa 2',
            mesero: 'Ilario Medina',
            detalles: [
              ComandaDetalle(
                id: 'det-2',
                comandaId: 'cmd-100002',
                productoBarraId: 'prod-promo-balde-feria',
                nombreProducto: 'Promo Balde Feria (12x Cerveza Polar Negra)',
                categoria: 'Promociones',
                cantidad: 1,
                precioUnitario: 10.00,
              ),
            ],
          ),
        ];

        final fakeService = FakeComandasService(
          productos: _catalogoPrueba(),
          historialComandas: comandas,
          selectorOptions: const ComandaSelectorOptions(
            clientes: ['Jesús Ríos', 'María Pérez'],
            meseros: ['Vladimir Argüelles', 'Ilario Medina'],
          ),
        );

        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.darkTheme,
            home: HistorialComandasScreen(service: fakeService),
          ),
        );
        await tester.pumpAndSettle();

        final fechaEsperada1 =
            '${DateFormat('dd/MM/yyyy').format(fechaSoloDia)} - ${DateFormat('HH:mm').format(creado1.toLocal())}';

        // Verifica que renderiza Cliente, Fecha + hora de createdAt y Mesero en el listado
        expect(find.text('Jesús Ríos'), findsOneWidget);
        expect(find.text('María Pérez'), findsOneWidget);
        expect(find.text('Vladimir Argüelles'), findsOneWidget);
        expect(find.text('Ilario Medina'), findsOneWidget);
        expect(find.text(fechaEsperada1), findsOneWidget);

        // Expandir la primera comanda para inspeccionar detalle completo
        await tester.tap(find.text('Jesús Ríos'));
        await tester.pumpAndSettle();

        expect(find.text('2x  Nestea Limon'), findsOneWidget);
        expect(find.text('Sin Alcohol & Jugos'), findsOneWidget);
        expect(find.text('\$3.00 c/u'), findsOneWidget);
        expect(find.text('\$6.00'), findsWidgets);

        // Filtrar por Mesero usando ComandaFiltroTextoSelector
        final meseroFilter = find.widgetWithText(TextFormField, 'Mesero');
        await tester.tap(meseroFilter);
        await tester.pumpAndSettle();
        await tester.enterText(meseroFilter, 'ilario');
        await tester.pumpAndSettle();
        await tester.tap(find.text('Ilario Medina').last);
        await tester.pumpAndSettle();

        expect(find.text('María Pérez'), findsOneWidget);
        expect(find.text('Jesús Ríos'), findsNothing);
        expect(fakeService.historialQueries.last.filtroMesero, 'Ilario Medina');

        // Filtrar también por Cliente y Producto
        final clienteFilter = find.widgetWithText(TextFormField, 'Cliente');
        await tester.enterText(clienteFilter, 'maria');
        await tester.pumpAndSettle();
        expect(fakeService.historialQueries.last.filtroCliente, 'maria');

        final productoFilter = find.widgetWithText(TextFormField, 'Producto');
        await tester.enterText(productoFilter, 'balde');
        await tester.pumpAndSettle();
        expect(fakeService.historialQueries.last.filtroProducto, 'balde');
        expect(find.text('María Pérez'), findsOneWidget);
      },
    );

    testWidgets(
      'VerRegistroScreen y MesasAbiertasScreen muestran fecha, mesero, categoría y precio unitario',
      (tester) async {
        tester.view.physicalSize = const Size(1000, 900);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final fecha = DateTime(2026, 12, 9);
        final creado = DateTime(2026, 12, 9, 19, 30);

        final cmd = Comanda(
          id: 'cmd-200001',
          numeroTicket: 'CMD-201',
          fecha: fecha,
          createdAt: creado,
          nombreCliente: 'Carlos Mendoza',
          sedeId: 'sede-1',
          precioTotal: 13.00,
          mesa: 'Mesa 4',
          mesero: 'Kleiber Dales',
          estado: 'ABIERTA',
          detalles: [
            ComandaDetalle(
              id: 'det-201',
              comandaId: 'cmd-200001',
              productoBarraId: 'prod-nestea-durazno',
              nombreProducto: 'Nestea Durazno',
              categoria: 'Sin Alcohol & Jugos',
              cantidad: 1,
              precioUnitario: 3.00,
            ),
            ComandaDetalle(
              id: 'det-202',
              comandaId: 'cmd-200001',
              productoBarraId: 'prod-promo-balde-feria',
              nombreProducto: 'Promo Balde Feria (12x Cerveza Polar Negra)',
              categoria: 'Promociones',
              cantidad: 1,
              precioUnitario: 10.00,
            ),
          ],
        );

        final fakeService = FakeComandasService(
          productos: _catalogoPrueba(),
          comandasAbiertas: [cmd],
          historialComandas: [cmd],
          selectorOptions: const ComandaSelectorOptions(
            clientes: ['Carlos Mendoza'],
            meseros: ['Kleiber Dales'],
          ),
        );

        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.darkTheme,
            home: VerRegistroScreen(fechaInicial: fecha, service: fakeService),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Carlos Mendoza'), findsOneWidget);
        expect(find.text('Kleiber Dales'), findsOneWidget);
        expect(find.textContaining('09/12/2026'), findsWidgets);

        await tester.tap(find.text('Carlos Mendoza'));
        await tester.pumpAndSettle();

        expect(find.text('Sin Alcohol & Jugos'), findsOneWidget);
        expect(find.text('Promociones'), findsOneWidget);
        expect(find.text('\$3.00 c/u'), findsOneWidget);
        expect(find.text('\$10.00 c/u'), findsOneWidget);

        // Ahora verificar MesasAbiertasScreen
        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.darkTheme,
            home: MesasAbiertasScreen(
              service: fakeService,
              getSedeId: () async => 'sede-1',
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Carlos Mendoza'), findsOneWidget);
        expect(find.text('Kleiber Dales'), findsOneWidget);
        expect(find.text('09/12/2026'), findsOneWidget);
        expect(find.text('Sin Alcohol & Jugos'), findsOneWidget);
        expect(find.text('Promociones'), findsOneWidget);
        expect(find.text('\$3.00 c/u'), findsOneWidget);
        expect(find.text('\$10.00 c/u'), findsOneWidget);
      },
    );
  });
}

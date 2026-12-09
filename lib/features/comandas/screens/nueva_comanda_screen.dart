import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';

import '../../../core/config/supabase_config.dart';
import '../../../core/theme/app_theme.dart';
import '../models/comanda_model.dart';
import '../services/comandas_service.dart';
import '../widgets/comanda_filter_selector.dart';
import '../widgets/comanda_ui_helpers.dart';
import '../widgets/escanear_ticket_dialog.dart';
import '../widgets/mesas_abiertas_widget.dart';

/// Pantalla táctil de gestión de comandas de barra:
/// - Despacho por rondas a cuenta abierta (botón DESPACHAR con ticket térmico POS)
/// - Widget de Mesas / Cuentas Abiertas para seguimiento continuo
/// - Botón REGISTRAR para cobrar y liquidar la comanda al finalizar el cliente
class NuevaComandaScreen extends StatefulWidget {
  final Comanda? comandaInicial;
  final VoidCallback? onComandaDespachada;
  final ComandasService? service;
  final Future<String> Function()? getSedeId;

  const NuevaComandaScreen({
    super.key,
    this.comandaInicial,
    this.onComandaDespachada,
    this.service,
    this.getSedeId,
  });

  @override
  State<NuevaComandaScreen> createState() => _NuevaComandaScreenState();
}

class _NuevaComandaScreenState extends State<NuevaComandaScreen> {
  final _formKey = GlobalKey<FormState>();
  late final ComandasService _service = widget.service ?? ComandasService();

  // Controladores de formulario
  final _clienteController = TextEditingController();
  final _mesaController = TextEditingController(text: 'BARRA');
  final _meseroController = TextEditingController(text: 'ILARIO MEDINA');
  final _notasController = TextEditingController();
  final _filtroProductoController = TextEditingController();
  final ValueNotifier<int> _carritoRevision = ValueNotifier<int>(0);

  // Estado de fecha y selectores
  DateTime _fechaComanda = DateTime.now();
  List<String> _clientesOpciones = const [];
  List<String> _meserosOpciones = const [];
  String? _errorOpciones;
  bool _meseroEditadoManualmente = false;
  String _meseroPredeterminado = 'Ilario Medina';

  // Estado del catálogo y carrito
  List<ProductoBarra> _productos = [];
  bool _cargandoProductos = true;
  String _categoriaSeleccionada = 'Todas';

  // Carrito de compras de la ronda actual: key -> { 'producto', 'categoria', 'cantidad', 'precio_unitario', 'nombre_personalizado' }
  final Map<String, Map<String, dynamic>> _carrito = {};
  bool _enviando = false;
  BuildContext? _sheetContext;

  // Estado de Cuentas / Mesas Abiertas
  List<Comanda> _mesasAbiertas = [];
  Comanda? _comandaAbiertaSeleccionada;
  bool _cargandoMesas = false;

  static const List<String> _categoriasBase = [
    'Todas',
    'Cocteles',
    'Sin Alcohol & Jugos',
    'Licores & Destilados',
    'Cervezas',
    'Promociones',
    'Ofertas & Servicios',
  ];

  List<String> get _categoriasDisponibles {
    final result = <String>[..._categoriasBase];
    final existentes = result.map((c) => c.toLowerCase()).toSet();
    for (final prod in _productos) {
      final cat = prod.categoria.trim();
      if (cat.isNotEmpty && existentes.add(cat.toLowerCase())) {
        result.add(cat);
      }
    }
    return result;
  }

  Future<String> _resolveSedeId() =>
      (widget.getSedeId ?? SupabaseConfig.getSedePrincipalId)();

  @override
  void initState() {
    super.initState();
    if (widget.comandaInicial != null) {
      _aplicarMesaAbierta(widget.comandaInicial!);
    }
    _cargarDatosIniciales();
  }

  @override
  void didUpdateWidget(NuevaComandaScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.comandaInicial != oldWidget.comandaInicial &&
        widget.comandaInicial != null) {
      _seleccionarMesaAbierta(widget.comandaInicial!);
    }
  }

  @override
  void dispose() {
    _clienteController.dispose();
    _mesaController.dispose();
    _meseroController.dispose();
    _notasController.dispose();
    _filtroProductoController.dispose();
    _carritoRevision.dispose();
    super.dispose();
  }

  Future<void> _cargarDatosIniciales() async {
    await Future.wait([
      _cargarProductos(),
      _cargarMesasAbiertas(),
      _cargarOpcionesYMesero(),
    ]);
  }

  Future<void> _cargarOpcionesYMesero() async {
    ComandaSelectorOptions? opciones;
    String? errorOpciones;
    String? meseroActual;

    await Future.wait([
      () async {
        try {
          opciones = await _service.getSelectorOptions();
        } catch (e) {
          errorOpciones = 'No se pudieron cargar las listas sugeridas; puedes escribir manualmente.';
        }
      }(),
      () async {
        try {
          meseroActual = await _service.getMeseroUsuarioActual();
        } catch (_) {
          meseroActual = null;
        }
      }(),
    ]);

    if (!mounted) return;

    setState(() {
      _errorOpciones = errorOpciones;
      if (opciones != null) {
        _clientesOpciones = opciones!.clientes;
        _meserosOpciones = opciones!.meseros;
      }

      final perfilLimpio = meseroActual?.trim() ?? '';
      if (perfilLimpio.isNotEmpty) {
        _meseroPredeterminado = perfilLimpio;
        final existe = _meserosOpciones.any(
          (m) =>
              normalizarTextoFiltro(m) == normalizarTextoFiltro(perfilLimpio),
        );
        if (!existe) {
          _meserosOpciones = [perfilLimpio, ..._meserosOpciones];
        }
      } else {
        final matchIlario = _meserosOpciones
            .where((m) => normalizarTextoFiltro(m) == 'ilario medina')
            .firstOrNull;
        _meseroPredeterminado = matchIlario ?? 'Ilario Medina';
      }

      if (_comandaAbiertaSeleccionada == null &&
          (!_meseroEditadoManualmente ||
              _meseroController.text.trim().isEmpty)) {
        _meseroController.text = _meseroPredeterminado;
      }
    });
  }

  Future<void> _cargarProductos() async {
    setState(() => _cargandoProductos = true);
    try {
      final list = await _service.getProductosBarra();
      if (mounted) {
        setState(() {
          _productos = list;
          _cargandoProductos = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() => _cargandoProductos = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error al cargar catálogo de productos: $e'),
            backgroundColor: AppTheme.errorCoral,
          ),
        );
      }
    }
  }

  Future<void> _cargarMesasAbiertas() async {
    setState(() => _cargandoMesas = true);
    try {
      final sedeId = await _resolveSedeId();
      final list = await _service.getComandasAbiertas(sedeId: sedeId);
      if (mounted) {
        setState(() {
          _mesasAbiertas = list;
          _cargandoMesas = false;
          // Si había una comanda seleccionada, actualizar sus datos del servidor
          if (_comandaAbiertaSeleccionada != null) {
            final match = list
                .where((c) => c.id == _comandaAbiertaSeleccionada!.id)
                .firstOrNull;
            _comandaAbiertaSeleccionada = match;
          }
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() => _cargandoMesas = false);
      }
    }
  }

  void _aplicarMesaAbierta(Comanda cmd) {
    _comandaAbiertaSeleccionada = cmd;
    _fechaComanda = cmd.fecha;
    _clienteController.text = cmd.nombreCliente;
    _mesaController.text = cmd.mesa;
    _meseroController.text = cmd.mesero;
    _meseroEditadoManualmente = false;
    _notasController.clear();
    _carrito.clear();
    _carritoRevision.value++;
  }

  void _seleccionarMesaAbierta(Comanda cmd) {
    setState(() => _aplicarMesaAbierta(cmd));
  }

  void _iniciarNuevaCuenta() {
    setState(() {
      _comandaAbiertaSeleccionada = null;
      _fechaComanda = DateTime.now();
      _clienteController.clear();
      _mesaController.text = 'BARRA';
      _meseroController.text = _meseroPredeterminado;
      _meseroEditadoManualmente = false;
      _notasController.clear();
      _carrito.clear();
      _carritoRevision.value++;
    });
  }

  Future<void> _seleccionarFechaComanda() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _fechaComanda,
      firstDate: DateTime(2024, 1, 1),
      lastDate: DateTime(2032, 12, 31),
      builder: (context, child) {
        return Theme(
          data: Theme.of(context).copyWith(
            colorScheme: const ColorScheme.dark(
              primary: AppTheme.primaryAmber,
              onPrimary: AppTheme.background,
              surface: AppTheme.surface,
              onSurface: AppTheme.textPrimary,
            ),
          ),
          child: child!,
        );
      },
    );

    if (picked != null && mounted) {
      setState(() {
        _fechaComanda = DateTime(picked.year, picked.month, picked.day);
      });
    }
  }

  double get _totalRondaActual {
    double total = 0.0;
    for (final item in _carrito.values) {
      final ProductoBarra prod = item['producto'] as ProductoBarra;
      final double cant = (item['cantidad'] as num).toDouble();
      final double precio =
          (item['precio_unitario'] as num?)?.toDouble() ?? prod.precioVenta;
      total += (cant * precio);
    }
    return total;
  }

  double get _totalAcumuladoCuenta {
    final base = _comandaAbiertaSeleccionada?.precioTotal ?? 0.0;
    return base + _totalRondaActual;
  }

  int get _proximaRonda {
    if (_comandaAbiertaSeleccionada != null) {
      return _comandaAbiertaSeleccionada!.ronda + 1;
    }
    return 1;
  }

  void _agregarOIncrementar(ProductoBarra prod) {
    final nombreLower = prod.nombre.toLowerCase();
    if (nombreLower.contains('promo coctel')) {
      _mostrarDialogoPromoCocteles(prod);
      return;
    }
    if (nombreLower.contains('promo balde')) {
      _mostrarDialogoPromoBalde(prod);
      return;
    }

    setState(() {
      if (_carrito.containsKey(prod.id)) {
        _carrito[prod.id]!['cantidad'] =
            (_carrito[prod.id]!['cantidad'] as num).toDouble() + 1.0;
      } else {
        _carrito[prod.id] = {
          'producto': prod,
          'categoria': prod.categoria,
          'cantidad': 1.0,
          'precio_unitario': prod.precioVenta,
          'nombre_personalizado': prod.nombre,
        };
      }
      _carritoRevision.value++;
    });
  }

  void _incrementar(String key) {
    setState(() {
      if (_carrito.containsKey(key)) {
        final cantActual = (_carrito[key]!['cantidad'] as num).toDouble();
        _carrito[key]!['cantidad'] = cantActual + 1.0;
        _carritoRevision.value++;
      }
    });
  }

  void _decrementar(String key) {
    setState(() {
      if (_carrito.containsKey(key)) {
        final cantActual = (_carrito[key]!['cantidad'] as num).toDouble();
        if (cantActual > 1.0) {
          _carrito[key]!['cantidad'] = cantActual - 1.0;
        } else {
          _carrito.remove(key);
        }
        _carritoRevision.value++;
      }
    });
  }

  Future<void> _editarCantidadItem(String key) async {
    final item = _carrito[key];
    if (item == null) return;
    final prod = item['producto'] as ProductoBarra;
    final nombre = item['nombre_personalizado'] as String? ?? prod.nombre;
    final cantActual = (item['cantidad'] as num).toDouble();

    final nuevaCantidad = await showDialog<double>(
      context: context,
      builder: (_) => _EditarValorComandaDialog(
        title: 'Cantidad: $nombre',
        labelText: 'Cantidad *',
        hintText: 'Ej. 2 o 1.5',
        icon: Icons.numbers,
        initialText: formatearCantidadComanda(cantActual),
        confirmLabel: 'Guardar',
        validator: (val) {
          final parsed = double.tryParse(
            (val ?? '').trim().replaceAll(',', '.'),
          );
          if (parsed == null || parsed <= 0) {
            return 'Ingrese una cantidad mayor a 0';
          }
          return null;
        },
      ),
    );

    if (nuevaCantidad != null && mounted && _carrito.containsKey(key)) {
      setState(() {
        _carrito[key]!['cantidad'] = nuevaCantidad;
        _carritoRevision.value++;
      });
    }
  }

  Future<void> _editarPrecioItem(String key) async {
    final item = _carrito[key];
    if (item == null) return;
    final prod = item['producto'] as ProductoBarra;
    final nombre = item['nombre_personalizado'] as String? ?? prod.nombre;
    final precioActual =
        (item['precio_unitario'] as num?)?.toDouble() ?? prod.precioVenta;

    final nuevoPrecio = await showDialog<double>(
      context: context,
      builder: (_) => _EditarValorComandaDialog(
        title: 'Precio Unitario: $nombre',
        labelText: 'Precio Unitario (\$) *',
        hintText: 'Ej. 3.00',
        icon: Icons.attach_money,
        initialText: precioActual.toStringAsFixed(2),
        confirmLabel: 'Actualizar',
        validator: (val) {
          final parsed = double.tryParse(
            (val ?? '').trim().replaceAll(',', '.'),
          );
          if (parsed == null || parsed < 0) {
            return 'Ingrese un precio válido (>= 0)';
          }
          return null;
        },
      ),
    );

    if (nuevoPrecio != null && mounted && _carrito.containsKey(key)) {
      setState(() {
        _carrito[key]!['precio_unitario'] = nuevoPrecio;
        _carritoRevision.value++;
      });
    }
  }

  /// Abre el diálogo interactivo para escanear una comanda/ticket físico con cámara o galería
  Future<void> _abrirDialogoEscanearTicket() async {
    if (_productos.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('El catálogo de productos aún se está cargando...'),
          backgroundColor: AppTheme.warningAmber,
        ),
      );
      return;
    }

    final resultado = await EscanearTicketDialog.mostrar(
      context,
      catalogo: _productos,
    );

    if (resultado == null || !mounted) return;

    setState(() {
      // 1. Asignar cliente si fue detectado y el campo está vacío o es por defecto
      if (resultado.cliente != null && resultado.cliente!.isNotEmpty) {
        if (_clienteController.text.trim().isEmpty ||
            _clienteController.text.trim().toLowerCase() == 'cliente barra') {
          _clienteController.text = resultado.cliente!;
        }
      }

      // 2. Asignar mesero si fue detectado
      if (resultado.mesero != null && resultado.mesero!.isNotEmpty) {
        _meseroController.text = resultado.mesero!;
      }

      // 3. Documentar folio / número de ticket físico y productos identificados en notas
      final listaProductosNotas = <String>[];
      final itemsParaNotas = resultado.todosLosItems.isNotEmpty
          ? resultado.todosLosItems
          : resultado.items;

      for (final item in itemsParaNotas) {
        final cant = item.cantidad % 1 == 0
            ? item.cantidad.toInt().toString()
            : item.cantidad.toString();
        final nombre = item.productoSugerido?.nombre ?? item.nombreDetectado;

        if (item.nombreDetectado.contains('>>')) {
          final mod = item.nombreDetectado
              .split('>>')
              .sublist(1)
              .join('>>')
              .trim();
          if (mod.isNotEmpty &&
              !nombre.toLowerCase().contains(mod.toLowerCase())) {
            listaProductosNotas.add('${cant}X $nombre >> $mod');
            continue;
          }
        }
        listaProductosNotas.add('${cant}X $nombre');
      }

      final textoProductos = listaProductosNotas.join(', ');
      final tieneFolio =
          resultado.numeroTicket != null &&
          resultado.numeroTicket!.trim().isNotEmpty;
      final tagTicket = tieneFolio
          ? '[Ticket Físico: ${resultado.numeroTicket!.trim()}]'
          : '[Ticket Físico]';

      final textoNotaTicket = textoProductos.isNotEmpty
          ? '$tagTicket $textoProductos'
          : tagTicket;

      if (_notasController.text.trim().isEmpty) {
        _notasController.text = textoNotaTicket;
      } else if (textoProductos.isNotEmpty &&
          !_notasController.text.contains(textoProductos)) {
        if (tieneFolio && _notasController.text.contains(tagTicket)) {
          _notasController.text = _notasController.text.replaceAll(
            tagTicket,
            textoNotaTicket,
          );
        } else {
          _notasController.text =
              '${_notasController.text.trim()} | $textoNotaTicket';
        }
      } else if (!_notasController.text.contains(tagTicket)) {
        _notasController.text = '${_notasController.text.trim()} $tagTicket';
      }

      // 4. Agregar productos vinculados al carrito de la ronda actual
      int agregados = 0;
      for (final item in resultado.items) {
        final prod = item.productoSugerido;
        if (prod == null) continue;

        final key = prod.id;
        final cant = item.cantidad;

        if (_carrito.containsKey(key)) {
          final cantActual = (_carrito[key]!['cantidad'] as num).toDouble();
          _carrito[key]!['cantidad'] = cantActual + cant;
        } else {
          _carrito[key] = {
            'producto': prod,
            'categoria': prod.categoria,
            'cantidad': cant,
            'precio_unitario': prod.precioVenta,
            'nombre_personalizado': prod.nombre,
          };
        }
        agregados++;
      }
      _carritoRevision.value++;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            '$agregados productos importados del ticket a la ronda actual',
          ),
          backgroundColor: AppTheme.successMint,
          duration: const Duration(seconds: 4),
        ),
      );
    });
  }

  /// Diálogo táctil para seleccionar los 2 cócteles de la promoción 2x1.
  /// Calcula automáticamente el precio colocando el valor del cóctel de mayor valor.
  Future<void> _mostrarDialogoPromoCocteles(ProductoBarra prodPromo) async {
    final cocteles = _productos
        .where((p) => p.categoria.toLowerCase().contains('coctel') && p.activo)
        .toList();

    if (cocteles.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('No hay cócteles activos disponibles en el catálogo'),
          backgroundColor: AppTheme.warningAmber,
        ),
      );
      return;
    }

    ProductoBarra coctel1 = cocteles.first;
    ProductoBarra coctel2 = cocteles.length > 1 ? cocteles[1] : cocteles.first;

    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setDialogState) {
          final p1 = coctel1.precioVenta;
          final p2 = coctel2.precioVenta;
          final precioFinal = math.max(p1, p2);
          final ahorro = math.min(p1, p2);

          return AlertDialog(
            backgroundColor: AppTheme.surface,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
              side: const BorderSide(color: AppTheme.primaryAmber, width: 1.5),
            ),
            title: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: AppTheme.primaryAmber.withValues(alpha: 0.2),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Icon(
                    Icons.local_bar,
                    color: AppTheme.primaryAmber,
                    size: 24,
                  ),
                ),
                const SizedBox(width: 12),
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Promo Cócteles (2x1)',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                          color: AppTheme.textPrimary,
                        ),
                      ),
                      Text(
                        'Paga el cóctel de mayor valor',
                        style: TextStyle(
                          fontSize: 11,
                          color: AppTheme.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text(
                    'Seleccionar Cóctel 1:',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                      color: AppTheme.textSecondary,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    decoration: BoxDecoration(
                      color: AppTheme.surfaceVariant,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: AppTheme.borderLight),
                    ),
                    child: DropdownButtonHideUnderline(
                      child: DropdownButton<ProductoBarra>(
                        value: coctel1,
                        isExpanded: true,
                        dropdownColor: AppTheme.surface,
                        items: cocteles.map((c) {
                          return DropdownMenuItem<ProductoBarra>(
                            value: c,
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Expanded(
                                  child: Text(
                                    c.nombre,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                                Text(
                                  '\$${c.precioVenta.toStringAsFixed(2)}',
                                  style: const TextStyle(
                                    fontWeight: FontWeight.bold,
                                    color: AppTheme.primaryAmber,
                                  ),
                                ),
                              ],
                            ),
                          );
                        }).toList(),
                        onChanged: (val) {
                          if (val != null) {
                            setDialogState(() => coctel1 = val);
                          }
                        },
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  const Text(
                    'Seleccionar Cóctel 2:',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                      color: AppTheme.textSecondary,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    decoration: BoxDecoration(
                      color: AppTheme.surfaceVariant,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: AppTheme.borderLight),
                    ),
                    child: DropdownButtonHideUnderline(
                      child: DropdownButton<ProductoBarra>(
                        value: coctel2,
                        isExpanded: true,
                        dropdownColor: AppTheme.surface,
                        items: cocteles.map((c) {
                          return DropdownMenuItem<ProductoBarra>(
                            value: c,
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Expanded(
                                  child: Text(
                                    c.nombre,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                                Text(
                                  '\$${c.precioVenta.toStringAsFixed(2)}',
                                  style: const TextStyle(
                                    fontWeight: FontWeight.bold,
                                    color: AppTheme.primaryAmber,
                                  ),
                                ),
                              ],
                            ),
                          );
                        }).toList(),
                        onChanged: (val) {
                          if (val != null) {
                            setDialogState(() => coctel2 = val);
                          }
                        },
                      ),
                    ),
                  ),
                  const SizedBox(height: 18),

                  // Caja de cálculo dinámico y comparativa
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: AppTheme.surfaceVariant,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: AppTheme.primaryAmber.withValues(alpha: 0.4),
                      ),
                    ),
                    child: Column(
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Expanded(
                              child: Text(
                                coctel1.nombre,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 12,
                                  color: AppTheme.textSecondary,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Text(
                              '\$${p1.toStringAsFixed(2)}',
                              style: const TextStyle(
                                fontSize: 12,
                                color: AppTheme.textSecondary,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Expanded(
                              child: Text(
                                coctel2.nombre,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 12,
                                  color: AppTheme.textSecondary,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Text(
                              '\$${p2.toStringAsFixed(2)}',
                              style: const TextStyle(
                                fontSize: 12,
                                color: AppTheme.textSecondary,
                              ),
                            ),
                          ],
                        ),
                        const Divider(height: 14),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            const Expanded(
                              child: Text(
                                'PRECIO PROMO (Mayor Valor):',
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.bold,
                                  color: AppTheme.textPrimary,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Text(
                              '\$${precioFinal.toStringAsFixed(2)}',
                              style: const TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.w900,
                                color: AppTheme.primaryAmber,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: AppTheme.successMint.withValues(alpha: 0.15),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            '¡Ahorras \$${ahorro.toStringAsFixed(2)}! El cóctel de menor valor es GRATIS',
                            style: const TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.bold,
                              color: AppTheme.successMint,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(ctx).pop(),
                child: const Text('Cancelar'),
              ),
              ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppTheme.primaryAmber,
                  foregroundColor: AppTheme.background,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 10,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
                icon: const Icon(Icons.add_shopping_cart, size: 18),
                label: Text(
                  'Añadir Promo (\$${precioFinal.toStringAsFixed(2)})',
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
                onPressed: () {
                  final key =
                      'promo_coctel_${DateTime.now().millisecondsSinceEpoch}';
                  final categoriaPromo = prodPromo.categoria.trim().isNotEmpty
                      ? prodPromo.categoria.trim()
                      : 'Promociones';
                  setState(() {
                    _carrito[key] = {
                      'producto': prodPromo,
                      'categoria': categoriaPromo,
                      'nombre_personalizado':
                          'Promo Cócteles 2x1 (${coctel1.nombre} + ${coctel2.nombre})',
                      'precio_unitario': precioFinal,
                      'cantidad': 1.0,
                      'coctel1': coctel1,
                      'coctel2': coctel2,
                    };
                    _carritoRevision.value++;
                  });
                  Navigator.of(ctx).pop();
                },
              ),
            ],
          );
        },
      ),
    );
  }

  /// Diálogo táctil para seleccionar la cerveza del balde (12 unidades) por REF. 10.00
  Future<void> _mostrarDialogoPromoBalde(ProductoBarra prodPromo) async {
    final cervezas = _productos
        .where(
          (p) =>
              p.categoria.toLowerCase().contains('cerveza') &&
              p.activo &&
              !p.nombre.toLowerCase().contains('balde') &&
              !p.nombre.toLowerCase().contains('caja'),
        )
        .toList();

    ProductoBarra? cervezaSeleccionada = cervezas.isNotEmpty
        ? cervezas.first
        : null;

    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setDialogState) {
          return AlertDialog(
            backgroundColor: AppTheme.surface,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
              side: const BorderSide(color: AppTheme.primaryAmber, width: 1.5),
            ),
            title: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: AppTheme.primaryAmber.withValues(alpha: 0.2),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Icon(
                    Icons.sports_bar,
                    color: AppTheme.primaryAmber,
                    size: 24,
                  ),
                ),
                const SizedBox(width: 12),
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Promo Balde Feria (12 Cervezas)',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                          color: AppTheme.textPrimary,
                        ),
                      ),
                      Text(
                        'Promoción REF. \$10.00',
                        style: TextStyle(
                          fontSize: 11,
                          color: AppTheme.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text(
                  'Seleccionar Cerveza del Balde:',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                    color: AppTheme.textSecondary,
                  ),
                ),
                const SizedBox(height: 8),
                if (cervezas.isEmpty)
                  const Text('No hay cervezas registradas en catálogo')
                else
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    decoration: BoxDecoration(
                      color: AppTheme.surfaceVariant,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: AppTheme.borderLight),
                    ),
                    child: DropdownButtonHideUnderline(
                      child: DropdownButton<ProductoBarra>(
                        value: cervezaSeleccionada,
                        isExpanded: true,
                        dropdownColor: AppTheme.surface,
                        items: cervezas.map((c) {
                          return DropdownMenuItem<ProductoBarra>(
                            value: c,
                            child: Text(c.nombre),
                          );
                        }).toList(),
                        onChanged: (val) {
                          if (val != null) {
                            setDialogState(() => cervezaSeleccionada = val);
                          }
                        },
                      ),
                    ),
                  ),
                const SizedBox(height: 16),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: AppTheme.surfaceVariant,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Flexible(child: Text('Contenido:')),
                      SizedBox(width: 8),
                      Flexible(
                        child: Text(
                          '12 Cervezas',
                          textAlign: TextAlign.right,
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            color: AppTheme.primaryAmber,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                const Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(
                      child: Text(
                        'TOTAL PROMO BALDE:',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    SizedBox(width: 8),
                    Text(
                      '\$10.00',
                      style: TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w900,
                        color: AppTheme.primaryAmber,
                      ),
                    ),
                  ],
                ),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(ctx).pop(),
                child: const Text('Cancelar'),
              ),
              ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppTheme.primaryAmber,
                  foregroundColor: AppTheme.background,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 10,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
                icon: const Icon(Icons.add_shopping_cart, size: 18),
                label: const Text(
                  'Añadir Promo Balde Feria (\$10.00)',
                  style: TextStyle(fontWeight: FontWeight.bold),
                ),
                onPressed: () {
                  final nombreCerveza =
                      cervezaSeleccionada?.nombre ?? 'Polar Light';
                  final key =
                      'promo_balde_${cervezaSeleccionada?.id ?? "def"}_${DateTime.now().millisecondsSinceEpoch}';
                  final categoriaPromo = prodPromo.categoria.trim().isNotEmpty
                      ? prodPromo.categoria.trim()
                      : 'Promociones';
                  setState(() {
                    _carrito[key] = {
                      'producto': prodPromo,
                      'categoria': categoriaPromo,
                      'nombre_personalizado':
                          'Promo Balde Feria (12x $nombreCerveza)',
                      'precio_unitario': 10.00,
                      'cantidad': 1.0,
                    };
                    _carritoRevision.value++;
                  });
                  Navigator.of(ctx).pop();
                },
              ),
            ],
          );
        },
      ),
    );
  }

  void _cerrarCarritoMovilSiAbierto() {
    if (_sheetContext != null && _sheetContext!.mounted) {
      Navigator.of(_sheetContext!).pop();
    }
    _sheetContext = null;
  }

  /// Acción principal: DESPACHAR RONDA A CUENTA ABIERTA
  /// Descuenta de inmediato insumos de la ronda e imprime ticket térmico con QR.
  Future<void> _despacharRonda() async {
    if (!(_formKey.currentState?.validate() ?? false)) {
      _cerrarCarritoMovilSiAbierto();
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Complete los campos obligatorios en Datos de la Orden',
          ),
          backgroundColor: AppTheme.warningAmber,
        ),
      );
      return;
    }

    if (_carrito.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Debe agregar al menos un producto a la ronda para despachar',
          ),
          backgroundColor: AppTheme.warningAmber,
        ),
      );
      return;
    }

    setState(() => _enviando = true);
    _carritoRevision.value++;

    try {
      final clienteNombre = _clienteController.text.trim();
      final mesaNombre = _mesaController.text.trim().isEmpty
          ? 'BARRA'
          : _mesaController.text.trim();
      final meseroNombre = _meseroController.text.trim().isEmpty
          ? _meseroPredeterminado
          : _meseroController.text.trim();
      final notasComanda = _notasController.text.trim();
      final sedeId = await _resolveSedeId();

      final List<Map<String, dynamic>> itemsPayload = [];

      for (final it in _carrito.values) {
        final ProductoBarra p = it['producto'] as ProductoBarra;
        final double cant = (it['cantidad'] as num).toDouble();
        final double precio =
            (it['precio_unitario'] as num?)?.toDouble() ?? p.precioVenta;
        final String nombre = it['nombre_personalizado'] as String? ?? p.nombre;
        final String categoriaItem =
            (it['categoria'] as String?)?.trim().isNotEmpty == true
            ? (it['categoria'] as String).trim()
            : p.categoria.trim();

        // Si es una Promo 2x1 de cócteles con 2 cócteles para descuento de escandallo:
        final ProductoBarra? c1 = it['coctel1'] as ProductoBarra?;
        final ProductoBarra? c2 = it['coctel2'] as ProductoBarra?;
        if (c1 != null && c2 != null) {
          final catPromo = categoriaItem.isNotEmpty
              ? categoriaItem
              : 'Promociones';
          itemsPayload.add({
            'producto_barra_id': c1.id,
            'nombre_producto': 'Promo 2x1: ${c1.nombre}',
            'categoria': catPromo,
            'cantidad': cant,
            'precio_unitario': precio,
          });
          itemsPayload.add({
            'producto_barra_id': c2.id,
            'nombre_producto': 'Promo 2x1: ${c2.nombre} (Gratis)',
            'categoria': catPromo,
            'cantidad': cant,
            'precio_unitario': 0.00,
          });
        } else {
          itemsPayload.add({
            'producto_barra_id': p.id,
            'nombre_producto': nombre,
            'categoria': categoriaItem,
            'cantidad': cant,
            'precio_unitario': precio,
          });
        }
      }

      final resultado = await _service.despacharRonda(
        comandaId: _comandaAbiertaSeleccionada?.id,
        nombreCliente: clienteNombre,
        mesa: mesaNombre,
        mesero: meseroNombre,
        sedeId: sedeId,
        items: itemsPayload,
        notas: notasComanda.isEmpty ? null : notasComanda,
        fecha: _fechaComanda,
      );

      final comandaId = resultado['comanda_id']?.toString() ?? '';

      // Recargar mesas abiertas y opciones en segundo plano
      await _cargarMesasAbiertas();
      await _cargarOpcionesYMesero();

      if (mounted) {
        setState(() {
          _carrito.clear();
          _notasController.clear();
          _carritoRevision.value++;
          // Mantener la mesa abierta seleccionada para siguientes rondas
          _comandaAbiertaSeleccionada = _mesasAbiertas
              .where((c) => c.id == comandaId)
              .firstOrNull;
        });

        _cerrarCarritoMovilSiAbierto();

        if (widget.onComandaDespachada != null) {
          widget.onComandaDespachada!();
        }
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error al despachar ronda: $e'),
            backgroundColor: AppTheme.errorCoral,
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _enviando = false);
        _carritoRevision.value++;
      }
    }
  }

  /// Acción secundaria: REGISTRAR Y CERRAR CUENTA ABIERTA
  /// Se ejecuta cuando el cliente solicita la cuenta final para pagar antes de retirarse.
  Future<void> _cerrarComandaFinal() async {
    if (_comandaAbiertaSeleccionada == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Seleccione una mesa abierta para registrar su cierre'),
          backgroundColor: AppTheme.warningAmber,
        ),
      );
      return;
    }

    final cmd = _comandaAbiertaSeleccionada!;
    String metodoSeleccionado = 'EFECTIVO_USD';

    final confirmado = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setModalState) => AlertDialog(
          backgroundColor: AppTheme.surface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          title: Row(
            children: [
              const Icon(
                Icons.check_circle_outline,
                color: AppTheme.primaryAmber,
                size: 24,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text('Registrar Comanda de ${cmd.nombreCliente}'),
              ),
            ],
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Mesa: ${cmd.mesa.toUpperCase()} • Rondas servidas: ${cmd.ronda}',
                style: const TextStyle(
                  color: AppTheme.textSecondary,
                  fontSize: 13,
                ),
              ),
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: AppTheme.surfaceVariant,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text(
                      'TOTAL A CANCELAR:',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 14,
                      ),
                    ),
                    Text(
                      '\$${cmd.precioTotal.toStringAsFixed(2)}',
                      style: const TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.w900,
                        color: AppTheme.primaryAmber,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              const Text(
                'Método de Pago:',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                  color: AppTheme.textSecondary,
                ),
              ),
              const SizedBox(height: 6),
              DropdownButtonFormField<String>(
                initialValue: metodoSeleccionado,
                decoration: InputDecoration(
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 8,
                  ),
                  filled: true,
                  fillColor: AppTheme.surfaceVariant,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(8),
                  ),
                ),
                items: const [
                  DropdownMenuItem(
                    value: 'EFECTIVO_USD',
                    child: Text('Efectivo USD (\$)'),
                  ),
                  DropdownMenuItem(
                    value: 'PAGO_MOVIL_BS',
                    child: Text('Pago Móvil (Bs.)'),
                  ),
                  DropdownMenuItem(
                    value: 'PUNTO_VENTA',
                    child: Text('Punto de Venta'),
                  ),
                  DropdownMenuItem(
                    value: 'TRANSFERENCIA',
                    child: Text('Transferencia'),
                  ),
                  DropdownMenuItem(value: 'MIXTO', child: Text('Pago Mixto')),
                ],
                onChanged: (val) {
                  if (val != null) {
                    setModalState(() => metodoSeleccionado = val);
                  }
                },
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('Volver'),
            ),
            ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: AppTheme.successMint,
                foregroundColor: AppTheme.background,
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 12,
                ),
              ),
              icon: const Icon(Icons.receipt_long, size: 18),
              label: const Text(
                'REGISTRAR Y CERRAR',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
              onPressed: () => Navigator.of(ctx).pop(true),
            ),
          ],
        ),
      ),
    );

    if (confirmado != true) return;

    setState(() => _enviando = true);
    _carritoRevision.value++;

    try {
      await _service.cerrarComandaAbierta(
        comandaId: cmd.id,
        metodoPago: metodoSeleccionado,
      );

      // Recargar mesas abiertas y resetear formulario tras registro exitoso
      await _cargarMesasAbiertas();

      if (mounted) {
        _iniciarNuevaCuenta();

        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              '¡Comanda de ${cmd.nombreCliente} registrada y liquidada con éxito por \$${cmd.precioTotal.toStringAsFixed(2)}!',
            ),
            backgroundColor: AppTheme.successMint,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error al registrar comanda: $e'),
            backgroundColor: AppTheme.errorCoral,
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _enviando = false);
        _carritoRevision.value++;
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final categorias = _categoriasDisponibles;
    final categoriaActiva = categorias.contains(_categoriaSeleccionada)
        ? _categoriaSeleccionada
        : 'Todas';
    final filtroProd = _filtroProductoController.text.trim();
    final productosFiltrados = _productos.where((p) {
      final matchCategoria =
          categoriaActiva == 'Todas' ||
          normalizarTextoFiltro(p.categoria) ==
              normalizarTextoFiltro(categoriaActiva);
      final matchTexto =
          filtroProd.isEmpty ||
          coincideFiltroTexto('${p.nombre} ${p.categoria}', filtroProd);
      return matchCategoria && matchTexto;
    }).toList();

    return Scaffold(
      backgroundColor: AppTheme.background,
      appBar: AppBar(
        title: Text(
          _comandaAbiertaSeleccionada != null
              ? 'Mesa: ${_comandaAbiertaSeleccionada!.mesa.toUpperCase()} [Ronda $_proximaRonda]'
              : 'Nueva Comanda',
        ),
        actions: [
          IconButton(
            icon: const Icon(
              Icons.document_scanner,
              color: AppTheme.primaryAmber,
            ),
            tooltip: 'Escanear Ticket Físico con Cámara',
            onPressed: _abrirDialogoEscanearTicket,
          ),
          IconButton(
            icon: const Icon(Icons.refresh),
            tooltip: 'Recargar catálogo y mesas',
            onPressed: _cargarDatosIniciales,
          ),
        ],
      ),
      body: LayoutBuilder(
        builder: (context, constraints) {
          final isWide = constraints.maxWidth > 850;

          if (isWide) {
            return Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Columna izquierda: Mesas Abiertas + Formulario + Catálogo
                Expanded(
                  flex: 6,
                  child: _buildCatalogoYFormulario(
                    productosFiltrados,
                    categorias: categorias,
                    categoriaActiva: categoriaActiva,
                  ),
                ),
                const VerticalDivider(width: 1),
                // Columna derecha: Resumen de Rondas Anteriores + Carrito Actual + Botones
                Expanded(flex: 4, child: _buildResumenCarrito(isWide: true)),
              ],
            );
          } else {
            return Column(
              children: [
                Expanded(
                  child: _buildCatalogoYFormulario(
                    productosFiltrados,
                    categorias: categorias,
                    categoriaActiva: categoriaActiva,
                  ),
                ),
                _buildBarraInferiorMovil(),
              ],
            );
          }
        },
      ),
    );
  }

  Widget _buildCatalogoYFormulario(
    List<ProductoBarra> productos, {
    required List<String> categorias,
    required String categoriaActiva,
  }) {
    return Form(
      key: _formKey,
      child: ListView(
        padding: const EdgeInsets.all(14.0),
        children: [
          // 1. WIDGET DE MESAS ABIERTAS
          MesasAbiertasWidget(
            comandasAbiertas: _mesasAbiertas,
            comandaSeleccionada: _comandaAbiertaSeleccionada,
            isLoading: _cargandoMesas,
            onSelectComanda: _seleccionarMesaAbierta,
            onNuevaComanda: _iniciarNuevaCuenta,
            onRecargar: _cargarMesasAbiertas,
          ),

          // 2. INDICADOR DE CUENTA ACTIVA SI EXISTE
          if (_comandaAbiertaSeleccionada != null)
            Container(
              margin: const EdgeInsets.only(bottom: 12),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppTheme.primaryAmber.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: AppTheme.primaryAmber),
              ),
              child: Row(
                children: [
                  const Icon(
                    Icons.edit_note,
                    color: AppTheme.primaryAmber,
                    size: 24,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'CUENTA ABIERTA: ${_comandaAbiertaSeleccionada!.nombreCliente.toUpperCase()}',
                          style: const TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 13,
                            color: AppTheme.primaryAmber,
                          ),
                        ),
                        Text(
                          'Mesa: ${_comandaAbiertaSeleccionada!.mesa} • Despachadas: ${_comandaAbiertaSeleccionada!.ronda} rondas • Total Acumulado: \$${_comandaAbiertaSeleccionada!.precioTotal.toStringAsFixed(2)}',
                          style: const TextStyle(
                            fontSize: 11,
                            color: AppTheme.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    icon: const Icon(
                      Icons.close,
                      size: 18,
                      color: AppTheme.textMuted,
                    ),
                    tooltip: 'Deseleccionar mesa',
                    onPressed: _iniciarNuevaCuenta,
                  ),
                ],
              ),
            ),

          // 3. DATOS DE LA COMANDA (CLIENTE, MESA, MESERO)
          Card(
            margin: const EdgeInsets.only(bottom: 14),
            child: Padding(
              padding: const EdgeInsets.all(14.0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Expanded(
                        child: Text(
                          'DATOS DE LA ORDEN',
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                            color: AppTheme.primaryAmber,
                            letterSpacing: 1.0,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: AppTheme.secondaryCyan.withValues(alpha: 0.2),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          'Ronda a Despachar: $_proximaRonda',
                          style: const TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.bold,
                            color: AppTheme.secondaryCyan,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  // Botón táctil para digitalizar comanda física
                  InkWell(
                    onTap: _abrirDialogoEscanearTicket,
                    borderRadius: BorderRadius.circular(10),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 9,
                      ),
                      decoration: BoxDecoration(
                        color: AppTheme.primaryAmber.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: AppTheme.primaryAmber.withValues(alpha: 0.5),
                          width: 1.2,
                        ),
                      ),
                      child: const Row(
                        children: [
                          Icon(
                            Icons.camera_enhance,
                            color: AppTheme.primaryAmber,
                            size: 20,
                          ),
                          SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Escanear Ticket de Barra (Cámara / Foto)',
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.bold,
                                    color: AppTheme.primaryAmber,
                                  ),
                                ),
                                Text(
                                  'Digitaliza el ticket con IA y carga los productos automáticamente',
                                  style: TextStyle(
                                    fontSize: 10,
                                    color: AppTheme.textSecondary,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Icon(
                            Icons.chevron_right,
                            color: AppTheme.primaryAmber,
                            size: 18,
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  if (_errorOpciones != null) ...[
                    Container(
                      margin: const EdgeInsets.only(bottom: 10),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: AppTheme.warningAmber.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(
                          color: AppTheme.warningAmber.withValues(alpha: 0.4),
                        ),
                      ),
                      child: Row(
                        children: [
                          const Icon(
                            Icons.info_outline,
                            size: 16,
                            color: AppTheme.warningAmber,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              _errorOpciones!,
                              style: const TextStyle(
                                fontSize: 11,
                                color: AppTheme.textSecondary,
                              ),
                            ),
                          ),
                          IconButton(
                            tooltip: 'Reintentar cargar listas',
                            visualDensity: VisualDensity.compact,
                            icon: const Icon(
                              Icons.refresh,
                              size: 16,
                              color: AppTheme.warningAmber,
                            ),
                            onPressed: _cargarOpcionesYMesero,
                          ),
                        ],
                      ),
                    ),
                  ],
                  ComandaFiltroTextoSelector(
                    controller: _clienteController,
                    opciones: _clientesOpciones,
                    labelText: 'Nombre completo del Cliente *',
                    hintText: 'Seleccionar cliente o escribir uno nuevo',
                    prefixIcon: const Icon(
                      Icons.person,
                      color: AppTheme.primaryAmber,
                      size: 20,
                    ),
                    validator: (val) {
                      if (val == null || val.trim().isEmpty) {
                        return 'Ingrese el nombre completo del cliente';
                      }
                      return null;
                    },
                  ),
                  const SizedBox(height: 10),
                  LayoutBuilder(
                    builder: (context, fieldConstraints) {
                      final isCompact = fieldConstraints.maxWidth < 460;
                      final fechaField = InkWell(
                        onTap: _seleccionarFechaComanda,
                        borderRadius: BorderRadius.circular(10),
                        child: InputDecorator(
                          decoration: const InputDecoration(
                            labelText: 'Fecha de la Comanda *',
                            prefixIcon: Icon(
                              Icons.calendar_today_outlined,
                              color: AppTheme.primaryAmber,
                              size: 18,
                            ),
                          ),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Flexible(
                                child: Text(
                                  DateFormat('dd/MM/yyyy')
                                      .format(_fechaComanda),
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    color: AppTheme.textPrimary,
                                    fontWeight: FontWeight.w600,
                                    fontSize: 14,
                                  ),
                                ),
                              ),
                              const Icon(
                                Icons.edit_calendar_outlined,
                                color: AppTheme.primaryAmber,
                                size: 18,
                              ),
                            ],
                          ),
                        ),
                      );
                      final mesaField = TextFormField(
                        controller: _mesaController,
                        decoration: const InputDecoration(
                          labelText: 'Mesa / Área',
                          hintText: 'BARRA / Mesa 1',
                          prefixIcon: Icon(
                            Icons.table_bar,
                            color: AppTheme.secondaryCyan,
                            size: 18,
                          ),
                        ),
                      );

                      if (isCompact) {
                        return Column(
                          children: [
                            fechaField,
                            const SizedBox(height: 10),
                            mesaField,
                          ],
                        );
                      }
                      return Row(
                        children: [
                          Expanded(child: fechaField),
                          const SizedBox(width: 10),
                          Expanded(child: mesaField),
                        ],
                      );
                    },
                  ),
                  const SizedBox(height: 10),
                  ComandaFiltroTextoSelector(
                    controller: _meseroController,
                    opciones: _meserosOpciones,
                    labelText: 'Mesero *',
                    hintText: 'Seleccionar mesero o escribir uno nuevo',
                    prefixIcon: const Icon(
                      Icons.badge_outlined,
                      color: AppTheme.secondaryCyan,
                      size: 18,
                    ),
                    onChanged: (_) => _meseroEditadoManualmente = true,
                    onSelected: (_) => _meseroEditadoManualmente = true,
                    validator: (val) {
                      if (val == null || val.trim().isEmpty) {
                        return 'Ingrese o seleccione el mesero';
                      }
                      return null;
                    },
                  ),
                  const SizedBox(height: 10),
                  TextFormField(
                    controller: _notasController,
                    maxLines: null,
                    minLines: 1,
                    decoration: const InputDecoration(
                      labelText: 'Coordinación con otras áreas / Notas',
                      hintText: 'Ej. 2X PIZZA TRADICIONAL >> Para llevar',
                      prefixIcon: Icon(
                        Icons.notes,
                        color: AppTheme.textMuted,
                        size: 18,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),

          // 4. FILTRO DE PRODUCTO Y CATEGORÍA
          ComandaProductoSelector(
            productos: _productos,
            controller: _filtroProductoController,
            labelText: 'Buscar o seleccionar producto',
            hintText: 'Ej. Nestea Limon, Promo Balde Feria, Cocteles...',
            onChanged: (_) => setState(() {}),
            onSelectProducto: _agregarOIncrementar,
          ),
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
            decoration: BoxDecoration(
              color: AppTheme.surfaceVariant,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: AppTheme.primaryAmber.withValues(alpha: 0.35),
              ),
            ),
            child: Row(
              children: [
                const Icon(
                  Icons.filter_alt_outlined,
                  color: AppTheme.primaryAmber,
                  size: 20,
                ),
                const SizedBox(width: 10),
                const Text(
                  'Categoría:',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.bold,
                    color: AppTheme.primaryAmber,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: DropdownButtonHideUnderline(
                    child: DropdownButton<String>(
                      value: categoriaActiva,
                      isExpanded: true,
                      dropdownColor: AppTheme.surface,
                      icon: const Icon(
                        Icons.keyboard_arrow_down,
                        color: AppTheme.primaryAmber,
                      ),
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: AppTheme.textPrimary,
                      ),
                      items: categorias.map((cat) {
                        return DropdownMenuItem<String>(
                          value: cat,
                          child: Text(
                            cat == 'Todas' ? 'Todas las categorías' : cat,
                          ),
                        );
                      }).toList(),
                      onChanged: (val) {
                        if (val != null) {
                          setState(() => _categoriaSeleccionada = val);
                        }
                      },
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),

          // 5. GRILLA DE PRODUCTOS TÁCTILES
          if (_cargandoProductos)
            const Center(
              child: Padding(
                padding: EdgeInsets.all(32.0),
                child: CircularProgressIndicator(),
              ),
            )
          else if (productos.isEmpty)
            Container(
              padding: const EdgeInsets.all(24),
              alignment: Alignment.center,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text(
                    'No hay productos que coincidan con el filtro actual',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: AppTheme.textMuted),
                  ),
                  if (categoriaActiva != 'Todas' ||
                      _filtroProductoController.text.trim().isNotEmpty) ...[
                    const SizedBox(height: 10),
                    OutlinedButton(
                      onPressed: () {
                        setState(() {
                          _categoriaSeleccionada = 'Todas';
                          _filtroProductoController.clear();
                        });
                      },
                      child: const Text('Mostrar todos los productos'),
                    ),
                  ],
                ],
              ),
            )
          else
            GridView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                maxCrossAxisExtent: 205,
                mainAxisExtent: 114,
                crossAxisSpacing: 10,
                mainAxisSpacing: 10,
              ),
              itemCount: productos.length,
              itemBuilder: (context, index) {
                final p = productos[index];
                final cantEnCarrito = _carrito.values
                    .where(
                      (item) => (item['producto'] as ProductoBarra).id == p.id,
                    )
                    .fold(
                      0.0,
                      (acc, item) =>
                          acc + ((item['cantidad'] as num).toDouble()),
                    );

                return InkWell(
                  onTap: () => _agregarOIncrementar(p),
                  borderRadius: BorderRadius.circular(12),
                  child: Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: cantEnCarrito > 0
                          ? AppTheme.surfaceHighlight
                          : AppTheme.surface,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: cantEnCarrito > 0
                            ? AppTheme.primaryAmber
                            : AppTheme.borderLight,
                        width: cantEnCarrito > 0 ? 1.8 : 1.0,
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Expanded(
                              child: Text(
                                p.nombre,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontWeight: FontWeight.bold,
                                  fontSize: 12,
                                  color: AppTheme.textPrimary,
                                ),
                              ),
                            ),
                            if (cantEnCarrito > 0) ...[
                              const SizedBox(width: 4),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 6,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: AppTheme.primaryAmber,
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: Text(
                                  formatearCantidadComanda(cantEnCarrito),
                                  style: const TextStyle(
                                    fontSize: 10,
                                    fontWeight: FontWeight.bold,
                                    color: AppTheme.background,
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                        ComandaCategoriaBadge(
                          categoria: p.categoria,
                          fontSize: 9.5,
                        ),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              p.nombre.toLowerCase().contains('promo coctel')
                                  ? 'PROMO 2x1'
                                  : '\$${p.precioVenta.toStringAsFixed(2)}',
                              style: TextStyle(
                                fontSize:
                                    p.nombre.toLowerCase().contains(
                                      'promo coctel',
                                    )
                                    ? 11
                                    : 13,
                                fontWeight: FontWeight.w800,
                                color: AppTheme.primaryAmber,
                              ),
                            ),
                            const SizedBox(width: 4),
                            Flexible(
                              child: Text(
                                p.nombre.toLowerCase().contains('promo coctel')
                                    ? 'MAYOR VALOR'
                                    : (p.nombre.toLowerCase().contains(
                                            'promo balde',
                                          )
                                          ? '12 CERVEZAS'
                                          : (p.esReceta
                                                ? 'PREPARADO'
                                                : 'DIRECTO')),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                textAlign: TextAlign.right,
                                style: TextStyle(
                                  fontSize: 8.5,
                                  fontWeight: FontWeight.bold,
                                  color:
                                      (p.nombre.toLowerCase().contains('promo')
                                      ? AppTheme.secondaryCyan
                                      : (p.esReceta
                                            ? AppTheme.secondaryCyan
                                            : AppTheme.textMuted)),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
        ],
      ),
    );
  }

  Widget _buildResumenCarrito({
    bool isWide = false,
    VoidCallback? onCloseSheet,
  }) {
    return Container(
      color: AppTheme.surface,
      child: Column(
        children: [
          // Cabecera del panel
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            decoration: const BoxDecoration(
              color: AppTheme.surfaceVariant,
              border: Border(bottom: BorderSide(color: AppTheme.borderLight)),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'RONDA ACTUAL (RONDA $_proximaRonda)',
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                          color: AppTheme.primaryAmber,
                          letterSpacing: 0.8,
                        ),
                      ),
                      if (_comandaAbiertaSeleccionada != null)
                        Text(
                          'Cliente: ${_comandaAbiertaSeleccionada!.nombreCliente}',
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 11,
                            color: AppTheme.textSecondary,
                          ),
                        ),
                    ],
                  ),
                ),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (_carrito.isNotEmpty)
                      TextButton.icon(
                        style: TextButton.styleFrom(
                          visualDensity: VisualDensity.compact,
                        ),
                        icon: const Icon(
                          Icons.delete_outline,
                          size: 16,
                          color: AppTheme.errorCoral,
                        ),
                        label: const Text(
                          'Vaciar',
                          style: TextStyle(
                            color: AppTheme.errorCoral,
                            fontSize: 11,
                          ),
                        ),
                        onPressed: () => setState(() {
                          _carrito.clear();
                          _carritoRevision.value++;
                        }),
                      ),
                    if (onCloseSheet != null)
                      IconButton(
                        tooltip: 'Cerrar carrito',
                        visualDensity: VisualDensity.compact,
                        icon: const Icon(
                          Icons.close,
                          size: 20,
                          color: AppTheme.textMuted,
                        ),
                        onPressed: onCloseSheet,
                      ),
                  ],
                ),
              ],
            ),
          ),

          // Lista de Rondas Anteriores si existen
          if (_comandaAbiertaSeleccionada != null &&
              _comandaAbiertaSeleccionada!.detalles.isNotEmpty)
            ExpansionTile(
              dense: true,
              initiallyExpanded: false,
              leading: const Icon(
                Icons.history,
                color: AppTheme.secondaryCyan,
                size: 18,
              ),
              title: Text(
                'Consumo Despachado Previo (${_comandaAbiertaSeleccionada!.detalles.length} ítems)',
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                  color: AppTheme.secondaryCyan,
                ),
              ),
              subtitle: Text(
                'Subtotal anterior: \$${_comandaAbiertaSeleccionada!.precioTotal.toStringAsFixed(2)}',
                style: const TextStyle(fontSize: 11, color: AppTheme.textMuted),
              ),
              children: [
                Container(
                  constraints: const BoxConstraints(maxHeight: 140),
                  child: ListView.builder(
                    shrinkWrap: true,
                    itemCount: _comandaAbiertaSeleccionada!.detalles.length,
                    itemBuilder: (context, index) {
                      final det = _comandaAbiertaSeleccionada!.detalles[index];
                      return Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 4,
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Expanded(
                              child: Text(
                                '[R${det.ronda}] ${formatearCantidadComanda(det.cantidad)}x ${det.nombreProducto}',
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 11,
                                  color: AppTheme.textSecondary,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Text(
                              '\$${det.subtotal.toStringAsFixed(2)}',
                              style: const TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                ),
              ],
            ),

          // Lista de productos de la ronda actual
          Expanded(
            child: _carrito.isEmpty
                ? Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.sports_bar_outlined,
                          size: 40,
                          color: AppTheme.textMuted.withValues(alpha: 0.5),
                        ),
                        const SizedBox(height: 8),
                        const Text(
                          'Selecciona productos para despachar en esta ronda',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: AppTheme.textMuted,
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ),
                  )
                : ListView.separated(
                    padding: const EdgeInsets.all(12),
                    itemCount: _carrito.length,
                    separatorBuilder: (_, _) => const Divider(height: 12),
                    itemBuilder: (context, index) {
                      final key = _carrito.keys.elementAt(index);
                      final item = _carrito[key]!;
                      final ProductoBarra prod =
                          item['producto'] as ProductoBarra;
                      final double cant = (item['cantidad'] as num).toDouble();
                      final String nombre =
                          item['nombre_personalizado'] as String? ??
                          prod.nombre;
                      final String categoria =
                          (item['categoria'] as String?)?.trim().isNotEmpty ==
                              true
                          ? (item['categoria'] as String).trim()
                          : prod.categoria.trim();
                      final double precio =
                          (item['precio_unitario'] as num?)?.toDouble() ??
                          prod.precioVenta;
                      final subtotal = cant * precio;

                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(
                                child: Text(
                                  nombre,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.bold,
                                    fontSize: 13,
                                    color: AppTheme.textPrimary,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Text(
                                '\$${subtotal.toStringAsFixed(2)}',
                                textAlign: TextAlign.right,
                                style: const TextStyle(
                                  fontWeight: FontWeight.bold,
                                  fontSize: 14,
                                  color: AppTheme.primaryAmber,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          Row(
                            children: [
                              Expanded(
                                child: Wrap(
                                  spacing: 6,
                                  runSpacing: 4,
                                  crossAxisAlignment: WrapCrossAlignment.center,
                                  children: [
                                    if (categoria.isNotEmpty)
                                      ComandaCategoriaBadge(
                                        categoria: categoria,
                                      ),
                                    Tooltip(
                                      message: 'Editar precio unitario',
                                      child: InkWell(
                                        onTap: () => _editarPrecioItem(key),
                                        borderRadius: BorderRadius.circular(6),
                                        child: Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 7,
                                            vertical: 3,
                                          ),
                                          decoration: BoxDecoration(
                                            color: AppTheme.surfaceVariant,
                                            borderRadius: BorderRadius.circular(
                                              6,
                                            ),
                                            border: Border.all(
                                              color: AppTheme.borderLight,
                                            ),
                                          ),
                                          child: Row(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              Text(
                                                '\$${precio.toStringAsFixed(2)} c/u',
                                                style: const TextStyle(
                                                  color: AppTheme.textSecondary,
                                                  fontSize: 11,
                                                  fontWeight: FontWeight.w600,
                                                ),
                                              ),
                                              const SizedBox(width: 4),
                                              const Icon(
                                                Icons.edit,
                                                size: 12,
                                                color: AppTheme.primaryAmber,
                                              ),
                                            ],
                                          ),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  IconButton(
                                    tooltip: 'Disminuir cantidad',
                                    visualDensity: VisualDensity.compact,
                                    constraints: const BoxConstraints(
                                      minWidth: 32,
                                      minHeight: 32,
                                    ),
                                    padding: EdgeInsets.zero,
                                    icon: const Icon(
                                      Icons.remove_circle_outline,
                                      size: 20,
                                    ),
                                    color: AppTheme.errorCoral,
                                    onPressed: () => _decrementar(key),
                                  ),
                                  Tooltip(
                                    message: 'Editar cantidad',
                                    child: InkWell(
                                      onTap: () => _editarCantidadItem(key),
                                      borderRadius: BorderRadius.circular(6),
                                      child: Container(
                                        constraints: const BoxConstraints(
                                          minWidth: 30,
                                        ),
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 6,
                                          vertical: 3,
                                        ),
                                        decoration: BoxDecoration(
                                          color: AppTheme.surfaceVariant,
                                          borderRadius: BorderRadius.circular(
                                            6,
                                          ),
                                          border: Border.all(
                                            color: AppTheme.borderLight,
                                          ),
                                        ),
                                        alignment: Alignment.center,
                                        child: Text(
                                          formatearCantidadComanda(cant),
                                          style: const TextStyle(
                                            fontWeight: FontWeight.bold,
                                            fontSize: 13,
                                            color: AppTheme.textPrimary,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                  IconButton(
                                    tooltip: 'Aumentar cantidad',
                                    visualDensity: VisualDensity.compact,
                                    constraints: const BoxConstraints(
                                      minWidth: 32,
                                      minHeight: 32,
                                    ),
                                    padding: EdgeInsets.zero,
                                    icon: const Icon(
                                      Icons.add_circle_outline,
                                      size: 20,
                                    ),
                                    color: AppTheme.successMint,
                                    onPressed: () => _incrementar(key),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ],
                      );
                    },
                  ),
          ),

          // Total y Botones de Acción (DESPACHAR y REGISTRAR)
          Container(
            padding: const EdgeInsets.all(14),
            decoration: const BoxDecoration(
              color: AppTheme.surfaceVariant,
              border: Border(top: BorderSide(color: AppTheme.borderLight)),
            ),
            child: Column(
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text(
                      'Ronda actual:',
                      style: TextStyle(fontSize: 12, color: AppTheme.textMuted),
                    ),
                    Text(
                      '\$${_totalRondaActual.toStringAsFixed(2)}',
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text(
                      'TOTAL CUENTA:',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.bold,
                        color: AppTheme.textPrimary,
                      ),
                    ),
                    Text(
                      '\$${_totalAcumuladoCuenta.toStringAsFixed(2)}',
                      style: const TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.w900,
                        color: AppTheme.primaryAmber,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),

                // BOTÓN 1: DESPACHAR
                SizedBox(
                  width: double.infinity,
                  height: 46,
                  child: ElevatedButton.icon(
                    onPressed: _enviando ? null : _despacharRonda,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppTheme.primaryAmber,
                      foregroundColor: AppTheme.background,
                    ),
                    icon: _enviando
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: AppTheme.background,
                            ),
                          )
                        : const Icon(Icons.send_rounded, size: 18),
                    label: Text(
                      _comandaAbiertaSeleccionada != null
                          ? 'DESPACHAR RONDA $_proximaRonda'
                          : 'DESPACHAR (ABRIR CUENTA)',
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ),

                // BOTÓN 2: REGISTRAR (Cierre de comanda)
                if (_comandaAbiertaSeleccionada != null) ...[
                  const SizedBox(height: 8),
                  SizedBox(
                    width: double.infinity,
                    height: 42,
                    child: OutlinedButton.icon(
                      onPressed: _enviando
                          ? null
                          : () {
                              _cerrarCarritoMovilSiAbierto();
                              _cerrarComandaFinal();
                            },
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppTheme.successMint,
                        side: const BorderSide(
                          color: AppTheme.successMint,
                          width: 1.5,
                        ),
                      ),
                      icon: const Icon(Icons.check_circle_outline, size: 18),
                      label: Text(
                        'REGISTRAR Y CERRAR CUENTA (\$${_comandaAbiertaSeleccionada!.precioTotal.toStringAsFixed(2)})',
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _abrirCarritoMovil() async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppTheme.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
      ),
      builder: (sheetCtx) {
        _sheetContext = sheetCtx;
        final maxHeight = MediaQuery.of(sheetCtx).size.height * 0.85;
        return SafeArea(
          top: false,
          child: SizedBox(
            height: maxHeight,
            child: ValueListenableBuilder<int>(
              valueListenable: _carritoRevision,
              builder: (context, _, _) => _buildResumenCarrito(
                isWide: false,
                onCloseSheet: () {
                  if (sheetCtx.mounted) {
                    Navigator.of(sheetCtx).pop();
                  }
                },
              ),
            ),
          ),
        );
      },
    ).whenComplete(() {
      _sheetContext = null;
    });
  }

  Widget _buildBarraInferiorMovil() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: const BoxDecoration(
        color: AppTheme.surface,
        border: Border(top: BorderSide(color: AppTheme.borderLight)),
      ),
      child: SafeArea(
        top: false,
        child: Row(
          children: [
            Expanded(
              child: InkWell(
                onTap: _abrirCarritoMovil,
                borderRadius: BorderRadius.circular(8),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 2),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Row(
                        children: [
                          const Icon(
                            Icons.shopping_cart_outlined,
                            size: 14,
                            color: AppTheme.secondaryCyan,
                          ),
                          const SizedBox(width: 4),
                          Flexible(
                            child: Text(
                              _comandaAbiertaSeleccionada != null
                                  ? 'Cuenta: ${_comandaAbiertaSeleccionada!.nombreCliente}'
                                  : '${_carrito.length} ítems • Ver carrito',
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: AppTheme.secondaryCyan,
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ],
                      ),
                      Text(
                        'Total: \$${_totalAcumuladoCuenta.toStringAsFixed(2)}',
                        style: const TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                          color: AppTheme.primaryAmber,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(width: 8),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              alignment: WrapAlignment.end,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppTheme.secondaryCyan,
                    side: const BorderSide(color: AppTheme.secondaryCyan),
                    minimumSize: const Size(0, 38),
                    visualDensity: VisualDensity.compact,
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                  ),
                  icon: const Icon(Icons.shopping_cart_outlined, size: 15),
                  label: Text(
                    'Carrito (${_carrito.length})',
                    style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  onPressed: _abrirCarritoMovil,
                ),
                if (_comandaAbiertaSeleccionada != null)
                  OutlinedButton(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppTheme.successMint,
                      side: const BorderSide(color: AppTheme.successMint),
                      minimumSize: const Size(0, 38),
                      visualDensity: VisualDensity.compact,
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                    ),
                    onPressed: _enviando ? null : _cerrarComandaFinal,
                    child: const Text(
                      'REGISTRAR',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppTheme.primaryAmber,
                    foregroundColor: AppTheme.background,
                    minimumSize: const Size(0, 38),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 10,
                    ),
                  ),
                  onPressed: _enviando ? null : _despacharRonda,
                  child: _enviando
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: AppTheme.background,
                          ),
                        )
                      : Text(
                          _comandaAbiertaSeleccionada != null
                              ? 'DESPACHAR R$_proximaRonda'
                              : 'DESPACHAR',
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _EditarValorComandaDialog extends StatefulWidget {
  final String title;
  final String labelText;
  final String hintText;
  final IconData icon;
  final String initialText;
  final String confirmLabel;
  final String? Function(String?) validator;

  const _EditarValorComandaDialog({
    required this.title,
    required this.labelText,
    required this.hintText,
    required this.icon,
    required this.initialText,
    required this.confirmLabel,
    required this.validator,
  });

  @override
  State<_EditarValorComandaDialog> createState() =>
      _EditarValorComandaDialogState();
}

class _EditarValorComandaDialogState extends State<_EditarValorComandaDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _controller = TextEditingController(
    text: widget.initialText,
  );

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: AppTheme.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: const BorderSide(color: AppTheme.borderLight),
      ),
      title: Text(
        widget.title,
        style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
      ),
      content: Form(
        key: _formKey,
        child: TextFormField(
          controller: _controller,
          autofocus: true,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          inputFormatters: [
            FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]')),
          ],
          decoration: InputDecoration(
            labelText: widget.labelText,
            hintText: widget.hintText,
            prefixIcon: Icon(
              widget.icon,
              color: AppTheme.primaryAmber,
              size: 18,
            ),
          ),
          validator: widget.validator,
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancelar'),
        ),
        ElevatedButton(
          onPressed: () {
            if (!_formKey.currentState!.validate()) return;
            final parsed = double.parse(
              _controller.text.trim().replaceAll(',', '.'),
            );
            Navigator.of(context).pop(parsed);
          },
          child: Text(widget.confirmLabel),
        ),
      ],
    );
  }
}

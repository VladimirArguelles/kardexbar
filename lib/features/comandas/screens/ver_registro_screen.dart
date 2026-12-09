import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/export_print_widget.dart';
import '../../../core/widgets/ticket_pos_barra.dart';
import '../models/caja_import_model.dart';
import '../models/comanda_model.dart';
import '../services/comandas_service.dart';
import '../widgets/comanda_filter_selector.dart';
import '../widgets/comanda_ui_helpers.dart';
import '../widgets/importar_caja_dialog.dart';

/// Widget y Pantalla "Ver Registro":
/// Cuenta con un buscador Calendario interactivo para consultar cualquier fecha,
/// ver el registro completo de comandas y ventas, y descargar o imprimir reportes.
class VerRegistroScreen extends StatefulWidget {
  final DateTime? fechaInicial;
  final ComandasService? service;

  const VerRegistroScreen({super.key, this.fechaInicial, this.service});

  @override
  State<VerRegistroScreen> createState() => _VerRegistroScreenState();
}

class _VerRegistroScreenState extends State<VerRegistroScreen> {
  late final ComandasService _service = widget.service ?? ComandasService();
  final _filtroClienteController = TextEditingController();
  final _filtroMeseroController = TextEditingController();
  final _filtroProductoController = TextEditingController();

  late DateTime _fechaSeleccionada;
  List<Comanda> _comandas = [];
  List<String> _clientesOpciones = const [];
  List<String> _meserosOpciones = const [];
  List<String> _productosOpciones = const [];
  bool _isLoading = true;
  int _requestToken = 0;

  @override
  void initState() {
    super.initState();
    _fechaSeleccionada = widget.fechaInicial ?? DateTime.now();
    _cargarOpcionesFiltros();
    _cargarRegistro();
  }

  @override
  void dispose() {
    _filtroClienteController.dispose();
    _filtroMeseroController.dispose();
    _filtroProductoController.dispose();
    super.dispose();
  }

  Future<void> _cargarOpcionesFiltros() async {
    ComandaSelectorOptions? selectorOptions;
    List<ProductoBarra>? productos;

    await Future.wait([
      () async {
        try {
          selectorOptions = await _service.getSelectorOptions();
        } catch (_) {}
      }(),
      () async {
        try {
          productos = await _service.getProductosBarra();
        } catch (_) {}
      }(),
    ]);

    if (!mounted) return;
    setState(() {
      if (selectorOptions != null) {
        _clientesOpciones = selectorOptions!.clientes;
        _meserosOpciones = selectorOptions!.meseros;
      }
      if (productos != null) {
        final seen = <String>{};
        final nombres = <String>[];
        for (final p in productos!) {
          final nombre = p.nombre.trim();
          if (nombre.isNotEmpty && seen.add(nombre.toLowerCase())) {
            nombres.add(nombre);
          }
        }
        _productosOpciones = nombres;
      }
    });
  }

  Future<void> _cargarRegistro() async {
    final token = ++_requestToken;
    setState(() => _isLoading = true);
    try {
      final list = await _service.getHistorialComandas(
        fecha: _fechaSeleccionada,
        filtroCliente: _filtroClienteController.text,
        filtroProducto: _filtroProductoController.text,
        filtroMesero: _filtroMeseroController.text,
      );
      if (mounted && token == _requestToken) {
        setState(() {
          _comandas = list;
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted && token == _requestToken) {
        setState(() => _isLoading = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error al cargar registro: $e'),
            backgroundColor: AppTheme.errorCoral,
          ),
        );
      }
    }
  }

  void _limpiarFiltros() {
    setState(() {
      _filtroClienteController.clear();
      _filtroMeseroController.clear();
      _filtroProductoController.clear();
    });
    _cargarRegistro();
  }

  bool get _tieneFiltrosActivos =>
      _filtroClienteController.text.trim().isNotEmpty ||
      _filtroMeseroController.text.trim().isNotEmpty ||
      _filtroProductoController.text.trim().isNotEmpty;

  void _seleccionarFecha(DateTime nuevaFecha) {
    setState(() => _fechaSeleccionada = nuevaFecha);
    _cargarRegistro();
  }

  Future<void> _abrirSelectorCalendario() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _fechaSeleccionada,
      firstDate: DateTime(2025, 1, 1),
      lastDate: DateTime(2030, 12, 31),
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

    if (picked != null) {
      _seleccionarFecha(picked);
    }
  }

  double get _totalRecaudado =>
      _comandas.fold(0.0, (sum, c) => sum + c.precioTotal);

  Future<void> _abrirImportarCaja() async {
    final result = await showDialog<CajaImportResult>(
      context: context,
      barrierDismissible: false,
      builder: (_) => const ImportarCajaDialog(),
    );

    if (!mounted || result == null) return;
    if (result.importadas > 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            result.mensaje.isNotEmpty
                ? result.mensaje
                : 'Se importaron ${result.importadas} venta(s) de caja',
          ),
          backgroundColor: AppTheme.successMint,
        ),
      );
      await _cargarRegistro();
    } else if (result.mensaje.isNotEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(result.mensaje),
          backgroundColor: AppTheme.secondaryCyan,
        ),
      );
    }
  }

  void _descargarOImprimirRegistro() {
    final List<List<String>> filas = [];

    for (final cmd in _comandas) {
      final ticketId = cmd.numeroTicket ?? cmd.id.substring(0, 8);
      final fechaHora = formatearFechaComanda(cmd, separadorGuion: false);
      if (cmd.detalles.isEmpty) {
        filas.add([
          ticketId,
          fechaHora,
          cmd.nombreCliente,
          cmd.mesero,
          '-',
          'Sin detalles',
          '0',
          '\$0.00',
          '\$${cmd.precioTotal.toStringAsFixed(2)}',
        ]);
      } else {
        for (final d in cmd.detalles) {
          filas.add([
            ticketId,
            fechaHora,
            cmd.nombreCliente,
            cmd.mesero,
            d.categoria.trim().isNotEmpty ? d.categoria.trim() : '-',
            d.nombreProducto,
            formatearCantidadComanda(d.cantidad),
            '\$${d.precioUnitario.toStringAsFixed(2)}',
            '\$${d.subtotal.toStringAsFixed(2)}',
          ]);
        }
      }
    }

    final fechaStr = DateFormat('dd/MM/yyyy').format(_fechaSeleccionada);

    ExportPrintWidget.showModal(
      context,
      data: ReporteExportData(
        titulo: 'Registro de Barra e Inventario',
        subtitulo: 'Fecha consultada: $fechaStr',
        fecha: DateTime.now(),
        resumenKpis: {
          'Fecha': fechaStr,
          'Total Comandas': '${_comandas.length}',
          'Total Recaudado': '\$${_totalRecaudado.toStringAsFixed(2)}',
        },
        columnasTabla: [
          'Ticket #',
          'Fecha / Hora',
          'Cliente',
          'Mesero',
          'Categoría',
          'Producto',
          'Cant',
          'Precio Unit.',
          'Total',
        ],
        filasTabla: filas,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final fechaFormat = DateFormat('dd/MM/yyyy').format(_fechaSeleccionada);
    final esHoy =
        DateFormat('yyyy-MM-dd').format(_fechaSeleccionada) ==
        DateFormat('yyyy-MM-dd').format(DateTime.now());

    return Scaffold(
      backgroundColor: AppTheme.background,
      appBar: AppBar(
        title: const Text('Ver Registro'),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            tooltip: 'Recargar registro',
            onPressed: _cargarRegistro,
          ),
          IconButton(
            icon: const Icon(Icons.print_outlined),
            tooltip: 'Descargar o Imprimir registro',
            onPressed: _comandas.isEmpty ? null : _descargarOImprimirRegistro,
          ),
        ],
      ),
      body: Column(
        children: [
          // 1. BUSCADOR CALENDARIO INTERACTIVO
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            color: AppTheme.surface,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    // Botón día anterior
                    IconButton(
                      icon: const Icon(Icons.chevron_left, size: 24),
                      tooltip: 'Día anterior',
                      visualDensity: VisualDensity.compact,
                      onPressed: () => _seleccionarFecha(
                        _fechaSeleccionada.subtract(const Duration(days: 1)),
                      ),
                    ),
                    // Selector principal de calendario
                    Expanded(
                      child: InkWell(
                        onTap: _abrirSelectorCalendario,
                        borderRadius: BorderRadius.circular(10),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 8,
                          ),
                          decoration: BoxDecoration(
                            color: AppTheme.surfaceVariant,
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                              color: AppTheme.primaryAmber.withValues(
                                alpha: 0.5,
                              ),
                            ),
                          ),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              const Icon(
                                Icons.calendar_month,
                                color: AppTheme.primaryAmber,
                                size: 20,
                              ),
                              const SizedBox(width: 8),
                              Text(
                                'Fecha: $fechaFormat',
                                style: const TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.bold,
                                  color: AppTheme.primaryAmber,
                                ),
                              ),
                              if (esHoy) ...[
                                const SizedBox(width: 6),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 6,
                                    vertical: 2,
                                  ),
                                  decoration: BoxDecoration(
                                    color: AppTheme.successMint.withValues(
                                      alpha: 0.2,
                                    ),
                                    borderRadius: BorderRadius.circular(4),
                                  ),
                                  child: const Text(
                                    'HOY',
                                    style: TextStyle(
                                      fontSize: 10,
                                      fontWeight: FontWeight.bold,
                                      color: AppTheme.successMint,
                                    ),
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ),
                    ),
                    // Botón día siguiente
                    IconButton(
                      icon: const Icon(Icons.chevron_right, size: 24),
                      tooltip: 'Día siguiente',
                      visualDensity: VisualDensity.compact,
                      onPressed: () => _seleccionarFecha(
                        _fechaSeleccionada.add(const Duration(days: 1)),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                // Botones rápidos de fecha y acciones (Importar Caja / Descargar / Imprimir)
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        OutlinedButton(
                          style: OutlinedButton.styleFrom(
                            minimumSize: const Size(0, 36),
                            visualDensity: VisualDensity.compact,
                            foregroundColor: esHoy
                                ? AppTheme.primaryAmber
                                : AppTheme.textSecondary,
                            side: BorderSide(
                              color: esHoy
                                  ? AppTheme.primaryAmber
                                  : AppTheme.borderLight,
                            ),
                            padding: const EdgeInsets.symmetric(horizontal: 10),
                          ),
                          onPressed: () => _seleccionarFecha(DateTime.now()),
                          child: const Text(
                            'Hoy',
                            style: TextStyle(fontSize: 12),
                          ),
                        ),
                        OutlinedButton(
                          style: OutlinedButton.styleFrom(
                            minimumSize: const Size(0, 36),
                            visualDensity: VisualDensity.compact,
                            foregroundColor: AppTheme.textSecondary,
                            side: const BorderSide(color: AppTheme.borderLight),
                            padding: const EdgeInsets.symmetric(horizontal: 10),
                          ),
                          onPressed: () => _seleccionarFecha(
                            DateTime.now().subtract(const Duration(days: 1)),
                          ),
                          child: const Text(
                            'Ayer',
                            style: TextStyle(fontSize: 12),
                          ),
                        ),
                      ],
                    ),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(
                            minimumSize: const Size(0, 36),
                            visualDensity: VisualDensity.compact,
                            foregroundColor: AppTheme.secondaryCyan,
                            side: const BorderSide(
                              color: AppTheme.secondaryCyan,
                            ),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 6,
                            ),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(8),
                            ),
                          ),
                          icon: const Icon(
                            Icons.upload_file_outlined,
                            size: 16,
                          ),
                          label: const Text(
                            'Importar Caja',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          onPressed: _abrirImportarCaja,
                        ),
                        ElevatedButton.icon(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AppTheme.primaryAmber,
                            foregroundColor: AppTheme.background,
                            minimumSize: const Size(0, 36),
                            visualDensity: VisualDensity.compact,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 6,
                            ),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(8),
                            ),
                          ),
                          icon: const Icon(Icons.print, size: 16),
                          label: const Text(
                            'Descargar / Imprimir',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          onPressed: _comandas.isEmpty
                              ? null
                              : _descargarOImprimirRegistro,
                        ),
                      ],
                    ),
                  ],
                ),
                // 1B. FILTROS DE CLIENTE, MESERO Y PRODUCTO
                const SizedBox(height: 10),
                LayoutBuilder(
                  builder: (context, constraints) {
                    final clienteFilter = ComandaFiltroTextoSelector(
                      controller: _filtroClienteController,
                      opciones: _clientesOpciones,
                      labelText: 'Cliente',
                      hintText: 'Filtrar por cliente...',
                      prefixIcon: const Icon(
                        Icons.person_search,
                        color: AppTheme.secondaryCyan,
                        size: 18,
                      ),
                      isDense: true,
                      allowCreateNew: false,
                      emptyMessage: 'Filtrando por texto escrito',
                      onChanged: (_) => _cargarRegistro(),
                      onSelected: (_) => _cargarRegistro(),
                    );
                    final meseroFilter = ComandaFiltroTextoSelector(
                      controller: _filtroMeseroController,
                      opciones: _meserosOpciones,
                      labelText: 'Mesero',
                      hintText: 'Filtrar por mesero...',
                      prefixIcon: const Icon(
                        Icons.badge_outlined,
                        color: AppTheme.secondaryCyan,
                        size: 18,
                      ),
                      isDense: true,
                      allowCreateNew: false,
                      emptyMessage: 'Filtrando por texto escrito',
                      onChanged: (_) => _cargarRegistro(),
                      onSelected: (_) => _cargarRegistro(),
                    );
                    final productoFilter = ComandaFiltroTextoSelector(
                      controller: _filtroProductoController,
                      opciones: _productosOpciones,
                      labelText: 'Producto',
                      hintText: 'Filtrar por producto...',
                      prefixIcon: const Icon(
                        Icons.local_drink,
                        color: AppTheme.primaryAmber,
                        size: 18,
                      ),
                      isDense: true,
                      allowCreateNew: false,
                      emptyMessage: 'Filtrando por texto escrito',
                      onChanged: (_) => _cargarRegistro(),
                      onSelected: (_) => _cargarRegistro(),
                    );

                    Widget layout;
                    if (constraints.maxWidth >= 700) {
                      layout = Row(
                        children: [
                          Expanded(child: clienteFilter),
                          const SizedBox(width: 8),
                          Expanded(child: meseroFilter),
                          const SizedBox(width: 8),
                          Expanded(child: productoFilter),
                        ],
                      );
                    } else if (constraints.maxWidth >= 460) {
                      layout = Column(
                        children: [
                          Row(
                            children: [
                              Expanded(child: clienteFilter),
                              const SizedBox(width: 8),
                              Expanded(child: meseroFilter),
                            ],
                          ),
                          const SizedBox(height: 8),
                          productoFilter,
                        ],
                      );
                    } else {
                      layout = Column(
                        children: [
                          clienteFilter,
                          const SizedBox(height: 8),
                          meseroFilter,
                          const SizedBox(height: 8),
                          productoFilter,
                        ],
                      );
                    }

                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        layout,
                        if (_tieneFiltrosActivos)
                          Align(
                            alignment: Alignment.centerRight,
                            child: TextButton.icon(
                              style: TextButton.styleFrom(
                                visualDensity: VisualDensity.compact,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                ),
                              ),
                              icon: const Icon(
                                Icons.clear_all,
                                size: 16,
                                color: AppTheme.textMuted,
                              ),
                              label: const Text(
                                'Limpiar filtros',
                                style: TextStyle(
                                  fontSize: 11,
                                  color: AppTheme.textMuted,
                                ),
                              ),
                              onPressed: _limpiarFiltros,
                            ),
                          ),
                      ],
                    );
                  },
                ),
              ],
            ),
          ),

          // 2. RESUMEN DE TOTALES Y RECAUDACIÓN DEL REGISTRO
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            decoration: const BoxDecoration(
              color: AppTheme.surfaceVariant,
              border: Border(bottom: BorderSide(color: AppTheme.borderLight)),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  children: [
                    const Icon(
                      Icons.receipt_long,
                      size: 16,
                      color: AppTheme.secondaryCyan,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      '${_comandas.length} Comandas',
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
                Row(
                  children: [
                    const Text(
                      'Total Recaudado: ',
                      style: TextStyle(fontSize: 12, color: AppTheme.textMuted),
                    ),
                    Text(
                      '\$${_totalRecaudado.toStringAsFixed(2)}',
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w900,
                        color: AppTheme.primaryAmber,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),

          // 3. LISTADO DE COMANDAS DEL REGISTRO
          Expanded(
            child: _isLoading
                ? const Center(child: CircularProgressIndicator())
                : _comandas.isEmpty
                ? Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Icon(
                          Icons.calendar_today_outlined,
                          size: 48,
                          color: AppTheme.textMuted,
                        ),
                        const SizedBox(height: 12),
                        Text(
                          'No se encontraron comandas registradas el $fechaFormat',
                          style: const TextStyle(
                            color: AppTheme.textMuted,
                            fontSize: 13,
                          ),
                        ),
                        const SizedBox(height: 12),
                        OutlinedButton.icon(
                          icon: const Icon(Icons.today, size: 16),
                          label: const Text('Ver Registro de Hoy'),
                          onPressed: () => _seleccionarFecha(DateTime.now()),
                        ),
                      ],
                    ),
                  )
                : ListView.builder(
                    padding: const EdgeInsets.all(12),
                    itemCount: _comandas.length,
                    itemBuilder: (context, index) {
                      final cmd = _comandas[index];
                      final ticketNum =
                          cmd.numeroTicket ??
                          cmd.id.substring(0, 8).toUpperCase();
                      final fechaHoraStr = formatearFechaComanda(cmd);

                      return Card(
                        margin: const EdgeInsets.only(bottom: 10),
                        color: AppTheme.surface,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                          side: const BorderSide(color: AppTheme.borderLight),
                        ),
                        child: ExpansionTile(
                          tilePadding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 4,
                          ),
                          leading: Container(
                            padding: const EdgeInsets.all(8),
                            decoration: BoxDecoration(
                              color: AppTheme.surfaceVariant,
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: const Icon(
                              Icons.receipt,
                              color: AppTheme.primaryAmber,
                              size: 20,
                            ),
                          ),
                          title: Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Expanded(
                                child: Text(
                                  cmd.nombreCliente,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.bold,
                                    fontSize: 14,
                                  ),
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              Text(
                                '\$${cmd.precioTotal.toStringAsFixed(2)}',
                                style: const TextStyle(
                                  fontWeight: FontWeight.w900,
                                  fontSize: 15,
                                  color: AppTheme.primaryAmber,
                                ),
                              ),
                            ],
                          ),
                          subtitle: Padding(
                            padding: const EdgeInsets.only(top: 4),
                            child: Wrap(
                              spacing: 8,
                              runSpacing: 4,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                Text(
                                  ticketNum,
                                  style: const TextStyle(
                                    fontSize: 11,
                                    color: AppTheme.secondaryCyan,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                Text(
                                  '• $fechaHoraStr',
                                  style: const TextStyle(
                                    fontSize: 11,
                                    color: AppTheme.textMuted,
                                  ),
                                ),
                                Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    const Icon(
                                      Icons.badge_outlined,
                                      size: 12,
                                      color: AppTheme.textSecondary,
                                    ),
                                    const SizedBox(width: 3),
                                    Text(
                                      cmd.mesero,
                                      style: const TextStyle(
                                        fontSize: 11,
                                        color: AppTheme.textSecondary,
                                        fontWeight: FontWeight.w500,
                                      ),
                                    ),
                                  ],
                                ),
                                Text(
                                  '• ${cmd.detalles.length} productos',
                                  style: const TextStyle(
                                    fontSize: 11,
                                    color: AppTheme.textMuted,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          children: [
                            const Divider(height: 1),
                            Padding(
                              padding: const EdgeInsets.all(12),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  ...cmd.detalles.map(
                                    (d) => Padding(
                                      padding: const EdgeInsets.symmetric(
                                        vertical: 4,
                                      ),
                                      child: Row(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Expanded(
                                            child: Column(
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.start,
                                              children: [
                                                Text(
                                                  '${formatearCantidadComanda(d.cantidad)}x  ${d.nombreProducto}',
                                                  style: const TextStyle(
                                                    fontSize: 12,
                                                    fontWeight: FontWeight.w600,
                                                    color: AppTheme.textPrimary,
                                                  ),
                                                ),
                                                const SizedBox(height: 3),
                                                Wrap(
                                                  spacing: 6,
                                                  runSpacing: 4,
                                                  crossAxisAlignment:
                                                      WrapCrossAlignment.center,
                                                  children: [
                                                    if (d.categoria
                                                        .trim()
                                                        .isNotEmpty)
                                                      ComandaCategoriaBadge(
                                                        categoria: d.categoria,
                                                      ),
                                                    Text(
                                                      '\$${d.precioUnitario.toStringAsFixed(2)} c/u',
                                                      style: const TextStyle(
                                                        fontSize: 11,
                                                        color:
                                                            AppTheme.textMuted,
                                                      ),
                                                    ),
                                                  ],
                                                ),
                                              ],
                                            ),
                                          ),
                                          const SizedBox(width: 8),
                                          Text(
                                            '\$${d.subtotal.toStringAsFixed(2)}',
                                            style: const TextStyle(
                                              fontSize: 12,
                                              fontWeight: FontWeight.bold,
                                              color: AppTheme.primaryAmber,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                  const SizedBox(height: 10),
                                  Row(
                                    mainAxisAlignment:
                                        MainAxisAlignment.spaceBetween,
                                    children: [
                                      if (cmd.metodoPago != null)
                                        Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 8,
                                            vertical: 3,
                                          ),
                                          decoration: BoxDecoration(
                                            color: AppTheme.surfaceVariant,
                                            borderRadius: BorderRadius.circular(
                                              6,
                                            ),
                                          ),
                                          child: Text(
                                            'Pago: ${cmd.metodoPago}',
                                            style: const TextStyle(
                                              fontSize: 11,
                                              color: AppTheme.textMuted,
                                            ),
                                          ),
                                        )
                                      else
                                        const SizedBox(),
                                      TextButton.icon(
                                        icon: const Icon(
                                          Icons.print_outlined,
                                          size: 16,
                                        ),
                                        label: const Text(
                                          'Imprimir Ticket',
                                          style: TextStyle(fontSize: 12),
                                        ),
                                        onPressed: () {
                                          final items = cmd.detalles
                                              .map(
                                                (d) => TicketItemData(
                                                  cantidad: d.cantidad,
                                                  nombreProducto:
                                                      d.nombreProducto,
                                                  precioUnitario:
                                                      d.precioUnitario,
                                                ),
                                              )
                                              .toList();
                                          final data = TicketPosData(
                                            ordenArea: cmd.mesa,
                                            cliente: cmd.nombreCliente,
                                            mesero: cmd.mesero,
                                            fecha: cmd.fecha,
                                            ronda: cmd.ronda,
                                            numeroOrden: ticketNum,
                                            items: items,
                                            notasCoordinacion: cmd.notas,
                                            total: cmd.precioTotal,
                                          );
                                          TicketPosBarra.imprimirTicket(data);
                                        },
                                      ),
                                    ],
                                  ),
                                ],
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
    );
  }
}

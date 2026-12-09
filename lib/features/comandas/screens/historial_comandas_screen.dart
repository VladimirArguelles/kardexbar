import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/export_print_widget.dart';
import '../../../core/widgets/ticket_pos_barra.dart';
import '../models/comanda_model.dart';
import '../services/comandas_service.dart';
import '../widgets/comanda_filter_selector.dart';
import '../widgets/comanda_ui_helpers.dart';
import 'ver_registro_screen.dart';

/// Pantalla de Historial de Comandas — Restringida al día en curso
class HistorialComandasScreen extends StatefulWidget {
  final ComandasService? service;

  const HistorialComandasScreen({super.key, this.service});

  @override
  State<HistorialComandasScreen> createState() =>
      _HistorialComandasScreenState();
}

class _HistorialComandasScreenState extends State<HistorialComandasScreen> {
  late final ComandasService _service = widget.service ?? ComandasService();

  final _filtroClienteController = TextEditingController();
  final _filtroMeseroController = TextEditingController();
  final _filtroProductoController = TextEditingController();

  final DateTime _fechaHoy = DateTime.now();
  List<Comanda> _comandas = [];
  List<String> _clientesOpciones = const [];
  List<String> _meserosOpciones = const [];
  List<String> _productosOpciones = const [];
  bool _isLoading = true;
  int _requestToken = 0;

  @override
  void initState() {
    super.initState();
    _cargarOpcionesFiltros();
    _cargarComandas();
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

  Future<void> _cargarComandas() async {
    final token = ++_requestToken;
    setState(() => _isLoading = true);
    try {
      final list = await _service.getHistorialComandas(
        fecha: _fechaHoy,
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
            content: Text('Error al cargar historial: $e'),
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
    _cargarComandas();
  }

  double get _totalRecaudado =>
      _comandas.fold(0.0, (sum, c) => sum + c.precioTotal);

  void _exportarHistorial() {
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

    final fechaTitulo = DateFormat('dd/MM/yyyy').format(_fechaHoy);

    ExportPrintWidget.showModal(
      context,
      data: ReporteExportData(
        titulo: 'Comandas del Día en Curso',
        subtitulo: 'Fecha: $fechaTitulo',
        fecha: DateTime.now(),
        resumenKpis: {
          'Fecha': fechaTitulo,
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
    return Scaffold(
      backgroundColor: AppTheme.background,
      appBar: AppBar(
        title: const Text('Historial de Comandas'),
        actions: [
          ElevatedButton.icon(
            style: ElevatedButton.styleFrom(
              backgroundColor: AppTheme.primaryAmber,
              foregroundColor: AppTheme.background,
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              visualDensity: VisualDensity.compact,
            ),
            icon: const Icon(Icons.calendar_month, size: 16),
            label: const Text(
              'VER REGISTRO',
              style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold),
            ),
            onPressed: () {
              Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => VerRegistroScreen(service: widget.service),
                ),
              );
            },
          ),
          const SizedBox(width: 4),
          IconButton(
            icon: const Icon(Icons.refresh),
            tooltip: 'Actualizar historial',
            onPressed: _cargarComandas,
          ),
          IconButton(
            icon: const Icon(Icons.print_outlined),
            tooltip: 'Exportar o Imprimir historial de hoy',
            onPressed: _comandas.isEmpty ? null : _exportarHistorial,
          ),
        ],
      ),
      body: Column(
        children: [
          // PANEL DE DOBLE BUSCADOR Y FILTROS
          Card(
            margin: const EdgeInsets.all(12),
            child: Padding(
              padding: const EdgeInsets.all(14.0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text(
                        'FILTROS DE COMANDAS',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                          color: AppTheme.primaryAmber,
                          letterSpacing: 0.8,
                        ),
                      ),
                      TextButton.icon(
                        style: TextButton.styleFrom(
                          padding: const EdgeInsets.symmetric(horizontal: 8),
                          visualDensity: VisualDensity.compact,
                        ),
                        icon: const Icon(
                          Icons.clear_all,
                          size: 16,
                          color: AppTheme.textMuted,
                        ),
                        label: const Text(
                          'Limpiar',
                          style: TextStyle(
                            fontSize: 12,
                            color: AppTheme.textMuted,
                          ),
                        ),
                        onPressed: _limpiarFiltros,
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  // Fila 1: Buscadores filtrables por Cliente, Mesero y Producto (adaptativo responsive)
                  LayoutBuilder(
                    builder: (context, constraints) {
                      final clienteSelector = ComandaFiltroTextoSelector(
                        controller: _filtroClienteController,
                        opciones: _clientesOpciones,
                        labelText: 'Cliente',
                        hintText: 'Filtrar por cliente...',
                        prefixIcon: const Icon(
                          Icons.person_search,
                          color: AppTheme.secondaryCyan,
                          size: 20,
                        ),
                        isDense: true,
                        allowCreateNew: false,
                        emptyMessage: 'Filtrando por texto escrito',
                        onChanged: (_) => _cargarComandas(),
                        onSelected: (_) => _cargarComandas(),
                      );
                      final meseroSelector = ComandaFiltroTextoSelector(
                        controller: _filtroMeseroController,
                        opciones: _meserosOpciones,
                        labelText: 'Mesero',
                        hintText: 'Filtrar por mesero...',
                        prefixIcon: const Icon(
                          Icons.badge_outlined,
                          color: AppTheme.secondaryCyan,
                          size: 20,
                        ),
                        isDense: true,
                        allowCreateNew: false,
                        emptyMessage: 'Filtrando por texto escrito',
                        onChanged: (_) => _cargarComandas(),
                        onSelected: (_) => _cargarComandas(),
                      );
                      final productoSelector = ComandaFiltroTextoSelector(
                        controller: _filtroProductoController,
                        opciones: _productosOpciones,
                        labelText: 'Producto',
                        hintText: 'Filtrar por producto...',
                        prefixIcon: const Icon(
                          Icons.local_drink,
                          color: AppTheme.primaryAmber,
                          size: 20,
                        ),
                        isDense: true,
                        allowCreateNew: false,
                        emptyMessage: 'Filtrando por texto escrito',
                        onChanged: (_) => _cargarComandas(),
                        onSelected: (_) => _cargarComandas(),
                      );

                      if (constraints.maxWidth >= 700) {
                        return Row(
                          children: [
                            Expanded(child: clienteSelector),
                            const SizedBox(width: 10),
                            Expanded(child: meseroSelector),
                            const SizedBox(width: 10),
                            Expanded(child: productoSelector),
                          ],
                        );
                      }

                      if (constraints.maxWidth >= 460) {
                        return Column(
                          children: [
                            Row(
                              children: [
                                Expanded(child: clienteSelector),
                                const SizedBox(width: 10),
                                Expanded(child: meseroSelector),
                              ],
                            ),
                            const SizedBox(height: 8),
                            productoSelector,
                          ],
                        );
                      }

                      return Column(
                        children: [
                          clienteSelector,
                          const SizedBox(height: 8),
                          meseroSelector,
                          const SizedBox(height: 8),
                          productoSelector,
                        ],
                      );
                    },
                  ),
                  const SizedBox(height: 10),
                  // Fila 2: Indicador de Día en Curso y Total Recaudado (con Wrap anti-desborde)
                  Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 7,
                            ),
                            decoration: BoxDecoration(
                              color: AppTheme.surfaceVariant,
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(
                                color: AppTheme.secondaryCyan.withValues(
                                  alpha: 0.4,
                                ),
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(
                                  Icons.today,
                                  size: 16,
                                  color: AppTheme.secondaryCyan,
                                ),
                                const SizedBox(width: 6),
                                Text(
                                  'Día en curso: ${DateFormat('dd/MM/yyyy').format(_fechaHoy)}',
                                  style: const TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.bold,
                                    color: AppTheme.textPrimary,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          OutlinedButton.icon(
                            style: OutlinedButton.styleFrom(
                              foregroundColor: AppTheme.primaryAmber,
                              side: const BorderSide(
                                color: AppTheme.primaryAmber,
                              ),
                              visualDensity: VisualDensity.compact,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 6,
                              ),
                            ),
                            icon: const Icon(Icons.calendar_month, size: 15),
                            label: const Text(
                              'Buscador Calendario',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            onPressed: () {
                              Navigator.of(context).push(
                                MaterialPageRoute(
                                  builder: (_) => VerRegistroScreen(
                                    service: widget.service,
                                  ),
                                ),
                              );
                            },
                          ),
                        ],
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 5,
                        ),
                        decoration: BoxDecoration(
                          color: AppTheme.primaryAmber.withValues(alpha: 0.15),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(
                            color: AppTheme.primaryAmber.withValues(alpha: 0.4),
                          ),
                        ),
                        child: Text(
                          'Total: \$${_totalRecaudado.toStringAsFixed(2)}',
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.bold,
                            color: AppTheme.primaryAmber,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),

          // LISTA DE COMANDAS
          Expanded(
            child: _isLoading
                ? const Center(child: CircularProgressIndicator())
                : _comandas.isEmpty
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24.0),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          const Icon(
                            Icons.receipt_long,
                            size: 54,
                            color: AppTheme.textMuted,
                          ),
                          const SizedBox(height: 12),
                          Text(
                            'No hay comandas registradas en el día de hoy (${DateFormat('dd/MM/yyyy').format(_fechaHoy)}) con los filtros actuales',
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              color: AppTheme.textSecondary,
                              fontSize: 14,
                            ),
                          ),
                          const SizedBox(height: 12),
                          Wrap(
                            alignment: WrapAlignment.center,
                            spacing: 10,
                            runSpacing: 8,
                            children: [
                              OutlinedButton(
                                onPressed: _limpiarFiltros,
                                child: const Text('Restablecer Filtros'),
                              ),
                              ElevatedButton.icon(
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: AppTheme.primaryAmber,
                                  foregroundColor: AppTheme.background,
                                ),
                                icon: const Icon(
                                  Icons.calendar_month,
                                  size: 16,
                                ),
                                label: const Text(
                                  'Consultar otras fechas en Ver Registro',
                                ),
                                onPressed: () {
                                  Navigator.of(context).push(
                                    MaterialPageRoute(
                                      builder: (_) => VerRegistroScreen(
                                        service: widget.service,
                                      ),
                                    ),
                                  );
                                },
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  )
                : ListView.builder(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 6,
                    ),
                    itemCount: _comandas.length,
                    itemBuilder: (context, index) {
                      final cmd = _comandas[index];
                      return _buildCardComanda(cmd);
                    },
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildCardComanda(Comanda cmd) {
    final fechaFormateada = formatearFechaComanda(cmd);
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: ExpansionTile(
        tilePadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
        leading: Container(
          width: 44,
          height: 44,
          decoration: BoxDecoration(
            color: AppTheme.surfaceVariant,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(
              color: AppTheme.primaryAmber.withValues(alpha: 0.5),
            ),
          ),
          child: const Icon(
            Icons.receipt,
            color: AppTheme.primaryAmber,
            size: 22,
          ),
        ),
        title: Row(
          children: [
            Expanded(
              child: Text(
                cmd.nombreCliente,
                style: const TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 15,
                  color: AppTheme.textPrimary,
                ),
              ),
            ),
            Text(
              '\$${cmd.precioTotal.toStringAsFixed(2)}',
              style: const TextStyle(
                fontWeight: FontWeight.w900,
                fontSize: 16,
                color: AppTheme.primaryAmber,
              ),
            ),
          ],
        ),
        subtitle: Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Wrap(
            spacing: 10,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    Icons.calendar_today_outlined,
                    size: 12,
                    color: AppTheme.textMuted,
                  ),
                  const SizedBox(width: 4),
                  Text(
                    fechaFormateada,
                    style: const TextStyle(
                      fontSize: 11,
                      color: AppTheme.textMuted,
                    ),
                  ),
                ],
              ),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    Icons.badge_outlined,
                    size: 12,
                    color: AppTheme.textSecondary,
                  ),
                  const SizedBox(width: 4),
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
                '${cmd.detalles.length} productos',
                style: const TextStyle(
                  fontSize: 11,
                  color: AppTheme.secondaryCyan,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
        children: [
          Container(
            padding: const EdgeInsets.all(16),
            color: AppTheme.surfaceVariant.withValues(alpha: 0.5),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (cmd.notas != null && cmd.notas!.isNotEmpty) ...[
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Icon(
                        Icons.comment,
                        size: 14,
                        color: AppTheme.textMuted,
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          'Notas: ${cmd.notas}',
                          style: const TextStyle(
                            fontSize: 12,
                            fontStyle: FontStyle.italic,
                            color: AppTheme.textSecondary,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                ],
                const Text(
                  'DETALLE DE ÍTEMS DESPACHADOS:',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                    color: AppTheme.textSecondary,
                    letterSpacing: 0.5,
                  ),
                ),
                const SizedBox(height: 8),
                ...cmd.detalles.map((d) {
                  return Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4.0),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '${formatearCantidadComanda(d.cantidad)}x  ${d.nombreProducto}',
                                style: const TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                  color: AppTheme.textPrimary,
                                ),
                              ),
                              const SizedBox(height: 3),
                              Wrap(
                                spacing: 6,
                                runSpacing: 4,
                                crossAxisAlignment: WrapCrossAlignment.center,
                                children: [
                                  if (d.categoria.trim().isNotEmpty)
                                    ComandaCategoriaBadge(
                                      categoria: d.categoria,
                                    ),
                                  Text(
                                    '\$${d.precioUnitario.toStringAsFixed(2)} c/u',
                                    style: const TextStyle(
                                      fontSize: 11,
                                      color: AppTheme.textMuted,
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 10),
                        Text(
                          '\$${d.subtotal.toStringAsFixed(2)}',
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.bold,
                            color: AppTheme.primaryAmber,
                          ),
                        ),
                      ],
                    ),
                  );
                }),
                const SizedBox(height: 12),
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 8,
                        ),
                      ),
                      icon: const Icon(
                        Icons.print,
                        size: 16,
                        color: AppTheme.primaryAmber,
                      ),
                      label: const Text(
                        'Reimprimir Ticket',
                        style: TextStyle(fontSize: 12),
                      ),
                      onPressed: () {
                        TicketPosBarra.imprimirTicket(
                          TicketPosData(
                            ordenArea: cmd.mesa,
                            cliente: cmd.nombreCliente,
                            mesero: cmd.mesero,
                            fecha: cmd.fecha,
                            ronda: cmd.ronda,
                            numeroOrden:
                                cmd.numeroTicket ??
                                (cmd.id.length >= 8
                                    ? cmd.id.substring(0, 8).toUpperCase()
                                    : 'BARRA'),
                            items: cmd.detalles
                                .map(
                                  (d) => TicketItemData(
                                    cantidad: d.cantidad,
                                    nombreProducto: d.nombreProducto,
                                    precioUnitario: d.precioUnitario,
                                  ),
                                )
                                .toList(),
                            notasCoordinacion: cmd.notas,
                            total: cmd.precioTotal,
                          ),
                        );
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
  }
}

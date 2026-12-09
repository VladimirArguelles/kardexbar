import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../core/theme/app_theme.dart';
import '../models/dashboard_analytics_model.dart';
import 'registrar_diferencia_venta_dialog.dart';

export 'registrar_diferencia_venta_dialog.dart';

/// Modal de detalle completo para las diferencias Caja vs. Barra.
class DiferenciasDetalleDialog extends StatefulWidget {
  final String meseroSeleccionado;
  final List<DiferenciaDetalle> detalle;
  final double totalDiferencias;
  final List<String> meserosDisponibles;
  final DateTime? fechaReferencia;
  final VoidCallback? onDiferenciaRegistrada;
  final Future<void> Function()? onRecargarAnalytics;
  final Future<List<ProductoCatalogoItem>> Function()? onLoadProductos;
  final RegistrarDiferenciaCallback? onRegistrarDiferencia;

  const DiferenciasDetalleDialog({
    super.key,
    required this.meseroSeleccionado,
    required this.detalle,
    required this.totalDiferencias,
    this.meserosDisponibles = const <String>[],
    this.fechaReferencia,
    this.onDiferenciaRegistrada,
    this.onRecargarAnalytics,
    this.onLoadProductos,
    this.onRegistrarDiferencia,
  });

  @override
  State<DiferenciasDetalleDialog> createState() =>
      _DiferenciasDetalleDialogState();
}

class _DiferenciasDetalleDialogState extends State<DiferenciasDetalleDialog> {
  late List<DiferenciaDetalle> _detalle;
  late double _totalDiferencias;
  String? _mensajeConfirmacion;

  @override
  void initState() {
    super.initState();
    _detalle = List<DiferenciaDetalle>.from(widget.detalle);
    _totalDiferencias = widget.totalDiferencias;
  }

  @override
  void didUpdateWidget(covariant DiferenciasDetalleDialog oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.detalle != widget.detalle ||
        oldWidget.totalDiferencias != widget.totalDiferencias) {
      _detalle = List<DiferenciaDetalle>.from(widget.detalle);
      _totalDiferencias = widget.totalDiferencias;
    }
  }

  Future<void> _abrirRegistrarDiferencia() async {
    final result = await showDialog<RegistroDiferenciaResult>(
      context: context,
      barrierDismissible: false,
      builder: (_) => RegistrarDiferenciaVentaDialog(
        meseroSeleccionado: widget.meseroSeleccionado,
        meserosDisponibles: widget.meserosDisponibles,
        fechaReferencia: widget.fechaReferencia,
        onLoadProductos: widget.onLoadProductos,
        onRegistrarDiferencia: widget.onRegistrarDiferencia,
      ),
    );

    if (!mounted || result == null) return;
    final nuevoDetalle = result.detalle;
    if (!result.success || nuevoDetalle == null) return;

    final mensaje = result.mensaje.isNotEmpty
        ? result.mensaje
        : 'Diferencia registrada: ${nuevoDetalle.producto}';

    setState(() {
      _detalle.insert(0, nuevoDetalle);
      _totalDiferencias = double.parse(
        (_totalDiferencias + nuevoDetalle.totalDiferencia).toStringAsFixed(2),
      );
      _mensajeConfirmacion = mensaje;
    });

    ScaffoldMessenger.maybeOf(context)?.showSnackBar(
      SnackBar(content: Text(mensaje), backgroundColor: AppTheme.successMint),
    );

    widget.onDiferenciaRegistrada?.call();
    if (widget.onRecargarAnalytics != null) {
      widget.onRecargarAnalytics!().catchError((Object _) {});
    }
  }

  @override
  Widget build(BuildContext context) {
    final currencyFormat = NumberFormat.currency(
      locale: 'en_US',
      symbol: '\$',
      decimalDigits: 2,
    );
    final qtyFormat = NumberFormat('#,##0.##', 'en_US');

    return Dialog(
      backgroundColor: const Color(0xFF161B26),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: AppTheme.borderLight),
      ),
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 920, maxHeight: 640),
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Icon(
                    Icons.fact_check_outlined,
                    color: Color(0xFFFFC107),
                    size: 24,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Detalle de Diferencias (Caja vs. Barra)',
                          style: TextStyle(
                            color: AppTheme.textPrimary,
                            fontSize: 17,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        Text(
                          'Filtro: ${widget.meseroSeleccionado} • Total: ${currencyFormat.format(_totalDiferencias)}',
                          style: const TextStyle(
                            color: AppTheme.textSecondary,
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: 'Registrar venta no registrada por caja',
                    icon: const Icon(
                      Icons.add_circle_outline,
                      color: Color(0xFFFFC107),
                    ),
                    onPressed: _abrirRegistrarDiferencia,
                  ),
                  IconButton(
                    tooltip: 'Cerrar',
                    icon: const Icon(Icons.close, color: AppTheme.textMuted),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
              if (_mensajeConfirmacion != null) ...[
                const SizedBox(height: 10),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: AppTheme.successMint.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                      color: AppTheme.successMint.withValues(alpha: 0.6),
                    ),
                  ),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.check_circle_outline,
                        color: AppTheme.successMint,
                        size: 18,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          _mensajeConfirmacion!,
                          style: const TextStyle(
                            color: AppTheme.textPrimary,
                            fontSize: 12,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 12),
              const Divider(height: 1),
              const SizedBox(height: 12),
              Expanded(
                child: _detalle.isEmpty
                    ? const Center(
                        child: Text(
                          'No hay diferencias registradas para este filtro.',
                          style: TextStyle(color: AppTheme.textMuted),
                        ),
                      )
                    : SingleChildScrollView(
                        scrollDirection: Axis.vertical,
                        child: SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          child: DataTable(
                            headingRowColor: WidgetStateProperty.all(
                              AppTheme.surfaceVariant.withValues(alpha: 0.6),
                            ),
                            columnSpacing: 20,
                            columns: const [
                              DataColumn(label: Text('Fecha')),
                              DataColumn(label: Text('Mesero / Caja')),
                              DataColumn(label: Text('Cliente')),
                              DataColumn(label: Text('Producto')),
                              DataColumn(
                                label: Text('Cant. Caja'),
                                numeric: true,
                              ),
                              DataColumn(
                                label: Text('Cant. Barra'),
                                numeric: true,
                              ),
                              DataColumn(label: Text('Dif.'), numeric: true),
                              DataColumn(label: Text('Total'), numeric: true),
                            ],
                            rows: _detalle.map((item) {
                              final difColor = item.diferenciaUnidades == 0
                                  ? AppTheme.textSecondary
                                  : item.diferenciaUnidades < 0
                                  ? AppTheme.errorCoral
                                  : AppTheme.successMint;
                              return DataRow(
                                cells: [
                                  DataCell(Text(item.fecha)),
                                  DataCell(Text(item.mesero)),
                                  DataCell(Text(item.cliente)),
                                  DataCell(Text(item.producto)),
                                  DataCell(
                                    Text(qtyFormat.format(item.cantCaja)),
                                  ),
                                  DataCell(
                                    Text(qtyFormat.format(item.cantBarra)),
                                  ),
                                  DataCell(
                                    Text(
                                      qtyFormat.format(item.diferenciaUnidades),
                                      style: TextStyle(
                                        color: difColor,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                  ),
                                  DataCell(
                                    Text(
                                      currencyFormat.format(
                                        item.totalDiferencia,
                                      ),
                                      style: const TextStyle(
                                        color: Color(0xFFFFC107),
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                  ),
                                ],
                              );
                            }).toList(),
                          ),
                        ),
                      ),
              ),
              const SizedBox(height: 12),
              Align(
                alignment: Alignment.centerRight,
                child: ElevatedButton(
                  onPressed: () => Navigator.of(context).pop(),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFFFFC107),
                    foregroundColor: const Color(0xFF00162B),
                  ),
                  child: const Text('Cerrar'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

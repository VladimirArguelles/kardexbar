import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../core/theme/app_theme.dart';
import '../models/dashboard_analytics_model.dart';

/// Modal de detalle completo para las diferencias Caja vs. Barra.
class DiferenciasDetalleDialog extends StatelessWidget {
  final String meseroSeleccionado;
  final List<DiferenciaDetalle> detalle;
  final double totalDiferencias;

  const DiferenciasDetalleDialog({
    super.key,
    required this.meseroSeleccionado,
    required this.detalle,
    required this.totalDiferencias,
  });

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
        constraints: const BoxConstraints(maxWidth: 920, maxHeight: 620),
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
                          'Filtro: $meseroSeleccionado • Total: ${currencyFormat.format(totalDiferencias)}',
                          style: const TextStyle(
                            color: AppTheme.textSecondary,
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close, color: AppTheme.textMuted),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              const Divider(height: 1),
              const SizedBox(height: 12),
              Expanded(
                child: detalle.isEmpty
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
                            rows: detalle.map((item) {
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

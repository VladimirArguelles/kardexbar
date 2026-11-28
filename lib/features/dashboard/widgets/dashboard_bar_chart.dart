import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../core/theme/app_theme.dart';

/// Dato individual para una barra vertical del Dashboard.
class DashboardBarItem {
  final String label;
  final String tooltipTitle;
  final String? tooltipSubtitle;
  final double value;

  const DashboardBarItem({
    required this.label,
    required this.tooltipTitle,
    this.tooltipSubtitle,
    required this.value,
  });
}

/// Gráfico de barras verticales interactivo con `fl_chart`, tooltips y etiquetas inclinadas.
class DashboardBarChart extends StatelessWidget {
  final String title;
  final IconData icon;
  final Color accentColor;
  final List<DashboardBarItem> items;
  final bool isCurrency;
  final String emptyMessage;

  const DashboardBarChart({
    super.key,
    required this.title,
    required this.icon,
    required this.accentColor,
    required this.items,
    this.isCurrency = true,
    this.emptyMessage = 'Sin datos en el período seleccionado',
  });

  static const Color cardColor = Color(0xFF161B26);

  @override
  Widget build(BuildContext context) {
    final currencyFormat = NumberFormat.currency(
      locale: 'en_US',
      symbol: '\$',
      decimalDigits: 2,
    );
    final qtyFormat = NumberFormat('#,##0.##', 'en_US');

    final maxVal = items.isEmpty
        ? 0.0
        : items.map((e) => e.value).reduce(math.max);
    final maxY = maxVal <= 0 ? 10.0 : maxVal * 1.22;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: cardColor,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppTheme.borderLight),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: accentColor.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Icon(icon, color: accentColor, size: 18),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  title,
                  style: const TextStyle(
                    color: AppTheme.textPrimary,
                    fontSize: 15,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          SizedBox(
            height: 250,
            child: items.isEmpty
                ? Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.bar_chart_rounded,
                          size: 40,
                          color: AppTheme.textMuted.withValues(alpha: 0.5),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          emptyMessage,
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            color: AppTheme.textMuted,
                            fontSize: 13,
                          ),
                        ),
                      ],
                    ),
                  )
                : BarChart(
                    BarChartData(
                      alignment: BarChartAlignment.spaceAround,
                      maxY: maxY,
                      minY: 0,
                      gridData: FlGridData(
                        show: true,
                        drawVerticalLine: false,
                        horizontalInterval: maxY / 4,
                        getDrawingHorizontalLine: (value) => FlLine(
                          color: AppTheme.borderLight.withValues(alpha: 0.35),
                          strokeWidth: 1,
                        ),
                      ),
                      borderData: FlBorderData(show: false),
                      barTouchData: BarTouchData(
                        enabled: true,
                        touchTooltipData: BarTouchTooltipData(
                          getTooltipColor: (_) => AppTheme.surfaceVariant,
                          tooltipBorderRadius: BorderRadius.circular(8),
                          tooltipPadding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 8,
                          ),
                          getTooltipItem: (group, groupIndex, rod, rodIndex) {
                            final item = items[group.x];
                            final valText = isCurrency
                                ? currencyFormat.format(item.value)
                                : '${qtyFormat.format(item.value)} u.';
                            final subtitle = item.tooltipSubtitle != null
                                ? '\n${item.tooltipSubtitle}'
                                : '';
                            return BarTooltipItem(
                              '${item.tooltipTitle}\n',
                              const TextStyle(
                                color: AppTheme.textPrimary,
                                fontWeight: FontWeight.bold,
                                fontSize: 12,
                              ),
                              children: [
                                TextSpan(
                                  text: '$valText$subtitle',
                                  style: TextStyle(
                                    color: accentColor,
                                    fontWeight: FontWeight.w600,
                                    fontSize: 12,
                                  ),
                                ),
                              ],
                            );
                          },
                        ),
                      ),
                      titlesData: FlTitlesData(
                        topTitles: const AxisTitles(
                          sideTitles: SideTitles(showTitles: false),
                        ),
                        rightTitles: const AxisTitles(
                          sideTitles: SideTitles(showTitles: false),
                        ),
                        leftTitles: AxisTitles(
                          sideTitles: SideTitles(
                            showTitles: true,
                            reservedSize: 48,
                            interval: maxY / 4,
                            getTitlesWidget: (value, meta) {
                              if (value == 0) {
                                return const SizedBox.shrink();
                              }
                              final formatted = _compactAxisNumber(
                                value,
                                isCurrency: isCurrency,
                              );
                              return Padding(
                                padding: const EdgeInsets.only(right: 6),
                                child: Text(
                                  formatted,
                                  style: const TextStyle(
                                    color: AppTheme.textMuted,
                                    fontSize: 10,
                                  ),
                                  textAlign: TextAlign.right,
                                ),
                              );
                            },
                          ),
                        ),
                        bottomTitles: AxisTitles(
                          sideTitles: SideTitles(
                            showTitles: true,
                            reservedSize: 58,
                            getTitlesWidget: (value, meta) {
                              final idx = value.toInt();
                              if (idx < 0 || idx >= items.length) {
                                return const SizedBox.shrink();
                              }
                              final shortLabel = _abbreviate(
                                items[idx].label,
                                12,
                              );
                              return SideTitleWidget(
                                meta: meta,
                                space: 10,
                                child: Transform.rotate(
                                  angle: -0.45,
                                  child: Text(
                                    shortLabel,
                                    style: const TextStyle(
                                      color: AppTheme.textSecondary,
                                      fontSize: 10,
                                      fontWeight: FontWeight.w500,
                                    ),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              );
                            },
                          ),
                        ),
                      ),
                      barGroups: List.generate(items.length, (idx) {
                        final item = items[idx];
                        return BarChartGroupData(
                          x: idx,
                          barRods: [
                            BarChartRodData(
                              toY: item.value,
                              width: items.length <= 3 ? 28 : 20,
                              borderRadius: const BorderRadius.vertical(
                                top: Radius.circular(6),
                              ),
                              gradient: LinearGradient(
                                begin: Alignment.bottomCenter,
                                end: Alignment.topCenter,
                                colors: [
                                  accentColor.withValues(alpha: 0.65),
                                  accentColor,
                                ],
                              ),
                            ),
                          ],
                        );
                      }),
                    ),
                  ),
          ),
        ],
      ),
    );
  }

  static String _abbreviate(String text, int maxLen) {
    final clean = text.trim();
    if (clean.length <= maxLen) return clean;
    return '${clean.substring(0, maxLen - 1)}…';
  }

  static String _compactAxisNumber(double val, {required bool isCurrency}) {
    final prefix = isCurrency ? '\$' : '';
    if (val >= 1000) {
      return '$prefix${(val / 1000).toStringAsFixed(1)}k';
    }
    return '$prefix${val.toStringAsFixed(0)}';
  }
}

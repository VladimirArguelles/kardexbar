import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../core/config/supabase_config.dart';
import '../../../core/theme/app_theme.dart';
import '../../inventario/models/insumo_model.dart';
import '../models/registro_hielo_model.dart';

/// Filtros rápidos de período disponibles para el módulo de hielo.
enum PeriodoHielo { todo, julio, agosto, septiembre, octubre, noviembre, rango }

/// Rango de fechas resuelto para consultar `registro_hielo`.
class RangoPeriodoHielo {
  final DateTime? fechaInicio;
  final DateTime? fechaFin;

  const RangoPeriodoHielo({this.fechaInicio, this.fechaFin});
}

/// Resuelve el rango de fechas correspondiente a un [PeriodoHielo].
RangoPeriodoHielo resolverRangoPeriodoHielo(
  PeriodoHielo periodo, {
  DateTimeRange? rangoPersonalizado,
  int anioBase = 2026,
}) {
  switch (periodo) {
    case PeriodoHielo.todo:
      return const RangoPeriodoHielo();
    case PeriodoHielo.julio:
      return RangoPeriodoHielo(
        fechaInicio: DateTime(anioBase, 7, 1),
        fechaFin: DateTime(anioBase, 7, 31),
      );
    case PeriodoHielo.agosto:
      return RangoPeriodoHielo(
        fechaInicio: DateTime(anioBase, 8, 1),
        fechaFin: DateTime(anioBase, 8, 31),
      );
    case PeriodoHielo.septiembre:
      return RangoPeriodoHielo(
        fechaInicio: DateTime(anioBase, 9, 1),
        fechaFin: DateTime(anioBase, 9, 30),
      );
    case PeriodoHielo.octubre:
      return RangoPeriodoHielo(
        fechaInicio: DateTime(anioBase, 10, 1),
        fechaFin: DateTime(anioBase, 10, 31),
      );
    case PeriodoHielo.noviembre:
      return RangoPeriodoHielo(
        fechaInicio: DateTime(anioBase, 11, 1),
        fechaFin: DateTime(anioBase, 11, 30),
      );
    case PeriodoHielo.rango:
      if (rangoPersonalizado == null) return const RangoPeriodoHielo();
      return RangoPeriodoHielo(
        fechaInicio: DateTime(
          rangoPersonalizado.start.year,
          rangoPersonalizado.start.month,
          rangoPersonalizado.start.day,
        ),
        fechaFin: DateTime(
          rangoPersonalizado.end.year,
          rangoPersonalizado.end.month,
          rangoPersonalizado.end.day,
        ),
      );
  }
}

/// Etiqueta legible para un rango de fechas en formato `dd/MM/yyyy - dd/MM/yyyy`.
String formatearRangoFechasHielo(DateTime? inicio, DateTime? fin) {
  if (inicio == null && fin == null) return 'Sin registros en el período';
  final fmt = DateFormat('dd/MM/yyyy');
  final inicioStr = fmt.format(inicio ?? fin!);
  final finStr = fmt.format(fin ?? inicio!);
  if (inicioStr == finStr) return inicioStr;
  return '$inicioStr - $finStr';
}

/// Busca estrictamente el insumo `Bolsa de Hielo` en el stock de una sede,
/// evitando coincidir con el insumo heredado `HIELO` en gramos (7000 gr).
InsumoInventario? encontrarBolsaHieloEnStock(List<InsumoInventario> insumos) {
  for (final insumo in insumos) {
    if (insumo.unidadMedida.trim().toLowerCase() == 'bolsa_hielo') {
      return insumo;
    }
  }
  for (final insumo in insumos) {
    if (insumo.nombre.trim().toLowerCase() == 'bolsa de hielo') {
      return insumo;
    }
  }
  return null;
}

/// Barra de filtros rápidos de período (`Todo`, `Jul`..`Nov`, `Rango`).
class HieloPeriodoFilterBar extends StatelessWidget {
  final PeriodoHielo periodoActivo;
  final DateTimeRange? rangoPersonalizado;
  final ValueChanged<PeriodoHielo> onPeriodoChanged;
  final VoidCallback onSeleccionarRango;

  const HieloPeriodoFilterBar({
    super.key,
    required this.periodoActivo,
    this.rangoPersonalizado,
    required this.onPeriodoChanged,
    required this.onSeleccionarRango,
  });

  @override
  Widget build(BuildContext context) {
    final shortFmt = DateFormat('dd/MM');
    final rangoLabel =
        periodoActivo == PeriodoHielo.rango && rangoPersonalizado != null
        ? 'Rango (${shortFmt.format(rangoPersonalizado!.start)} - ${shortFmt.format(rangoPersonalizado!.end)})'
        : 'Rango';

    return Wrap(
      spacing: 8,
      runSpacing: 8,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        _buildChip('Todo', PeriodoHielo.todo),
        _buildChip('Jul', PeriodoHielo.julio),
        _buildChip('Ago', PeriodoHielo.agosto),
        _buildChip('Sep', PeriodoHielo.septiembre),
        _buildChip('Oct', PeriodoHielo.octubre),
        _buildChip('Nov', PeriodoHielo.noviembre),
        ChoiceChip(
          avatar: Icon(
            Icons.date_range,
            size: 16,
            color: periodoActivo == PeriodoHielo.rango
                ? AppTheme.background
                : AppTheme.primaryAmber,
          ),
          label: Text(rangoLabel),
          selected: periodoActivo == PeriodoHielo.rango,
          selectedColor: AppTheme.primaryAmber,
          backgroundColor: AppTheme.surfaceVariant,
          labelStyle: TextStyle(
            color: periodoActivo == PeriodoHielo.rango
                ? AppTheme.background
                : AppTheme.textPrimary,
            fontWeight: periodoActivo == PeriodoHielo.rango
                ? FontWeight.bold
                : FontWeight.w500,
            fontSize: 12,
          ),
          side: BorderSide(
            color: periodoActivo == PeriodoHielo.rango
                ? AppTheme.primaryAmber
                : AppTheme.borderLight,
          ),
          onSelected: (_) => onSeleccionarRango(),
        ),
      ],
    );
  }

  Widget _buildChip(String label, PeriodoHielo periodo) {
    final selected = periodoActivo == periodo;
    return ChoiceChip(
      label: Text(label),
      selected: selected,
      selectedColor: AppTheme.primaryAmber,
      backgroundColor: AppTheme.surfaceVariant,
      labelStyle: TextStyle(
        color: selected ? AppTheme.background : AppTheme.textSecondary,
        fontWeight: selected ? FontWeight.bold : FontWeight.w500,
        fontSize: 12,
      ),
      side: BorderSide(
        color: selected ? AppTheme.primaryAmber : AppTheme.borderLight,
      ),
      onSelected: (isSelected) {
        if (isSelected) onPeriodoChanged(periodo);
      },
    );
  }
}

/// Tarjeta dual de sede para el panel principal de Control de Hielo.
class HieloSedeResumenCard extends StatelessWidget {
  final String titulo;
  final String subtitulo;
  final double totalConsumido;
  final String rangoFechasLabel;
  final double? stockActualCava;
  final bool esPrincipal;

  const HieloSedeResumenCard({
    super.key,
    required this.titulo,
    required this.subtitulo,
    required this.totalConsumido,
    required this.rangoFechasLabel,
    this.stockActualCava,
    required this.esPrincipal,
  });

  @override
  Widget build(BuildContext context) {
    final tieneConsumo = totalConsumido > 0;
    final estadoColor = tieneConsumo
        ? AppTheme.secondaryCyan
        : AppTheme.textMuted;
    final estadoTexto = tieneConsumo ? 'ABASTECIDO' : 'SIN CONSUMO';
    final accentColor = esPrincipal
        ? AppTheme.primaryAmber
        : AppTheme.secondaryCyan;

    return Card(
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(
          color: esPrincipal ? AppTheme.primaryAmber : AppTheme.borderLight,
          width: esPrincipal ? 1.8 : 1.0,
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.ac_unit, size: 26, color: accentColor),
                const SizedBox(width: 8),
                Flexible(
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: estadoColor.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(
                        color: estadoColor.withValues(alpha: 0.45),
                      ),
                    ),
                    child: Text(
                      estadoTexto,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.bold,
                        color: estadoColor,
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              titulo,
              style: const TextStyle(
                fontWeight: FontWeight.bold,
                fontSize: 15,
                color: AppTheme.textPrimary,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              subtitulo,
              style: const TextStyle(fontSize: 11, color: AppTheme.textMuted),
            ),
            const SizedBox(height: 12),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                formatearCantidadHielo(totalConsumido),
                style: TextStyle(
                  fontSize: 34,
                  fontWeight: FontWeight.w900,
                  color: tieneConsumo ? estadoColor : AppTheme.textSecondary,
                ),
              ),
            ),
            const SizedBox(height: 2),
            const Text(
              'Bolsas consumidas',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: AppTheme.textSecondary,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              rangoFechasLabel,
              style: const TextStyle(fontSize: 11, color: AppTheme.textMuted),
            ),
            if (stockActualCava != null) ...[
              const SizedBox(height: 10),
              const Divider(height: 1),
              const SizedBox(height: 8),
              Row(
                children: [
                  const Icon(
                    Icons.inventory_2_outlined,
                    size: 14,
                    color: AppTheme.textMuted,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      'Stock en cava: ${formatearCantidadHielo(stockActualCava!)} bolsas',
                      style: const TextStyle(
                        fontSize: 11,
                        color: AppTheme.textSecondary,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Barra compacta con el resumen total del período y bolsas canceladas en cortes.
class HieloResumenPeriodoBanner extends StatelessWidget {
  final ResumenRegistroHielo resumen;

  const HieloResumenPeriodoBanner({super.key, required this.resumen});

  @override
  Widget build(BuildContext context) {
    final totalStr = formatearCantidadHielo(resumen.totalGeneral);
    final canceladasStr = formatearCantidadHielo(resumen.totalCanceladas);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: AppTheme.surfaceVariant,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppTheme.borderLight),
      ),
      child: Wrap(
        spacing: 12,
        runSpacing: 8,
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.summarize_outlined,
                size: 18,
                color: AppTheme.primaryAmber,
              ),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  'Total: $totalStr bolsas · Canceladas en cortes: $canceladasStr',
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.bold,
                    color: AppTheme.textPrimary,
                  ),
                ),
              ),
            ],
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(
              color: AppTheme.surface,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: AppTheme.borderLight),
            ),
            child: Text(
              '${resumen.totalRegistros} registros',
              style: const TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: AppTheme.textSecondary,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

String _formatearMensajeResultadoStockHielo({
  required String mensajeBase,
  required String fallbackMensaje,
  required String etiquetaTotal,
  required double totalDia,
  required bool stockAjustado,
  required double? stockSede1,
  required double? stockSede2,
  required String detalleAjuste,
}) {
  final totalStr = formatearCantidadHielo(totalDia);
  final base = mensajeBase.isNotEmpty ? mensajeBase : fallbackMensaje;

  if (!stockAjustado) {
    return '$base • $etiquetaTotal: $totalStr bolsas (sin ajuste de stock en cava)';
  }

  final partesStock = <String>[
    if (stockSede1 != null)
      '${SupabaseConfig.sedePrincipalNombre}: ${formatearCantidadHielo(stockSede1)}',
    if (stockSede2 != null)
      '${SupabaseConfig.sedeSecundariaNombre}: ${formatearCantidadHielo(stockSede2)}',
  ];
  final detalleStock = partesStock.isNotEmpty
      ? '$detalleAjuste (${partesStock.join(' · ')})'
      : detalleAjuste;

  return '$base • $etiquetaTotal: $totalStr bolsas • $detalleStock';
}

/// Construye un mensaje informativo para el `SnackBar` tras editar un registro de hielo.
String formatearMensajeEdicionHielo(EdicionRegistroHieloResult result) {
  return _formatearMensajeResultadoStockHielo(
    mensajeBase: result.mensaje,
    fallbackMensaje: 'Registro de hielo actualizado',
    etiquetaTotal: 'Nuevo total',
    totalDia: result.totalDia,
    stockAjustado: result.stockAjustado,
    stockSede1: result.stockSede1,
    stockSede2: result.stockSede2,
    detalleAjuste: 'Stock en cava ajustado',
  );
}

/// Construye un mensaje informativo para el `SnackBar` tras eliminar un registro de hielo.
String formatearMensajeEliminacionHielo(EliminacionRegistroHieloResult result) {
  return _formatearMensajeResultadoStockHielo(
    mensajeBase: result.mensaje,
    fallbackMensaje: 'Registro de hielo eliminado',
    etiquetaTotal: 'Total eliminado',
    totalDia: result.totalDia,
    stockAjustado: result.stockAjustado,
    stockSede1: result.stockSede1,
    stockSede2: result.stockSede2,
    detalleAjuste: 'Stock en cava revertido',
  );
}

/// Muestra un `SnackBar` de resultado o error con contraste uniforme en el módulo de hielo.
void mostrarSnackBarHielo(
  BuildContext context, {
  required String mensaje,
  bool esError = false,
}) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        content: Text(
          mensaje,
          style: TextStyle(
            color: esError ? Colors.white : AppTheme.background,
            fontWeight: FontWeight.w600,
          ),
        ),
        backgroundColor: esError ? AppTheme.errorCoral : AppTheme.successMint,
      ),
    );
}

class _HieloAccionIconButton extends StatelessWidget {
  final VoidCallback? onPressed;
  final String tooltip;
  final IconData icon;
  final Color color;

  const _HieloAccionIconButton({
    required this.onPressed,
    required this.tooltip,
    required this.icon,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return IconButton(
      onPressed: onPressed,
      tooltip: tooltip,
      icon: Icon(icon, size: 20, color: color),
      style: IconButton.styleFrom(
        backgroundColor: color.withValues(alpha: 0.12),
        side: BorderSide(color: color.withValues(alpha: 0.30)),
        minimumSize: const Size(40, 40),
        padding: const EdgeInsets.all(8),
      ),
    );
  }
}

/// Botón reutilizable de edición para registros diarios de hielo.
class HieloEditarRegistroIconButton extends StatelessWidget {
  final VoidCallback onPressed;

  const HieloEditarRegistroIconButton({super.key, required this.onPressed});

  @override
  Widget build(BuildContext context) {
    return _HieloAccionIconButton(
      onPressed: onPressed,
      tooltip: 'Editar cantidad',
      icon: Icons.edit_outlined,
      color: AppTheme.primaryAmber,
    );
  }
}

/// Botón reutilizable de eliminación para registros diarios de hielo.
class HieloEliminarRegistroIconButton extends StatelessWidget {
  final VoidCallback? onPressed;

  const HieloEliminarRegistroIconButton({super.key, required this.onPressed});

  @override
  Widget build(BuildContext context) {
    return _HieloAccionIconButton(
      onPressed: onPressed,
      tooltip: 'Eliminar registro',
      icon: Icons.delete_outline,
      color: AppTheme.errorCoral,
    );
  }
}

/// Tarjeta detallada para mostrar un registro individual de `registro_hielo`.
class RegistroHieloCard extends StatelessWidget {
  final RegistroHielo registro;
  final VoidCallback? onEditar;
  final VoidCallback? onEliminar;

  const RegistroHieloCard({
    super.key,
    required this.registro,
    this.onEditar,
    this.onEliminar,
  });

  @override
  Widget build(BuildContext context) {
    final fechaStr = DateFormat('dd/MM/yyyy').format(registro.fecha);

    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Expanded(
                  child: Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          color: AppTheme.surfaceVariant,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: AppTheme.borderLight),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(
                              Icons.calendar_today,
                              size: 14,
                              color: AppTheme.primaryAmber,
                            ),
                            const SizedBox(width: 6),
                            Flexible(
                              child: Text(
                                fechaStr,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.bold,
                                  color: AppTheme.textPrimary,
                                ),
                              ),
                            ),
                            if (registro.ordenRegistro > 1) ...[
                              const SizedBox(width: 6),
                              Text(
                                '#${registro.ordenRegistro}',
                                style: const TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.bold,
                                  color: AppTheme.secondaryCyan,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                      Text(
                        'Total: ${formatearCantidadHielo(registro.totalDia)} bolsas',
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w900,
                          color: AppTheme.primaryAmber,
                        ),
                      ),
                    ],
                  ),
                ),
                if (onEditar != null) ...[
                  const SizedBox(width: 4),
                  HieloEditarRegistroIconButton(onPressed: onEditar!),
                ],
                if (onEliminar != null) ...[
                  const SizedBox(width: 4),
                  HieloEliminarRegistroIconButton(onPressed: onEliminar!),
                ],
              ],
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                _buildMetricPill(
                  label:
                      '${SupabaseConfig.sedePrincipalNombre}: ${formatearCantidadHielo(registro.hieloSede1)}',
                  color: registro.hieloSede1 > 0
                      ? AppTheme.secondaryCyan
                      : AppTheme.textMuted,
                ),
                _buildMetricPill(
                  label:
                      '${SupabaseConfig.sedeSecundariaNombre}: ${formatearCantidadHielo(registro.hieloSede2)}',
                  color: registro.hieloSede2 > 0
                      ? AppTheme.primaryAmber
                      : AppTheme.textMuted,
                ),
                if (registro.tieneCorteCancelado)
                  _buildMetricPill(
                    label:
                        'Corte cancelado: ${formatearCantidadHielo(registro.bolsasCanceladas!)}',
                    color: AppTheme.successMint,
                    highlighted: true,
                  ),
              ],
            ),
            if (registro.observaciones != null &&
                registro.observaciones!.isNotEmpty) ...[
              const SizedBox(height: 8),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(
                    Icons.notes_outlined,
                    size: 15,
                    color: AppTheme.textMuted,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      registro.observaciones!,
                      style: const TextStyle(
                        fontSize: 12,
                        color: AppTheme.textSecondary,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildMetricPill({
    required String label,
    required Color color,
    bool highlighted = false,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: highlighted
            ? color.withValues(alpha: 0.16)
            : AppTheme.surfaceVariant.withValues(alpha: 0.65),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: highlighted
              ? color.withValues(alpha: 0.55)
              : AppTheme.borderLight,
        ),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 11,
          fontWeight: highlighted ? FontWeight.bold : FontWeight.w600,
          color: highlighted ? color : AppTheme.textSecondary,
        ),
      ),
    );
  }
}

/// Elemento de KPI para el grid de resumen en la pantalla de registro completo.
class HieloKpiItem {
  final String titulo;
  final String valor;
  final String subtitulo;
  final IconData icono;
  final Color color;

  const HieloKpiItem({
    required this.titulo,
    required this.valor,
    required this.subtitulo,
    required this.icono,
    required this.color,
  });
}

/// Grid responsivo de tarjetas KPI (4 columnas en ancho, 2x2 en móvil).
class HieloKpiGrid extends StatelessWidget {
  final List<HieloKpiItem> items;

  const HieloKpiGrid({super.key, required this.items});

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final isWide = constraints.maxWidth >= 720;
        final columns = isWide ? 4 : 2;
        const spacing = 10.0;
        final cardWidth =
            (constraints.maxWidth - (spacing * (columns - 1))) / columns;

        return Wrap(
          spacing: spacing,
          runSpacing: spacing,
          children: items.map((item) {
            return SizedBox(
              width: cardWidth,
              child: Card(
                margin: EdgeInsets.zero,
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(item.icono, size: 16, color: item.color),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              item.titulo,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                                color: AppTheme.textSecondary,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Text(
                          item.valor,
                          style: TextStyle(
                            fontSize: 22,
                            fontWeight: FontWeight.w900,
                            color: item.color,
                          ),
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        item.subtitulo,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 10,
                          color: AppTheme.textMuted,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          }).toList(),
        );
      },
    );
  }
}

/// Tarjeta de error accionable con botón de reintento.
class HieloErrorCard extends StatelessWidget {
  final String mensaje;
  final VoidCallback onReintentar;

  const HieloErrorCard({
    super.key,
    required this.mensaje,
    required this.onReintentar,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: AppTheme.errorCoral.withValues(alpha: 0.6)),
      ),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.error_outline,
              color: AppTheme.errorCoral,
              size: 40,
            ),
            const SizedBox(height: 10),
            const Text(
              'No se pudo cargar la información de hielo',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.bold,
                color: AppTheme.textPrimary,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              mensaje,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 12,
                color: AppTheme.textSecondary,
              ),
            ),
            const SizedBox(height: 16),
            ElevatedButton.icon(
              onPressed: onReintentar,
              icon: const Icon(Icons.refresh),
              label: const Text('Reintentar'),
            ),
          ],
        ),
      ),
    );
  }
}

/// Tarjeta de estado vacío con acción opcional.
class HieloEmptyCard extends StatelessWidget {
  final String mensaje;
  final String? actionLabel;
  final VoidCallback? onAction;

  const HieloEmptyCard({
    super.key,
    required this.mensaje,
    this.actionLabel,
    this.onAction,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.ac_unit_outlined,
              size: 40,
              color: AppTheme.textMuted,
            ),
            const SizedBox(height: 10),
            Text(
              mensaje,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 13,
                color: AppTheme.textSecondary,
              ),
            ),
            if (actionLabel != null && onAction != null) ...[
              const SizedBox(height: 14),
              OutlinedButton.icon(
                onPressed: onAction,
                icon: const Icon(Icons.filter_alt_off, size: 18),
                label: Text(actionLabel!),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Callback para registrar una compra desde [ComprarHieloDialog].
typedef RegistrarCompraHieloCallback = Future<CompraHieloResult> Function({
  required DateTime fecha,
  required String sedeCodigo,
  required double cantidad,
  double? bolsasCanceladas,
  String? observaciones,
});

/// Modal de registro de compra de bolsas de hielo con bloqueo anti-doble-envío.
class ComprarHieloDialog extends StatefulWidget {
  final RegistrarCompraHieloCallback onRegistrarCompra;

  const ComprarHieloDialog({super.key, required this.onRegistrarCompra});

  @override
  State<ComprarHieloDialog> createState() => _ComprarHieloDialogState();
}

class _ComprarHieloDialogState extends State<ComprarHieloDialog> {
  final _formKey = GlobalKey<FormState>();
  final _cantidadController = TextEditingController();
  final _canceladasController = TextEditingController();
  final _observacionesController = TextEditingController();

  String _sedeCodigo = 'SEDE_1';
  DateTime _fecha = DateTime.now();
  bool _isSaving = false;
  String? _errorMensaje;

  @override
  void dispose() {
    _cantidadController.dispose();
    _canceladasController.dispose();
    _observacionesController.dispose();
    super.dispose();
  }

  Future<void> _seleccionarFecha() async {
    if (_isSaving) return;
    final picked = await showDatePicker(
      context: context,
      initialDate: _fecha,
      firstDate: DateTime(2025, 1, 1),
      lastDate: DateTime(2030, 12, 31),
      builder: (context, child) {
        return Theme(
          data: AppTheme.darkTheme.copyWith(
            colorScheme: AppTheme.darkTheme.colorScheme.copyWith(
              primary: AppTheme.primaryAmber,
              onPrimary: AppTheme.background,
              surface: AppTheme.surface,
            ),
          ),
          child: child!,
        );
      },
    );

    if (picked != null && mounted) {
      setState(() => _fecha = picked);
    }
  }

  Future<void> _guardar() async {
    if (_isSaving) return;
    if (!(_formKey.currentState?.validate() ?? false)) return;

    final cantidad = double.parse(
      _cantidadController.text.trim().replaceAll(',', '.'),
    );
    final rawCanceladas = _canceladasController.text.trim();
    final bolsasCanceladas = rawCanceladas.isEmpty
        ? null
        : double.parse(rawCanceladas.replaceAll(',', '.'));
    final obs = _observacionesController.text.trim();

    setState(() {
      _isSaving = true;
      _errorMensaje = null;
    });

    try {
      final result = await widget.onRegistrarCompra(
        fecha: _fecha,
        sedeCodigo: _sedeCodigo,
        cantidad: cantidad,
        bolsasCanceladas: bolsasCanceladas,
        observaciones: obs.isEmpty ? null : obs,
      );

      if (!mounted) return;
      Navigator.of(context).pop(result);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isSaving = false;
        _errorMensaje = e.toString();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final fechaStr = DateFormat('dd/MM/yyyy').format(_fecha);

    return PopScope(
      canPop: !_isSaving,
      child: AlertDialog(
        backgroundColor: AppTheme.surface,
        title: const Row(
          children: [
            Icon(
              Icons.add_shopping_cart,
              color: AppTheme.successMint,
              size: 22,
            ),
            SizedBox(width: 8),
            Expanded(
              child: Text(
                'Comprar / Ingresar Bolsas de Hielo',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
              ),
            ),
          ],
        ),
        content: SingleChildScrollView(
          child: SizedBox(
            width: 400,
            child: Form(
              key: _formKey,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text(
                    'Sede de destino *',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: AppTheme.textSecondary,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      _buildSedeChip(
                        codigo: 'SEDE_1',
                        nombre: SupabaseConfig.sedePrincipalNombre,
                      ),
                      _buildSedeChip(
                        codigo: 'SEDE_2',
                        nombre: SupabaseConfig.sedeSecundariaNombre,
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  InkWell(
                    onTap: _isSaving ? null : _seleccionarFecha,
                    borderRadius: BorderRadius.circular(10),
                    child: InputDecorator(
                      decoration: const InputDecoration(
                        labelText: 'Fecha del registro *',
                        prefixIcon: Icon(
                          Icons.calendar_month,
                          color: AppTheme.primaryAmber,
                        ),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            fechaStr,
                            style: const TextStyle(
                              fontSize: 14,
                              color: AppTheme.textPrimary,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const Icon(
                            Icons.edit_calendar_outlined,
                            size: 18,
                            color: AppTheme.textMuted,
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _cantidadController,
                    enabled: !_isSaving,
                    autofocus: true,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    decoration: const InputDecoration(
                      labelText: 'Cantidad de bolsas *',
                      hintText: 'Ej. 10',
                      prefixIcon: Icon(
                        Icons.ac_unit,
                        color: AppTheme.secondaryCyan,
                      ),
                    ),
                    validator: (val) {
                      final parsed = double.tryParse(
                        (val ?? '').trim().replaceAll(',', '.'),
                      );
                      if (parsed == null || parsed <= 0) {
                        return 'Ingrese una cantidad válida mayor a 0';
                      }
                      return null;
                    },
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _canceladasController,
                    enabled: !_isSaving,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    decoration: const InputDecoration(
                      labelText: 'Bolsas canceladas en corte (opcional)',
                      hintText: 'Dejar vacío si no aplica corte',
                      prefixIcon: Icon(
                        Icons.receipt_long,
                        color: AppTheme.primaryAmber,
                      ),
                    ),
                    validator: (val) {
                      final trimmed = (val ?? '').trim();
                      if (trimmed.isEmpty) return null;
                      final parsed = double.tryParse(
                        trimmed.replaceAll(',', '.'),
                      );
                      if (parsed == null || parsed < 0) {
                        return 'Debe ser un número mayor o igual a 0';
                      }
                      return null;
                    },
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _observacionesController,
                    enabled: !_isSaving,
                    maxLines: 2,
                    decoration: const InputDecoration(
                      labelText: 'Observaciones (opcional)',
                      hintText: 'Ej. Compra de turno / Corte semanal',
                      prefixIcon: Icon(Icons.notes),
                    ),
                  ),
                  if (_errorMensaje != null) ...[
                    const SizedBox(height: 12),
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: AppTheme.errorCoral.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(
                          color: AppTheme.errorCoral.withValues(alpha: 0.5),
                        ),
                      ),
                      child: Text(
                        _errorMensaje!,
                        style: const TextStyle(
                          fontSize: 12,
                          color: AppTheme.errorCoral,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: _isSaving ? null : () => Navigator.of(context).pop(),
            child: const Text('Cancelar'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: AppTheme.successMint,
              foregroundColor: AppTheme.background,
            ),
            onPressed: _isSaving ? null : _guardar,
            child: _isSaving
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2.2,
                      color: AppTheme.background,
                    ),
                  )
                : const Text('REGISTRAR'),
          ),
        ],
      ),
    );
  }

  Widget _buildSedeChip({required String codigo, required String nombre}) {
    final selected = _sedeCodigo == codigo;
    return ChoiceChip(
      label: Text(nombre),
      selected: selected,
      selectedColor: AppTheme.secondaryCyan,
      backgroundColor: AppTheme.surfaceVariant,
      labelStyle: TextStyle(
        color: selected ? AppTheme.background : AppTheme.textPrimary,
        fontWeight: selected ? FontWeight.bold : FontWeight.w500,
        fontSize: 12,
      ),
      side: BorderSide(
        color: selected ? AppTheme.secondaryCyan : AppTheme.borderLight,
      ),
      onSelected: _isSaving
          ? null
          : (isSelected) {
              if (isSelected) {
                setState(() => _sedeCodigo = codigo);
              }
            },
    );
  }
}

/// Callback para editar un registro diario desde [EditarRegistroHieloDialog].
typedef EditarRegistroHieloCallback =
    Future<EdicionRegistroHieloResult> Function({
      required String registroId,
      required double hieloSede1,
      required double hieloSede2,
      double? bolsasCanceladas,
      String? observaciones,
    });

/// Callback para eliminar un registro diario de hielo.
typedef EliminarRegistroHieloCallback =
    Future<EliminacionRegistroHieloResult> Function({
      required String registroId,
    });

/// Resultado tipado emitido por [EditarRegistroHieloDialog] según la acción ejecutada.
sealed class AccionRegistroHieloDialogResult {
  const AccionRegistroHieloDialogResult();
}

class RegistroHieloDialogEditado extends AccionRegistroHieloDialogResult {
  final EdicionRegistroHieloResult edicion;
  const RegistroHieloDialogEditado(this.edicion);
}

class RegistroHieloDialogEliminado extends AccionRegistroHieloDialogResult {
  final EliminacionRegistroHieloResult eliminacion;
  const RegistroHieloDialogEliminado(this.eliminacion);
}

/// Diálogo reutilizable de confirmación antes de eliminar un registro de hielo.
Future<bool> confirmarEliminacionRegistroHielo(
  BuildContext context,
  RegistroHielo registro,
) async {
  final fechaStr = DateFormat('dd/MM/yyyy').format(registro.fecha);
  final ordenStr = registro.ordenRegistro > 1
      ? ' (#${registro.ordenRegistro})'
      : '';

  final confirmado = await showDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (dialogContext) => AlertDialog(
      backgroundColor: AppTheme.surface,
      title: const Row(
        children: [
          Icon(Icons.delete_outline, color: AppTheme.errorCoral, size: 22),
          SizedBox(width: 8),
          Expanded(
            child: Text(
              '¿Eliminar registro de hielo?',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
            ),
          ),
        ],
      ),
      content: SingleChildScrollView(
        child: SizedBox(
          width: 380,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppTheme.surfaceVariant,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: AppTheme.borderLight),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Fecha: $fechaStr$ordenStr',
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.bold,
                        color: AppTheme.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      '${SupabaseConfig.sedePrincipalNombre}: ${formatearCantidadHielo(registro.hieloSede1)} bolsas',
                      style: const TextStyle(
                        fontSize: 12,
                        color: AppTheme.textSecondary,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${SupabaseConfig.sedeSecundariaNombre}: ${formatearCantidadHielo(registro.hieloSede2)} bolsas',
                      style: const TextStyle(
                        fontSize: 12,
                        color: AppTheme.textSecondary,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Total: ${formatearCantidadHielo(registro.totalDia)} bolsas',
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w800,
                        color: AppTheme.primaryAmber,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: AppTheme.errorCoral.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                    color: AppTheme.errorCoral.withValues(alpha: 0.45),
                  ),
                ),
                child: const Text(
                  'Esta acción no se puede deshacer. Si el registro tiene movimientos de inventario asociados, se revertirá el stock en cava (si hay stock disponible).',
                  style: TextStyle(fontSize: 12, color: AppTheme.textPrimary),
                ),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(dialogContext).pop(false),
          child: const Text('Cancelar'),
        ),
        ElevatedButton(
          style: ElevatedButton.styleFrom(
            backgroundColor: AppTheme.errorCoral,
            foregroundColor: Colors.white,
          ),
          onPressed: () => Navigator.of(dialogContext).pop(true),
          child: const Text('Eliminar'),
        ),
      ],
    ),
  );

  return confirmado == true;
}

/// Abre [EditarRegistroHieloDialog], comunica el resultado en `SnackBar`
/// y retorna `true` si el registro fue editado o eliminado.
Future<bool> abrirDialogoEditarRegistroHielo({
  required BuildContext context,
  required RegistroHielo registro,
  required EditarRegistroHieloCallback onEditarRegistro,
  required EliminarRegistroHieloCallback onEliminarRegistro,
}) async {
  final result = await showDialog<AccionRegistroHieloDialogResult>(
    context: context,
    barrierDismissible: false,
    builder: (_) => EditarRegistroHieloDialog(
      registro: registro,
      onEditarRegistro: onEditarRegistro,
      onEliminarRegistro: onEliminarRegistro,
    ),
  );

  if (result == null || !context.mounted) return false;

  switch (result) {
    case RegistroHieloDialogEditado(:final edicion):
      mostrarSnackBarHielo(
        context,
        mensaje: formatearMensajeEdicionHielo(edicion),
      );
    case RegistroHieloDialogEliminado(:final eliminacion):
      mostrarSnackBarHielo(
        context,
        mensaje: formatearMensajeEliminacionHielo(eliminacion),
      );
  }
  return true;
}

/// Solicita confirmación, ejecuta la eliminación con diálogo de progreso anti-doble-envío,
/// muestra el `SnackBar` correspondiente y retorna `true` si se eliminó con éxito.
Future<bool> confirmarYEliminarRegistroHielo({
  required BuildContext context,
  required RegistroHielo registro,
  required EliminarRegistroHieloCallback onEliminarRegistro,
}) async {
  final confirmado = await confirmarEliminacionRegistroHielo(context, registro);
  if (!confirmado || !context.mounted) return false;

  var progresoAbierto = true;
  final navigator = Navigator.of(context, rootNavigator: true);
  showDialog<void>(
    context: context,
    barrierDismissible: false,
    useRootNavigator: true,
    builder: (_) => const PopScope(
      canPop: false,
      child: AlertDialog(
        backgroundColor: AppTheme.surface,
        content: Row(
          children: [
            SizedBox(
              width: 22,
              height: 22,
              child: CircularProgressIndicator(
                strokeWidth: 2.5,
                color: AppTheme.errorCoral,
              ),
            ),
            SizedBox(width: 14),
            Expanded(
              child: Text(
                'Eliminando registro de hielo...',
                style: TextStyle(fontSize: 14, color: AppTheme.textPrimary),
              ),
            ),
          ],
        ),
      ),
    ),
  ).whenComplete(() => progresoAbierto = false);

  try {
    final result = await onEliminarRegistro(registroId: registro.id);
    if (progresoAbierto && navigator.mounted) {
      navigator.pop();
    }
    if (!context.mounted) return true;
    mostrarSnackBarHielo(
      context,
      mensaje: formatearMensajeEliminacionHielo(result),
    );
    return true;
  } catch (e) {
    if (progresoAbierto && navigator.mounted) {
      navigator.pop();
    }
    if (context.mounted) {
      mostrarSnackBarHielo(context, mensaje: e.toString(), esError: true);
    }
    return false;
  }
}

/// Modal de edición de cantidades y observaciones de un registro diario de hielo.
class EditarRegistroHieloDialog extends StatefulWidget {
  final RegistroHielo registro;
  final EditarRegistroHieloCallback onEditarRegistro;
  final EliminarRegistroHieloCallback? onEliminarRegistro;

  const EditarRegistroHieloDialog({
    super.key,
    required this.registro,
    required this.onEditarRegistro,
    this.onEliminarRegistro,
  });

  @override
  State<EditarRegistroHieloDialog> createState() =>
      _EditarRegistroHieloDialogState();
}

class _EditarRegistroHieloDialogState extends State<EditarRegistroHieloDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _sede1Controller;
  late final TextEditingController _sede2Controller;
  late final TextEditingController _canceladasController;
  late final TextEditingController _observacionesController;

  bool _isSaving = false;
  String? _errorMensaje;

  @override
  void initState() {
    super.initState();
    _sede1Controller = TextEditingController(
      text: formatearCantidadHielo(widget.registro.hieloSede1),
    );
    _sede2Controller = TextEditingController(
      text: formatearCantidadHielo(widget.registro.hieloSede2),
    );
    _canceladasController = TextEditingController(
      text: widget.registro.bolsasCanceladas != null
          ? formatearCantidadHielo(widget.registro.bolsasCanceladas!)
          : '',
    );
    _observacionesController = TextEditingController(
      text: widget.registro.observaciones ?? '',
    );
  }

  @override
  void dispose() {
    _sede1Controller.dispose();
    _sede2Controller.dispose();
    _canceladasController.dispose();
    _observacionesController.dispose();
    super.dispose();
  }

  double? _parseDecimalNoNegativo(String? raw) {
    final trimmed = (raw ?? '').trim();
    if (trimmed.isEmpty) return null;
    final parsed = double.tryParse(trimmed.replaceAll(',', '.'));
    if (parsed == null || !parsed.isFinite || parsed < 0) return null;
    return double.parse(parsed.toStringAsFixed(2));
  }

  double get _totalDiaPreview {
    final s1 = _parseDecimalNoNegativo(_sede1Controller.text) ?? 0.0;
    final s2 = _parseDecimalNoNegativo(_sede2Controller.text) ?? 0.0;
    return double.parse((s1 + s2).toStringAsFixed(2));
  }

  void _onCantidadChanged() {
    setState(() {
      if (_errorMensaje != null) {
        _errorMensaje = null;
      }
    });
  }

  Future<void> _guardar() async {
    if (_isSaving) return;
    if (!(_formKey.currentState?.validate() ?? false)) return;

    final hieloSede1 = _parseDecimalNoNegativo(_sede1Controller.text)!;
    final hieloSede2 = _parseDecimalNoNegativo(_sede2Controller.text)!;

    if (hieloSede1 + hieloSede2 <= 0) {
      setState(() {
        _errorMensaje =
            'El total del día debe ser mayor a 0 bolsas entre ambas sedes.';
      });
      return;
    }

    final rawCanceladas = _canceladasController.text.trim();
    final bolsasCanceladas = rawCanceladas.isEmpty
        ? null
        : _parseDecimalNoNegativo(rawCanceladas);
    final obs = _observacionesController.text.trim();

    setState(() {
      _isSaving = true;
      _errorMensaje = null;
    });

    try {
      final result = await widget.onEditarRegistro(
        registroId: widget.registro.id,
        hieloSede1: hieloSede1,
        hieloSede2: hieloSede2,
        bolsasCanceladas: bolsasCanceladas,
        observaciones: obs.isEmpty ? null : obs,
      );

      if (!mounted) return;
      Navigator.of(context).pop(RegistroHieloDialogEditado(result));
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isSaving = false;
        _errorMensaje = e.toString();
      });
    }
  }

  Future<void> _confirmarYEliminar() async {
    if (_isSaving || widget.onEliminarRegistro == null) return;
    final confirmado = await confirmarEliminacionRegistroHielo(
      context,
      widget.registro,
    );
    if (!confirmado || !mounted) return;

    setState(() {
      _isSaving = true;
      _errorMensaje = null;
    });

    try {
      final result = await widget.onEliminarRegistro!(
        registroId: widget.registro.id,
      );
      if (!mounted) return;
      Navigator.of(context).pop(RegistroHieloDialogEliminado(result));
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isSaving = false;
        _errorMensaje = e.toString();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final fechaStr = DateFormat('dd/MM/yyyy').format(widget.registro.fecha);
    final totalPreview = _totalDiaPreview;
    final totalValido = totalPreview > 0;

    return PopScope(
      canPop: !_isSaving,
      child: AlertDialog(
        backgroundColor: AppTheme.surface,
        title: Row(
          children: [
            const Icon(
              Icons.edit_outlined,
              color: AppTheme.primaryAmber,
              size: 22,
            ),
            const SizedBox(width: 8),
            const Expanded(
              child: Text(
                'Editar Registro de Hielo',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
              ),
            ),
            if (widget.onEliminarRegistro != null) ...[
              const SizedBox(width: 4),
              HieloEliminarRegistroIconButton(
                onPressed: _isSaving ? null : _confirmarYEliminar,
              ),
            ],
          ],
        ),
        content: SingleChildScrollView(
          child: SizedBox(
            width: 400,
            child: Form(
              key: _formKey,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                    decoration: BoxDecoration(
                      color: AppTheme.surfaceVariant,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: AppTheme.borderLight),
                    ),
                    child: Row(
                      children: [
                        const Icon(
                          Icons.calendar_today,
                          size: 16,
                          color: AppTheme.primaryAmber,
                        ),
                        const SizedBox(width: 8),
                        const Text(
                          'Fecha:',
                          style: TextStyle(
                            fontSize: 12,
                            color: AppTheme.textSecondary,
                          ),
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Wrap(
                            spacing: 6,
                            runSpacing: 4,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              Text(
                                fechaStr,
                                style: const TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.bold,
                                  color: AppTheme.textPrimary,
                                ),
                              ),
                              if (widget.registro.ordenRegistro > 1)
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 6,
                                    vertical: 2,
                                  ),
                                  decoration: BoxDecoration(
                                    color: AppTheme.secondaryCyan.withValues(
                                      alpha: 0.16,
                                    ),
                                    borderRadius: BorderRadius.circular(4),
                                  ),
                                  child: Text(
                                    '#${widget.registro.ordenRegistro}',
                                    style: const TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.bold,
                                      color: AppTheme.secondaryCyan,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                  _buildCampoSede(
                    controller: _sede1Controller,
                    label: '${SupabaseConfig.sedePrincipalNombre} (bolsas) *',
                    hint: 'Ej. 7',
                    icon: Icons.storefront,
                    iconColor: AppTheme.secondaryCyan,
                    autofocus: true,
                  ),
                  const SizedBox(height: 12),
                  _buildCampoSede(
                    controller: _sede2Controller,
                    label: '${SupabaseConfig.sedeSecundariaNombre} (bolsas) *',
                    hint: 'Ej. 2',
                    icon: Icons.warehouse_outlined,
                    iconColor: AppTheme.primaryAmber,
                  ),
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                    decoration: BoxDecoration(
                      color:
                          (totalValido
                                  ? AppTheme.primaryAmber
                                  : AppTheme.errorCoral)
                              .withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color:
                            (totalValido
                                    ? AppTheme.primaryAmber
                                    : AppTheme.errorCoral)
                                .withValues(alpha: 0.45),
                      ),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          Icons.ac_unit,
                          size: 18,
                          color: totalValido
                              ? AppTheme.primaryAmber
                              : AppTheme.errorCoral,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'Total del día: ${formatearCantidadHielo(totalPreview)} bolsas',
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.bold,
                              color: totalValido
                                  ? AppTheme.primaryAmber
                                  : AppTheme.errorCoral,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _canceladasController,
                    enabled: !_isSaving,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    decoration: const InputDecoration(
                      labelText: 'Bolsas canceladas en corte (opcional)',
                      hintText: 'Dejar vacío si no aplica corte',
                      prefixIcon: Icon(
                        Icons.receipt_long,
                        color: AppTheme.primaryAmber,
                      ),
                    ),
                    validator: (val) {
                      final trimmed = (val ?? '').trim();
                      if (trimmed.isEmpty) return null;
                      if (_parseDecimalNoNegativo(trimmed) == null) {
                        return 'Debe ser un número mayor o igual a 0';
                      }
                      return null;
                    },
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _observacionesController,
                    enabled: !_isSaving,
                    maxLines: 2,
                    decoration: const InputDecoration(
                      labelText: 'Observaciones (opcional)',
                      hintText: 'Ej. Ajuste por conteo físico',
                      prefixIcon: Icon(Icons.notes),
                    ),
                  ),
                  if (_errorMensaje != null) ...[
                    const SizedBox(height: 12),
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: AppTheme.errorCoral.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(
                          color: AppTheme.errorCoral.withValues(alpha: 0.5),
                        ),
                      ),
                      child: Text(
                        _errorMensaje!,
                        style: const TextStyle(
                          fontSize: 12,
                          color: AppTheme.errorCoral,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: _isSaving ? null : () => Navigator.of(context).pop(),
            child: const Text('Cancelar'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: AppTheme.primaryAmber,
              foregroundColor: AppTheme.background,
            ),
            onPressed: _isSaving ? null : _guardar,
            child: _isSaving
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2.2,
                      color: AppTheme.background,
                    ),
                  )
                : const Text('GUARDAR CAMBIOS'),
          ),
        ],
      ),
    );
  }

  Widget _buildCampoSede({
    required TextEditingController controller,
    required String label,
    required String hint,
    required IconData icon,
    required Color iconColor,
    bool autofocus = false,
  }) {
    return TextFormField(
      controller: controller,
      enabled: !_isSaving,
      autofocus: autofocus,
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      onChanged: (_) => _onCantidadChanged(),
      decoration: InputDecoration(
        labelText: label,
        hintText: hint,
        prefixIcon: Icon(icon, color: iconColor),
      ),
      validator: (val) {
        if (_parseDecimalNoNegativo(val) == null) {
          return 'Ingrese una cantidad válida mayor o igual a 0';
        }
        return null;
      },
    );
  }
}

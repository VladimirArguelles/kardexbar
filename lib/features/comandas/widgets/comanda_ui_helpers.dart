import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../core/theme/app_theme.dart';
import '../models/comanda_model.dart';

/// Formatea cantidades evitando decimales innecesarios en enteros (`2` vs `1.5`).
String formatearCantidadComanda(double cantidad) {
  if (cantidad % 1 == 0) {
    return cantidad.toInt().toString();
  }
  final text = cantidad.toStringAsFixed(2);
  return text.replaceFirst(RegExp(r'\.?0+$'), '');
}

/// Obtiene la hora real de la comanda priorizando `createdAt` en hora local
/// y evitando mostrar `00:00` ficticio cuando `fecha` es solo fecha calendario.
DateTime? resolverHoraComanda(Comanda cmd) {
  if (cmd.createdAt != null) {
    return cmd.createdAt!.toLocal();
  }
  if (cmd.fecha.hour != 0 || cmd.fecha.minute != 0 || cmd.fecha.second != 0) {
    return cmd.fecha;
  }
  return null;
}

/// Formatea fecha (`dd/MM/yyyy`) y hora real si está disponible.
String formatearFechaComanda(Comanda cmd, {bool separadorGuion = true}) {
  final fechaStr = DateFormat('dd/MM/yyyy').format(cmd.fecha);
  final hora = resolverHoraComanda(cmd);
  if (hora == null) return fechaStr;
  final horaStr = DateFormat('HH:mm').format(hora);
  return separadorGuion ? '$fechaStr - $horaStr' : '$fechaStr $horaStr';
}

/// Badge compacto reutilizable para mostrar la categoría de un producto/detalle.
class ComandaCategoriaBadge extends StatelessWidget {
  final String categoria;
  final double fontSize;

  const ComandaCategoriaBadge({
    super.key,
    required this.categoria,
    this.fontSize = 10,
  });

  @override
  Widget build(BuildContext context) {
    final texto = categoria.trim();
    if (texto.isEmpty) {
      return const SizedBox.shrink();
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: AppTheme.surfaceVariant,
        borderRadius: BorderRadius.circular(5),
        border: Border.all(
          color: AppTheme.secondaryCyan.withValues(alpha: 0.45),
        ),
      ),
      child: Text(
        texto,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          fontSize: fontSize,
          fontWeight: FontWeight.w600,
          color: AppTheme.secondaryCyan,
        ),
      ),
    );
  }
}

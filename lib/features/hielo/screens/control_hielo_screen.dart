import 'package:flutter/material.dart';

import '../../../core/config/supabase_config.dart';
import '../../../core/theme/app_theme.dart';
import '../../inventario/models/insumo_model.dart';
import '../../inventario/services/inventario_service.dart';
import '../models/registro_hielo_model.dart';
import '../services/hielo_service.dart';
import '../widgets/hielo_widgets.dart';
import 'ver_registro_hielo_screen.dart';

/// Panel dual de control de bolsas de hielo (Sede Principal y Sede Secundaria).
class ControlHieloScreen extends StatefulWidget {
  const ControlHieloScreen({super.key});

  @override
  State<ControlHieloScreen> createState() => _ControlHieloScreenState();
}

class _ControlHieloScreenState extends State<ControlHieloScreen> {
  final _inventarioService = InventarioService();
  final _hieloService = HieloService();

  PeriodoHielo _periodoActivo = PeriodoHielo.todo;
  DateTimeRange? _rangoPersonalizado;

  ResumenRegistroHielo _resumen = const ResumenRegistroHielo.empty();
  List<RegistroHielo> _historialReciente = [];
  InsumoInventario? _hieloPrincipal;
  InsumoInventario? _hieloSecundaria;

  bool _isLoading = true;
  bool _procesandoAccionRegistro = false;
  String? _errorMensaje;
  String _sedePrincipalId = SupabaseConfig.defaultSedePrincipalId;
  String _sedeSecundariaId = SupabaseConfig.defaultSedeSecundariaId;

  @override
  void initState() {
    super.initState();
    _cargarDatosHielo();
  }

  Future<void> _cargarDatosHielo() async {
    setState(() {
      _isLoading = true;
      _errorMensaje = null;
    });

    try {
      _sedePrincipalId = await SupabaseConfig.getSedePrincipalId();
      _sedeSecundariaId = await SupabaseConfig.getSedeSecundariaId();

      final rango = resolverRangoPeriodoHielo(
        _periodoActivo,
        rangoPersonalizado: _rangoPersonalizado,
      );

      final results = await Future.wait([
        _inventarioService.getStockSede(_sedePrincipalId),
        _inventarioService.getStockSede(_sedeSecundariaId),
        _hieloService.getResumenRegistroHielo(
          fechaInicio: rango.fechaInicio,
          fechaFin: rango.fechaFin,
        ),
        _hieloService.getRegistrosHielo(
          fechaInicio: rango.fechaInicio,
          fechaFin: rango.fechaFin,
          limit: 15,
        ),
      ]);

      final stockPrincipal = results[0] as List<InsumoInventario>;
      final stockSecundaria = results[1] as List<InsumoInventario>;
      final resumen = results[2] as ResumenRegistroHielo;
      final recientes = results[3] as List<RegistroHielo>;

      if (!mounted) return;
      setState(() {
        _hieloPrincipal =
            encontrarBolsaHieloEnStock(stockPrincipal) ??
            InsumoInventario(
              id: '',
              sedeId: _sedePrincipalId,
              nombre: 'Bolsa de Hielo',
              unidadMedida: 'bolsa_hielo',
              stockActual: 0,
              stockMinimo: 5,
              costoUnitario: 1.5,
            );

        _hieloSecundaria =
            encontrarBolsaHieloEnStock(stockSecundaria) ??
            InsumoInventario(
              id: '',
              sedeId: _sedeSecundariaId,
              nombre: 'Bolsa de Hielo',
              unidadMedida: 'bolsa_hielo',
              stockActual: 0,
              stockMinimo: 5,
              costoUnitario: 1.5,
            );

        _resumen = resumen;
        _historialReciente = recientes;
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _errorMensaje = e.toString();
      });
    }
  }

  Future<void> _seleccionarRangoPersonalizado() async {
    final rangoActual = resolverRangoPeriodoHielo(
      _periodoActivo,
      rangoPersonalizado: _rangoPersonalizado,
    );
    final initialStart =
        rangoActual.fechaInicio ?? _resumen.fechaMin ?? DateTime(2026, 7, 1);
    final initialEnd =
        rangoActual.fechaFin ?? _resumen.fechaMax ?? DateTime(2026, 11, 28);

    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2024, 1, 1),
      lastDate: DateTime(2030, 12, 31),
      initialDateRange: DateTimeRange(
        start: initialStart,
        end: initialEnd.isBefore(initialStart) ? initialStart : initialEnd,
      ),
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
      setState(() {
        _periodoActivo = PeriodoHielo.rango;
        _rangoPersonalizado = picked;
      });
      await _cargarDatosHielo();
    }
  }

  void _cambiarPeriodo(PeriodoHielo nuevo) {
    setState(() => _periodoActivo = nuevo);
    _cargarDatosHielo();
  }

  String get _etiquetaRangoFechas {
    if (_periodoActivo == PeriodoHielo.todo) {
      return formatearRangoFechasHielo(_resumen.fechaMin, _resumen.fechaMax);
    }
    final rango = resolverRangoPeriodoHielo(
      _periodoActivo,
      rangoPersonalizado: _rangoPersonalizado,
    );
    return formatearRangoFechasHielo(rango.fechaInicio, rango.fechaFin);
  }

  Future<void> _abrirRegistroCompleto() async {
    final huboCambios = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => VerRegistroHieloScreen(
          periodoInicial: _periodoActivo,
          rangoInicial: _rangoPersonalizado,
        ),
      ),
    );

    if (huboCambios == true && mounted) {
      await _cargarDatosHielo();
    }
  }

  Future<void> _abrirModalComprarHielo() async {
    final result = await showDialog<CompraHieloResult>(
      context: context,
      barrierDismissible: false,
      builder: (_) => ComprarHieloDialog(
        onRegistrarCompra:
            ({
              required DateTime fecha,
              required String sedeCodigo,
              required double cantidad,
              double? bolsasCanceladas,
              String? observaciones,
            }) {
              return _hieloService.registrarCompraHielo(
                fecha: fecha,
                sedeCodigo: sedeCodigo,
                cantidad: cantidad,
                bolsasCanceladas: bolsasCanceladas,
                observaciones: observaciones,
              );
            },
      ),
    );

    if (result != null && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            '${result.mensaje} • Stock en sede: ${formatearCantidadHielo(result.stockActual)} bolsas',
          ),
          backgroundColor: AppTheme.successMint,
        ),
      );
      await _cargarDatosHielo();
    }
  }

  Future<void> _abrirModalEditarRegistro(RegistroHielo registro) async {
    if (_procesandoAccionRegistro) return;
    _procesandoAccionRegistro = true;
    try {
      final actualizado = await abrirDialogoEditarRegistroHielo(
        context: context,
        registro: registro,
        onEditarRegistro: _hieloService.editarRegistroHielo,
        onEliminarRegistro: _hieloService.eliminarRegistroHielo,
      );

      if (actualizado && mounted) {
        await _cargarDatosHielo();
      }
    } finally {
      _procesandoAccionRegistro = false;
    }
  }

  Future<void> _eliminarRegistroDirecto(RegistroHielo registro) async {
    if (_procesandoAccionRegistro) return;
    _procesandoAccionRegistro = true;
    try {
      final eliminado = await confirmarYEliminarRegistroHielo(
        context: context,
        registro: registro,
        onEliminarRegistro: _hieloService.eliminarRegistroHielo,
      );

      if (eliminado && mounted) {
        await _cargarDatosHielo();
      }
    } finally {
      _procesandoAccionRegistro = false;
    }
  }

  Future<void> _abrirModalMovimientoStock(String tipo) async {
    final registrado = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _MovimientoStockHieloDialog(
        tipoMovimiento: tipo,
        sedePrincipalId: _sedePrincipalId,
        sedeSecundariaId: _sedeSecundariaId,
        stockPrincipal: _hieloPrincipal?.stockActual ?? 0.0,
        stockSecundaria: _hieloSecundaria?.stockActual ?? 0.0,
        onRegistrarMovimiento:
            ({
              required String sedeId,
              required String tipoMovimiento,
              required double cantidad,
              required String motivo,
              String? sedeDestinoId,
            }) {
              return _inventarioService.registrarMovimientoHielo(
                sedeId: sedeId,
                tipoMovimiento: tipoMovimiento,
                cantidad: cantidad,
                motivo: motivo,
                sedeDestinoId: sedeDestinoId,
              );
            },
      ),
    );

    if (registrado == true && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Operación de hielo registrada exitosamente'),
          backgroundColor: AppTheme.successMint,
        ),
      );
      await _cargarDatosHielo();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.background,
      appBar: AppBar(
        title: const Text('Control de Bolsas de Hielo'),
        actions: [
          IconButton(
            icon: const Icon(Icons.receipt_long),
            tooltip: 'Ver Registro de Compras de Hielo',
            onPressed: _abrirRegistroCompleto,
          ),
          IconButton(
            icon: const Icon(Icons.refresh),
            tooltip: 'Actualizar',
            onPressed: _cargarDatosHielo,
          ),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              color: AppTheme.primaryAmber,
              onRefresh: _cargarDatosHielo,
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.all(16),
                children: [
                  const Text(
                    'PANEL DUAL DE CONSUMO E INVENTARIO DE HIELO',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                      color: AppTheme.primaryAmber,
                      letterSpacing: 1.0,
                    ),
                  ),
                  const SizedBox(height: 10),
                  HieloPeriodoFilterBar(
                    periodoActivo: _periodoActivo,
                    rangoPersonalizado: _rangoPersonalizado,
                    onPeriodoChanged: _cambiarPeriodo,
                    onSeleccionarRango: _seleccionarRangoPersonalizado,
                  ),
                  const SizedBox(height: 14),
                  if (_errorMensaje != null) ...[
                    HieloErrorCard(
                      mensaje: _errorMensaje!,
                      onReintentar: _cargarDatosHielo,
                    ),
                    const SizedBox(height: 18),
                  ] else ...[
                    _buildPanelDualSedes(),
                    const SizedBox(height: 12),
                    HieloResumenPeriodoBanner(resumen: _resumen),
                    const SizedBox(height: 14),
                  ],
                  _buildBotonVerRegistroCompleto(),
                  const SizedBox(height: 16),
                  _buildAccionesRapidasCard(),
                  const SizedBox(height: 22),
                  _buildSeccionHistorialReciente(),
                ],
              ),
            ),
    );
  }

  Widget _buildPanelDualSedes() {
    final rangoLabel = _etiquetaRangoFechas;
    final cardPrincipal = HieloSedeResumenCard(
      titulo: SupabaseConfig.sedePrincipalNombre,
      subtitulo: 'Barra Operativa Principal',
      totalConsumido: _resumen.totalSede1,
      rangoFechasLabel: rangoLabel,
      stockActualCava: _hieloPrincipal?.stockActual ?? 0.0,
      esPrincipal: true,
    );
    final cardSecundaria = HieloSedeResumenCard(
      titulo: SupabaseConfig.sedeSecundariaNombre,
      subtitulo: 'Depósito / Respaldo',
      totalConsumido: _resumen.totalSede2,
      rangoFechasLabel: rangoLabel,
      stockActualCava: _hieloSecundaria?.stockActual ?? 0.0,
      esPrincipal: false,
    );

    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth < 380) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              cardPrincipal,
              const SizedBox(height: 12),
              cardSecundaria,
            ],
          );
        }

        return IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(child: cardPrincipal),
              const SizedBox(width: 12),
              Expanded(child: cardSecundaria),
            ],
          ),
        );
      },
    );
  }

  Widget _buildBotonVerRegistroCompleto() {
    return SizedBox(
      width: double.infinity,
      child: ElevatedButton.icon(
        style: ElevatedButton.styleFrom(
          backgroundColor: AppTheme.primaryAmber,
          foregroundColor: AppTheme.background,
          minimumSize: const Size.fromHeight(50),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
        onPressed: _abrirRegistroCompleto,
        icon: const Icon(Icons.receipt_long, size: 20),
        label: const Text(
          'Ver Registro de Compras de Hielo',
          style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold),
        ),
      ),
    );
  }

  Widget _buildAccionesRapidasCard() {
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'ACCIONES RÁPIDAS DE HIELO',
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.bold,
                color: AppTheme.secondaryCyan,
                letterSpacing: 0.8,
              ),
            ),
            const SizedBox(height: 14),
            LayoutBuilder(
              builder: (context, constraints) {
                final compraBtn = _buildAccionBtn(
                  label: 'Comprar Hielo',
                  icon: Icons.add_shopping_cart,
                  backgroundColor: AppTheme.successMint,
                  foregroundColor: AppTheme.background,
                  onPressed: _abrirModalComprarHielo,
                );
                final trasladoBtn = _buildAccionBtn(
                  label: 'Trasladar Hielo',
                  icon: Icons.swap_horiz,
                  backgroundColor: AppTheme.secondaryCyan,
                  foregroundColor: AppTheme.background,
                  onPressed: () => _abrirModalMovimientoStock('TRASLADO'),
                );
                final mermaBtn = _buildAccionBtn(
                  label: 'Merma / Deshielo',
                  icon: Icons.water_drop_outlined,
                  backgroundColor: AppTheme.errorCoral,
                  foregroundColor: Colors.white,
                  onPressed: () => _abrirModalMovimientoStock('MERMA'),
                );

                if (constraints.maxWidth < 460) {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      compraBtn,
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          Expanded(child: trasladoBtn),
                          const SizedBox(width: 8),
                          Expanded(child: mermaBtn),
                        ],
                      ),
                    ],
                  );
                }

                return Row(
                  children: [
                    Expanded(child: compraBtn),
                    const SizedBox(width: 8),
                    Expanded(child: trasladoBtn),
                    const SizedBox(width: 8),
                    Expanded(child: mermaBtn),
                  ],
                );
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildAccionBtn({
    required String label,
    required IconData icon,
    required Color backgroundColor,
    required Color foregroundColor,
    required VoidCallback onPressed,
  }) {
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 50),
      child: ElevatedButton(
        style: ElevatedButton.styleFrom(
          backgroundColor: backgroundColor,
          foregroundColor: foregroundColor,
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
          ),
        ),
        onPressed: onPressed,
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 18),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                label,
                textAlign: TextAlign.center,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 12,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSeccionHistorialReciente() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 6,
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            const Text(
              'HISTORIAL RECIENTE DE HIELO',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.bold,
                color: AppTheme.textSecondary,
                letterSpacing: 0.8,
              ),
            ),
            TextButton.icon(
              onPressed: _abrirRegistroCompleto,
              icon: const Icon(Icons.open_in_new, size: 16),
              label: const Text('Ver registro completo'),
            ),
          ],
        ),
        const SizedBox(height: 8),
        if (_errorMensaje != null)
          const SizedBox.shrink()
        else if (_historialReciente.isEmpty)
          HieloEmptyCard(
            mensaje: 'No hay registros de hielo en el período seleccionado.',
            actionLabel: _periodoActivo != PeriodoHielo.todo
                ? 'Ver todo el historial'
                : null,
            onAction: _periodoActivo != PeriodoHielo.todo
                ? () => _cambiarPeriodo(PeriodoHielo.todo)
                : null,
          )
        else ...[
          ..._historialReciente.map(
            (registro) => RegistroHieloCard(
              registro: registro,
              onEditar: () => _abrirModalEditarRegistro(registro),
              onEliminar: () => _eliminarRegistroDirecto(registro),
            ),
          ),
          const SizedBox(height: 6),
          OutlinedButton.icon(
            onPressed: _abrirRegistroCompleto,
            icon: const Icon(Icons.list_alt),
            label: const Text('Abrir Registro Completo de Compras de Hielo'),
          ),
        ],
      ],
    );
  }
}

typedef _RegistrarMovimientoStockCallback =
    Future<Map<String, dynamic>> Function({
      required String sedeId,
      required String tipoMovimiento,
      required double cantidad,
      required String motivo,
      String? sedeDestinoId,
    });

class _MovimientoStockHieloDialog extends StatefulWidget {
  final String tipoMovimiento; // 'TRASLADO' o 'MERMA'
  final String sedePrincipalId;
  final String sedeSecundariaId;
  final double stockPrincipal;
  final double stockSecundaria;
  final _RegistrarMovimientoStockCallback onRegistrarMovimiento;

  const _MovimientoStockHieloDialog({
    required this.tipoMovimiento,
    required this.sedePrincipalId,
    required this.sedeSecundariaId,
    required this.stockPrincipal,
    required this.stockSecundaria,
    required this.onRegistrarMovimiento,
  });

  @override
  State<_MovimientoStockHieloDialog> createState() =>
      _MovimientoStockHieloDialogState();
}

class _MovimientoStockHieloDialogState
    extends State<_MovimientoStockHieloDialog> {
  final _formKey = GlobalKey<FormState>();
  final _cantidadController = TextEditingController();
  late final TextEditingController _motivoController;

  bool _desdePrincipal = true;
  bool _isSaving = false;
  String? _errorMensaje;

  bool get _esTraslado => widget.tipoMovimiento == 'TRASLADO';

  @override
  void initState() {
    super.initState();
    _motivoController = TextEditingController(
      text: _esTraslado
          ? 'Traslado de bolsas de hielo a Sede Secundaria'
          : 'Pérdida por deshielo en cava',
    );
  }

  @override
  void dispose() {
    _cantidadController.dispose();
    _motivoController.dispose();
    super.dispose();
  }

  double get _stockDisponibleOrigen =>
      _desdePrincipal ? widget.stockPrincipal : widget.stockSecundaria;

  String get _sedeOrigenId =>
      _desdePrincipal ? widget.sedePrincipalId : widget.sedeSecundariaId;

  String get _sedeDestinoId =>
      _desdePrincipal ? widget.sedeSecundariaId : widget.sedePrincipalId;

  Future<void> _confirmar() async {
    if (_isSaving) return;
    if (!(_formKey.currentState?.validate() ?? false)) return;

    final cantidad = double.parse(
      _cantidadController.text.trim().replaceAll(',', '.'),
    );
    final motivo = _motivoController.text.trim();

    setState(() {
      _isSaving = true;
      _errorMensaje = null;
    });

    try {
      await widget.onRegistrarMovimiento(
        sedeId: _sedeOrigenId,
        tipoMovimiento: widget.tipoMovimiento,
        cantidad: cantidad,
        motivo: motivo,
        sedeDestinoId: _esTraslado ? _sedeDestinoId : null,
      );
      if (!mounted) return;
      Navigator.of(context).pop(true);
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
    final titulo = _esTraslado
        ? 'Trasladar Bolsas de Hielo'
        : 'Merma por Deshielo / Pérdida';
    final accentColor = _esTraslado
        ? AppTheme.secondaryCyan
        : AppTheme.errorCoral;

    return PopScope(
      canPop: !_isSaving,
      child: AlertDialog(
        backgroundColor: AppTheme.surface,
        title: Row(
          children: [
            Icon(
              _esTraslado ? Icons.swap_horiz : Icons.water_drop_outlined,
              color: accentColor,
              size: 22,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                titulo,
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ],
        ),
        content: SingleChildScrollView(
          child: SizedBox(
            width: 390,
            child: Form(
              key: _formKey,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    _esTraslado ? 'Dirección del traslado' : 'Sede afectada',
                    style: const TextStyle(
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
                      ChoiceChip(
                        label: Text(
                          _esTraslado
                              ? 'Principal → Secundaria'
                              : SupabaseConfig.sedePrincipalNombre,
                        ),
                        selected: _desdePrincipal,
                        selectedColor: accentColor,
                        backgroundColor: AppTheme.surfaceVariant,
                        labelStyle: TextStyle(
                          color: _desdePrincipal
                              ? (_esTraslado
                                    ? AppTheme.background
                                    : Colors.white)
                              : AppTheme.textPrimary,
                          fontWeight: _desdePrincipal
                              ? FontWeight.bold
                              : FontWeight.w500,
                          fontSize: 12,
                        ),
                        onSelected: _isSaving
                            ? null
                            : (selected) {
                                if (selected) {
                                  setState(() {
                                    _desdePrincipal = true;
                                    if (_esTraslado) {
                                      _motivoController.text = 'Traslado de bolsas de hielo a Sede Secundaria';
                                    }
                                  });
                                }
                              },
                      ),
                      ChoiceChip(
                        label: Text(
                          _esTraslado
                              ? 'Secundaria → Principal'
                              : SupabaseConfig.sedeSecundariaNombre,
                        ),
                        selected: !_desdePrincipal,
                        selectedColor: accentColor,
                        backgroundColor: AppTheme.surfaceVariant,
                        labelStyle: TextStyle(
                          color: !_desdePrincipal
                              ? (_esTraslado
                                    ? AppTheme.background
                                    : Colors.white)
                              : AppTheme.textPrimary,
                          fontWeight: !_desdePrincipal
                              ? FontWeight.bold
                              : FontWeight.w500,
                          fontSize: 12,
                        ),
                        onSelected: _isSaving
                            ? null
                            : (selected) {
                                if (selected) {
                                  setState(() {
                                    _desdePrincipal = false;
                                    if (_esTraslado) {
                                      _motivoController.text = 'Traslado de bolsas de hielo a Sede Principal';
                                    }
                                  });
                                }
                              },
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: AppTheme.surfaceVariant,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: AppTheme.borderLight),
                    ),
                    child: Text(
                      'Stock disponible en origen: ${formatearCantidadHielo(_stockDisponibleOrigen)} bolsas',
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: AppTheme.textSecondary,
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
                      labelText: 'Cantidad de Bolsas *',
                      hintText: 'Ej. 5',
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
                    controller: _motivoController,
                    enabled: !_isSaving,
                    decoration: const InputDecoration(
                      labelText: 'Motivo / Detalle',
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
            onPressed: _isSaving
                ? null
                : () => Navigator.of(context).pop(false),
            child: const Text('Cancelar'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: accentColor,
              foregroundColor: _esTraslado ? AppTheme.background : Colors.white,
            ),
            onPressed: _isSaving ? null : _confirmar,
            child: _isSaving
                ? SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2.2,
                      color: _esTraslado ? AppTheme.background : Colors.white,
                    ),
                  )
                : const Text('REGISTRAR'),
          ),
        ],
      ),
    );
  }
}

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../core/theme/app_theme.dart';
import '../../comandas/models/caja_import_model.dart';
import '../../comandas/widgets/importar_caja_dialog.dart';
import '../models/dashboard_analytics_model.dart';
import '../services/dashboard_service.dart';
import '../widgets/dashboard_bar_chart.dart';
import '../widgets/diferencias_detalle_dialog.dart';

enum _PeriodoPreset { hoy, semana, mes, anio2026, personalizado }

/// Pantalla de Dashboard Analítico de KardexBar (Responsiva Web y Móvil).
class DashboardScreen extends StatefulWidget {
  const DashboardScreen({super.key});

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  static const Color _cardColor = Color(0xFF161B26);
  static const Color _amberAccent = Color(0xFFFFC107);

  static const List<String> _categorias = [
    'VENTA REAL',
    'COCTELES Y JUGOS',
    'CONSUMO INTERNO',
    'DESCOLCHE',
    'CORTESIA',
    'MERMAS',
    'VER TODO',
  ];

  final _dashboardService = DashboardService();
  final _currencyFormat = NumberFormat.currency(
    locale: 'en_US',
    symbol: '\$',
    decimalDigits: 2,
  );
  final _dateFormat = DateFormat('dd/MM/yyyy');

  _PeriodoPreset _presetActivo = _PeriodoPreset.anio2026;
  late DateTime _fechaInicio;
  late DateTime _fechaFin;
  String _categoriaFiltro = 'VENTA REAL';
  String _meseroFiltro = 'TODOS';

  DashboardAnalyticsData? _data;
  bool _isLoading = true;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _aplicarPreset(_PeriodoPreset.anio2026, recargar: false);
    _cargarAnalytics();
  }

  void _aplicarPreset(_PeriodoPreset preset, {bool recargar = true}) {
    final now = DateTime.now();
    final hoy = DateTime(now.year, now.month, now.day);

    switch (preset) {
      case _PeriodoPreset.hoy:
        _fechaInicio = hoy;
        _fechaFin = hoy;
      case _PeriodoPreset.semana:
        final inicioSemana = hoy.subtract(Duration(days: hoy.weekday - 1));
        _fechaInicio = inicioSemana;
        _fechaFin = hoy;
      case _PeriodoPreset.mes:
        _fechaInicio = DateTime(hoy.year, hoy.month, 1);
        _fechaFin = hoy;
      case _PeriodoPreset.anio2026:
        _fechaInicio = DateTime(2026, 1, 1);
        _fechaFin = DateTime(2026, 12, 31);
      case _PeriodoPreset.personalizado:
        break;
    }

    _presetActivo = preset;
    if (recargar) {
      _cargarAnalytics();
    }
  }

  Future<void> _seleccionarRangoPersonalizado() async {
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2024, 1, 1),
      lastDate: DateTime(2030, 12, 31),
      initialDateRange: DateTimeRange(start: _fechaInicio, end: _fechaFin),
      builder: (context, child) {
        return Theme(
          data: AppTheme.darkTheme.copyWith(
            colorScheme: AppTheme.darkTheme.colorScheme.copyWith(
              primary: _amberAccent,
              onPrimary: AppTheme.background,
              surface: _cardColor,
            ),
          ),
          child: child!,
        );
      },
    );

    if (picked != null && mounted) {
      setState(() {
        _presetActivo = _PeriodoPreset.personalizado;
        _fechaInicio = picked.start;
        _fechaFin = picked.end;
      });
      _cargarAnalytics();
    }
  }

  Future<void> _cargarAnalytics() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final result = await _dashboardService.getDashboardAnalytics(
        fechaInicio: _fechaInicio,
        fechaFin: _fechaFin,
        categoriaFiltro: _categoriaFiltro,
        meseroFiltro: _meseroFiltro,
      );

      if (!mounted) return;
      final meseros = result.diferencias.meserosDisponibles;
      final meseroValido =
          _meseroFiltro == 'TODOS' || meseros.contains(_meseroFiltro);

      setState(() {
        _data = result;
        if (!meseroValido) {
          _meseroFiltro = 'TODOS';
        }
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _errorMessage = e.toString();
      });
    }
  }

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
                : 'Se importaron ${result.importadas} venta(s) de caja (${_currencyFormat.format(result.montoImportado)})',
          ),
          backgroundColor: AppTheme.successMint,
        ),
      );
      await _cargarAnalytics();
    } else if (result.mensaje.isNotEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(result.mensaje),
          backgroundColor: AppTheme.secondaryCyan,
        ),
      );
    }
  }

  void _abrirDetalleDiferencias() {
    final difs = _data?.diferencias;
    if (difs == null) return;

    showDialog<void>(
      context: context,
      builder: (_) => DiferenciasDetalleDialog(
        meseroSeleccionado: _meseroFiltro == 'TODOS' ? 'Todos' : _meseroFiltro,
        detalle: difs.detalle,
        totalDiferencias: difs.totalDiferencias,
        meserosDisponibles: difs.meserosDisponibles,
        fechaReferencia: _fechaFin,
        onDiferenciaRegistrada: _cargarAnalytics,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final isDesktop = constraints.maxWidth >= 1000;
        final isTablet = constraints.maxWidth >= 680;

        return RefreshIndicator(
          color: _amberAccent,
          onRefresh: _cargarAnalytics,
          child: SingleChildScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: EdgeInsets.all(isDesktop ? 20 : 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _buildHeader(isDesktop: isDesktop),
                const SizedBox(height: 16),
                if (_errorMessage != null)
                  _buildErrorBanner()
                else ...[
                  _buildKpiSection(isTablet: isTablet),
                  const SizedBox(height: 16),
                  _buildChartsSection(isDesktop: isDesktop),
                ],
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildHeader({required bool isDesktop}) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: _cardColor,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppTheme.borderLight),
      ),
      child: isDesktop
          ? Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Expanded(flex: 5, child: _buildLeftBrandAndDates()),
                const SizedBox(width: 20),
                Expanded(
                  flex: 6,
                  child: Align(
                    alignment: Alignment.centerRight,
                    child: _buildCategoryFilterPanel(isDesktop: true),
                  ),
                ),
              ],
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _buildLeftBrandAndDates(),
                const SizedBox(height: 14),
                _buildCategoryFilterPanel(isDesktop: false),
              ],
            ),
    );
  }

  Widget _buildLeftBrandAndDates() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Image.asset(
              'assets/images/logo.png',
              height: 40,
              fit: BoxFit.contain,
              errorBuilder: (context, error, stackTrace) => Image.asset(
                'assets/images/KardexBar-Logo.png',
                height: 40,
                fit: BoxFit.contain,
              ),
            ),
            const SizedBox(width: 10),
            const Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Dashboard Analítico',
                  style: TextStyle(
                    color: AppTheme.textPrimary,
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                Text(
                  'KardexBar • Inteligencia Operativa',
                  style: TextStyle(color: AppTheme.textMuted, fontSize: 12),
                ),
              ],
            ),
          ],
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            _buildPresetChip('Hoy', _PeriodoPreset.hoy),
            _buildPresetChip('Semana', _PeriodoPreset.semana),
            _buildPresetChip('Mes', _PeriodoPreset.mes),
            _buildPresetChip('Año 2026', _PeriodoPreset.anio2026),
            OutlinedButton.icon(
              onPressed: _seleccionarRangoPersonalizado,
              icon: const Icon(Icons.date_range, size: 16, color: _amberAccent),
              label: Text(
                '${_dateFormat.format(_fechaInicio)} - ${_dateFormat.format(_fechaFin)}',
                style: const TextStyle(
                  fontSize: 12,
                  color: AppTheme.textPrimary,
                ),
              ),
              style: OutlinedButton.styleFrom(
                minimumSize: const Size(0, 36),
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 8,
                ),
                side: BorderSide(
                  color: _presetActivo == _PeriodoPreset.personalizado
                      ? _amberAccent
                      : AppTheme.borderLight,
                ),
                backgroundColor: AppTheme.surfaceVariant.withValues(alpha: 0.4),
              ),
            ),
            ElevatedButton.icon(
              onPressed: _abrirImportarCaja,
              icon: const Icon(Icons.upload_file_rounded, size: 17),
              label: const Text(
                'Importar Caja',
                style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
              ),
              style: ElevatedButton.styleFrom(
                backgroundColor: _amberAccent,
                foregroundColor: const Color(0xFF00162B),
                minimumSize: const Size(0, 36),
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 8,
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildPresetChip(String label, _PeriodoPreset preset) {
    final selected = _presetActivo == preset;
    return ChoiceChip(
      label: Text(label),
      selected: selected,
      selectedColor: _amberAccent,
      backgroundColor: AppTheme.surfaceVariant.withValues(alpha: 0.5),
      labelStyle: TextStyle(
        color: selected ? const Color(0xFF00162B) : AppTheme.textSecondary,
        fontWeight: selected ? FontWeight.bold : FontWeight.w500,
        fontSize: 12,
      ),
      side: BorderSide(color: selected ? _amberAccent : AppTheme.borderLight),
      onSelected: (val) {
        if (val) {
          setState(() => _aplicarPreset(preset, recargar: false));
          _cargarAnalytics();
        }
      },
    );
  }

  Widget _buildCategoryFilterPanel({required bool isDesktop}) {
    final buttons = _categorias.map((cat) {
      final active = _categoriaFiltro == cat;
      return InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: () {
          if (_categoriaFiltro == cat) return;
          setState(() => _categoriaFiltro = cat);
          _cargarAnalytics();
        },
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color: active
                ? _amberAccent
                : AppTheme.surfaceVariant.withValues(alpha: 0.5),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: active ? _amberAccent : AppTheme.borderLight,
              width: active ? 1.5 : 1,
            ),
          ),
          child: Text(
            cat,
            style: TextStyle(
              color: active ? const Color(0xFF00162B) : AppTheme.textPrimary,
              fontWeight: active ? FontWeight.bold : FontWeight.w600,
              fontSize: 12,
              letterSpacing: 0.3,
            ),
          ),
        ),
      );
    }).toList();

    if (isDesktop) {
      return Wrap(
        spacing: 8,
        runSpacing: 8,
        alignment: WrapAlignment.end,
        children: buttons,
      );
    }

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: buttons
            .map(
              (b) =>
                  Padding(padding: const EdgeInsets.only(right: 8), child: b),
            )
            .toList(),
      ),
    );
  }

  Widget _buildKpiSection({required bool isTablet}) {
    final ingresosCard = _buildIngresosCard();
    final diferenciasCard = _buildDiferenciasCard();

    if (isTablet) {
      return IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(child: ingresosCard),
            const SizedBox(width: 16),
            Expanded(child: diferenciasCard),
          ],
        ),
      );
    }

    return Column(
      children: [ingresosCard, const SizedBox(height: 12), diferenciasCard],
    );
  }

  Widget _buildIngresosCard() {
    final total = _data?.totalIngresos ?? 0.0;
    final esMerma = _categoriaFiltro == 'MERMAS';

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: _cardColor,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _amberAccent.withValues(alpha: 0.45)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: _amberAccent.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(
                  esMerma
                      ? Icons.trending_down_rounded
                      : Icons.attach_money_rounded,
                  color: _amberAccent,
                  size: 24,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      esMerma ? 'MERMAS VALORIZADAS' : 'INGRESOS',
                      style: const TextStyle(
                        color: AppTheme.textSecondary,
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                        letterSpacing: 0.8,
                      ),
                    ),
                    Text(
                      'Categoría: $_categoriaFiltro',
                      style: const TextStyle(
                        color: AppTheme.textMuted,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),
              if (_isLoading)
                const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: _amberAccent,
                  ),
                ),
            ],
          ),
          const SizedBox(height: 18),
          Text(
            _currencyFormat.format(total),
            style: TextStyle(
              color: esMerma ? AppTheme.errorCoral : _amberAccent,
              fontSize: 32,
              fontWeight: FontWeight.w800,
              letterSpacing: -0.5,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'Período: ${_dateFormat.format(_fechaInicio)} al ${_dateFormat.format(_fechaFin)}',
            style: const TextStyle(color: AppTheme.textMuted, fontSize: 12),
          ),
        ],
      ),
    );
  }

  Widget _buildDiferenciasCard() {
    final difs = _data?.diferencias;
    final totalDif = difs?.totalDiferencias ?? 0.0;
    final meseros = difs?.meserosDisponibles ?? const <String>[];
    final opciones = <String>['TODOS', ...meseros];
    final valorActual = opciones.contains(_meseroFiltro)
        ? _meseroFiltro
        : 'TODOS';

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: _cardColor,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppTheme.borderLight),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: AppTheme.errorCoral.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(
                  Icons.compare_arrows_rounded,
                  color: AppTheme.errorCoral,
                  size: 24,
                ),
              ),
              const SizedBox(width: 12),
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'DIFERENCIAS (CAJA VS. BARRA)',
                      style: TextStyle(
                        color: AppTheme.textSecondary,
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                        letterSpacing: 0.8,
                      ),
                    ),
                    Text(
                      'Auditoría de descuadres',
                      style: TextStyle(color: AppTheme.textMuted, fontSize: 12),
                    ),
                  ],
                ),
              ),
              TextButton.icon(
                onPressed: difs == null ? null : _abrirDetalleDiferencias,
                icon: const Icon(
                  Icons.visibility_outlined,
                  size: 16,
                  color: _amberAccent,
                ),
                label: const Text(
                  'Ver Detalle',
                  style: TextStyle(
                    color: _amberAccent,
                    fontWeight: FontWeight.bold,
                    fontSize: 12,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(
                flex: 4,
                child: Text(
                  _currencyFormat.format(totalDif),
                  style: TextStyle(
                    color: totalDif == 0
                        ? AppTheme.successMint
                        : AppTheme.errorCoral,
                    fontSize: 28,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                flex: 5,
                child: DropdownButtonFormField<String>(
                  initialValue: valorActual,
                  isExpanded: true,
                  dropdownColor: _cardColor,
                  decoration: const InputDecoration(
                    labelText: 'Mesero / Caja',
                    contentPadding: EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                  ),
                  items: opciones.map((m) {
                    return DropdownMenuItem<String>(
                      value: m,
                      child: Text(
                        m == 'TODOS' ? 'Todos' : m,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 13),
                      ),
                    );
                  }).toList(),
                  onChanged: (nuevo) {
                    if (nuevo == null || nuevo == _meseroFiltro) return;
                    setState(() => _meseroFiltro = nuevo);
                    _cargarAnalytics();
                  },
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildChartsSection({required bool isDesktop}) {
    if (_isLoading && _data == null) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 48),
        child: Center(child: CircularProgressIndicator(color: _amberAccent)),
      );
    }

    final data = _data;
    final chartDias = DashboardBarChart(
      title: 'Top 3 Días de Mayor Venta',
      icon: Icons.calendar_today_rounded,
      accentColor: _amberAccent,
      isCurrency: true,
      items: (data?.top3Dias ?? const <TopDiaVenta>[])
          .map(
            (d) => DashboardBarItem(
              label: d.diaSemana.isNotEmpty ? d.diaSemana : d.fecha,
              tooltipTitle: '${d.diaSemana} (${d.fecha})',
              value: d.total,
            ),
          )
          .toList(),
    );

    final chartProductos = DashboardBarChart(
      title: 'Top 5 Productos Más Vendidos',
      icon: Icons.local_bar_rounded,
      accentColor: AppTheme.secondaryCyan,
      isCurrency: false,
      items: (data?.top5Productos ?? const <TopProductoVenta>[])
          .map(
            (p) => DashboardBarItem(
              label: p.nombre,
              tooltipTitle: p.nombre,
              tooltipSubtitle: _currencyFormat.format(p.totalDinero),
              value: p.cantidadTotal,
            ),
          )
          .toList(),
    );

    final chartClientes = DashboardBarChart(
      title: 'Top 5 Clientes de Mayor Pago',
      icon: Icons.people_alt_rounded,
      accentColor: AppTheme.successMint,
      isCurrency: true,
      items: (data?.top5Clientes ?? const <TopClienteVenta>[])
          .map(
            (c) => DashboardBarItem(
              label: c.cliente,
              tooltipTitle: c.cliente,
              tooltipSubtitle: '${c.comandasCount} comanda(s)',
              value: c.totalDinero,
            ),
          )
          .toList(),
    );

    if (isDesktop) {
      return Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(child: chartDias),
          const SizedBox(width: 14),
          Expanded(child: chartProductos),
          const SizedBox(width: 14),
          Expanded(child: chartClientes),
        ],
      );
    }

    return Column(
      children: [
        chartDias,
        const SizedBox(height: 12),
        chartProductos,
        const SizedBox(height: 12),
        chartClientes,
      ],
    );
  }

  Widget _buildErrorBanner() {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: _cardColor,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppTheme.errorCoral),
      ),
      child: Column(
        children: [
          const Icon(
            Icons.error_outline_rounded,
            color: AppTheme.errorCoral,
            size: 36,
          ),
          const SizedBox(height: 10),
          const Text(
            'No se pudo cargar el Dashboard Analítico',
            style: TextStyle(
              color: AppTheme.textPrimary,
              fontSize: 16,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            _errorMessage ?? 'Error desconocido',
            textAlign: TextAlign.center,
            style: const TextStyle(color: AppTheme.textSecondary, fontSize: 13),
          ),
          const SizedBox(height: 14),
          ElevatedButton.icon(
            onPressed: _cargarAnalytics,
            icon: const Icon(Icons.refresh),
            label: const Text('Reintentar'),
          ),
        ],
      ),
    );
  }
}

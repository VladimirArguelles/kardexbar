import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../core/config/supabase_config.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/export_print_widget.dart';
import '../models/registro_hielo_model.dart';
import '../services/hielo_service.dart';
import '../widgets/hielo_widgets.dart';

enum _FiltroSedeRegistro {
  todas,
  sedePrincipal,
  sedeSecundaria,
  soloCancelados,
}

/// Pantalla dedicada para consultar, filtrar, imprimir y exportar
/// el registro completo de compras y consumos de bolsas de hielo.
class VerRegistroHieloScreen extends StatefulWidget {
  final PeriodoHielo periodoInicial;
  final DateTimeRange? rangoInicial;

  const VerRegistroHieloScreen({
    super.key,
    this.periodoInicial = PeriodoHielo.todo,
    this.rangoInicial,
  });

  @override
  State<VerRegistroHieloScreen> createState() => _VerRegistroHieloScreenState();
}

class _VerRegistroHieloScreenState extends State<VerRegistroHieloScreen> {
  final _hieloService = HieloService();
  final _searchController = TextEditingController();
  final _horizontalScrollController = ScrollController();

  late PeriodoHielo _periodoActivo;
  DateTimeRange? _rangoPersonalizado;
  _FiltroSedeRegistro _filtroSede = _FiltroSedeRegistro.todas;
  String _textoBusqueda = '';

  ResumenRegistroHielo _resumenPeriodo = const ResumenRegistroHielo.empty();
  List<RegistroHielo> _registrosPeriodo = [];
  bool _isLoading = true;
  bool _procesandoAccionRegistro = false;
  String? _errorMensaje;
  bool _huboCambios = false;

  @override
  void initState() {
    super.initState();
    _periodoActivo = widget.periodoInicial;
    _rangoPersonalizado = widget.rangoInicial;
    _cargarRegistros();
  }

  @override
  void dispose() {
    _searchController.dispose();
    _horizontalScrollController.dispose();
    super.dispose();
  }

  Future<void> _cargarRegistros() async {
    setState(() {
      _isLoading = true;
      _errorMensaje = null;
    });

    try {
      final rango = resolverRangoPeriodoHielo(
        _periodoActivo,
        rangoPersonalizado: _rangoPersonalizado,
      );

      final results = await Future.wait([
        _hieloService.getResumenRegistroHielo(
          fechaInicio: rango.fechaInicio,
          fechaFin: rango.fechaFin,
        ),
        _hieloService.getRegistrosHielo(
          fechaInicio: rango.fechaInicio,
          fechaFin: rango.fechaFin,
          limit: 1000,
        ),
      ]);

      if (!mounted) return;
      setState(() {
        _resumenPeriodo = results[0] as ResumenRegistroHielo;
        _registrosPeriodo = results[1] as List<RegistroHielo>;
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
        rangoActual.fechaInicio ??
        _resumenPeriodo.fechaMin ??
        DateTime(2026, 7, 1);
    final initialEnd =
        rangoActual.fechaFin ??
        _resumenPeriodo.fechaMax ??
        DateTime(2026, 11, 28);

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
      await _cargarRegistros();
    }
  }

  void _cambiarPeriodo(PeriodoHielo nuevo) {
    setState(() => _periodoActivo = nuevo);
    _cargarRegistros();
  }

  void _limpiarFiltros() {
    _searchController.clear();
    setState(() {
      _periodoActivo = PeriodoHielo.todo;
      _rangoPersonalizado = null;
      _filtroSede = _FiltroSedeRegistro.todas;
      _textoBusqueda = '';
    });
    _cargarRegistros();
  }

  List<RegistroHielo> get _registrosFiltrados {
    final q = _textoBusqueda.trim().toLowerCase();
    final fmt = DateFormat('dd/MM/yyyy');

    return _registrosPeriodo.where((r) {
      switch (_filtroSede) {
        case _FiltroSedeRegistro.todas:
          break;
        case _FiltroSedeRegistro.sedePrincipal:
          if (!r.tieneSede1) return false;
        case _FiltroSedeRegistro.sedeSecundaria:
          if (!r.tieneSede2) return false;
        case _FiltroSedeRegistro.soloCancelados:
          if (!r.tieneCorteCancelado) return false;
      }

      if (q.isEmpty) return true;

      final fechaFormatted = fmt.format(r.fecha).toLowerCase();
      final fechaIso = r.fechaIso.toLowerCase();
      final obs = (r.observaciones ?? '').toLowerCase();
      return fechaFormatted.contains(q) ||
          fechaIso.contains(q) ||
          obs.contains(q);
    }).toList();
  }

  bool get _usaResumenServidorDirecto =>
      _filtroSede == _FiltroSedeRegistro.todas &&
      _textoBusqueda.trim().isEmpty &&
      _registrosPeriodo.length >= 1000;

  double get _kpiSede1 => _usaResumenServidorDirecto
      ? _resumenPeriodo.totalSede1
      : _registrosFiltrados.fold(0.0, (sum, r) => sum + r.hieloSede1);

  double get _kpiSede2 => _usaResumenServidorDirecto
      ? _resumenPeriodo.totalSede2
      : _registrosFiltrados.fold(0.0, (sum, r) => sum + r.hieloSede2);

  double get _kpiTotalPeriodo => _usaResumenServidorDirecto
      ? _resumenPeriodo.totalGeneral
      : _registrosFiltrados.fold(0.0, (sum, r) => sum + r.totalDia);

  double get _kpiCanceladas => _usaResumenServidorDirecto
      ? _resumenPeriodo.totalCanceladas
      : _registrosFiltrados.fold(
          0.0,
          (sum, r) => sum + (r.bolsasCanceladas ?? 0.0),
        );

  String get _etiquetaPeriodoActual {
    if (_periodoActivo == PeriodoHielo.todo) {
      return formatearRangoFechasHielo(
        _resumenPeriodo.fechaMin,
        _resumenPeriodo.fechaMax,
      );
    }
    final rango = resolverRangoPeriodoHielo(
      _periodoActivo,
      rangoPersonalizado: _rangoPersonalizado,
    );
    return formatearRangoFechasHielo(rango.fechaInicio, rango.fechaFin);
  }

  String get _etiquetaFiltroSede {
    switch (_filtroSede) {
      case _FiltroSedeRegistro.todas:
        return 'Todas las sedes';
      case _FiltroSedeRegistro.sedePrincipal:
        return SupabaseConfig.sedePrincipalNombre;
      case _FiltroSedeRegistro.sedeSecundaria:
        return SupabaseConfig.sedeSecundariaNombre;
      case _FiltroSedeRegistro.soloCancelados:
        return 'Solo Cortes / Cancelados';
    }
  }

  Future<void> _abrirModalCompra() async {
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
      _huboCambios = true;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            '${result.mensaje} • Stock actual: ${formatearCantidadHielo(result.stockActual)} bolsas',
          ),
          backgroundColor: AppTheme.successMint,
        ),
      );
      await _cargarRegistros();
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
        _huboCambios = true;
        await _cargarRegistros();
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
        _huboCambios = true;
        await _cargarRegistros();
      }
    } finally {
      _procesandoAccionRegistro = false;
    }
  }

  void _exportarOImprimir() {
    final filtrados = _registrosFiltrados;
    final dateFmt = DateFormat('dd/MM/yyyy');

    final filas = filtrados.map((r) {
      final fechaBase = dateFmt.format(r.fecha);
      final fechaCol = r.ordenRegistro > 1
          ? '$fechaBase (#${r.ordenRegistro})'
          : fechaBase;
      return [
        fechaCol,
        formatearCantidadHielo(r.hieloSede1),
        formatearCantidadHielo(r.hieloSede2),
        formatearCantidadHielo(r.totalDia),
        r.bolsasCanceladas != null
            ? formatearCantidadHielo(r.bolsasCanceladas!)
            : '—',
        r.observaciones ?? '—',
      ];
    }).toList();

    ExportPrintWidget.showModal(
      context,
      data: ReporteExportData(
        titulo: 'Registro de Compras y Consumos de Hielo',
        subtitulo:
            'Período: $_etiquetaPeriodoActual · Filtro: $_etiquetaFiltroSede',
        fecha: DateTime.now(),
        resumenKpis: {
          'Registros': '${filtrados.length}',
          SupabaseConfig.sedePrincipalNombre:
              '${formatearCantidadHielo(_kpiSede1)} bolsas',
          SupabaseConfig.sedeSecundariaNombre:
              '${formatearCantidadHielo(_kpiSede2)} bolsas',
          'Total Período': '${formatearCantidadHielo(_kpiTotalPeriodo)} bolsas',
          'Bolsas Canceladas':
              '${formatearCantidadHielo(_kpiCanceladas)} bolsas',
        },
        columnasTabla: const [
          'Fecha',
          'Sede Principal',
          'Sede Secundaria',
          'Total Día',
          'Bolsas Canceladas',
          'Observaciones',
        ],
        filasTabla: filas,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final filtrados = _registrosFiltrados;

    return PopScope<bool>(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        Navigator.of(context).pop(_huboCambios);
      },
      child: Scaffold(
        backgroundColor: AppTheme.background,
        appBar: AppBar(
          leading: IconButton(
            icon: const Icon(Icons.arrow_back),
            tooltip: 'Volver',
            onPressed: () => Navigator.of(context).pop(_huboCambios),
          ),
          title: const Text('Registro de Compras de Hielo'),
          actions: [
            IconButton(
              icon: const Icon(Icons.add_shopping_cart),
              tooltip: 'Registrar compra de hielo',
              onPressed: _abrirModalCompra,
            ),
            IconButton(
              icon: const Icon(Icons.refresh),
              tooltip: 'Recargar registro',
              onPressed: _cargarRegistros,
            ),
            IconButton(
              icon: const Icon(Icons.print_outlined),
              tooltip: 'Imprimir o Exportar',
              onPressed: (_isLoading || filtrados.isEmpty)
                  ? null
                  : _exportarOImprimir,
            ),
          ],
        ),
        body: RefreshIndicator(
          color: AppTheme.primaryAmber,
          onRefresh: _cargarRegistros,
          child: CustomScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            slivers: [
              SliverPadding(
                padding: const EdgeInsets.all(16),
                sliver: SliverToBoxAdapter(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _buildPanelFiltros(),
                      const SizedBox(height: 14),
                      if (!_isLoading && _errorMensaje == null) ...[
                        _buildSeccionKpis(filtrados.length),
                        const SizedBox(height: 14),
                      ],
                    ],
                  ),
                ),
              ),
              if (_isLoading)
                const SliverFillRemaining(
                  hasScrollBody: false,
                  child: Center(child: CircularProgressIndicator()),
                )
              else if (_errorMensaje != null)
                SliverPadding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  sliver: SliverToBoxAdapter(
                    child: HieloErrorCard(
                      mensaje: _errorMensaje!,
                      onReintentar: _cargarRegistros,
                    ),
                  ),
                )
              else if (filtrados.isEmpty)
                SliverPadding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  sliver: SliverToBoxAdapter(
                    child: HieloEmptyCard(
                      mensaje: 'No se encontraron registros de hielo para los filtros aplicados.',
                      actionLabel: 'Limpiar filtros',
                      onAction: _limpiarFiltros,
                    ),
                  ),
                )
              else
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                  sliver: SliverLayoutBuilder(
                    builder: (context, constraints) {
                      if (constraints.crossAxisExtent >= 720) {
                        return SliverToBoxAdapter(
                          child: _buildTablaDesktop(
                            filtrados,
                            constraints.crossAxisExtent,
                          ),
                        );
                      }
                      return SliverList.builder(
                        itemCount: filtrados.length,
                        itemBuilder: (context, index) {
                          final registro = filtrados[index];
                          return RegistroHieloCard(
                            registro: registro,
                            onEditar: () => _abrirModalEditarRegistro(registro),
                            onEliminar: () =>
                                _eliminarRegistroDirecto(registro),
                          );
                        },
                      );
                    },
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildPanelFiltros() {
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const Icon(
                  Icons.filter_list,
                  size: 18,
                  color: AppTheme.primaryAmber,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Período: $_etiquetaPeriodoActual',
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.bold,
                      color: AppTheme.textPrimary,
                    ),
                  ),
                ),
                ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppTheme.primaryAmber,
                    foregroundColor: AppTheme.background,
                    minimumSize: const Size(0, 40),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                  ),
                  onPressed: (_isLoading || _registrosFiltrados.isEmpty)
                      ? null
                      : _exportarOImprimir,
                  icon: const Icon(Icons.print_outlined, size: 18),
                  label: const Text(
                    'Imprimir / Exportar',
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            HieloPeriodoFilterBar(
              periodoActivo: _periodoActivo,
              rangoPersonalizado: _rangoPersonalizado,
              onPeriodoChanged: _cambiarPeriodo,
              onSeleccionarRango: _seleccionarRangoPersonalizado,
            ),
            const SizedBox(height: 12),
            const Text(
              'Filtrar por sede o cortes',
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: AppTheme.textMuted,
              ),
            ),
            const SizedBox(height: 6),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                _buildSedeFilterChip('Todas', _FiltroSedeRegistro.todas),
                _buildSedeFilterChip(
                  SupabaseConfig.sedePrincipalNombre,
                  _FiltroSedeRegistro.sedePrincipal,
                ),
                _buildSedeFilterChip(
                  SupabaseConfig.sedeSecundariaNombre,
                  _FiltroSedeRegistro.sedeSecundaria,
                ),
                _buildSedeFilterChip(
                  'Solo Cortes/Cancelados',
                  _FiltroSedeRegistro.soloCancelados,
                ),
              ],
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _searchController,
              onChanged: (value) => setState(() => _textoBusqueda = value),
              decoration: InputDecoration(
                hintText:
                    'Buscar por fecha (ej. 15/08/2026) u observaciones...',
                prefixIcon: const Icon(
                  Icons.search,
                  color: AppTheme.secondaryCyan,
                ),
                suffixIcon: _textoBusqueda.isNotEmpty
                    ? IconButton(
                        tooltip: 'Limpiar búsqueda',
                        icon: const Icon(Icons.close),
                        onPressed: () {
                          _searchController.clear();
                          setState(() => _textoBusqueda = '');
                        },
                      )
                    : null,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSedeFilterChip(String label, _FiltroSedeRegistro filtro) {
    final selected = _filtroSede == filtro;
    return ChoiceChip(
      label: Text(label),
      selected: selected,
      selectedColor: AppTheme.secondaryCyan,
      backgroundColor: AppTheme.surfaceVariant,
      labelStyle: TextStyle(
        color: selected ? AppTheme.background : AppTheme.textSecondary,
        fontWeight: selected ? FontWeight.bold : FontWeight.w500,
        fontSize: 12,
      ),
      side: BorderSide(
        color: selected ? AppTheme.secondaryCyan : AppTheme.borderLight,
      ),
      onSelected: (isSelected) {
        if (isSelected) {
          setState(() => _filtroSede = filtro);
        }
      },
    );
  }

  Widget _buildSeccionKpis(int cantidadRegistros) {
    return HieloKpiGrid(
      items: [
        HieloKpiItem(
          titulo: SupabaseConfig.sedePrincipalNombre,
          valor: formatearCantidadHielo(_kpiSede1),
          subtitulo: 'Bolsas en el filtro',
          icono: Icons.storefront,
          color: AppTheme.primaryAmber,
        ),
        HieloKpiItem(
          titulo: SupabaseConfig.sedeSecundariaNombre,
          valor: formatearCantidadHielo(_kpiSede2),
          subtitulo: 'Bolsas en el filtro',
          icono: Icons.warehouse_outlined,
          color: AppTheme.secondaryCyan,
        ),
        HieloKpiItem(
          titulo: 'Total Período',
          valor: formatearCantidadHielo(_kpiTotalPeriodo),
          subtitulo: '$cantidadRegistros registros',
          icono: Icons.ac_unit,
          color: AppTheme.textPrimary,
        ),
        HieloKpiItem(
          titulo: 'Bolsas Canceladas',
          valor: formatearCantidadHielo(_kpiCanceladas),
          subtitulo: 'Acumulado en cortes',
          icono: Icons.receipt_long,
          color: AppTheme.successMint,
        ),
      ],
    );
  }

  Widget _buildTablaDesktop(List<RegistroHielo> registros, double maxWidth) {
    final dateFmt = DateFormat('dd/MM/yyyy');

    return Card(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      child: Scrollbar(
        controller: _horizontalScrollController,
        thumbVisibility: true,
        child: SingleChildScrollView(
          controller: _horizontalScrollController,
          scrollDirection: Axis.horizontal,
          child: ConstrainedBox(
            constraints: BoxConstraints(minWidth: maxWidth),
            child: DataTable(
              headingRowColor: WidgetStateProperty.all(AppTheme.surfaceVariant),
              dataRowMinHeight: 46,
              dataRowMaxHeight: 68,
              columnSpacing: 20,
              columns: const [
                DataColumn(
                  label: Text(
                    'Fecha',
                    style: TextStyle(fontWeight: FontWeight.bold),
                  ),
                ),
                DataColumn(
                  numeric: true,
                  label: Text(
                    'Sede Principal',
                    style: TextStyle(fontWeight: FontWeight.bold),
                  ),
                ),
                DataColumn(
                  numeric: true,
                  label: Text(
                    'Sede Secundaria',
                    style: TextStyle(fontWeight: FontWeight.bold),
                  ),
                ),
                DataColumn(
                  numeric: true,
                  label: Text(
                    'Total Día',
                    style: TextStyle(fontWeight: FontWeight.bold),
                  ),
                ),
                DataColumn(
                  numeric: true,
                  label: Text(
                    'Bolsas Canceladas',
                    style: TextStyle(fontWeight: FontWeight.bold),
                  ),
                ),
                DataColumn(
                  label: Text(
                    'Observaciones',
                    style: TextStyle(fontWeight: FontWeight.bold),
                  ),
                ),
                DataColumn(
                  label: Text(
                    'Acciones',
                    style: TextStyle(fontWeight: FontWeight.bold),
                  ),
                ),
              ],
              rows: registros.map((r) {
                final fechaStr = dateFmt.format(r.fecha);
                return DataRow(
                  cells: [
                    DataCell(
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            fechaStr,
                            style: const TextStyle(fontWeight: FontWeight.w600),
                          ),
                          if (r.ordenRegistro > 1) ...[
                            const SizedBox(width: 6),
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
                                '#${r.ordenRegistro}',
                                style: const TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.bold,
                                  color: AppTheme.secondaryCyan,
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                    DataCell(
                      Text(
                        formatearCantidadHielo(r.hieloSede1),
                        style: TextStyle(
                          fontWeight: r.hieloSede1 > 0
                              ? FontWeight.bold
                              : FontWeight.normal,
                          color: r.hieloSede1 > 0
                              ? AppTheme.textPrimary
                              : AppTheme.textMuted,
                        ),
                      ),
                    ),
                    DataCell(
                      Text(
                        formatearCantidadHielo(r.hieloSede2),
                        style: TextStyle(
                          fontWeight: r.hieloSede2 > 0
                              ? FontWeight.bold
                              : FontWeight.normal,
                          color: r.hieloSede2 > 0
                              ? AppTheme.secondaryCyan
                              : AppTheme.textMuted,
                        ),
                      ),
                    ),
                    DataCell(
                      Text(
                        formatearCantidadHielo(r.totalDia),
                        style: const TextStyle(
                          fontWeight: FontWeight.w900,
                          color: AppTheme.primaryAmber,
                        ),
                      ),
                    ),
                    DataCell(
                      r.bolsasCanceladas != null
                          ? Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                color: AppTheme.successMint.withValues(
                                  alpha: 0.16,
                                ),
                                borderRadius: BorderRadius.circular(6),
                                border: Border.all(
                                  color: AppTheme.successMint.withValues(
                                    alpha: 0.45,
                                  ),
                                ),
                              ),
                              child: Text(
                                formatearCantidadHielo(r.bolsasCanceladas!),
                                style: const TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.bold,
                                  color: AppTheme.successMint,
                                ),
                              ),
                            )
                          : const Text(
                              '—',
                              style: TextStyle(color: AppTheme.textMuted),
                            ),
                    ),
                    DataCell(
                      ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 340),
                        child: Text(
                          r.observaciones ?? '—',
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 12,
                            color: r.observaciones != null
                                ? AppTheme.textSecondary
                                : AppTheme.textMuted,
                          ),
                        ),
                      ),
                    ),
                    DataCell(
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          HieloEditarRegistroIconButton(
                            onPressed: () => _abrirModalEditarRegistro(r),
                          ),
                          const SizedBox(width: 6),
                          HieloEliminarRegistroIconButton(
                            onPressed: () => _eliminarRegistroDirecto(r),
                          ),
                        ],
                      ),
                    ),
                  ],
                );
              }).toList(),
            ),
          ),
        ),
      ),
    );
  }
}

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/export_print_widget.dart';
import '../models/consumo_interno_model.dart';
import '../services/consumo_interno_service.dart';

/// Pantalla para el registro diferenciado de Consumo Interno: Dueño vs Trabajadores
class ConsumoInternoScreen extends StatefulWidget {
  const ConsumoInternoScreen({super.key});

  @override
  State<ConsumoInternoScreen> createState() => _ConsumoInternoScreenState();
}

class _ConsumoInternoScreenState extends State<ConsumoInternoScreen> {
  final _formKey = GlobalKey<FormState>();
  final _service = ConsumoInternoService();

  final _cantidadController = TextEditingController(text: '1');
  final _motivoController = TextEditingController();

  String _tipoSeleccionado = 'DUENO';
  String? _responsableSeleccionado;
  late DateTime _fechaConsumo;

  List<ProductoConsumoInterno> _productos = [];
  List<PersonalInterno> _personalInterno = [];
  ProductoConsumoInterno? _productoSeleccionado;
  List<ConsumoInternoHistorialItem> _historialConsumos = [];
  List<ConsumoInternoAcumuladoPersona> _acumuladosPorPersona = [];
  double _totalConsumoDueno = 0;
  double _totalConsumoTrabajadores = 0;
  String? _loadError;
  bool _isLoading = true;
  bool _isSaving = false;

  final NumberFormat _currencyFormat = NumberFormat.currency(
    locale: 'en_US',
    symbol: '\$',
    decimalDigits: 2,
  );
  final DateFormat _dateFormat = DateFormat('dd/MM/yyyy');

  @override
  void initState() {
    super.initState();
    _fechaConsumo = _hoy();
    _cantidadController.addListener(_recalcularMonto);
    _cargarDatos();
  }

  DateTime _hoy() {
    final ahora = DateTime.now();
    return DateTime(ahora.year, ahora.month, ahora.day);
  }

  @override
  void dispose() {
    _cantidadController.removeListener(_recalcularMonto);
    _cantidadController.dispose();
    _motivoController.dispose();
    super.dispose();
  }

  Future<void> _cargarDatos() async {
    setState(() {
      _isLoading = true;
      _loadError = null;
    });
    try {
      final productos = await _service.getProductosCatalogo();
      final personalInterno = await _service.getPersonalInterno();
      final resumen = await _service.getResumen();
      ProductoConsumoInterno? productoSeleccionado;
      for (final producto in productos) {
        if (producto.id == _productoSeleccionado?.id) {
          productoSeleccionado = producto;
          break;
        }
      }
      productoSeleccionado ??= productos.isEmpty ? null : productos.first;
      final rolSeleccionado = _tipoSeleccionado == 'DUENO'
          ? RolPersonalInterno.dueno
          : RolPersonalInterno.trabajador;
      final responsableSeleccionado =
          personalInterno.any(
            (persona) =>
                persona.id == _responsableSeleccionado &&
                persona.rol == rolSeleccionado,
          )
          ? _responsableSeleccionado
          : null;

      if (mounted) {
        setState(() {
          _productos = productos;
          _personalInterno = personalInterno;
          _responsableSeleccionado = responsableSeleccionado;
          _productoSeleccionado = productoSeleccionado;
          _historialConsumos = resumen.historial;
          _acumuladosPorPersona = resumen.acumuladosPorPersona;
          _totalConsumoDueno = resumen.totalDueno;
          _totalConsumoTrabajadores = resumen.totalTrabajadores;
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _loadError = e.toString();
          _isLoading = false;
        });
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error al cargar datos: $e'),
            backgroundColor: AppTheme.errorCoral,
          ),
        );
      }
    }
  }

  double get _montoConsumoActual {
    final cantidad =
        double.tryParse(_cantidadController.text.replaceAll(',', '.')) ?? 0;
    return (_productoSeleccionado?.precio ?? 0) * cantidad;
  }

  void _recalcularMonto() {
    if (mounted) setState(() {});
  }

  List<PersonalInterno> get _personalSeleccionable {
    final rolSeleccionado = _tipoSeleccionado == 'DUENO'
        ? RolPersonalInterno.dueno
        : RolPersonalInterno.trabajador;
    return _personalInterno
        .where((persona) => persona.rol == rolSeleccionado)
        .toList();
  }

  PersonalInterno? get _responsableActual {
    for (final persona in _personalSeleccionable) {
      if (persona.id == _responsableSeleccionado) return persona;
    }
    return null;
  }

  Future<void> _seleccionarFecha() async {
    final hoy = _hoy();
    final fecha = await showDatePicker(
      context: context,
      initialDate: _fechaConsumo.isAfter(hoy) ? hoy : _fechaConsumo,
      firstDate: DateTime(1900),
      lastDate: hoy,
    );
    if (fecha != null && mounted) {
      setState(() {
        _fechaConsumo = DateTime(fecha.year, fecha.month, fecha.day);
      });
    }
  }

  Future<void> _guardarConsumoInterno() async {
    if (!_formKey.currentState!.validate() ||
        _productoSeleccionado == null ||
        _responsableSeleccionado == null) {
      return;
    }

    setState(() => _isSaving = true);
    try {
      final cantidad = double.parse(
        _cantidadController.text.replaceAll(',', '.'),
      );
      final responsable = _responsableActual;
      if (responsable == null) {
        throw StateError('Selecciona una persona activa para el consumo.');
      }
      final motivo = _motivoController.text.trim();

      await _service.registrarConsumo(
        tipoConsumo: _tipoSeleccionado,
        responsable: responsable.nombre,
        productoId: _productoSeleccionado!.id,
        cantidad: cantidad,
        fecha: DateFormat('yyyy-MM-dd').format(_fechaConsumo),
        observaciones: motivo.isEmpty ? null : motivo,
      );

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              '¡Consumo registrado exitosamente (${_tipoSeleccionado == 'DUENO' ? 'Dueño' : 'Trabajadores'})!',
            ),
            backgroundColor: AppTheme.successMint,
          ),
        );
        _cantidadController.text = '1';
        _motivoController.clear();
        _fechaConsumo = _hoy();
        _responsableSeleccionado = null;
        await _cargarDatos();
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error al registrar consumo: $e'),
            backgroundColor: AppTheme.errorCoral,
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isSaving = false);
      }
    }
  }

  void _exportarReporteConsumos() {
    final filas = _historialConsumos.map((c) {
      return [
        DateFormat('dd/MM/yyyy HH:mm').format(c.fecha),
        c.tipo == 'DUENO' ? 'DUEÑO' : 'TRABAJADORES',
        c.producto,
        c.cantidad.toStringAsFixed(1),
        _currencyFormat.format(c.monto),
        c.beneficiario,
      ];
    }).toList();

    ExportPrintWidget.showModal(
      context,
      data: ReporteExportData(
        titulo: 'Reporte de Consumo Interno',
        subtitulo: 'Montos de venta registrados en el detalle de las comandas',
        fecha: DateTime.now(),
        resumenKpis: {
          'Consumo Dueño': _currencyFormat.format(_totalConsumoDueno),
          'Consumo Trabajadores': _currencyFormat.format(
            _totalConsumoTrabajadores,
          ),
          'Total Registros': '${_historialConsumos.length}',
        },
        columnasTabla: [
          'Fecha / Hora',
          'Tipo',
          'Producto / Insumo',
          'Cantidad',
          'Monto consumido',
          'Beneficiario / Detalle',
        ],
        filasTabla: filas,
      ),
    );
  }

  Widget _buildAcumuladosPorPersona() {
    Widget listarPersonas(String tipo, String titulo) {
      final personas = _acumuladosPorPersona
          .where((acumulado) => acumulado.tipo == tipo)
          .toList();
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            titulo,
            style: const TextStyle(
              fontWeight: FontWeight.bold,
              color: AppTheme.textSecondary,
            ),
          ),
          if (personas.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 6),
              child: Text(
                'Sin consumos históricos',
                style: TextStyle(color: AppTheme.textMuted, fontSize: 12),
              ),
            )
          else
            ...personas.map(
              (persona) => Padding(
                padding: const EdgeInsets.symmetric(vertical: 5),
                child: Row(
                  children: [
                    Expanded(child: Text(persona.responsable)),
                    Text(
                      _currencyFormat.format(persona.total),
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                  ],
                ),
              ),
            ),
        ],
      );
    }

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'ACUMULADO HISTÓRICO POR PERSONA',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.bold,
                color: AppTheme.textSecondary,
                letterSpacing: 0.6,
              ),
            ),
            const SizedBox(height: 12),
            listarPersonas('DUENO', 'DUEÑOS'),
            const SizedBox(height: 12),
            listarPersonas('TRABAJADORES', 'TRABAJADORES'),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.background,
      appBar: AppBar(
        title: const Text('Consumo Interno'),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            tooltip: 'Actualizar consumos',
            onPressed: _cargarDatos,
          ),
          IconButton(
            icon: const Icon(Icons.print_outlined),
            tooltip: 'Exportar reporte de consumos',
            onPressed: _historialConsumos.isEmpty
                ? null
                : _exportarReporteConsumos,
          ),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(16.0),
              children: [
                // KPIS RESUMEN DUAL: DUEÑO VS TRABAJADORES
                Row(
                  children: [
                    Expanded(
                      child: Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: AppTheme.surface,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: AppTheme.primaryAmber,
                            width: 1.5,
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Row(
                              children: [
                                Icon(
                                  Icons.star,
                                  color: AppTheme.primaryAmber,
                                  size: 18,
                                ),
                                SizedBox(width: 6),
                                Text(
                                  'CONSUMO DUEÑO',
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.bold,
                                    color: AppTheme.primaryAmber,
                                    letterSpacing: 0.5,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            FittedBox(
                              fit: BoxFit.scaleDown,
                              alignment: Alignment.centerLeft,
                              child: Text(
                                _currencyFormat.format(_totalConsumoDueno),
                                style: const TextStyle(
                                  fontSize: 22,
                                  fontWeight: FontWeight.bold,
                                  color: AppTheme.textPrimary,
                                ),
                              ),
                            ),
                            const Text(
                              'Precio de venta registrado',
                              style: TextStyle(
                                fontSize: 10,
                                color: AppTheme.textMuted,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: AppTheme.surface,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: AppTheme.secondaryCyan,
                            width: 1.5,
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Row(
                              children: [
                                Icon(
                                  Icons.badge,
                                  color: AppTheme.secondaryCyan,
                                  size: 18,
                                ),
                                SizedBox(width: 6),
                                Text(
                                  'TRABAJADORES',
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.bold,
                                    color: AppTheme.secondaryCyan,
                                    letterSpacing: 0.5,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            FittedBox(
                              fit: BoxFit.scaleDown,
                              alignment: Alignment.centerLeft,
                              child: Text(
                                _currencyFormat.format(
                                  _totalConsumoTrabajadores,
                                ),
                                style: const TextStyle(
                                  fontSize: 22,
                                  fontWeight: FontWeight.bold,
                                  color: AppTheme.textPrimary,
                                ),
                              ),
                            ),
                            const Text(
                              'Precio de venta registrado',
                              style: TextStyle(
                                fontSize: 10,
                                color: AppTheme.secondaryCyan,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 18),
                _buildAcumuladosPorPersona(),
                const SizedBox(height: 18),

                // FORMULARIO DE REGISTRO
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(18.0),
                    child: Form(
                      key: _formKey,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          const Text(
                            'REGISTRO DIFERENCIADO DE CONSUMO',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                              color: AppTheme.primaryAmber,
                              letterSpacing: 1.0,
                            ),
                          ),
                          const SizedBox(height: 16),

                          // Selector Segmentado de Tipo: Dueño vs Trabajador
                          SegmentedButton<String>(
                            segments: const [
                              ButtonSegment(
                                value: 'DUENO',
                                label: Text('Consumo Dueño'),
                                icon: Icon(Icons.star_outline),
                              ),
                              ButtonSegment(
                                value: 'TRABAJADORES',
                                label: Text('Trabajadores'),
                                icon: Icon(Icons.badge_outlined),
                              ),
                            ],
                            selected: {_tipoSeleccionado},
                            onSelectionChanged: (set) {
                              setState(() {
                                _tipoSeleccionado = set.first;
                                _responsableSeleccionado = null;
                              });
                            },
                          ),
                          const SizedBox(height: 16),

                          // Selector de productos de las categorías de barra
                          DropdownButtonFormField<ProductoConsumoInterno>(
                            initialValue: _productoSeleccionado,
                            isExpanded: true,
                            decoration: const InputDecoration(
                              labelText: 'Producto / Bebida a Consumir *',
                              prefixIcon: Icon(
                                Icons.local_bar,
                                color: AppTheme.primaryAmber,
                              ),
                            ),
                            items: _productos.map((producto) {
                              return DropdownMenuItem(
                                value: producto,
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text(
                                      producto.nombre,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                    Text(
                                      '${producto.categoria} • ${_currencyFormat.format(producto.precio)}',
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        fontSize: 11,
                                        color: AppTheme.textMuted,
                                      ),
                                    ),
                                  ],
                                ),
                              );
                            }).toList(),
                            onChanged: (val) =>
                                setState(() => _productoSeleccionado = val),
                            validator: (value) => value == null
                                ? 'Selecciona un producto con ruta de inventario'
                                : !value.tieneRutaInventario
                                ? 'El producto no tiene ruta de inventario configurada'
                                : null,
                          ),
                          if (_productos.isEmpty)
                            const Padding(
                              padding: EdgeInsets.only(top: 6),
                              child: Text(
                                'No hay productos activos con receta o descuento de inventario configurado.',
                                style: TextStyle(
                                  color: AppTheme.textMuted,
                                  fontSize: 12,
                                ),
                              ),
                            ),
                          const SizedBox(height: 14),

                          LayoutBuilder(
                            builder: (context, constraints) {
                              final cantidadField = TextFormField(
                                controller: _cantidadController,
                                keyboardType:
                                    const TextInputType.numberWithOptions(
                                      decimal: true,
                                    ),
                                decoration: const InputDecoration(
                                  labelText: 'Cant. *',
                                  hintText: 'Ej. 1',
                                  suffixText: 'unid.',
                                  prefixIcon: Icon(
                                    Icons.calculate,
                                    color: AppTheme.secondaryCyan,
                                    size: 20,
                                  ),
                                ),
                                validator: (val) {
                                  if (val == null || val.trim().isEmpty) {
                                    return 'Requerido';
                                  }
                                  final n = double.tryParse(
                                    val.trim().replaceAll(',', '.'),
                                  );
                                  if (n == null || !n.isFinite || n <= 0) {
                                    return '> 0';
                                  }
                                  if (n != double.parse(n.toStringAsFixed(2))) {
                                    return 'Máximo 2 decimales';
                                  }
                                  return null;
                                },
                              );
                              final responsableField =
                                  DropdownButtonFormField<String>(
                                    key: ValueKey(
                                      '$_tipoSeleccionado:${_responsableSeleccionado ?? ''}',
                                    ),
                                    initialValue: _responsableSeleccionado,
                                    isExpanded: true,
                                    decoration: InputDecoration(
                                      labelText: _tipoSeleccionado == 'DUENO'
                                          ? 'Dueño *'
                                          : 'Trabajador *',
                                      hintText: _personalSeleccionable.isEmpty
                                          ? 'No hay personal activo'
                                          : 'Selecciona una persona',
                                      prefixIcon: const Icon(
                                        Icons.person,
                                        color: AppTheme.textMuted,
                                        size: 20,
                                      ),
                                    ),
                                    items: _personalSeleccionable
                                        .map(
                                          (persona) => DropdownMenuItem<String>(
                                            value: persona.id,
                                            child: Text(
                                              persona.etiqueta,
                                              overflow: TextOverflow.ellipsis,
                                            ),
                                          ),
                                        )
                                        .toList(),
                                    onChanged: (value) => setState(
                                      () => _responsableSeleccionado = value,
                                    ),
                                    validator: (value) {
                                      if (value == null || value.isEmpty) {
                                        return 'Ingrese beneficiario';
                                      }
                                      return null;
                                    },
                                  );
                              final fechaField = InkWell(
                                onTap: _seleccionarFecha,
                                child: InputDecorator(
                                  decoration: const InputDecoration(
                                    labelText: 'Fecha *',
                                    prefixIcon: Icon(Icons.calendar_today),
                                  ),
                                  child: Text(
                                    _dateFormat.format(_fechaConsumo),
                                  ),
                                ),
                              );

                              if (constraints.maxWidth < 650) {
                                return Column(
                                  children: [
                                    Row(
                                      children: [
                                        Expanded(flex: 4, child: cantidadField),
                                        const SizedBox(width: 10),
                                        Expanded(
                                          flex: 6,
                                          child: responsableField,
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 14),
                                    fechaField,
                                  ],
                                );
                              }

                              return Row(
                                children: [
                                  Expanded(flex: 3, child: cantidadField),
                                  const SizedBox(width: 10),
                                  Expanded(flex: 5, child: responsableField),
                                  const SizedBox(width: 10),
                                  Expanded(flex: 3, child: fechaField),
                                ],
                              );
                            },
                          ),
                          const SizedBox(height: 14),

                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 12,
                            ),
                            decoration: BoxDecoration(
                              color: AppTheme.surface,
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(
                                color: AppTheme.primaryAmber.withValues(
                                  alpha: 0.45,
                                ),
                              ),
                            ),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                const Text(
                                  'Monto consumido',
                                  style: TextStyle(
                                    color: AppTheme.textSecondary,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                Text(
                                  _currencyFormat.format(_montoConsumoActual),
                                  style: const TextStyle(
                                    color: AppTheme.primaryAmber,
                                    fontSize: 18,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 14),

                          // Motivo / Observaciones
                          TextFormField(
                            controller: _motivoController,
                            decoration: const InputDecoration(
                              labelText: 'Motivo / Detalle (opcional)',
                              hintText:
                                  'Ej. Cena fin de turno / Prueba de cóctel',
                              prefixIcon: Icon(
                                Icons.notes,
                                color: AppTheme.textMuted,
                              ),
                            ),
                          ),
                          const SizedBox(height: 20),

                          // Botón de Envío
                          ElevatedButton.icon(
                            style: ElevatedButton.styleFrom(
                              backgroundColor: _tipoSeleccionado == 'DUENO'
                                  ? AppTheme.primaryAmber
                                  : AppTheme.secondaryCyan,
                              foregroundColor: AppTheme.background,
                              padding: const EdgeInsets.symmetric(vertical: 14),
                            ),
                            icon: _isSaving
                                ? const SizedBox(
                                    width: 18,
                                    height: 18,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: AppTheme.background,
                                    ),
                                  )
                                : const Icon(Icons.check, size: 20),
                            label: Text(
                              'REGISTRAR CONSUMO ATÓMICO',
                              style: const TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 14,
                              ),
                            ),
                            onPressed: _isSaving
                                ? null
                                : _guardarConsumoInterno,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 24),

                // HISTORIAL DE CONSUMOS INTERNOS
                const Text(
                  'CONSUMOS RECIENTES REGISTRADOS',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.bold,
                    color: AppTheme.textSecondary,
                    letterSpacing: 0.8,
                  ),
                ),
                const SizedBox(height: 10),

                if (_loadError != null)
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(18),
                      child: Column(
                        children: [
                          Text(
                            'No se pudo cargar el historial: $_loadError',
                            textAlign: TextAlign.center,
                            style: const TextStyle(color: AppTheme.errorCoral),
                          ),
                          TextButton(
                            onPressed: _cargarDatos,
                            child: const Text('Reintentar'),
                          ),
                        ],
                      ),
                    ),
                  )
                else if (_historialConsumos.isEmpty)
                  const Card(
                    child: Padding(
                      padding: EdgeInsets.all(24.0),
                      child: Center(
                        child: Text(
                          'No hay consumos internos registrados',
                          style: TextStyle(color: AppTheme.textMuted),
                        ),
                      ),
                    ),
                  )
                else
                  ..._historialConsumos.map((c) {
                    final esDueno = c.tipo == 'DUENO';
                    final colorBadge = esDueno
                        ? AppTheme.primaryAmber
                        : AppTheme.secondaryCyan;

                    return Card(
                      margin: const EdgeInsets.only(bottom: 8),
                      child: ListTile(
                        leading: CircleAvatar(
                          backgroundColor: colorBadge.withValues(alpha: 0.15),
                          child: Icon(
                            esDueno ? Icons.star : Icons.badge,
                            color: colorBadge,
                            size: 20,
                          ),
                        ),
                        title: Text(
                          c.producto,
                          style: const TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 14,
                          ),
                        ),
                        subtitle: Text(
                          '${DateFormat('dd/MM/yyyy HH:mm').format(c.fecha)}  •  ${c.beneficiario}  •  ${c.cantidad} unid.',
                          style: const TextStyle(
                            fontSize: 11,
                            color: AppTheme.textMuted,
                          ),
                        ),
                        trailing: Text(
                          _currencyFormat.format(c.monto),
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.bold,
                            color: colorBadge,
                          ),
                        ),
                      ),
                    );
                  }),
              ],
            ),
    );
  }
}

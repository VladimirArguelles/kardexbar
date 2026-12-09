import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';

import '../../../core/theme/app_theme.dart';
import '../models/dashboard_analytics_model.dart';
import '../services/dashboard_service.dart';

/// Callback tipado para persistir una diferencia o venta no registrada por caja.
typedef RegistrarDiferenciaCallback =
    Future<RegistroDiferenciaResult> Function({
      required DateTime fecha,
      required String productoId,
      required double cantBarra,
      double cantCaja,
      double? precioUnitario,
      String? mesero,
      String? cliente,
      String? observacion,
    });

/// Diálogo modal para registrar una venta despachada en barra no facturada en caja
/// o un descuadre manual Barra vs. Caja.
class RegistrarDiferenciaVentaDialog extends StatefulWidget {
  final String meseroSeleccionado;
  final List<String> meserosDisponibles;
  final DateTime? fechaReferencia;
  final Future<List<ProductoCatalogoItem>> Function()? onLoadProductos;
  final RegistrarDiferenciaCallback? onRegistrarDiferencia;

  const RegistrarDiferenciaVentaDialog({
    super.key,
    this.meseroSeleccionado = 'Todos',
    this.meserosDisponibles = const <String>[],
    this.fechaReferencia,
    this.onLoadProductos,
    this.onRegistrarDiferencia,
  });

  @override
  State<RegistrarDiferenciaVentaDialog> createState() =>
      _RegistrarDiferenciaVentaDialogState();
}

class _RegistrarDiferenciaVentaDialogState
    extends State<RegistrarDiferenciaVentaDialog> {
  static const Color _cardColor = Color(0xFF161B26);
  static const Color _amberAccent = Color(0xFFFFC107);
  static const String _opcionOtros = '__OTROS__';
  static const String _opcionSinAsignar = '';

  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  DashboardService? _serviceInstance;
  DashboardService get _service => _serviceInstance ??= DashboardService();

  late DateTime _fecha;
  final TextEditingController _filtroProductoController =
      TextEditingController();
  final TextEditingController _precioController = TextEditingController();
  final TextEditingController _cantBarraController = TextEditingController(
    text: '1',
  );
  final TextEditingController _cantCajaController = TextEditingController(
    text: '0',
  );
  final TextEditingController _meseroManualController = TextEditingController();
  final TextEditingController _clienteController = TextEditingController();
  final TextEditingController _observacionController = TextEditingController();

  final NumberFormat _currencyFormat = NumberFormat.currency(
    locale: 'en_US',
    symbol: '\$',
    decimalDigits: 2,
  );
  final NumberFormat _qtyFormat = NumberFormat('#,##0.##', 'en_US');
  final DateFormat _dateFormat = DateFormat('dd/MM/yyyy');

  bool _isLoadingProductos = true;
  String? _loadError;
  bool _isSaving = false;
  String? _saveError;

  List<ProductoCatalogoItem> _productosOrdenados =
      const <ProductoCatalogoItem>[];
  ProductoCatalogoItem? _productoSeleccionado;

  late final List<String> _meserosOpciones;
  String? _meseroDropdownValor;

  @override
  void initState() {
    super.initState();
    final ref = widget.fechaReferencia ?? DateTime.now();
    _fecha = DateTime(ref.year, ref.month, ref.day);

    _meserosOpciones =
        widget.meserosDisponibles
            .map((m) => m.trim())
            .where((m) => m.isNotEmpty && m.toUpperCase() != 'TODOS')
            .toSet()
            .toList()
          ..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));

    final preMesero = widget.meseroSeleccionado.trim();
    final tienePreMesero =
        preMesero.isNotEmpty && preMesero.toUpperCase() != 'TODOS';

    if (_meserosOpciones.isNotEmpty) {
      if (tienePreMesero) {
        if (_meserosOpciones.contains(preMesero)) {
          _meseroDropdownValor = preMesero;
        } else {
          _meseroDropdownValor = _opcionOtros;
          _meseroManualController.text = preMesero;
        }
      } else {
        _meseroDropdownValor = _opcionSinAsignar;
      }
    } else if (tienePreMesero) {
      _meseroManualController.text = preMesero;
    }

    _precioController.addListener(_recalcularPreview);
    _cantBarraController.addListener(_recalcularPreview);
    _cantCajaController.addListener(_recalcularPreview);
    _filtroProductoController.addListener(_recalcularPreview);

    _cargarProductos();
  }

  @override
  void dispose() {
    _filtroProductoController.dispose();
    _precioController.dispose();
    _cantBarraController.dispose();
    _cantCajaController.dispose();
    _meseroManualController.dispose();
    _clienteController.dispose();
    _observacionController.dispose();
    super.dispose();
  }

  void _recalcularPreview() {
    if (mounted) setState(() {});
  }

  Future<void> _cargarProductos() async {
    setState(() {
      _isLoadingProductos = true;
      _loadError = null;
    });

    try {
      final list = widget.onLoadProductos != null
          ? await widget.onLoadProductos!()
          : await _service.getProductosCatalogo();

      if (!mounted) return;
      final activos = list.where((p) => p.activo).toList();
      final ordenados =
          List<ProductoCatalogoItem>.from(activos.isNotEmpty ? activos : list)
            ..sort(
              (a, b) =>
                  a.nombre.toLowerCase().compareTo(b.nombre.toLowerCase()),
            );

      setState(() {
        _productosOrdenados = ordenados;
        _isLoadingProductos = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isLoadingProductos = false;
        _loadError = _formatearError(e);
      });
    }
  }

  Future<void> _seleccionarFecha() async {
    if (_isSaving) return;
    final picked = await showDatePicker(
      context: context,
      initialDate: _fecha,
      firstDate: DateTime(2024, 1, 1),
      lastDate: DateTime(2030, 12, 31),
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
        _fecha = DateTime(picked.year, picked.month, picked.day);
      });
    }
  }

  void _onProductoChanged(ProductoCatalogoItem? producto) {
    setState(() {
      _productoSeleccionado = producto;
      _saveError = null;
      if (producto != null) {
        _precioController.text = producto.precio.toStringAsFixed(2);
      }
    });
  }

  double? _parseDecimal(String raw) {
    final limpio = raw.trim().replaceAll(',', '.');
    if (limpio.isEmpty) return null;
    final val = double.tryParse(limpio);
    if (val == null || !val.isFinite) return null;
    return val;
  }

  String? _resolverMeseroFinal() {
    if (_meserosOpciones.isEmpty || _meseroDropdownValor == _opcionOtros) {
      final manual = _meseroManualController.text.trim();
      return manual.isEmpty ? null : manual;
    }
    final seleccion = _meseroDropdownValor?.trim() ?? '';
    return seleccion.isEmpty ? null : seleccion;
  }

  Future<void> _guardar() async {
    if (_isSaving || _isLoadingProductos) return;
    FocusScope.of(context).unfocus();

    final formValido = _formKey.currentState?.validate() ?? false;
    if (!formValido) return;

    final producto = _productoSeleccionado;
    final cantBarra = _parseDecimal(_cantBarraController.text);
    final cantCaja = _parseDecimal(_cantCajaController.text);
    final precio = _parseDecimal(_precioController.text);

    if (producto == null ||
        cantBarra == null ||
        cantCaja == null ||
        precio == null) {
      return;
    }

    setState(() {
      _isSaving = true;
      _saveError = null;
    });

    try {
      final mesero = _resolverMeseroFinal();
      final cliente = _clienteController.text.trim();
      final observacion = _observacionController.text.trim();

      final result = widget.onRegistrarDiferencia != null
          ? await widget.onRegistrarDiferencia!(
              fecha: _fecha,
              productoId: producto.id,
              cantBarra: cantBarra,
              cantCaja: cantCaja,
              precioUnitario: precio,
              mesero: mesero,
              cliente: cliente.isEmpty ? null : cliente,
              observacion: observacion.isEmpty ? null : observacion,
            )
          : await _service.registrarDiferenciaVenta(
              fecha: _fecha,
              productoId: producto.id,
              cantBarra: cantBarra,
              cantCaja: cantCaja,
              precioUnitario: precio,
              mesero: mesero,
              cliente: cliente.isEmpty ? null : cliente,
              observacion: observacion.isEmpty ? null : observacion,
            );

      if (!mounted) return;
      if (!result.success || result.detalle == null) {
        setState(() {
          _isSaving = false;
          _saveError = result.mensaje.isNotEmpty
              ? result.mensaje
              : 'No se pudo registrar la diferencia.';
        });
        return;
      }

      Navigator.of(context).pop(result);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isSaving = false;
        _saveError = _formatearError(e);
      });
    }
  }

  String _formatearError(Object error) {
    return error
        .toString()
        .replaceFirst('Bad state: ', '')
        .replaceFirst('Invalid argument(s): ', '')
        .replaceFirst('Exception: ', '');
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final isSmall = size.width < 560;

    return PopScope(
      canPop: !_isSaving,
      child: Dialog(
        backgroundColor: _cardColor,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: const BorderSide(color: AppTheme.borderLight, width: 1.5),
        ),
        insetPadding: EdgeInsets.symmetric(
          horizontal: isSmall ? 12 : 24,
          vertical: isSmall ? 14 : 24,
        ),
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: 580,
            maxHeight: size.height * (isSmall ? 0.94 : 0.90),
          ),
          child: Padding(
            padding: EdgeInsets.all(isSmall ? 14 : 20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _buildHeader(isSmall: isSmall),
                const SizedBox(height: 12),
                const Divider(height: 1),
                const SizedBox(height: 12),
                Expanded(child: _buildBody(isSmall: isSmall)),
                const SizedBox(height: 12),
                const Divider(height: 1),
                const SizedBox(height: 12),
                _buildFooter(),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildHeader({required bool isSmall}) {
    return Row(
      children: [
        Container(
          padding: EdgeInsets.all(isSmall ? 8 : 10),
          decoration: BoxDecoration(
            color: _amberAccent.withValues(alpha: 0.16),
            borderRadius: BorderRadius.circular(10),
          ),
          child: const Icon(
            Icons.add_shopping_cart_rounded,
            color: _amberAccent,
            size: 22,
          ),
        ),
        const SizedBox(width: 12),
        const Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Registrar Venta / Diferencia',
                style: TextStyle(
                  color: AppTheme.textPrimary,
                  fontSize: 17,
                  fontWeight: FontWeight.bold,
                ),
              ),
              SizedBox(height: 2),
              Text(
                'Venta despachada en barra no emitida por caja',
                style: TextStyle(color: AppTheme.textMuted, fontSize: 12),
              ),
            ],
          ),
        ),
        IconButton(
          tooltip: 'Cerrar',
          icon: const Icon(Icons.close, color: AppTheme.textMuted),
          onPressed: _isSaving ? null : () => Navigator.of(context).pop(),
        ),
      ],
    );
  }

  Widget _buildBody({required bool isSmall}) {
    if (_isLoadingProductos) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.symmetric(vertical: 28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              CircularProgressIndicator(color: _amberAccent),
              SizedBox(height: 12),
              Text(
                'Cargando catálogo de productos...',
                style: TextStyle(color: AppTheme.textSecondary, fontSize: 13),
              ),
            ],
          ),
        ),
      );
    }

    if (_loadError != null) {
      return Center(
        child: Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            color: AppTheme.surfaceVariant,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: AppTheme.errorCoral),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.error_outline_rounded,
                color: AppTheme.errorCoral,
                size: 34,
              ),
              const SizedBox(height: 8),
              const Text(
                'No se pudo cargar el catálogo',
                style: TextStyle(
                  color: AppTheme.textPrimary,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                _loadError!,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: AppTheme.textSecondary,
                  fontSize: 12,
                ),
              ),
              const SizedBox(height: 12),
              ElevatedButton.icon(
                onPressed: _cargarProductos,
                icon: const Icon(Icons.refresh),
                label: const Text('Reintentar'),
              ),
            ],
          ),
        ),
      );
    }

    if (_productosOrdenados.isEmpty) {
      return const Center(
        child: Text(
          'No hay productos activos disponibles en el catálogo.',
          style: TextStyle(color: AppTheme.textMuted),
          textAlign: TextAlign.center,
        ),
      );
    }

    final filtro = _filtroProductoController.text.trim().toLowerCase();
    final productosVisibles = _productosOrdenados.where((p) {
      if (filtro.isEmpty) return true;
      return p.nombre.toLowerCase().contains(filtro) ||
          p.categoria.toLowerCase().contains(filtro);
    }).toList();

    if (_productoSeleccionado != null &&
        !productosVisibles.any((p) => p.id == _productoSeleccionado!.id)) {
      productosVisibles.insert(0, _productoSeleccionado!);
    }

    final cantBarraVal = _parseDecimal(_cantBarraController.text) ?? 0.0;
    final cantCajaVal = _parseDecimal(_cantCajaController.text) ?? 0.0;
    final precioVal = _parseDecimal(_precioController.text) ?? 0.0;
    final diffUnidades = double.parse(
      (cantBarraVal - cantCajaVal).toStringAsFixed(2),
    );
    final totalDiferencia = double.parse(
      (diffUnidades * precioVal).toStringAsFixed(2),
    );

    return SingleChildScrollView(
      child: Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (_saveError != null) ...[
              Container(
                margin: const EdgeInsets.only(bottom: 12),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppTheme.errorCoral.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: AppTheme.errorCoral),
                ),
                child: Row(
                  children: [
                    const Icon(
                      Icons.error_outline_rounded,
                      color: AppTheme.errorCoral,
                      size: 18,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        _saveError!,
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
            // Selector de fecha
            InkWell(
              onTap: _isSaving ? null : _seleccionarFecha,
              borderRadius: BorderRadius.circular(10),
              child: InputDecorator(
                decoration: const InputDecoration(
                  labelText: 'Fecha de la diferencia',
                  prefixIcon: Icon(
                    Icons.calendar_today_outlined,
                    color: _amberAccent,
                    size: 18,
                  ),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      _dateFormat.format(_fecha),
                      style: const TextStyle(
                        color: AppTheme.textPrimary,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const Text(
                      'Cambiar',
                      style: TextStyle(
                        color: _amberAccent,
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),
            // Buscador rápido opcional del catálogo
            TextField(
              controller: _filtroProductoController,
              enabled: !_isSaving,
              decoration: InputDecoration(
                labelText: 'Buscar producto (opcional)',
                hintText: 'Filtrar por nombre o categoría...',
                isDense: true,
                prefixIcon: const Icon(Icons.search, size: 18),
                suffixIcon: filtro.isNotEmpty
                    ? IconButton(
                        tooltip: 'Limpiar búsqueda',
                        icon: const Icon(Icons.clear, size: 16),
                        onPressed: () => _filtroProductoController.clear(),
                      )
                    : null,
              ),
            ),
            const SizedBox(height: 10),
            // Selector de producto
            DropdownButtonFormField<ProductoCatalogoItem>(
              initialValue: _productoSeleccionado,
              isExpanded: true,
              dropdownColor: _cardColor,
              decoration: const InputDecoration(
                labelText: 'Producto *',
                prefixIcon: Icon(Icons.local_bar_outlined, size: 18),
              ),
              items: productosVisibles
                  .map(
                    (p) => DropdownMenuItem<ProductoCatalogoItem>(
                      value: p,
                      child: Text(
                        '${p.nombre} • ${_currencyFormat.format(p.precio)}',
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 13),
                      ),
                    ),
                  )
                  .toList(),
              onChanged: _isSaving ? null : _onProductoChanged,
              validator: (v) =>
                  v == null ? 'Selecciona un producto del catálogo' : null,
            ),
            const SizedBox(height: 12),
            // Cantidades y Precio unitario
            LayoutBuilder(
              builder: (context, constraints) {
                final narrow = constraints.maxWidth < 430;
                final campoBarra = TextFormField(
                  controller: _cantBarraController,
                  enabled: !_isSaving,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  inputFormatters: [
                    FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]')),
                  ],
                  decoration: const InputDecoration(
                    labelText: 'Cantidad Barra *',
                    hintText: '1',
                  ),
                  validator: (value) {
                    final barra = _parseDecimal(value ?? '');
                    if (barra == null || barra < 0) {
                      return 'Cantidad >= 0';
                    }
                    final caja = _parseDecimal(_cantCajaController.text);
                    if (caja != null && caja == 0 && barra <= 0) {
                      return 'Debe ser > 0 si Caja es 0';
                    }
                    if (caja != null && barra == caja) {
                      return 'Debe diferir de Caja';
                    }
                    return null;
                  },
                );

                final campoCaja = TextFormField(
                  controller: _cantCajaController,
                  enabled: !_isSaving,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  inputFormatters: [
                    FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]')),
                  ],
                  decoration: const InputDecoration(
                    labelText: 'Cantidad Caja *',
                    hintText: '0',
                    helperText: '0 = no facturada en caja',
                  ),
                  validator: (value) {
                    final caja = _parseDecimal(value ?? '');
                    if (caja == null || caja < 0) {
                      return 'Cantidad >= 0';
                    }
                    final barra = _parseDecimal(_cantBarraController.text);
                    if (barra != null && barra == caja) {
                      return 'Debe diferir de Barra';
                    }
                    return null;
                  },
                );

                final campoPrecio = TextFormField(
                  controller: _precioController,
                  enabled: !_isSaving,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  inputFormatters: [
                    FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]')),
                  ],
                  decoration: const InputDecoration(
                    labelText: 'Precio Unitario (\$) *',
                    hintText: '0.00',
                  ),
                  validator: (value) {
                    final precio = _parseDecimal(value ?? '');
                    if (precio == null || precio < 0) {
                      return 'Precio >= 0';
                    }
                    return null;
                  },
                );

                if (narrow) {
                  return Column(
                    children: [
                      campoBarra,
                      const SizedBox(height: 10),
                      campoCaja,
                      const SizedBox(height: 10),
                      campoPrecio,
                    ],
                  );
                }

                return Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(child: campoBarra),
                    const SizedBox(width: 10),
                    Expanded(child: campoCaja),
                    const SizedBox(width: 10),
                    Expanded(child: campoPrecio),
                  ],
                );
              },
            ),
            const SizedBox(height: 12),
            // Previsualización dinámica de diferencia
            _buildPreviewDiferencia(
              diffUnidades: diffUnidades,
              totalDiferencia: totalDiferencia,
            ),
            const SizedBox(height: 12),
            // Selector / campo de Mesero
            if (_meserosOpciones.isNotEmpty) ...[
              DropdownButtonFormField<String>(
                initialValue: _meseroDropdownValor,
                isExpanded: true,
                dropdownColor: _cardColor,
                decoration: const InputDecoration(
                  labelText: 'Mesero / Caja',
                  prefixIcon: Icon(Icons.person_outline, size: 18),
                ),
                items: [
                  const DropdownMenuItem<String>(
                    value: _opcionSinAsignar,
                    child: Text('Sin especificar (MESERO/CAJERO)'),
                  ),
                  ..._meserosOpciones.map(
                    (m) => DropdownMenuItem<String>(value: m, child: Text(m)),
                  ),
                  const DropdownMenuItem<String>(
                    value: _opcionOtros,
                    child: Text('Otros (escribir nombre)'),
                  ),
                ],
                onChanged: _isSaving
                    ? null
                    : (val) {
                        setState(() => _meseroDropdownValor = val);
                      },
              ),
              if (_meseroDropdownValor == _opcionOtros) ...[
                const SizedBox(height: 10),
                TextFormField(
                  controller: _meseroManualController,
                  enabled: !_isSaving,
                  decoration: const InputDecoration(
                    labelText: 'Nombre del mesero / caja',
                    hintText: 'Ej. Zulay Quintero',
                  ),
                ),
              ],
            ] else
              TextFormField(
                controller: _meseroManualController,
                enabled: !_isSaving,
                decoration: const InputDecoration(
                  labelText: 'Mesero / Caja (opcional)',
                  hintText: 'Ej. Zulay Quintero',
                  prefixIcon: Icon(Icons.person_outline, size: 18),
                ),
              ),
            const SizedBox(height: 12),
            // Cliente y Observación
            TextFormField(
              controller: _clienteController,
              enabled: !_isSaving,
              decoration: const InputDecoration(
                labelText: 'Cliente (opcional)',
                hintText: 'Ej. Mesa 3 / CLIENTE BARRA',
                prefixIcon: Icon(Icons.badge_outlined, size: 18),
              ),
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _observacionController,
              enabled: !_isSaving,
              maxLines: 2,
              decoration: const InputDecoration(
                labelText: 'Observación (opcional)',
                hintText: 'Venta no registrada en caja',
                alignLabelWithHint: true,
                prefixIcon: Icon(Icons.notes_outlined, size: 18),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPreviewDiferencia({
    required double diffUnidades,
    required double totalDiferencia,
  }) {
    final color = diffUnidades == 0
        ? AppTheme.textMuted
        : diffUnidades > 0
        ? AppTheme.successMint
        : AppTheme.errorCoral;

    final signo = diffUnidades > 0 ? '+' : '';

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppTheme.surfaceVariant.withValues(alpha: 0.65),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: _amberAccent.withValues(alpha: 0.45)),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Diferencia unidades',
                  style: TextStyle(color: AppTheme.textMuted, fontSize: 11),
                ),
                const SizedBox(height: 2),
                Text(
                  '$signo${_qtyFormat.format(diffUnidades)} uds.',
                  style: TextStyle(
                    color: color,
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                const Text(
                  'Total diferencia (\$)',
                  style: TextStyle(color: AppTheme.textMuted, fontSize: 11),
                ),
                const SizedBox(height: 2),
                Text(
                  _currencyFormat.format(totalDiferencia),
                  style: const TextStyle(
                    color: _amberAccent,
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFooter() {
    return Wrap(
      spacing: 10,
      runSpacing: 10,
      alignment: WrapAlignment.end,
      children: [
        OutlinedButton(
          onPressed: _isSaving ? null : () => Navigator.of(context).pop(),
          child: const Text('Cancelar'),
        ),
        ElevatedButton.icon(
          onPressed: (_isSaving || _isLoadingProductos || _loadError != null)
              ? null
              : _guardar,
          style: ElevatedButton.styleFrom(
            backgroundColor: _amberAccent,
            foregroundColor: const Color(0xFF00162B),
          ),
          icon: _isSaving
              ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Color(0xFF00162B),
                  ),
                )
              : const Icon(Icons.save_outlined, size: 18),
          label: Text(_isSaving ? 'Guardando...' : 'Guardar diferencia'),
        ),
      ],
    );
  }
}

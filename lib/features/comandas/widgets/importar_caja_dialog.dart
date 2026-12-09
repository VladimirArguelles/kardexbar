import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../core/theme/app_theme.dart';
import '../models/caja_import_model.dart';
import '../services/caja_import_parser.dart';
import '../services/caja_import_service.dart';

enum _ModoImportacion { archivo, pegarCsv }

/// Diálogo modal para previsualizar, remapear e importar ventas emitidas por caja (`.csv` / `.xlsx`).
class ImportarCajaDialog extends StatefulWidget {
  final Future<List<CatalogoProductoImport>> Function()? onLoadCatalogo;
  final Future<Set<String>> Function()? onLoadTicketsExistentes;
  final Future<CajaImportResult> Function({
    required String nombreArchivo,
    required List<CajaVentaParseada> ventas,
  })?
  onImportarVentas;
  final Future<({String nombreArchivo, Uint8List bytes})?> Function()?
  onPickArchivo;

  const ImportarCajaDialog({
    super.key,
    this.onLoadCatalogo,
    this.onLoadTicketsExistentes,
    this.onImportarVentas,
    this.onPickArchivo,
  });

  /// Muestra el diálogo modal y retorna el [CajaImportResult] si la importación se completa.
  static Future<CajaImportResult?> mostrar(
    BuildContext context, {
    Future<List<CatalogoProductoImport>> Function()? onLoadCatalogo,
    Future<Set<String>> Function()? onLoadTicketsExistentes,
    Future<CajaImportResult> Function({
      required String nombreArchivo,
      required List<CajaVentaParseada> ventas,
    })?
    onImportarVentas,
    Future<({String nombreArchivo, Uint8List bytes})?> Function()?
    onPickArchivo,
  }) {
    return showDialog<CajaImportResult>(
      context: context,
      barrierDismissible: false,
      builder: (_) => ImportarCajaDialog(
        onLoadCatalogo: onLoadCatalogo,
        onLoadTicketsExistentes: onLoadTicketsExistentes,
        onImportarVentas: onImportarVentas,
        onPickArchivo: onPickArchivo,
      ),
    );
  }

  @override
  State<ImportarCajaDialog> createState() => _ImportarCajaDialogState();
}

class _ImportarCajaDialogState extends State<ImportarCajaDialog> {
  final CajaImportParser _parser = CajaImportParser();
  CajaImportService? _serviceInstance;
  CajaImportService get _service => _serviceInstance ??= CajaImportService();

  final TextEditingController _csvTextoController = TextEditingController();
  final TextEditingController _nombrePegadoController = TextEditingController(
    text: 'ventas_caja_pegadas.csv',
  );

  final NumberFormat _currencyFormat = NumberFormat.currency(
    locale: 'en_US',
    symbol: '\$',
    decimalDigits: 2,
  );

  _ModoImportacion _modo = _ModoImportacion.archivo;

  bool _isLoadingInit = true;
  String? _initError;

  bool _isPickingFile = false;
  bool _isImporting = false;
  String? _parseError;
  String? _importError;

  List<CatalogoProductoImport> _catalogo = const <CatalogoProductoImport>[];
  List<CatalogoProductoImport> _catalogoOpciones =
      const <CatalogoProductoImport>[];
  Set<String> _ticketsExistentes = const <String>{};

  String? _nombreArchivoSeleccionado;
  int? _tamanoBytesSeleccionado;
  CajaArchivoParseado? _archivo;

  @override
  void initState() {
    super.initState();
    _cargarDatosIniciales();
  }

  @override
  void dispose() {
    _csvTextoController.dispose();
    _nombrePegadoController.dispose();
    super.dispose();
  }

  Future<void> _cargarDatosIniciales() async {
    setState(() {
      _isLoadingInit = true;
      _initError = null;
    });

    try {
      final catalogoFuture = widget.onLoadCatalogo != null
          ? widget.onLoadCatalogo!()
          : _service.getCatalogoImportacion();
      final ticketsFuture = widget.onLoadTicketsExistentes != null
          ? widget.onLoadTicketsExistentes!()
          : _service.getTicketsPosExistentes();

      final results = await Future.wait<Object>([
        catalogoFuture,
        ticketsFuture,
      ]);

      if (!mounted) return;
      final catalogo = results[0] as List<CatalogoProductoImport>;
      final tickets = results[1] as Set<String>;

      final activos = catalogo.where((p) => p.activo).toList();
      final opciones =
          List<CatalogoProductoImport>.from(
            activos.isNotEmpty ? activos : catalogo,
          )..sort(
            (a, b) => a.nombre.toLowerCase().compareTo(b.nombre.toLowerCase()),
          );

      setState(() {
        _catalogo = catalogo;
        _catalogoOpciones = opciones;
        _ticketsExistentes = tickets;
        _isLoadingInit = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isLoadingInit = false;
        _initError = _formatearError(e);
      });
    }
  }

  Future<({String nombreArchivo, Uint8List bytes})?>
  _pickArchivoNativo() async {
    final picked = await FilePicker.pickFile(
      type: FileType.custom,
      allowedExtensions: const ['csv', 'xlsx'],
    );
    if (picked == null) return null;
    final bytes = await picked.readAsBytes();
    return (nombreArchivo: picked.name, bytes: bytes);
  }

  Future<void> _seleccionarYAnalizarArchivo() async {
    if (_isLoadingInit || _isImporting || _isPickingFile) return;

    setState(() {
      _isPickingFile = true;
      _parseError = null;
      _importError = null;
    });

    try {
      final picked = widget.onPickArchivo != null
          ? await widget.onPickArchivo!()
          : await _pickArchivoNativo();

      if (!mounted) return;
      if (picked == null) {
        setState(() => _isPickingFile = false);
        return;
      }

      final parsed = _parser.parsearArchivo(
        nombreArchivo: picked.nombreArchivo,
        bytes: picked.bytes,
        catalogo: _catalogo,
        ticketsExistentes: _ticketsExistentes,
      );

      setState(() {
        _isPickingFile = false;
        _nombreArchivoSeleccionado = picked.nombreArchivo;
        _tamanoBytesSeleccionado = picked.bytes.length;
        _archivo = parsed;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isPickingFile = false;
        _archivo = null;
        _parseError = _formatearError(e);
      });
    }
  }

  void _analizarCsvPegado() {
    if (_isLoadingInit || _isImporting) return;

    final contenido = _csvTextoController.text;
    if (contenido.trim().isEmpty) {
      setState(() {
        _parseError = 'Pega el contenido CSV antes de analizar.';
        _importError = null;
        _archivo = null;
      });
      return;
    }

    final nombreArchivo = _nombrePegadoController.text.trim().isNotEmpty
        ? _nombrePegadoController.text.trim()
        : 'ventas_caja_pegadas.csv';

    try {
      final parsed = _parser.parsearCsvTexto(
        nombreArchivo: nombreArchivo,
        contenidoCsv: contenido,
        catalogo: _catalogo,
        ticketsExistentes: _ticketsExistentes,
      );

      setState(() {
        _parseError = null;
        _importError = null;
        _archivo = parsed;
      });
    } catch (e) {
      setState(() {
        _archivo = null;
        _parseError = _formatearError(e);
      });
    }
  }

  void _asignarProductoManual(
    String nombreSinMapear,
    CatalogoProductoImport? producto,
  ) {
    if (_isImporting || producto == null || _archivo == null) return;
    setState(() {
      _importError = null;
      _archivo = _parser.recalcularMapeoProducto(
        archivo: _archivo!,
        nombreBuscado: nombreSinMapear,
        productoAsignado: producto,
      );
    });
  }

  Future<void> _importar() async {
    if (_isImporting) return;
    final archivo = _archivo;
    if (archivo == null ||
        archivo.ventasImportables.isEmpty ||
        archivo.ventasSinMapear.isNotEmpty) {
      return;
    }

    setState(() {
      _isImporting = true;
      _importError = null;
    });

    try {
      final importables = archivo.ventasImportables;
      final result = widget.onImportarVentas != null
          ? await widget.onImportarVentas!(
              nombreArchivo: archivo.nombreArchivo,
              ventas: importables,
            )
          : await _service.importarVentasCaja(
              nombreArchivo: archivo.nombreArchivo,
              ventas: importables,
            );

      if (!mounted) return;
      if (!result.success) {
        setState(() {
          _isImporting = false;
          _importError = result.mensaje.isNotEmpty
              ? result.mensaje
              : 'La importación no se pudo completar.';
        });
        return;
      }

      Navigator.of(context).pop(result);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isImporting = false;
        _importError = _formatearError(e);
      });
    }
  }

  String _formatearError(Object error) {
    if (error is FormatException) return error.message;
    return error
        .toString()
        .replaceFirst('Bad state: ', '')
        .replaceFirst('Invalid argument(s): ', '')
        .replaceFirst('Exception: ', '');
  }

  bool get _puedeImportar {
    final archivo = _archivo;
    return !_isLoadingInit &&
        !_isImporting &&
        !_isPickingFile &&
        archivo != null &&
        archivo.ventasImportables.isNotEmpty &&
        archivo.ventasSinMapear.isEmpty;
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final isSmall = size.width < 640;

    return PopScope(
      canPop: !_isImporting,
      child: Dialog(
        backgroundColor: AppTheme.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: const BorderSide(color: AppTheme.borderLight, width: 1.5),
        ),
        insetPadding: EdgeInsets.symmetric(
          horizontal: isSmall ? 10 : 28,
          vertical: isSmall ? 12 : 24,
        ),
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: 960,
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
                _buildFooter(isSmall: isSmall),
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
            color: AppTheme.primaryAmber.withValues(alpha: 0.16),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Icon(
            Icons.upload_file_rounded,
            color: AppTheme.primaryAmber,
            size: isSmall ? 22 : 26,
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Importar Ventas de Caja',
                style: TextStyle(
                  color: AppTheme.textPrimary,
                  fontSize: isSmall ? 16 : 18,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                _isLoadingInit
                    ? 'Sincronizando catálogo y tickets POS...'
                    : _initError != null
                    ? 'Error de sincronización inicial'
                    : 'Catálogo: ${_catalogo.length} productos • POS registrados: ${_ticketsExistentes.length}',
                style: const TextStyle(color: AppTheme.textMuted, fontSize: 12),
              ),
            ],
          ),
        ),
        IconButton(
          tooltip: 'Cerrar',
          icon: const Icon(Icons.close, color: AppTheme.textMuted),
          onPressed: _isImporting ? null : () => Navigator.of(context).pop(),
        ),
      ],
    );
  }

  Widget _buildBody({required bool isSmall}) {
    if (_isLoadingInit) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.symmetric(vertical: 32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              CircularProgressIndicator(color: AppTheme.primaryAmber),
              SizedBox(height: 14),
              Text(
                'Cargando catálogo y tickets POS existentes...',
                style: TextStyle(color: AppTheme.textSecondary, fontSize: 13),
              ),
            ],
          ),
        ),
      );
    }

    if (_initError != null) {
      return Center(
        child: Container(
          padding: const EdgeInsets.all(20),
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
                size: 36,
              ),
              const SizedBox(height: 10),
              const Text(
                'No se pudieron cargar los datos de importación',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: AppTheme.textPrimary,
                  fontWeight: FontWeight.bold,
                  fontSize: 15,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                _initError!,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: AppTheme.textSecondary,
                  fontSize: 13,
                ),
              ),
              const SizedBox(height: 14),
              ElevatedButton.icon(
                onPressed: _cargarDatosIniciales,
                icon: const Icon(Icons.refresh),
                label: const Text('Reintentar'),
              ),
            ],
          ),
        ),
      );
    }

    final archivo = _archivo;

    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _buildModeSelector(isSmall: isSmall),
          const SizedBox(height: 12),
          if (_modo == _ModoImportacion.archivo)
            _buildArchivoPickerCard()
          else
            _buildPegarCsvCard(),
          if (_parseError != null) ...[
            const SizedBox(height: 12),
            _buildBannerError(_parseError!),
          ],
          if (_importError != null) ...[
            const SizedBox(height: 12),
            _buildBannerError(_importError!),
          ],
          if (archivo != null) ...[
            const SizedBox(height: 16),
            _buildResumenKpis(archivo),
            if (archivo.productosSinMapear.isNotEmpty) ...[
              const SizedBox(height: 14),
              _buildProductosSinMapearSection(archivo),
            ],
            if (archivo.ventasConError.isNotEmpty) ...[
              const SizedBox(height: 12),
              _buildBannerAviso(
                color: AppTheme.errorCoral,
                icon: Icons.warning_amber_rounded,
                texto:
                    'Se detectaron ${archivo.ventasConError.length} fila(s) con errores de formato y serán omitidas.',
              ),
            ],
            if (archivo.ventasImportables.isEmpty &&
                archivo.ventasSinMapear.isEmpty) ...[
              const SizedBox(height: 12),
              _buildBannerAviso(
                color: AppTheme.secondaryCyan,
                icon: Icons.info_outline_rounded,
                texto:
                    'No hay ventas nuevas importables en "${archivo.nombreArchivo}".',
              ),
            ],
            const SizedBox(height: 14),
            _buildPreviewFilas(archivo),
          ],
        ],
      ),
    );
  }

  Widget _buildModeSelector({required bool isSmall}) {
    return SegmentedButton<_ModoImportacion>(
      segments: [
        ButtonSegment<_ModoImportacion>(
          value: _ModoImportacion.archivo,
          icon: const Icon(Icons.upload_file_outlined, size: 18),
          label: Text(
            isSmall ? 'Archivo (.csv/.xlsx)' : 'Subir archivo (.csv / .xlsx)',
          ),
        ),
        ButtonSegment<_ModoImportacion>(
          value: _ModoImportacion.pegarCsv,
          icon: const Icon(Icons.content_paste_outlined, size: 18),
          label: Text(isSmall ? 'Pegar CSV' : 'Pegar texto CSV'),
        ),
      ],
      selected: <_ModoImportacion>{_modo},
      onSelectionChanged: _isImporting
          ? null
          : (selection) {
              if (selection.isEmpty) return;
              setState(() {
                _modo = selection.first;
                _parseError = null;
                _importError = null;
              });
            },
      style: ButtonStyle(
        backgroundColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return AppTheme.primaryAmber;
          }
          return AppTheme.surfaceVariant;
        }),
        foregroundColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return AppTheme.background;
          }
          return AppTheme.textPrimary;
        }),
      ),
    );
  }

  Widget _buildArchivoPickerCard() {
    final kb = _tamanoBytesSeleccionado != null
        ? (_tamanoBytesSeleccionado! / 1024).toStringAsFixed(1)
        : null;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppTheme.surfaceVariant.withValues(alpha: 0.55),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppTheme.borderLight),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: 12,
            runSpacing: 12,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    Icons.table_chart_outlined,
                    color: AppTheme.secondaryCyan,
                    size: 24,
                  ),
                  const SizedBox(width: 10),
                  Flexible(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _nombreArchivoSeleccionado ??
                              'Ningún archivo seleccionado',
                          style: const TextStyle(
                            color: AppTheme.textPrimary,
                            fontWeight: FontWeight.bold,
                            fontSize: 14,
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                        Text(
                          kb != null
                              ? 'Tamaño: $kb KB'
                              : 'Soporta reportes de caja .csv y .xlsx',
                          style: const TextStyle(
                            color: AppTheme.textMuted,
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              ElevatedButton.icon(
                onPressed: (_isImporting || _isPickingFile)
                    ? null
                    : _seleccionarYAnalizarArchivo,
                icon: _isPickingFile
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: AppTheme.background,
                        ),
                      )
                    : const Icon(Icons.folder_open_rounded, size: 18),
                label: Text(
                  _isPickingFile
                      ? 'Leyendo...'
                      : _nombreArchivoSeleccionado == null
                      ? 'Seleccionar archivo'
                      : 'Cambiar archivo',
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildPegarCsvCard() {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppTheme.surfaceVariant.withValues(alpha: 0.55),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppTheme.borderLight),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(
            controller: _nombrePegadoController,
            enabled: !_isImporting,
            style: const TextStyle(color: AppTheme.textPrimary, fontSize: 13),
            decoration: const InputDecoration(
              labelText: 'Nombre de referencia del lote',
              isDense: true,
              prefixIcon: Icon(Icons.description_outlined, size: 18),
            ),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _csvTextoController,
            enabled: !_isImporting,
            minLines: 4,
            maxLines: 7,
            style: const TextStyle(
              color: AppTheme.textPrimary,
              fontSize: 12,
              fontFamily: 'monospace',
            ),
            decoration: const InputDecoration(
              labelText: 'Contenido CSV de caja',
              alignLabelWithHint: true,
              hintText: 'numero_orden,numero_documento,fecha_hora,cliente,cajero,mesero,productos,subtotal,descuento,total,metodos_pago,estado',
            ),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            alignment: WrapAlignment.end,
            children: [
              TextButton.icon(
                onPressed: _isImporting
                    ? null
                    : () {
                        _csvTextoController.clear();
                        setState(() {
                          _archivo = null;
                          _parseError = null;
                          _importError = null;
                        });
                      },
                icon: const Icon(Icons.clear, size: 16),
                label: const Text('Limpiar'),
              ),
              ElevatedButton.icon(
                onPressed: _isImporting ? null : _analizarCsvPegado,
                icon: const Icon(Icons.analytics_outlined, size: 18),
                label: const Text('Analizar CSV'),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildResumenKpis(CajaArchivoParseado archivo) {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        _buildKpiChip(
          label: 'Filas',
          value: '${archivo.totalFilas}',
          color: AppTheme.textPrimary,
        ),
        _buildKpiChip(
          label: 'Importables',
          value: '${archivo.ventasImportables.length}',
          color: AppTheme.successMint,
        ),
        _buildKpiChip(
          label: 'Duplicadas',
          value: '${archivo.ventasDuplicadas.length}',
          color: AppTheme.secondaryCyan,
        ),
        _buildKpiChip(
          label: 'Anuladas',
          value: '${archivo.ventasAnuladas.length}',
          color: AppTheme.textMuted,
        ),
        _buildKpiChip(
          label: 'Con error',
          value: '${archivo.ventasConError.length}',
          color: archivo.ventasConError.isNotEmpty
              ? AppTheme.errorCoral
              : AppTheme.textMuted,
        ),
        _buildKpiChip(
          label: 'Sin mapear',
          value: '${archivo.ventasSinMapear.length}',
          color: archivo.ventasSinMapear.isNotEmpty
              ? AppTheme.warningAmber
              : AppTheme.textMuted,
        ),
        _buildKpiChip(
          label: 'Monto importable',
          value: _currencyFormat.format(archivo.montoImportable),
          color: AppTheme.primaryAmber,
        ),
      ],
    );
  }

  Widget _buildKpiChip({
    required String label,
    required String value,
    required Color color,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: AppTheme.surfaceVariant,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: color.withValues(alpha: 0.45)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            label,
            style: const TextStyle(color: AppTheme.textMuted, fontSize: 11),
          ),
          const SizedBox(height: 2),
          Text(
            value,
            style: TextStyle(
              color: color,
              fontWeight: FontWeight.bold,
              fontSize: 15,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildProductosSinMapearSection(CajaArchivoParseado archivo) {
    final faltantes = archivo.productosSinMapear.toList()
      ..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppTheme.warningAmber.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppTheme.warningAmber.withValues(alpha: 0.6)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(
                Icons.link_off_rounded,
                color: AppTheme.warningAmber,
                size: 20,
              ),
              SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Productos sin mapear',
                  style: TextStyle(
                    color: AppTheme.warningAmber,
                    fontWeight: FontWeight.bold,
                    fontSize: 14,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          const Text(
            'Asigna cada producto faltante a un producto del catálogo para habilitar la importación.',
            style: TextStyle(color: AppTheme.textSecondary, fontSize: 12),
          ),
          const SizedBox(height: 10),
          ...faltantes.map(
            (nombre) => Padding(
              key: ValueKey<String>('unmapped-row-$nombre'),
              padding: const EdgeInsets.only(bottom: 10),
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final stacked = constraints.maxWidth < 520;
                  final labelWidget = Container(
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
                      nombre,
                      style: const TextStyle(
                        color: AppTheme.textPrimary,
                        fontWeight: FontWeight.w600,
                        fontSize: 13,
                      ),
                    ),
                  );

                  final dropdown = DropdownButtonFormField<CatalogoProductoImport>(
                    key: ValueKey<String>('unmapped-dropdown-$nombre'),
                    initialValue: null,
                    isExpanded: true,
                    dropdownColor: AppTheme.surface,
                    decoration: InputDecoration(
                      labelText: 'Asignar "$nombre" a...',
                      isDense: true,
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 10,
                      ),
                    ),
                    items: _catalogoOpciones
                        .map(
                          (prod) => DropdownMenuItem<CatalogoProductoImport>(
                            value: prod,
                            child: Text(
                              '${prod.nombre} (${_currencyFormat.format(prod.precioEfectivo)})',
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: 13),
                            ),
                          ),
                        )
                        .toList(),
                    onChanged: _isImporting
                        ? null
                        : (selected) =>
                              _asignarProductoManual(nombre, selected),
                  );

                  if (stacked) {
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        labelWidget,
                        const SizedBox(height: 6),
                        dropdown,
                      ],
                    );
                  }

                  return Row(
                    children: [
                      Expanded(flex: 4, child: labelWidget),
                      const SizedBox(width: 10),
                      Expanded(flex: 6, child: dropdown),
                    ],
                  );
                },
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPreviewFilas(CajaArchivoParseado archivo) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Vista previa (${archivo.ventas.length} fila${archivo.ventas.length == 1 ? '' : 's'})',
          style: const TextStyle(
            color: AppTheme.textPrimary,
            fontWeight: FontWeight.bold,
            fontSize: 14,
          ),
        ),
        const SizedBox(height: 8),
        LayoutBuilder(
          builder: (context, constraints) {
            if (constraints.maxWidth >= 660) {
              return Container(
                decoration: BoxDecoration(
                  color: AppTheme.surfaceVariant.withValues(alpha: 0.35),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: AppTheme.borderLight),
                ),
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: ConstrainedBox(
                    constraints: BoxConstraints(minWidth: constraints.maxWidth),
                    child: DataTable(
                      columnSpacing: 16,
                      headingRowColor: WidgetStateProperty.all(
                        AppTheme.surfaceVariant,
                      ),
                      columns: const [
                        DataColumn(label: Text('Ticket')),
                        DataColumn(label: Text('Fecha')),
                        DataColumn(label: Text('Cliente')),
                        DataColumn(label: Text('Mesero')),
                        DataColumn(label: Text('Total'), numeric: true),
                        DataColumn(label: Text('Estado')),
                      ],
                      rows: archivo.ventas.map((venta) {
                        final estado = _resolverEstadoVenta(venta);
                        final ticketLabel = venta.numeroTicket.isNotEmpty
                            ? venta.numeroTicket
                            : 'Fila ${venta.filaNumero}';
                        final fechaLabel = venta.fechaIso.isNotEmpty
                            ? venta.fechaIso
                            : 'Inválida';

                        return DataRow(
                          cells: [
                            DataCell(Text(ticketLabel)),
                            DataCell(Text(fechaLabel)),
                            DataCell(
                              ConstrainedBox(
                                constraints: const BoxConstraints(
                                  maxWidth: 160,
                                ),
                                child: Text(
                                  venta.cliente,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ),
                            DataCell(
                              Text(
                                venta.mesero.isNotEmpty ? venta.mesero : '—',
                              ),
                            ),
                            DataCell(Text(_currencyFormat.format(venta.total))),
                            DataCell(
                              Tooltip(
                                message: estado.detalle ?? estado.label,
                                child: _buildEstadoBadge(
                                  estado.label,
                                  estado.color,
                                ),
                              ),
                            ),
                          ],
                        );
                      }).toList(),
                    ),
                  ),
                ),
              );
            }

            return Column(
              children: archivo.ventas.map((venta) {
                final estado = _resolverEstadoVenta(venta);
                final ticketLabel = venta.numeroTicket.isNotEmpty
                    ? venta.numeroTicket
                    : 'Fila ${venta.filaNumero}';
                final fechaLabel = venta.fechaIso.isNotEmpty
                    ? venta.fechaIso
                    : 'Fecha inválida';

                return Container(
                  margin: const EdgeInsets.only(bottom: 8),
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: AppTheme.surfaceVariant.withValues(alpha: 0.45),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: estado.color.withValues(alpha: 0.4),
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              ticketLabel,
                              style: const TextStyle(
                                color: AppTheme.textPrimary,
                                fontWeight: FontWeight.bold,
                                fontSize: 13,
                              ),
                            ),
                          ),
                          _buildEstadoBadge(estado.label, estado.color),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Wrap(
                        spacing: 12,
                        runSpacing: 4,
                        children: [
                          Text(
                            'Fecha: $fechaLabel',
                            style: const TextStyle(
                              color: AppTheme.textSecondary,
                              fontSize: 12,
                            ),
                          ),
                          Text(
                            'Cliente: ${venta.cliente}',
                            style: const TextStyle(
                              color: AppTheme.textSecondary,
                              fontSize: 12,
                            ),
                          ),
                          Text(
                            'Mesero: ${venta.mesero.isNotEmpty ? venta.mesero : '—'}',
                            style: const TextStyle(
                              color: AppTheme.textSecondary,
                              fontSize: 12,
                            ),
                          ),
                          Text(
                            'Total: ${_currencyFormat.format(venta.total)}',
                            style: const TextStyle(
                              color: AppTheme.primaryAmber,
                              fontWeight: FontWeight.bold,
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                      if (estado.detalle != null) ...[
                        const SizedBox(height: 4),
                        Text(
                          estado.detalle!,
                          style: TextStyle(color: estado.color, fontSize: 11),
                        ),
                      ],
                    ],
                  ),
                );
              }).toList(),
            );
          },
        ),
      ],
    );
  }

  ({String label, Color color, String? detalle}) _resolverEstadoVenta(
    CajaVentaParseada venta,
  ) {
    if (venta.esAnulada) {
      return (
        label: 'Anulada',
        color: AppTheme.textMuted,
        detalle: venta.estadoOriginal.isNotEmpty ? venta.estadoOriginal : null,
      );
    }
    if (venta.yaImportada) {
      return (
        label: 'Duplicada',
        color: AppTheme.secondaryCyan,
        detalle: 'El ticket ${venta.numeroTicket} ya fue importado',
      );
    }
    if (venta.errorFila != null) {
      return (
        label: 'Error',
        color: AppTheme.errorCoral,
        detalle: venta.errorFila,
      );
    }
    if (venta.tieneItemsSinMapear) {
      final faltantes = venta.items
          .where((i) => !i.estaMapeado)
          .map((i) => i.nombreBuscado)
          .toSet()
          .join(', ');
      return (
        label: 'Sin mapear',
        color: AppTheme.warningAmber,
        detalle: 'Falta mapear: $faltantes',
      );
    }
    if (venta.esImportable) {
      return (label: 'Importable', color: AppTheme.successMint, detalle: null);
    }
    return (label: 'Omitida', color: AppTheme.textMuted, detalle: null);
  }

  Widget _buildEstadoBadge(String label, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: color.withValues(alpha: 0.6)),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: color,
          fontSize: 11,
          fontWeight: FontWeight.bold,
        ),
      ),
    );
  }

  Widget _buildBannerError(String mensaje) {
    return _buildBannerAviso(
      color: AppTheme.errorCoral,
      icon: Icons.error_outline_rounded,
      texto: mensaje,
    );
  }

  Widget _buildBannerAviso({
    required Color color,
    required IconData icon,
    required String texto,
  }) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: color.withValues(alpha: 0.7)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: color, size: 18),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              texto,
              style: const TextStyle(color: AppTheme.textPrimary, fontSize: 12),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFooter({required bool isSmall}) {
    final count = _archivo?.ventasImportables.length ?? 0;
    final importLabel = count > 0
        ? 'Importar $count ${count == 1 ? 'venta' : 'ventas'}'
        : 'Importar ventas';

    return Wrap(
      spacing: 10,
      runSpacing: 10,
      alignment: WrapAlignment.end,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        OutlinedButton(
          onPressed: _isImporting ? null : () => Navigator.of(context).pop(),
          child: const Text('Cancelar'),
        ),
        ElevatedButton.icon(
          onPressed: _puedeImportar ? _importar : null,
          icon: _isImporting
              ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: AppTheme.background,
                  ),
                )
              : const Icon(Icons.cloud_upload_outlined, size: 18),
          label: Text(_isImporting ? 'Importando...' : importLabel),
        ),
      ],
    );
  }
}

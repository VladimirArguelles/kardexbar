import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import '../../../core/theme/app_theme.dart';
import '../models/comanda_model.dart';

/// Normaliza texto a minúsculas sin tildes ni diacríticos comunes en español
/// para comparaciones y filtrado insensible a mayúsculas y acentos.
String normalizarTextoFiltro(String input) {
  final lower = input.trim().toLowerCase();
  if (lower.isEmpty) return '';

  const reemplazos = <String, String>{
    'á': 'a',
    'à': 'a',
    'ä': 'a',
    'â': 'a',
    'ã': 'a',
    'é': 'e',
    'è': 'e',
    'ë': 'e',
    'ê': 'e',
    'í': 'i',
    'ì': 'i',
    'ï': 'i',
    'î': 'i',
    'ó': 'o',
    'ò': 'o',
    'ö': 'o',
    'ô': 'o',
    'õ': 'o',
    'ú': 'u',
    'ù': 'u',
    'ü': 'u',
    'û': 'u',
    'ñ': 'n',
  };

  final buffer = StringBuffer();
  for (var i = 0; i < lower.length; i++) {
    final char = lower[i];
    buffer.write(reemplazos[char] ?? char);
  }
  return buffer.toString().replaceAll(RegExp(r'\s+'), ' ');
}

/// Verifica si [texto] coincide con todas las palabras de [query]
/// sin distinguir mayúsculas ni tildes.
bool coincideFiltroTexto(String texto, String query) {
  final queryNorm = normalizarTextoFiltro(query);
  if (queryNorm.isEmpty) return true;
  final textoNorm = normalizarTextoFiltro(texto);
  final tokens = queryNorm.split(' ').where((t) => t.isNotEmpty);
  return tokens.every(textoNorm.contains);
}

/// Selector de texto con lista desplegable flotante filtrable en vivo.
/// Permite elegir una opción existente o conservar/crear un nuevo texto si no está listado.
class ComandaFiltroTextoSelector extends StatefulWidget {
  final TextEditingController controller;
  final List<String> opciones;
  final String labelText;
  final String? hintText;
  final Widget? prefixIcon;
  final String? Function(String?)? validator;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSelected;
  final bool enabled;
  final bool isDense;
  final bool allowCreateNew;
  final String emptyMessage;

  const ComandaFiltroTextoSelector({
    super.key,
    required this.controller,
    required this.opciones,
    required this.labelText,
    this.hintText,
    this.prefixIcon,
    this.validator,
    this.onChanged,
    this.onSelected,
    this.enabled = true,
    this.isDense = false,
    this.allowCreateNew = true,
    this.emptyMessage = 'Sin coincidencias en la lista',
  });

  @override
  State<ComandaFiltroTextoSelector> createState() =>
      _ComandaFiltroTextoSelectorState();
}

class _ComandaFiltroTextoSelectorState
    extends State<ComandaFiltroTextoSelector> {
  final LayerLink _layerLink = LayerLink();
  final FocusNode _focusNode = FocusNode();
  final Object _tapRegionGroupId = Object();

  OverlayEntry? _overlayEntry;
  bool _mostrarTodasOpciones = false;
  bool _overlayRebuildScheduled = false;

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_onControllerChanged);
    _focusNode.addListener(_onFocusChanged);
  }

  @override
  void didUpdateWidget(ComandaFiltroTextoSelector oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.removeListener(_onControllerChanged);
      widget.controller.addListener(_onControllerChanged);
    }
    if (!widget.enabled && _overlayEntry != null) {
      _cerrarOverlay();
    } else if (_overlayEntry != null) {
      _programarRebuildOverlay();
    }
  }

  @override
  void dispose() {
    _removerOverlaySilencioso();
    widget.controller.removeListener(_onControllerChanged);
    _focusNode.removeListener(_onFocusChanged);
    _focusNode.dispose();
    super.dispose();
  }

  void _onControllerChanged() {
    if (!mounted) return;
    setState(() {});
    if (_overlayEntry != null) {
      _programarRebuildOverlay();
    }
  }

  void _onFocusChanged() {
    if (!mounted) return;
    if (!_focusNode.hasFocus && _overlayEntry != null) {
      _cerrarOverlay();
    }
  }

  void _programarRebuildOverlay() {
    if (_overlayRebuildScheduled || _overlayEntry == null) return;
    if (SchedulerBinding.instance.schedulerPhase ==
        SchedulerPhase.persistentCallbacks) {
      _overlayRebuildScheduled = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _overlayRebuildScheduled = false;
        if (mounted) {
          _overlayEntry?.markNeedsBuild();
        }
      });
    } else {
      _overlayEntry?.markNeedsBuild();
    }
  }

  void _removerOverlaySilencioso() {
    final entry = _overlayEntry;
    _overlayEntry = null;
    if (entry != null) {
      entry.remove();
      entry.dispose();
    }
  }

  void _cerrarOverlay() {
    if (_overlayEntry == null) return;
    _removerOverlaySilencioso();
    if (mounted) {
      setState(() {});
    }
  }

  void _abrirOverlay({required bool mostrarTodas}) {
    if (!widget.enabled) return;
    _mostrarTodasOpciones = mostrarTodas;
    if (_overlayEntry != null) {
      _programarRebuildOverlay();
      if (mounted) setState(() {});
      return;
    }

    final overlayState = Overlay.maybeOf(context);
    if (overlayState == null) return;

    _overlayEntry = OverlayEntry(builder: _buildOverlay);
    overlayState.insert(_overlayEntry!);
    if (mounted) {
      setState(() {});
    }
  }

  void _toggleDropdownPorBoton() {
    if (!widget.enabled) return;
    if (_overlayEntry != null && _mostrarTodasOpciones) {
      _cerrarOverlay();
      return;
    }
    if (!_focusNode.hasFocus) {
      _focusNode.requestFocus();
    }
    _abrirOverlay(mostrarTodas: true);
  }

  void _seleccionarValor(String valor) {
    final limpio = valor.trim();
    widget.controller.value = TextEditingValue(
      text: limpio,
      selection: TextSelection.collapsed(offset: limpio.length),
    );
    _cerrarOverlay();
    _focusNode.unfocus();
    widget.onChanged?.call(limpio);
    widget.onSelected?.call(limpio);
  }

  void _limpiarCampo() {
    widget.controller.clear();
    _mostrarTodasOpciones = false;
    widget.onChanged?.call('');
    if (_overlayEntry != null) {
      _programarRebuildOverlay();
    }
    if (mounted) {
      setState(() {});
    }
  }

  List<String> _obtenerOpcionesVisibles() {
    final queryNorm = normalizarTextoFiltro(widget.controller.text);
    if (_mostrarTodasOpciones || queryNorm.isEmpty) {
      return widget.opciones;
    }
    return widget.opciones
        .where((o) => coincideFiltroTexto(o, queryNorm))
        .toList();
  }

  bool _textoEsCoincidenciaExacta() {
    final queryNorm = normalizarTextoFiltro(widget.controller.text);
    if (queryNorm.isEmpty) return false;
    return widget.opciones.any((o) => normalizarTextoFiltro(o) == queryNorm);
  }

  Widget _buildOverlay(BuildContext overlayContext) {
    final renderBox = context.findRenderObject() as RenderBox?;
    final size = renderBox?.size ?? const Size(280, 52);
    final overlayBox =
        Overlay.maybeOf(context)?.context.findRenderObject() as RenderBox?;
    final overlayHeight =
        overlayBox?.size.height ?? MediaQuery.of(context).size.height;
    final targetTop = renderBox != null && overlayBox != null
        ? renderBox.localToGlobal(Offset.zero, ancestor: overlayBox).dy
        : 0.0;
    final spaceBelow = overlayHeight - (targetTop + size.height) - 8;
    final spaceAbove = targetTop - 8;
    final openUpwards = spaceBelow < 180 && spaceAbove > spaceBelow;
    final maxDropdownHeight = math.max(
      110.0,
      math.min(260.0, openUpwards ? spaceAbove : spaceBelow),
    );

    final queryTrimmed = widget.controller.text.trim();
    final queryNorm = normalizarTextoFiltro(queryTrimmed);
    final opcionesVisibles = _obtenerOpcionesVisibles();
    final existeExacto =
        queryNorm.isNotEmpty &&
        widget.opciones.any((o) => normalizarTextoFiltro(o) == queryNorm);
    final mostrarCrearNuevo =
        widget.allowCreateNew && queryTrimmed.isNotEmpty && !existeExacto;

    final totalRows = opcionesVisibles.length + (mostrarCrearNuevo ? 1 : 0);

    return Positioned(
      width: size.width,
      child: CompositedTransformFollower(
        link: _layerLink,
        showWhenUnlinked: false,
        targetAnchor: openUpwards ? Alignment.topLeft : Alignment.bottomLeft,
        followerAnchor: openUpwards ? Alignment.bottomLeft : Alignment.topLeft,
        offset: Offset(0, openUpwards ? -4 : 4),
        child: TextFieldTapRegion(
          groupId: _tapRegionGroupId,
          onTapOutside: (_) => _cerrarOverlay(),
          child: Material(
            elevation: 8,
            color: AppTheme.surface,
            borderRadius: BorderRadius.circular(10),
            child: Container(
              constraints: BoxConstraints(maxHeight: maxDropdownHeight),
              decoration: BoxDecoration(
                color: AppTheme.surface,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: AppTheme.primaryAmber.withValues(alpha: 0.7),
                  width: 1.2,
                ),
              ),
              child: totalRows == 0
                  ? Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 12,
                      ),
                      child: Text(
                        widget.emptyMessage,
                        style: const TextStyle(
                          fontSize: 12,
                          color: AppTheme.textMuted,
                        ),
                      ),
                    )
                  : ClipRRect(
                      borderRadius: BorderRadius.circular(9),
                      child: ListView.builder(
                        shrinkWrap: true,
                        padding: const EdgeInsets.symmetric(vertical: 4),
                        itemCount: totalRows,
                        itemBuilder: (ctx, index) {
                          if (mostrarCrearNuevo && index == 0) {
                            return InkWell(
                              canRequestFocus: false,
                              onTap: () => _seleccionarValor(queryTrimmed),
                              child: Container(
                                color: AppTheme.primaryAmber.withValues(
                                  alpha: 0.12,
                                ),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 10,
                                ),
                                child: Row(
                                  children: [
                                    const Icon(
                                      Icons.add_circle_outline,
                                      size: 18,
                                      color: AppTheme.primaryAmber,
                                    ),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: Text(
                                        'Usar nuevo: "$queryTrimmed"',
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          fontSize: 13,
                                          fontWeight: FontWeight.bold,
                                          color: AppTheme.primaryAmber,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            );
                          }

                          final optIndex = mostrarCrearNuevo
                              ? index - 1
                              : index;
                          final opcion = opcionesVisibles[optIndex];
                          final isSelected =
                              queryNorm.isNotEmpty &&
                              normalizarTextoFiltro(opcion) == queryNorm;

                          return InkWell(
                            canRequestFocus: false,
                            onTap: () => _seleccionarValor(opcion),
                            child: Container(
                              color: isSelected
                                  ? AppTheme.secondaryCyan.withValues(
                                      alpha: 0.14,
                                    )
                                  : null,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 10,
                              ),
                              child: Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      opcion,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 13,
                                        fontWeight: isSelected
                                            ? FontWeight.bold
                                            : FontWeight.normal,
                                        color: isSelected
                                            ? AppTheme.primaryAmber
                                            : AppTheme.textPrimary,
                                      ),
                                    ),
                                  ),
                                  if (isSelected)
                                    const Icon(
                                      Icons.check,
                                      size: 16,
                                      color: AppTheme.primaryAmber,
                                    ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
                    ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final tieneTexto = widget.controller.text.isNotEmpty;

    return TextFieldTapRegion(
      groupId: _tapRegionGroupId,
      child: CompositedTransformTarget(
        link: _layerLink,
        child: TextFormField(
          controller: widget.controller,
          focusNode: _focusNode,
          groupId: _tapRegionGroupId,
          enabled: widget.enabled,
          validator: widget.validator,
          onTap: () =>
              _abrirOverlay(mostrarTodas: _textoEsCoincidenciaExacta()),
          onChanged: (value) {
            _abrirOverlay(mostrarTodas: false);
            widget.onChanged?.call(value);
          },
          decoration: InputDecoration(
            labelText: widget.labelText,
            hintText: widget.hintText,
            prefixIcon: widget.prefixIcon,
            isDense: widget.isDense,
            suffixIcon: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (tieneTexto && widget.enabled)
                  IconButton(
                    tooltip: 'Limpiar',
                    visualDensity: VisualDensity.compact,
                    constraints: const BoxConstraints(
                      minWidth: 32,
                      minHeight: 32,
                    ),
                    padding: EdgeInsets.zero,
                    icon: const Icon(
                      Icons.close,
                      size: 18,
                      color: AppTheme.textMuted,
                    ),
                    onPressed: _limpiarCampo,
                  ),
                IconButton(
                  tooltip: 'Mostrar opciones',
                  visualDensity: VisualDensity.compact,
                  constraints: const BoxConstraints(
                    minWidth: 34,
                    minHeight: 32,
                  ),
                  padding: EdgeInsets.zero,
                  icon: Icon(
                    _overlayEntry != null
                        ? Icons.arrow_drop_up
                        : Icons.arrow_drop_down,
                    size: 22,
                    color: widget.enabled
                        ? AppTheme.primaryAmber
                        : AppTheme.textMuted,
                  ),
                  onPressed: widget.enabled ? _toggleDropdownPorBoton : null,
                ),
                const SizedBox(width: 4),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Selector filtrable para elegir un [ProductoBarra] de una lista.
/// Filtra por nombre o categoría (insensible a tildes) y muestra nombre, badge
/// de categoría y precio (`$X.XX` o `PROMO 2x1`).
class ComandaProductoSelector extends StatefulWidget {
  final List<ProductoBarra> productos;
  final ValueChanged<ProductoBarra> onSelectProducto;
  final TextEditingController? controller;
  final ValueChanged<String>? onChanged;
  final String labelText;
  final String? hintText;
  final Widget? prefixIcon;
  final bool enabled;
  final bool isDense;
  final bool clearOnSelect;

  const ComandaProductoSelector({
    super.key,
    required this.productos,
    required this.onSelectProducto,
    this.controller,
    this.onChanged,
    this.labelText = 'Buscar o seleccionar producto',
    this.hintText = 'Filtrar por nombre o categoría...',
    this.prefixIcon,
    this.enabled = true,
    this.isDense = false,
    this.clearOnSelect = false,
  });

  @override
  State<ComandaProductoSelector> createState() =>
      _ComandaProductoSelectorState();
}

class _ComandaProductoSelectorState extends State<ComandaProductoSelector> {
  final LayerLink _layerLink = LayerLink();
  final FocusNode _focusNode = FocusNode();
  final Object _tapRegionGroupId = Object();

  TextEditingController? _internalController;
  OverlayEntry? _overlayEntry;
  bool _mostrarTodos = false;
  bool _overlayRebuildScheduled = false;

  TextEditingController get _effectiveController =>
      widget.controller ?? _internalController!;

  @override
  void initState() {
    super.initState();
    if (widget.controller == null) {
      _internalController = TextEditingController();
    }
    _effectiveController.addListener(_onControllerChanged);
    _focusNode.addListener(_onFocusChanged);
  }

  @override
  void didUpdateWidget(ComandaProductoSelector oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      (oldWidget.controller ?? _internalController)?.removeListener(
        _onControllerChanged,
      );
      if (widget.controller == null && _internalController == null) {
        _internalController = TextEditingController();
      }
      _effectiveController.addListener(_onControllerChanged);
    }
    if (!widget.enabled && _overlayEntry != null) {
      _cerrarOverlay();
    } else if (_overlayEntry != null) {
      _programarRebuildOverlay();
    }
  }

  @override
  void dispose() {
    _removerOverlaySilencioso();
    _effectiveController.removeListener(_onControllerChanged);
    _focusNode.removeListener(_onFocusChanged);
    _focusNode.dispose();
    _internalController?.dispose();
    super.dispose();
  }

  void _onControllerChanged() {
    if (!mounted) return;
    setState(() {});
    if (_overlayEntry != null) {
      _programarRebuildOverlay();
    }
  }

  void _onFocusChanged() {
    if (!mounted) return;
    if (!_focusNode.hasFocus && _overlayEntry != null) {
      _cerrarOverlay();
    }
  }

  void _programarRebuildOverlay() {
    if (_overlayRebuildScheduled || _overlayEntry == null) return;
    if (SchedulerBinding.instance.schedulerPhase ==
        SchedulerPhase.persistentCallbacks) {
      _overlayRebuildScheduled = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _overlayRebuildScheduled = false;
        if (mounted) {
          _overlayEntry?.markNeedsBuild();
        }
      });
    } else {
      _overlayEntry?.markNeedsBuild();
    }
  }

  void _removerOverlaySilencioso() {
    final entry = _overlayEntry;
    _overlayEntry = null;
    if (entry != null) {
      entry.remove();
      entry.dispose();
    }
  }

  void _cerrarOverlay() {
    if (_overlayEntry == null) return;
    _removerOverlaySilencioso();
    if (mounted) {
      setState(() {});
    }
  }

  void _abrirOverlay({required bool mostrarTodos}) {
    if (!widget.enabled) return;
    _mostrarTodos = mostrarTodos;
    if (_overlayEntry != null) {
      _programarRebuildOverlay();
      if (mounted) setState(() {});
      return;
    }

    final overlayState = Overlay.maybeOf(context);
    if (overlayState == null) return;

    _overlayEntry = OverlayEntry(builder: _buildOverlay);
    overlayState.insert(_overlayEntry!);
    if (mounted) {
      setState(() {});
    }
  }

  void _toggleDropdownPorBoton() {
    if (!widget.enabled) return;
    if (_overlayEntry != null && _mostrarTodos) {
      _cerrarOverlay();
      return;
    }
    if (!_focusNode.hasFocus) {
      _focusNode.requestFocus();
    }
    _abrirOverlay(mostrarTodos: true);
  }

  void _limpiarCampo() {
    _effectiveController.clear();
    _mostrarTodos = false;
    widget.onChanged?.call('');
    if (_overlayEntry != null) {
      _programarRebuildOverlay();
    }
    if (mounted) {
      setState(() {});
    }
  }

  void _seleccionarProducto(ProductoBarra producto) {
    _cerrarOverlay();
    _focusNode.unfocus();

    if (widget.clearOnSelect) {
      _effectiveController.clear();
      widget.onChanged?.call('');
    } else {
      _effectiveController.value = TextEditingValue(
        text: producto.nombre,
        selection: TextSelection.collapsed(offset: producto.nombre.length),
      );
      widget.onChanged?.call(producto.nombre);
    }

    widget.onSelectProducto(producto);
  }

  List<ProductoBarra> _obtenerProductosVisibles() {
    final queryNorm = normalizarTextoFiltro(_effectiveController.text);
    if (_mostrarTodos || queryNorm.isEmpty) {
      return widget.productos;
    }
    return widget.productos
        .where(
          (p) => coincideFiltroTexto('${p.nombre} ${p.categoria}', queryNorm),
        )
        .toList();
  }

  bool _productoEsCoincidenciaExacta() {
    final queryNorm = normalizarTextoFiltro(_effectiveController.text);
    if (queryNorm.isEmpty) return false;
    return widget.productos.any(
      (p) => normalizarTextoFiltro(p.nombre) == queryNorm,
    );
  }

  Widget _buildOverlay(BuildContext overlayContext) {
    final renderBox = context.findRenderObject() as RenderBox?;
    final size = renderBox?.size ?? const Size(280, 52);
    final overlayBox =
        Overlay.maybeOf(context)?.context.findRenderObject() as RenderBox?;
    final overlayHeight =
        overlayBox?.size.height ?? MediaQuery.of(context).size.height;
    final targetTop = renderBox != null && overlayBox != null
        ? renderBox.localToGlobal(Offset.zero, ancestor: overlayBox).dy
        : 0.0;
    final spaceBelow = overlayHeight - (targetTop + size.height) - 8;
    final spaceAbove = targetTop - 8;
    final openUpwards = spaceBelow < 180 && spaceAbove > spaceBelow;
    final maxDropdownHeight = math.max(
      120.0,
      math.min(280.0, openUpwards ? spaceAbove : spaceBelow),
    );

    final productosVisibles = _obtenerProductosVisibles();
    final queryNorm = normalizarTextoFiltro(_effectiveController.text);

    return Positioned(
      width: size.width,
      child: CompositedTransformFollower(
        link: _layerLink,
        showWhenUnlinked: false,
        targetAnchor: openUpwards ? Alignment.topLeft : Alignment.bottomLeft,
        followerAnchor: openUpwards ? Alignment.bottomLeft : Alignment.topLeft,
        offset: Offset(0, openUpwards ? -4 : 4),
        child: TextFieldTapRegion(
          groupId: _tapRegionGroupId,
          onTapOutside: (_) => _cerrarOverlay(),
          child: Material(
            elevation: 8,
            color: AppTheme.surface,
            borderRadius: BorderRadius.circular(10),
            child: Container(
              constraints: BoxConstraints(maxHeight: maxDropdownHeight),
              decoration: BoxDecoration(
                color: AppTheme.surface,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: AppTheme.primaryAmber.withValues(alpha: 0.7),
                  width: 1.2,
                ),
              ),
              child: productosVisibles.isEmpty
                  ? const Padding(
                      padding: EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 12,
                      ),
                      child: Text(
                        'No se encontraron productos para esa búsqueda',
                        style: TextStyle(
                          fontSize: 12,
                          color: AppTheme.textMuted,
                        ),
                      ),
                    )
                  : ClipRRect(
                      borderRadius: BorderRadius.circular(9),
                      child: ListView.builder(
                        shrinkWrap: true,
                        padding: const EdgeInsets.symmetric(vertical: 4),
                        itemCount: productosVisibles.length,
                        itemBuilder: (ctx, index) {
                          final prod = productosVisibles[index];
                          final esPromoCoctel = prod.nombre
                              .toLowerCase()
                              .contains('promo coctel');
                          final precioTexto = esPromoCoctel
                              ? 'PROMO 2x1'
                              : '\$${prod.precioVenta.toStringAsFixed(2)}';
                          final isSelected =
                              queryNorm.isNotEmpty &&
                              normalizarTextoFiltro(prod.nombre) == queryNorm;

                          return InkWell(
                            canRequestFocus: false,
                            onTap: () => _seleccionarProducto(prod),
                            child: Container(
                              color: isSelected
                                  ? AppTheme.secondaryCyan.withValues(
                                      alpha: 0.14,
                                    )
                                  : null,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 9,
                              ),
                              child: Row(
                                children: [
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Text(
                                          prod.nombre,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            fontSize: 13,
                                            fontWeight: isSelected
                                                ? FontWeight.bold
                                                : FontWeight.w600,
                                            color: AppTheme.textPrimary,
                                          ),
                                        ),
                                        const SizedBox(height: 3),
                                        Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 6,
                                            vertical: 1,
                                          ),
                                          decoration: BoxDecoration(
                                            color: AppTheme.surfaceVariant,
                                            borderRadius: BorderRadius.circular(
                                              4,
                                            ),
                                            border: Border.all(
                                              color: AppTheme.borderLight,
                                            ),
                                          ),
                                          child: Text(
                                            prod.categoria,
                                            style: const TextStyle(
                                              fontSize: 10,
                                              fontWeight: FontWeight.w600,
                                              color: AppTheme.secondaryCyan,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Text(
                                    precioTexto,
                                    style: TextStyle(
                                      fontSize: esPromoCoctel ? 11 : 13,
                                      fontWeight: FontWeight.w800,
                                      color: AppTheme.primaryAmber,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
                    ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final tieneTexto = _effectiveController.text.isNotEmpty;

    return TextFieldTapRegion(
      groupId: _tapRegionGroupId,
      child: CompositedTransformTarget(
        link: _layerLink,
        child: TextField(
          controller: _effectiveController,
          focusNode: _focusNode,
          groupId: _tapRegionGroupId,
          enabled: widget.enabled,
          onTap: () =>
              _abrirOverlay(mostrarTodos: _productoEsCoincidenciaExacta()),
          onChanged: (value) {
            _abrirOverlay(mostrarTodos: false);
            widget.onChanged?.call(value);
          },
          decoration: InputDecoration(
            labelText: widget.labelText,
            hintText: widget.hintText,
            isDense: widget.isDense,
            prefixIcon:
                widget.prefixIcon ??
                const Icon(
                  Icons.search,
                  color: AppTheme.primaryAmber,
                  size: 20,
                ),
            suffixIcon: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (tieneTexto && widget.enabled)
                  IconButton(
                    tooltip: 'Limpiar búsqueda',
                    visualDensity: VisualDensity.compact,
                    constraints: const BoxConstraints(
                      minWidth: 32,
                      minHeight: 32,
                    ),
                    padding: EdgeInsets.zero,
                    icon: const Icon(
                      Icons.close,
                      size: 18,
                      color: AppTheme.textMuted,
                    ),
                    onPressed: _limpiarCampo,
                  ),
                IconButton(
                  tooltip: 'Mostrar lista de productos',
                  visualDensity: VisualDensity.compact,
                  constraints: const BoxConstraints(
                    minWidth: 34,
                    minHeight: 32,
                  ),
                  padding: EdgeInsets.zero,
                  icon: Icon(
                    _overlayEntry != null
                        ? Icons.arrow_drop_up
                        : Icons.arrow_drop_down,
                    size: 22,
                    color: widget.enabled
                        ? AppTheme.primaryAmber
                        : AppTheme.textMuted,
                  ),
                  onPressed: widget.enabled ? _toggleDropdownPorBoton : null,
                ),
                const SizedBox(width: 4),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

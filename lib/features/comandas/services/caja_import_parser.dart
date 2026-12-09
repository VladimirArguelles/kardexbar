import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:xml/xml.dart';

import '../models/caja_import_model.dart';

/// Parser puro en Dart para archivos de ventas emitidas por caja (`.csv` y `.xlsx`).
class CajaImportParser {
  static final RegExp _promoCoctelesRegex = RegExp(
    r'^(?:(\d+(?:[.,]\d+)?)\s*[xX×]\s*)?promo\s+c[oó]ctel(?:es)?(?:\s*2x1)?\s*\((.+)\)\s*(?:[xX×]\s*(\d+(?:[.,]\d+)?))?$',
    caseSensitive: false,
  );

  static final RegExp _prefijoCantidadRegex = RegExp(
    r'^\s*(\d+(?:[.,]\d+)?)\s*[xX×]\s*(?=[A-Za-zÁÉÍÓÚÜÑáéíóúüñ½])(.+)$',
  );

  static final RegExp _sufijoCantidadRegex = RegExp(
    r'^(.+?)\s*[xX×]\s*(\d+(?:[.,]\d+)?)\s*$',
  );

  static final RegExp _soloDigitosRegex = RegExp(r'^-?\d+(?:[.,]\d+)?$');

  static const Map<String, String> _aliasProductoNormalizado = <String, String>{
    'agua nevada': 'agua nevada 1.5l',
    'agua nevada 1.5': 'agua nevada 1.5l',
    'agua nevada 1.5 l': 'agua nevada 1.5l',
    'agua nevada 1,5l': 'agua nevada 1.5l',
    'agua nevada 1.5 lt': 'agua nevada 1.5l',
    'agua nevada 1.5lt': 'agua nevada 1.5l',
    'daiquiri fresa': 'daiquiri',
    'daiquiri de fresa': 'daiquiri',
    'margarita blue': 'margarita',
    'buscando a nemo': 'buscando nemo',
    'cerveza polar ligth': 'cerveza polar light',
    'polar light': 'cerveza polar light',
    'polar ligth': 'cerveza polar light',
    'polar negra': 'cerveza polar negra',
    'zulia': 'cerveza zulia',
    'polar': 'cerveza zulia/polar',
    'polar pilsen': 'cerveza zulia/polar',
    'cerveza polar pilsen': 'cerveza zulia/polar',
    'cerveza polar/zulia': 'cerveza zulia/polar',
    'cerveza zulia / polar': 'cerveza zulia/polar',
    'lata cerveza': 'cerveza zulia lata',
    'lata de cerveza': 'cerveza zulia lata',
    'cerveza lata': 'cerveza zulia lata',
    'solera': 'cerveza solera',
    'cerveza solera verde': 'cerveza solera',
    'cerveza solera azul': 'cerveza solera',
    'carorena': 'carorena lata',
    'cerveza carorena': 'carorena lata',
    'cerveza carorena lata': 'carorena lata',
    'balde zulia/polar': 'balde cerveza zulia/polar',
    'balde de cerveza zulia/polar': 'balde cerveza zulia/polar',
    'balde zulia/polar (10 uds.)': 'balde cerveza zulia/polar',
    'balde zulia/polar (10 uds)': 'balde cerveza zulia/polar',
    'balde polar-zulia': 'balde cerveza zulia/polar',
    'balde zulia': 'balde cerveza zulia',
    'balde de cerveza zulia': 'balde cerveza zulia',
    'balde polar light': 'balde cerveza polar light',
    'balde de cerveza polar light': 'balde cerveza polar light',
    'balde polar ligth': 'balde cerveza polar light',
    'balde cerveza polar ligth': 'balde cerveza polar light',
    'balde polar negra': 'balde cerveza polar negra',
    'balde de cerveza polar negra': 'balde cerveza polar negra',
    'balde cerveza light/negra': 'balde cerveza ligth/negra',
    'balde solera': 'balde cerveza solera',
    'balde de cerveza solera': 'balde cerveza solera',
    'balde solera (10 uds.)': 'balde cerveza solera',
    'balde solera (10 uds)': 'balde cerveza solera',
    '1/2 balde': '1/2 balde cerveza',
    'medio balde': '1/2 balde cerveza',
    '1/2 caja': '1/2 caja cerveza (18 uds)',
    '1/2 caja cerveza': '1/2 caja cerveza (18 uds)',
    '1/2 caja cerveza zulia/polar': '1/2 caja cerveza (18 uds)',
    'caja cerveza': 'caja cerveza (36 uds)',
    'caja de cerveza': 'caja cerveza (36 uds)',
    'caja cerveza zulia/polar': 'caja cerveza (36 uds)',
    'caja de cerveza zulia/polar': 'caja cerveza (36 uds)',
    'jugo de fresa': 'jugo fresa',
    'jugo de fresa con leche': 'jugo fresa con leche',
    'jugo de pina': 'jugo pina',
    'jugo de parchita': 'jugo parchita',
    'nestea de durazno': 'nestea durazno',
    'nestea de limon': 'nestea limon',
    'descorche': 'descolche',
    'servicio descorche': 'descolche',
    'servicio de descorche': 'descolche',
    'servicio descolche': 'descolche',
    'shot de tequila': 'shot tequila',
    'shot tequila (jose cuervo)': 'shot tequila',
    'sangria 1.75mlt': 'sangria 1.75lt',
    'sangria 1.75 l': 'sangria 1.75lt',
    'sangria 1.75 lt': 'sangria 1.75lt',
    'whisky 12': 'whisky 12 anos',
    'whisky 8': 'whisky 8 anos',
    'bolita de helado': 'bolita helado',
    'helado': 'bolita helado',
  };

  static const Set<String> _nombresPersonal = <String>{
    'TRABAJADOR',
    'TRABAJADORES',
    'PERSONAL',
    'EMPLEADO',
    'EMPLEADOS',
    'PIZZERO',
    'MESERO',
    'MESEROS',
    'CAJERO',
    'CAJEROS',
    'BARTENDER',
    'BARRA',
    'COCINA',
    'SEGURIDAD',
    'CESAR',
    'PEDRO',
    'EDUING',
    'GERALDO',
    'GERARDO',
    'JOSE',
    'ROGER',
    'ALEX',
    'NORVIS',
    'YULY',
    'YULI',
    'ILSIMAR',
    'MANUEL',
    'NORWIN',
    'ABDIEL',
    'ODIXON',
    'ILARIO',
    'HILARIO',
    'ZULAY',
    'HECTOR',
    'MARCO',
    'NAIKELIS',
    'JOELYSMAR',
    'KLEIBER',
    'DIEGO',
    'VLADIMIR',
    'NORBIS',
  };

  /// Parsea bytes de un archivo `.csv` o `.xlsx` emitido por caja.
  CajaArchivoParseado parsearArchivo({
    required String nombreArchivo,
    required Uint8List bytes,
    required List<CatalogoProductoImport> catalogo,
    Set<String> ticketsExistentes = const <String>{},
  }) {
    if (bytes.isEmpty) {
      throw const FormatException('El archivo seleccionado está vacío.');
    }

    final lowerName = nombreArchivo.trim().toLowerCase();
    final esZipXlsx =
        lowerName.endsWith('.xlsx') ||
        (bytes.length >= 4 &&
            bytes[0] == 0x50 &&
            bytes[1] == 0x4B &&
            bytes[2] == 0x03 &&
            bytes[3] == 0x04);

    final List<List<String>> filas = esZipXlsx
        ? _leerFilasXlsx(bytes)
        : _leerFilasCsvBytes(bytes);

    return _parsearTabla(
      nombreArchivo: nombreArchivo,
      filas: filas,
      catalogo: catalogo,
      ticketsExistentes: ticketsExistentes,
    );
  }

  /// Parsea directamente texto CSV usando el formato estándar de caja.
  CajaArchivoParseado parsearCsvTexto({
    required String nombreArchivo,
    required String contenidoCsv,
    required List<CatalogoProductoImport> catalogo,
    Set<String> ticketsExistentes = const <String>{},
  }) {
    final filas = _leerFilasCsvTexto(contenidoCsv);
    return _parsearTabla(
      nombreArchivo: nombreArchivo,
      filas: filas,
      catalogo: catalogo,
      ticketsExistentes: ticketsExistentes,
    );
  }

  /// Reasigna un producto sin mapear y recalcula el prorrateo proporcional de las ventas afectadas.
  CajaArchivoParseado recalcularMapeoProducto({
    required CajaArchivoParseado archivo,
    required String nombreBuscado,
    required CatalogoProductoImport productoAsignado,
  }) {
    final objetivoNorm = normalizarNombre(nombreBuscado);
    if (objetivoNorm.isEmpty) return archivo;

    final ventasActualizadas = archivo.ventas.map((venta) {
      var cambio = false;
      final itemsActualizados = venta.items.map((item) {
        if (!item.estaMapeado &&
            normalizarNombre(item.nombreBuscado) == objetivoNorm) {
          cambio = true;
          return item.copyWith(
            productoId: productoAsignado.id,
            productoNombre: productoAsignado.nombre,
            categoria: productoAsignado.categoria,
            precioReferencia: productoAsignado.precioEfectivo,
          );
        }
        return item;
      }).toList();

      if (!cambio) return venta;

      final itemsProrrateados = prorratearItemsAlTotal(
        items: itemsActualizados,
        totalVenta: venta.total,
      );

      final canal = _resolverCanalCodigo(
        cliente: venta.cliente,
        mesero: venta.mesero,
        cajero: venta.cajero,
        metodoPago: venta.metodoPago,
        metodosPagoRaw: venta.metodosPagoRaw,
        items: itemsProrrateados,
      );

      return venta.copyWith(items: itemsProrrateados, canalCodigo: canal);
    }).toList();

    return archivo.copyWith(ventas: ventasActualizadas);
  }

  CajaArchivoParseado _parsearTabla({
    required String nombreArchivo,
    required List<List<String>> filas,
    required List<CatalogoProductoImport> catalogo,
    required Set<String> ticketsExistentes,
  }) {
    if (filas.isEmpty) {
      throw const FormatException(
        'El archivo no contiene encabezados ni filas de datos.',
      );
    }

    final indiceCatalogo = _construirIndiceCatalogo(catalogo);
    final existentesUpper = ticketsExistentes
        .map((t) => t.trim().toUpperCase())
        .where((t) => t.isNotEmpty)
        .toSet();
    final vistosEnArchivo = <String>{};

    final headerIdx = _buscarIndiceEncabezado(filas);
    final headers = filas[headerIdx].map(_normalizarHeader).toList();
    final colMap = _mapearColumnas(headers);

    if (!colMap.containsKey('numero_documento') &&
        !colMap.containsKey('productos') &&
        !colMap.containsKey('total')) {
      throw const FormatException(
        'Encabezado no reconocido. Se esperan columnas de caja (numero_documento, fecha_hora, productos, total).',
      );
    }

    final ventas = <CajaVentaParseada>[];

    for (var i = headerIdx + 1; i < filas.length; i++) {
      final row = filas[i];
      if (_esFilaVacia(row)) continue;
      if (_esFilaTotales(row, colMap)) continue;

      final numeroOrden = _limpiarPlaceholder(
        _celda(row, colMap['numero_orden']),
      );
      final numeroDocumento = _limpiarPlaceholder(
        _celda(row, colMap['numero_documento']),
      );
      final fechaRaw = _celda(row, colMap['fecha_hora']);
      final clienteRaw = _limpiarPlaceholder(_celda(row, colMap['cliente']));
      final cajero = _limpiarPlaceholder(_celda(row, colMap['cajero']));
      final mesero = _limpiarPlaceholder(_celda(row, colMap['mesero']));
      final productosRaw = _celda(row, colMap['productos']);
      final subtotalRaw = _celda(row, colMap['subtotal']);
      final descuentoRaw = _celda(row, colMap['descuento']);
      final totalRaw = _celda(row, colMap['total']);
      final metodosPagoRaw = _celda(row, colMap['metodos_pago']);
      final estadoOriginal = _celda(row, colMap['estado']);

      final estadoNorm = normalizarNombre(estadoOriginal).toUpperCase();
      final esAnulada =
          estadoNorm == 'ANULADO' ||
          estadoNorm == 'ANULADA' ||
          estadoNorm == 'CANCELADO' ||
          estadoNorm == 'CANCELADA';

      final numeroTicket = numeroDocumento.isNotEmpty
          ? (numeroDocumento.toUpperCase().startsWith('POS-')
                ? numeroDocumento.trim()
                : 'POS-${numeroDocumento.trim()}')
          : '';
      final ticketUpper = numeroTicket.toUpperCase();
      final yaImportada =
          !esAnulada &&
          ticketUpper.isNotEmpty &&
          (existentesUpper.contains(ticketUpper) ||
              vistosEnArchivo.contains(ticketUpper));

      if (!esAnulada && ticketUpper.isNotEmpty) {
        vistosEnArchivo.add(ticketUpper);
      }

      final fechaHora = parsearFechaHoraCaja(fechaRaw);
      final totalParsed = _parseNumero(totalRaw);
      final subtotalParsed = _parseNumero(subtotalRaw);
      final descuentoParsed = _parseNumero(descuentoRaw);

      final total = _redondear2(totalParsed ?? 0.0);
      final descuento = _redondear2(descuentoParsed ?? 0.0);
      final subtotal = _redondear2(subtotalParsed ?? total);

      String? errorFila;
      if (numeroTicket.isEmpty) {
        errorFila = 'Falta numero_documento';
      } else if (fechaHora == null) {
        errorFila = 'Fecha/hora inválida: "$fechaRaw"';
      } else if (totalParsed == null || total < 0) {
        errorFila = 'Monto total inválido: "$totalRaw"';
      } else if (subtotal < 0 || descuento < 0) {
        errorFila = 'Subtotal o descuento negativo';
      }

      final itemsParseados = _parsearYExpandirProductos(
        productosRaw: productosRaw,
        indiceCatalogo: indiceCatalogo,
      );

      if (errorFila == null && itemsParseados.isEmpty) {
        errorFila = 'No se detectaron productos en la fila';
      }

      final itemsProrrateados = prorratearItemsAlTotal(
        items: itemsParseados,
        totalVenta: total,
      );

      final cliente = clienteRaw.isNotEmpty ? clienteRaw : 'CLIENTE BARRA';
      final metodoPago = mapearMetodoPago(metodosPagoRaw);
      final canalCodigo = _resolverCanalCodigo(
        cliente: cliente,
        mesero: mesero,
        cajero: cajero,
        metodoPago: metodoPago,
        metodosPagoRaw: metodosPagoRaw,
        items: itemsProrrateados,
      );

      ventas.add(
        CajaVentaParseada(
          filaNumero: i + 1,
          numeroOrden: numeroOrden,
          numeroDocumento: numeroDocumento,
          numeroTicket: numeroTicket,
          fechaHora: fechaHora,
          cliente: cliente,
          cajero: cajero,
          mesero: mesero,
          productosRaw: productosRaw,
          subtotal: subtotal,
          descuento: descuento,
          total: total,
          metodosPagoRaw: metodosPagoRaw,
          metodoPago: metodoPago,
          canalCodigo: canalCodigo,
          estadoOriginal: estadoOriginal,
          esAnulada: esAnulada,
          yaImportada: yaImportada,
          errorFila: errorFila,
          items: itemsProrrateados,
        ),
      );
    }

    return CajaArchivoParseado(nombreArchivo: nombreArchivo, ventas: ventas);
  }

  /// Normaliza textos removiendo acentos/diacríticos y compactando espacios.
  static String normalizarNombre(String input) {
    final lower = input.trim().toLowerCase().replaceAll('½', '1/2');
    final buffer = StringBuffer();
    for (var i = 0; i < lower.length; i++) {
      final ch = lower[i];
      switch (ch) {
        case 'á':
        case 'à':
        case 'ä':
        case 'â':
          buffer.write('a');
        case 'é':
        case 'è':
        case 'ë':
        case 'ê':
          buffer.write('e');
        case 'í':
        case 'ì':
        case 'ï':
        case 'î':
          buffer.write('i');
        case 'ó':
        case 'ò':
        case 'ö':
        case 'ô':
          buffer.write('o');
        case 'ú':
        case 'ù':
        case 'ü':
        case 'û':
          buffer.write('u');
        case 'ñ':
          buffer.write('n');
        default:
          buffer.write(ch);
      }
    }
    return buffer.toString().replaceAll(RegExp(r'\s+'), ' ').trim();
  }

  /// Parsea fechas estrictas de caja sin recurrir jamás a `DateTime.now()`.
  static DateTime? parsearFechaHoraCaja(String raw) {
    final limpio = raw.trim();
    if (limpio.isEmpty) return null;

    final normalizadoAmPm = limpio
        .replaceAll(RegExp(r'\s+'), ' ')
        .replaceAll(RegExp(r'a\.?\s*m\.?', caseSensitive: false), 'AM')
        .replaceAll(RegExp(r'p\.?\s*m\.?', caseSensitive: false), 'PM');

    // 1. dd/MM/yyyy hh:mm(:ss)? AM|PM  o  dd/MM/yyyy HH:mm(:ss)?
    final slashMatch = RegExp(
      r'^(\d{1,2})/(\d{1,2})/(\d{4})(?:\s+(\d{1,2}):(\d{2})(?::(\d{2}))?\s*(AM|PM)?)?$',
      caseSensitive: false,
    ).firstMatch(normalizadoAmPm);
    if (slashMatch != null) {
      final day = int.tryParse(slashMatch.group(1)!);
      final month = int.tryParse(slashMatch.group(2)!);
      final year = int.tryParse(slashMatch.group(3)!);
      final rawHour = slashMatch.group(4) != null
          ? int.tryParse(slashMatch.group(4)!)
          : 0;
      final minute = slashMatch.group(5) != null
          ? int.tryParse(slashMatch.group(5)!)
          : 0;
      final second = slashMatch.group(6) != null
          ? int.tryParse(slashMatch.group(6)!)
          : 0;
      final amPm = slashMatch.group(7)?.toUpperCase();

      return _construirFechaValida(
        year: year,
        month: month,
        day: day,
        rawHour: rawHour,
        minute: minute,
        second: second,
        amPm: amPm,
      );
    }

    // 2. yyyy-MM-dd (T| ) HH:mm(:ss)? (AM|PM)?
    final isoMatch = RegExp(
      r'^(\d{4})-(\d{1,2})-(\d{1,2})(?:[T\s]+(\d{1,2}):(\d{2})(?::(\d{2}))?(?:\.\d+)?(?:Z|[+-]\d{2}:?\d{2})?\s*(AM|PM)?)?$',
      caseSensitive: false,
    ).firstMatch(normalizadoAmPm);
    if (isoMatch != null) {
      final year = int.tryParse(isoMatch.group(1)!);
      final month = int.tryParse(isoMatch.group(2)!);
      final day = int.tryParse(isoMatch.group(3)!);
      final rawHour = isoMatch.group(4) != null
          ? int.tryParse(isoMatch.group(4)!)
          : 0;
      final minute = isoMatch.group(5) != null
          ? int.tryParse(isoMatch.group(5)!)
          : 0;
      final second = isoMatch.group(6) != null
          ? int.tryParse(isoMatch.group(6)!)
          : 0;
      final amPm = isoMatch.group(7)?.toUpperCase();

      return _construirFechaValida(
        year: year,
        month: month,
        day: day,
        rawHour: rawHour,
        minute: minute,
        second: second,
        amPm: amPm,
      );
    }

    return null;
  }

  static DateTime? _construirFechaValida({
    required int? year,
    required int? month,
    required int? day,
    required int? rawHour,
    required int? minute,
    required int? second,
    required String? amPm,
  }) {
    if (year == null ||
        month == null ||
        day == null ||
        rawHour == null ||
        minute == null ||
        second == null) {
      return null;
    }
    if (month < 1 || month > 12 || day < 1 || day > 31) return null;
    if (minute < 0 || minute > 59 || second < 0 || second > 59) return null;

    var hour = rawHour;
    if (amPm != null) {
      if (hour < 1 || hour > 12) return null;
      if (amPm == 'AM') {
        hour = hour == 12 ? 0 : hour;
      } else {
        hour = hour == 12 ? 12 : hour + 12;
      }
    } else if (hour < 0 || hour > 23) {
      return null;
    }

    final parsed = DateTime(year, month, day, hour, minute, second);
    if (parsed.year != year ||
        parsed.month != month ||
        parsed.day != day ||
        parsed.hour != hour ||
        parsed.minute != minute ||
        parsed.second != second) {
      return null;
    }
    return parsed;
  }

  /// Mapea el texto de `metodos_pago` al código estándar del sistema.
  static String mapearMetodoPago(String raw) {
    final norm = normalizarNombre(raw).toUpperCase();
    if (norm.isEmpty) return 'OTRO';
    if (norm.contains('MIXTO')) return 'MIXTO';

    final detectados = <String>{};

    if (norm.contains('PAGO MOVIL') ||
        norm.contains('PAGOMOVIL') ||
        RegExp(r'\bPM\b').hasMatch(norm)) {
      detectados.add('PAGO_MOVIL');
    }
    if (norm.contains('BIOPAGO') || norm.contains('BIO PAGO')) {
      detectados.add('BIOPAGO');
    }
    if (norm.contains('CASHEA')) {
      detectados.add('CASHEA');
    }
    if (norm.contains('ZELLE')) {
      detectados.add('ZELLE');
    }
    if (norm.contains('BINANCE') || norm.contains('USDT')) {
      detectados.add('BINANCE');
    }
    if (norm.contains('TRANSFERENCIA') ||
        norm.contains('TRANSF') ||
        norm.contains('VZLA') ||
        norm.contains('BANESCO') ||
        norm.contains('MERCANTIL') ||
        norm.contains('PROVINCIAL') ||
        norm.contains('BDV') ||
        norm.contains('BNC')) {
      detectados.add('TRANSFERENCIA');
    }

    final tieneTarjeta =
        norm.contains('PUNTO') ||
        norm.contains('DEBITO') ||
        norm.contains('TARJETA') ||
        RegExp(r'\b(POS|TD|TC)\b').hasMatch(norm);
    if (tieneTarjeta) {
      detectados.add('PUNTO_VENTA');
    }

    final tieneEfectivoBs =
        norm.contains('EFECTIVO BS') ||
        norm.contains('EFECTIVO BOLIVAR') ||
        (norm.contains('EFECTIVO') && RegExp(r'\bBS\b').hasMatch(norm)) ||
        norm.contains('BOLIVARES') ||
        (detectados.isEmpty && RegExp(r'\bBS\b').hasMatch(norm));
    if (tieneEfectivoBs) {
      detectados.add('EFECTIVO_BS');
    }

    final tieneEfectivoUsd =
        norm.contains('EFECTIVO USD') ||
        norm.contains('EFECTIVO \$') ||
        norm.contains('EFECTIVO(\$)') ||
        norm.contains('DIVISA') ||
        norm.contains('DOLAR') ||
        norm.contains('USD') ||
        norm.contains('\$') ||
        (norm.contains('EFECTIVO') && !tieneEfectivoBs);
    if (tieneEfectivoUsd) {
      detectados.add('EFECTIVO_USD');
    }

    if (!tieneTarjeta &&
        (norm.contains('CREDITO') ||
            norm.contains('FIADO') ||
            norm.contains('CUENTA INTERNA') ||
            norm.contains('CONSUMO INTERNO'))) {
      detectados.add('CREDITO');
    }

    if (detectados.length > 1) return 'MIXTO';
    if (detectados.length == 1) return detectados.first;
    return 'OTRO';
  }

  /// Distribuye proporcionalmente `totalVenta` entre los ítems según sus precios de referencia.
  static List<CajaItemParseado> prorratearItemsAlTotal({
    required List<CajaItemParseado> items,
    required double totalVenta,
  }) {
    if (items.isEmpty) return const <CajaItemParseado>[];

    final totalCentavos = (_redondear2(totalVenta) * 100).round();
    if (totalCentavos <= 0) {
      return items
          .map((item) => item.copyWith(totalLinea: 0.0, precioUnitario: 0.0))
          .toList();
    }

    if (items.length == 1) {
      final unico = items.first;
      final totalLinea = totalCentavos / 100.0;
      final pu = unico.cantidad > 0
          ? _redondear4(totalLinea / unico.cantidad)
          : 0.0;
      return <CajaItemParseado>[
        unico.copyWith(totalLinea: totalLinea, precioUnitario: pu),
      ];
    }

    final pesos = items.map((item) {
      final factorPromo = item.esPromocion ? 0.5 : 1.0;
      final precioBase = item.precioReferencia > 0
          ? item.precioReferencia
          : 1.0;
      return item.cantidad * precioBase * factorPromo;
    }).toList();
    final sumaPesos = pesos.fold(0.0, (sum, w) => sum + w);

    final centavosAsignados = List<int>.filled(items.length, 0);
    final residuos = <({int index, double residuo})>[];
    var acumulados = 0;

    for (var i = 0; i < items.length; i++) {
      final proporcion = sumaPesos > 0
          ? (pesos[i] / sumaPesos)
          : (1.0 / items.length);
      final crudo = totalCentavos * proporcion;
      final piso = crudo.floor();
      centavosAsignados[i] = piso;
      acumulados += piso;
      residuos.add((index: i, residuo: crudo - piso));
    }

    residuos.sort((a, b) => b.residuo.compareTo(a.residuo));
    var faltante = totalCentavos - acumulados;
    var cursor = 0;
    while (faltante > 0 && residuos.isNotEmpty) {
      centavosAsignados[residuos[cursor % residuos.length].index] += 1;
      faltante--;
      cursor++;
    }

    return List<CajaItemParseado>.generate(items.length, (i) {
      final item = items[i];
      final totalLinea = centavosAsignados[i] / 100.0;
      final pu = item.cantidad > 0
          ? _redondear4(totalLinea / item.cantidad)
          : 0.0;
      return item.copyWith(totalLinea: totalLinea, precioUnitario: pu);
    });
  }

  Map<String, CatalogoProductoImport> _construirIndiceCatalogo(
    List<CatalogoProductoImport> catalogo,
  ) {
    final indice = <String, CatalogoProductoImport>{};
    for (final producto in catalogo) {
      final key = normalizarNombre(producto.nombre);
      if (key.isEmpty) continue;
      final previo = indice[key];
      if (previo == null || _esMejorCandidato(producto, previo)) {
        indice[key] = producto;
      }
    }
    return indice;
  }

  bool _esMejorCandidato(
    CatalogoProductoImport nuevo,
    CatalogoProductoImport previo,
  ) {
    if (nuevo.activo != previo.activo) return nuevo.activo;
    final nuevoPrecio = nuevo.precioEfectivo;
    final previoPrecio = previo.precioEfectivo;
    if ((nuevoPrecio > 0) != (previoPrecio > 0)) {
      return nuevoPrecio > 0;
    }
    return nuevoPrecio > previoPrecio;
  }

  List<CajaItemParseado> _parsearYExpandirProductos({
    required String productosRaw,
    required Map<String, CatalogoProductoImport> indiceCatalogo,
  }) {
    final limpio = productosRaw.trim();
    if (limpio.isEmpty) return const <CajaItemParseado>[];

    final tokens = _dividirTokensNivelCero(limpio);
    final resultado = <CajaItemParseado>[];

    for (final token in tokens) {
      final promoMatch = _promoCoctelesRegex.firstMatch(token);
      if (promoMatch != null) {
        final cantPrefijo = _parseNumero(promoMatch.group(1) ?? '');
        final cantSufijo = _parseNumero(promoMatch.group(3) ?? '');
        final outerQty = cantPrefijo ?? cantSufijo ?? 1.0;
        final interior = (promoMatch.group(2) ?? '').trim();
        final subTokens = interior
            .split(RegExp(r'\s*[+,]\s*'))
            .map((s) => s.trim())
            .where((s) => s.isNotEmpty)
            .toList();

        for (final sub in subTokens) {
          final parsed = _parsearCantidadYNombre(sub);
          final cantidadTotal = _redondear2(parsed.cantidad * outerQty);
          if (cantidadTotal <= 0) continue;
          final matched = _resolverProductoCatalogo(
            nombre: parsed.nombre,
            indiceCatalogo: indiceCatalogo,
          );
          resultado.add(
            CajaItemParseado(
              textoOriginal: token,
              nombreBuscado: parsed.nombre,
              productoId: matched?.id,
              productoNombre: matched?.nombre,
              categoria: matched?.categoria,
              cantidad: cantidadTotal,
              precioReferencia: matched?.precioEfectivo ?? 0.0,
              precioUnitario: 0.0,
              totalLinea: 0.0,
              esPromocion: true,
            ),
          );
        }
        continue;
      }

      final parsed = _parsearCantidadYNombre(token);
      if (parsed.nombre.isEmpty || parsed.cantidad <= 0) continue;
      final matched = _resolverProductoCatalogo(
        nombre: parsed.nombre,
        indiceCatalogo: indiceCatalogo,
      );
      resultado.add(
        CajaItemParseado(
          textoOriginal: token,
          nombreBuscado: parsed.nombre,
          productoId: matched?.id,
          productoNombre: matched?.nombre,
          categoria: matched?.categoria,
          cantidad: _redondear2(parsed.cantidad),
          precioReferencia: matched?.precioEfectivo ?? 0.0,
          precioUnitario: 0.0,
          totalLinea: 0.0,
          esPromocion: false,
        ),
      );
    }

    return resultado;
  }

  List<String> _dividirTokensNivelCero(String raw) {
    final tokens = <String>[];
    final buffer = StringBuffer();
    var profundidad = 0;

    for (var i = 0; i < raw.length; i++) {
      final ch = raw[i];
      if (ch == '(') {
        profundidad++;
        buffer.write(ch);
      } else if (ch == ')') {
        if (profundidad > 0) profundidad--;
        buffer.write(ch);
      } else if (profundidad == 0 &&
          (ch == ',' || ch == ';' || ch == '|' || ch == '\n' || ch == '\r')) {
        final segmento = buffer.toString().trim();
        if (segmento.isNotEmpty) tokens.add(segmento);
        buffer.clear();
      } else {
        buffer.write(ch);
      }
    }
    final ultimo = buffer.toString().trim();
    if (ultimo.isNotEmpty) tokens.add(ultimo);
    return tokens;
  }

  ({double cantidad, String nombre}) _parsearCantidadYNombre(String token) {
    final limpio = token.trim();
    final prefijo = _prefijoCantidadRegex.firstMatch(limpio);
    if (prefijo != null) {
      final qty = _parseNumero(prefijo.group(1) ?? '');
      final nombre = (prefijo.group(2) ?? '').trim();
      if (qty != null && qty > 0 && nombre.isNotEmpty) {
        return (cantidad: qty, nombre: nombre);
      }
    }

    final sufijo = _sufijoCantidadRegex.firstMatch(limpio);
    if (sufijo != null) {
      final nombre = (sufijo.group(1) ?? '').trim();
      final qty = _parseNumero(sufijo.group(2) ?? '');
      if (qty != null && qty > 0 && nombre.isNotEmpty) {
        return (cantidad: qty, nombre: nombre);
      }
    }

    return (cantidad: 1.0, nombre: limpio);
  }

  CatalogoProductoImport? _resolverProductoCatalogo({
    required String nombre,
    required Map<String, CatalogoProductoImport> indiceCatalogo,
  }) {
    final norm = normalizarNombre(nombre);
    if (norm.isEmpty) return null;

    final directo = indiceCatalogo[norm];
    if (directo != null) return directo;

    final aliasKey = _aliasProductoNormalizado[norm];
    if (aliasKey != null && indiceCatalogo.containsKey(aliasKey)) {
      return indiceCatalogo[aliasKey];
    }

    // Intentar quitando "de " o sufijos entre paréntesis
    final sinDe = norm
        .replaceAll(RegExp(r'\bde\s+'), '')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    if (indiceCatalogo.containsKey(sinDe)) {
      return indiceCatalogo[sinDe];
    }
    final aliasSinDe = _aliasProductoNormalizado[sinDe];
    if (aliasSinDe != null && indiceCatalogo.containsKey(aliasSinDe)) {
      return indiceCatalogo[aliasSinDe];
    }

    final sinParentesis = norm
        .replaceAll(RegExp(r'\s*\([^)]*\)'), '')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    if (sinParentesis.isNotEmpty) {
      if (indiceCatalogo.containsKey(sinParentesis)) {
        return indiceCatalogo[sinParentesis];
      }
      final aliasSinParen = _aliasProductoNormalizado[sinParentesis];
      if (aliasSinParen != null && indiceCatalogo.containsKey(aliasSinParen)) {
        return indiceCatalogo[aliasSinParen];
      }
    }

    return null;
  }

  String _resolverCanalCodigo({
    required String cliente,
    required String mesero,
    required String cajero,
    required String metodoPago,
    required String metodosPagoRaw,
    required List<CajaItemParseado> items,
  }) {
    final clienteUpper = normalizarNombre(cliente).toUpperCase();
    final meseroUpper = normalizarNombre(mesero).toUpperCase();
    final cajeroUpper = normalizarNombre(cajero).toUpperCase();
    final metodoUpper = normalizarNombre(metodosPagoRaw).toUpperCase();

    if (clienteUpper.contains('PELUCHE') ||
        clienteUpper.contains('T_PELUCHE')) {
      return 'T_PELUCHE';
    }

    if (clienteUpper.contains('T_TRABAJADORES') ||
        clienteUpper.contains('TRABAJADOR')) {
      return 'T_TRABAJADORES';
    }

    final esCredito =
        metodoPago == 'CREDITO' ||
        (metodoUpper.contains('CREDITO') && !metodoUpper.contains('TARJETA'));
    if (esCredito && _esPersonal(clienteUpper, meseroUpper, cajeroUpper)) {
      return 'T_TRABAJADORES';
    }

    if (clienteUpper.contains('DESCOLCHE') ||
        clienteUpper.contains('DESCORCHE') ||
        (items.isNotEmpty &&
            items.every((item) {
              final nombre = normalizarNombre(
                item.productoNombre ?? item.nombreBuscado,
              ).toUpperCase();
              return nombre.contains('DESCOLCHE') ||
                  nombre.contains('DESCORCHE');
            }))) {
      return 'DESCOLCHE';
    }

    return 'VENTA_REGULAR';
  }

  bool _esPersonal(
    String clienteUpper,
    String meseroUpper,
    String cajeroUpper,
  ) {
    if (clienteUpper.isEmpty) return false;
    if (meseroUpper.isNotEmpty &&
        meseroUpper != 'CAJA' &&
        meseroUpper != 'MESERO/CAJERO' &&
        clienteUpper == meseroUpper) {
      return true;
    }
    if (cajeroUpper.isNotEmpty &&
        cajeroUpper != 'CAJA' &&
        clienteUpper == cajeroUpper) {
      return true;
    }

    final palabras = clienteUpper
        .split(RegExp(r'[^A-Z0-9]+'))
        .where((w) => w.isNotEmpty);
    for (final palabra in palabras) {
      if (_nombresPersonal.contains(palabra)) {
        return true;
      }
    }
    return false;
  }

  // ---------------------------------------------------------------------------
  // LECTORES CSV (RFC-4180) Y XLSX (archive + xml)
  // ---------------------------------------------------------------------------

  List<List<String>> _leerFilasCsvBytes(Uint8List bytes) {
    String texto;
    try {
      texto = utf8.decode(bytes);
    } on FormatException {
      texto = latin1.decode(bytes);
    }
    return _leerFilasCsvTexto(texto);
  }

  List<List<String>> _leerFilasCsvTexto(String contenido) {
    var texto = contenido;
    if (texto.startsWith('\uFEFF')) {
      texto = texto.substring(1);
    }
    if (texto.trim().isEmpty) return const <List<String>>[];

    final delimitador = _detectarDelimitadorCsv(texto);
    final filas = <List<String>>[];
    var filaActual = <String>[];
    final campo = StringBuffer();
    var enComillas = false;

    void cerrarCampo() {
      filaActual.add(campo.toString().trim());
      campo.clear();
    }

    void cerrarFila() {
      cerrarCampo();
      if (!_esFilaVacia(filaActual)) {
        filas.add(filaActual);
      }
      filaActual = <String>[];
    }

    for (var i = 0; i < texto.length; i++) {
      final ch = texto[i];
      if (enComillas) {
        if (ch == '"') {
          if (i + 1 < texto.length && texto[i + 1] == '"') {
            campo.write('"');
            i++;
          } else {
            enComillas = false;
          }
        } else {
          campo.write(ch);
        }
      } else {
        if (ch == '"' && campo.isEmpty) {
          enComillas = true;
        } else if (ch == delimitador) {
          cerrarCampo();
        } else if (ch == '\r') {
          if (i + 1 < texto.length && texto[i + 1] == '\n') {
            i++;
          }
          cerrarFila();
        } else if (ch == '\n') {
          cerrarFila();
        } else {
          campo.write(ch);
        }
      }
    }

    if (enComillas) {
      throw const FormatException('CSV inválido: comillas sin cerrar.');
    }

    if (campo.isNotEmpty || filaActual.isNotEmpty) {
      cerrarFila();
    }

    return filas;
  }

  String _detectarDelimitadorCsv(String texto) {
    var comas = 0;
    var puntoYComas = 0;
    var enComillas = false;

    for (var i = 0; i < texto.length; i++) {
      final ch = texto[i];
      if (ch == '"') {
        if (enComillas && i + 1 < texto.length && texto[i + 1] == '"') {
          i++;
        } else {
          enComillas = !enComillas;
        }
      } else if (!enComillas) {
        if (ch == '\n' || ch == '\r') {
          if (comas > 0 || puntoYComas > 0) break;
        } else if (ch == ',') {
          comas++;
        } else if (ch == ';') {
          puntoYComas++;
        }
      }
    }

    return (puntoYComas > 0 && comas == 0) ? ';' : ',';
  }

  List<List<String>> _leerFilasXlsx(Uint8List bytes) {
    final Archive archive;
    try {
      archive = ZipDecoder().decodeBytes(bytes);
    } catch (e) {
      throw FormatException('Archivo XLSX inválido o corrupto: $e');
    }

    final filesByPath = <String, ArchiveFile>{};
    for (final file in archive) {
      if (!file.isFile) continue;
      final normalizedPath = _normalizarRutaZip(file.name);
      filesByPath[normalizedPath] = file;
    }

    final sharedStrings = _leerSharedStringsXlsx(filesByPath);
    final dateStyles = _leerEstilosFechaXlsx(filesByPath);
    final sheetPath = _resolverPrimeraHojaXlsx(filesByPath);

    if (sheetPath == null || !filesByPath.containsKey(sheetPath)) {
      throw const FormatException(
        'No se encontró ninguna hoja de cálculo en el archivo XLSX.',
      );
    }

    final sheetXml = utf8.decode(filesByPath[sheetPath]!.content);
    final doc = XmlDocument.parse(sheetXml);

    final rows = <List<String>>[];
    int? fechaColIdx;

    final rowElements = doc.descendants.whereType<XmlElement>().where(
      (e) => e.name.local == 'row',
    );

    for (final rowEl in rowElements) {
      final cells = <int, String>{};
      var maxCol = -1;
      var sequentialCol = 0;

      for (final cellEl in rowEl.children.whereType<XmlElement>().where(
        (e) => e.name.local == 'c',
      )) {
        final ref = _attrLocal(cellEl, 'r');
        final colIdx = ref != null
            ? _columnaDesdeReferencia(ref)
            : sequentialCol;
        sequentialCol = colIdx + 1;
        if (colIdx > maxCol) maxCol = colIdx;

        final type = _attrLocal(cellEl, 't');
        final styleIdx = int.tryParse(_attrLocal(cellEl, 's') ?? '');
        final isDateCol = fechaColIdx != null && colIdx == fechaColIdx;
        final isDateStyle = styleIdx != null && dateStyles.contains(styleIdx);

        final value = _extraerValorCeldaXlsx(
          cellEl: cellEl,
          type: type,
          sharedStrings: sharedStrings,
          convertirSerialFecha: isDateStyle || isDateCol,
        );
        cells[colIdx] = value.trim();
      }

      if (maxCol < 0) continue;
      final rowValues = List<String>.generate(
        maxCol + 1,
        (idx) => cells[idx] ?? '',
      );
      if (_esFilaVacia(rowValues)) continue;

      if (fechaColIdx == null) {
        for (var idx = 0; idx < rowValues.length; idx++) {
          final h = _normalizarHeader(rowValues[idx]);
          if (h == 'fecha_hora' || h == 'fecha') {
            fechaColIdx = idx;
            break;
          }
        }
      }

      rows.add(rowValues);
    }

    return rows;
  }

  List<String> _leerSharedStringsXlsx(Map<String, ArchiveFile> filesByPath) {
    final file = filesByPath['xl/sharedstrings.xml'];
    if (file == null) return const <String>[];

    final xmlStr = utf8.decode(file.content);
    final doc = XmlDocument.parse(xmlStr);
    final strings = <String>[];

    for (final si in doc.descendants.whereType<XmlElement>().where(
      (e) => e.name.local == 'si',
    )) {
      final buffer = StringBuffer();
      for (final t in si.descendants.whereType<XmlElement>().where(
        (e) => e.name.local == 't',
      )) {
        buffer.write(t.innerText);
      }
      strings.add(buffer.toString());
    }
    return strings;
  }

  Set<int> _leerEstilosFechaXlsx(Map<String, ArchiveFile> filesByPath) {
    final file = filesByPath['xl/styles.xml'];
    if (file == null) return const <int>{};

    final xmlStr = utf8.decode(file.content);
    final doc = XmlDocument.parse(xmlStr);

    const builtInDateIds = <int>{
      14,
      15,
      16,
      17,
      18,
      19,
      20,
      21,
      22,
      45,
      46,
      47,
    };
    final customDateIds = <int>{};

    for (final numFmt in doc.descendants.whereType<XmlElement>().where(
      (e) => e.name.local == 'numFmt',
    )) {
      final id = int.tryParse(_attrLocal(numFmt, 'numFmtId') ?? '');
      final code = _attrLocal(numFmt, 'formatCode') ?? '';
      if (id != null && _esFormatoFechaExcel(code)) {
        customDateIds.add(id);
      }
    }

    final dateStyleIndices = <int>{};
    XmlElement? cellXfs;
    for (final el in doc.descendants.whereType<XmlElement>()) {
      if (el.name.local == 'cellXfs') {
        cellXfs = el;
        break;
      }
    }
    if (cellXfs == null) return dateStyleIndices;

    var index = 0;
    for (final xf in cellXfs.children.whereType<XmlElement>().where(
      (e) => e.name.local == 'xf',
    )) {
      final numFmtId = int.tryParse(_attrLocal(xf, 'numFmtId') ?? '');
      if (numFmtId != null &&
          (builtInDateIds.contains(numFmtId) ||
              customDateIds.contains(numFmtId))) {
        dateStyleIndices.add(index);
      }
      index++;
    }

    return dateStyleIndices;
  }

  bool _esFormatoFechaExcel(String formatCode) {
    final sinLiterales = formatCode
        .replaceAll(RegExp(r'"[^"]*"'), '')
        .replaceAll(RegExp(r'\[[^\]]*\]'), '')
        .toLowerCase();
    return sinLiterales.contains('yy') ||
        sinLiterales.contains('dd') ||
        (sinLiterales.contains('mm') &&
            (sinLiterales.contains('/') ||
                sinLiterales.contains('-') ||
                sinLiterales.contains(':')));
  }

  String? _resolverPrimeraHojaXlsx(Map<String, ArchiveFile> filesByPath) {
    final workbookFile = filesByPath['xl/workbook.xml'];
    final relsFile = filesByPath['xl/_rels/workbook.xml.rels'];

    if (workbookFile != null && relsFile != null) {
      final wbDoc = XmlDocument.parse(utf8.decode(workbookFile.content));
      final relsDoc = XmlDocument.parse(utf8.decode(relsFile.content));

      final relTargets = <String, String>{};
      for (final rel in relsDoc.descendants.whereType<XmlElement>().where(
        (e) => e.name.local == 'Relationship',
      )) {
        final id = _attrLocal(rel, 'Id');
        final target = _attrLocal(rel, 'Target');
        if (id != null && target != null) {
          relTargets[id] = target;
        }
      }

      for (final sheet in wbDoc.descendants.whereType<XmlElement>().where(
        (e) => e.name.local == 'sheet',
      )) {
        final rId = _attrLocal(sheet, 'id');
        if (rId != null && relTargets.containsKey(rId)) {
          final target = relTargets[rId]!;
          final resolved = _resolverRutaRelativaXl(target);
          if (filesByPath.containsKey(resolved)) {
            return resolved;
          }
        }
      }
    }

    if (filesByPath.containsKey('xl/worksheets/sheet1.xml')) {
      return 'xl/worksheets/sheet1.xml';
    }
    final sheetPaths =
        filesByPath.keys
            .where((p) => p.startsWith('xl/worksheets/') && p.endsWith('.xml'))
            .toList()
          ..sort();
    return sheetPaths.isEmpty ? null : sheetPaths.first;
  }

  String _resolverRutaRelativaXl(String target) {
    var limpio = target.trim().replaceAll('\\', '/');
    while (limpio.startsWith('/')) {
      limpio = limpio.substring(1);
    }
    if (limpio.startsWith('./')) {
      limpio = limpio.substring(2);
    }
    if (!limpio.toLowerCase().startsWith('xl/')) {
      limpio = 'xl/$limpio';
    }
    return limpio.toLowerCase();
  }

  String _normalizarRutaZip(String raw) {
    var limpio = raw.trim().replaceAll('\\', '/').toLowerCase();
    while (limpio.startsWith('/')) {
      limpio = limpio.substring(1);
    }
    return limpio;
  }

  String? _attrLocal(XmlElement element, String localName) {
    for (final attr in element.attributes) {
      if (attr.name.local == localName) {
        return attr.value;
      }
    }
    return null;
  }

  int _columnaDesdeReferencia(String ref) {
    final lettersMatch = RegExp(r'^([A-Za-z]+)').firstMatch(ref.trim());
    if (lettersMatch == null) return 0;
    final letters = lettersMatch.group(1)!.toUpperCase();
    var col = 0;
    for (var i = 0; i < letters.length; i++) {
      col = col * 26 + (letters.codeUnitAt(i) - 64);
    }
    return col - 1;
  }

  String _extraerValorCeldaXlsx({
    required XmlElement cellEl,
    required String? type,
    required List<String> sharedStrings,
    required bool convertirSerialFecha,
  }) {
    if (type == 'inlineStr') {
      final buffer = StringBuffer();
      for (final t in cellEl.descendants.whereType<XmlElement>().where(
        (e) => e.name.local == 't',
      )) {
        buffer.write(t.innerText);
      }
      return buffer.toString();
    }

    String? vText;
    for (final child in cellEl.children.whereType<XmlElement>()) {
      if (child.name.local == 'v') {
        vText = child.innerText;
        break;
      }
    }
    if (vText == null) return '';

    if (type == 's') {
      final idx = int.tryParse(vText.trim());
      if (idx != null && idx >= 0 && idx < sharedStrings.length) {
        return sharedStrings[idx];
      }
      return '';
    }
    if (type == 'b') {
      return vText.trim() == '1' ? 'TRUE' : 'FALSE';
    }
    if (type == 'str' || type == 'e') {
      return vText;
    }

    if (convertirSerialFecha) {
      final serial = double.tryParse(vText.trim());
      if (serial != null && serial >= 25569 && serial <= 73050) {
        final ms = (serial * 86400000).round();
        final dt = DateTime.utc(1899, 12, 30).add(Duration(milliseconds: ms));
        return '${dt.day.toString().padLeft(2, '0')}/'
            '${dt.month.toString().padLeft(2, '0')}/'
            '${dt.year.toString().padLeft(4, '0')} '
            '${dt.hour.toString().padLeft(2, '0')}:'
            '${dt.minute.toString().padLeft(2, '0')}:'
            '${dt.second.toString().padLeft(2, '0')}';
      }
    }

    return vText;
  }

  // ---------------------------------------------------------------------------
  // HELPERS DE TABLA Y NÚMEROS
  // ---------------------------------------------------------------------------

  int _buscarIndiceEncabezado(List<List<String>> filas) {
    for (var i = 0; i < filas.length && i < 10; i++) {
      final normCells = filas[i].map(_normalizarHeader).toSet();
      if (normCells.contains('numero_documento') ||
          normCells.contains('productos')) {
        return i;
      }
    }
    return 0;
  }

  String _normalizarHeader(String raw) {
    return normalizarNombre(raw)
        .replaceAll(RegExp(r'[^a-z0-9]+'), '_')
        .replaceAll(RegExp(r'^_+|_+$'), '');
  }

  Map<String, int> _mapearColumnas(List<String> headers) {
    final map = <String, int>{};
    for (var i = 0; i < headers.length; i++) {
      final h = headers[i];
      if (h.isEmpty) continue;
      if (h == 'numero_orden' || h == 'orden') {
        map['numero_orden'] = i;
      } else if (h == 'numero_documento' || h == 'documento' || h == 'ticket') {
        map['numero_documento'] = i;
      } else if (h == 'fecha_hora' || h == 'fecha') {
        map['fecha_hora'] = i;
      } else if (h == 'cliente') {
        map['cliente'] = i;
      } else if (h == 'cajero') {
        map['cajero'] = i;
      } else if (h == 'mesero') {
        map['mesero'] = i;
      } else if (h == 'productos' || h == 'producto' || h == 'items') {
        map['productos'] = i;
      } else if (h == 'subtotal') {
        map['subtotal'] = i;
      } else if (h == 'descuento') {
        map['descuento'] = i;
      } else if (h == 'total') {
        map['total'] = i;
      } else if (h == 'metodos_pago' ||
          h == 'metodo_pago' ||
          h == 'forma_pago') {
        map['metodos_pago'] = i;
      } else if (h == 'estado') {
        map['estado'] = i;
      }
    }
    return map;
  }

  String _celda(List<String> row, int? index) {
    if (index == null || index < 0 || index >= row.length) return '';
    return row[index].trim();
  }

  String _limpiarPlaceholder(String raw) {
    final limpio = raw.trim();
    final upper = limpio.toUpperCase();
    if (limpio.isEmpty ||
        limpio == '—' ||
        limpio == '–' ||
        limpio == '-' ||
        upper == 'N/A' ||
        upper == 'NA') {
      return '';
    }
    return limpio;
  }

  bool _esFilaVacia(List<String> row) {
    return row.every((cell) => cell.trim().isEmpty);
  }

  bool _esFilaTotales(List<String> row, Map<String, int> colMap) {
    final primeraNoVacia = row
        .map((c) => c.trim().toUpperCase())
        .firstWhere((c) => c.isNotEmpty, orElse: () => '');
    final orden = _celda(row, colMap['numero_orden']).toUpperCase();
    final doc = _celda(row, colMap['numero_documento']).toUpperCase();
    final fecha = _celda(row, colMap['fecha_hora']);
    if (orden == 'TOTALES' || orden == 'TOTAL') return true;
    if (primeraNoVacia == 'TOTALES' && doc.isEmpty && fecha.isEmpty) {
      return true;
    }
    return false;
  }

  double? _parseNumero(String raw) {
    var limpio = raw
        .trim()
        .replaceAll(RegExp(r'[\$€]|USD|BS', caseSensitive: false), '')
        .trim();
    if (limpio.isEmpty) return null;

    if (!_soloDigitosRegex.hasMatch(limpio)) {
      final tieneComa = limpio.contains(',');
      final tienePunto = limpio.contains('.');
      if (tieneComa && tienePunto) {
        if (limpio.lastIndexOf(',') > limpio.lastIndexOf('.')) {
          limpio = limpio.replaceAll('.', '').replaceAll(',', '.');
        } else {
          limpio = limpio.replaceAll(',', '');
        }
      } else if (tieneComa) {
        if (','.allMatches(limpio).length == 1) {
          limpio = limpio.replaceAll(',', '.');
        } else {
          limpio = limpio.replaceAll(',', '');
        }
      }
    }

    return double.tryParse(limpio);
  }

  static double _redondear2(double valor) =>
      double.parse(valor.toStringAsFixed(2));

  static double _redondear4(double valor) =>
      double.parse(valor.toStringAsFixed(4));
}

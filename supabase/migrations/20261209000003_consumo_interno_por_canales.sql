-- Validate the production contract before changing functions or constraints.
DO $preflight$
DECLARE
    v_missing_columns TEXT[];
    v_detail_rel OID;
    v_comandas_rel OID;
    v_detail_comanda_att SMALLINT;
    v_comandas_id_att SMALLINT;
    v_fk_count INTEGER;
BEGIN
    IF to_regclass('public.comandas') IS NULL
       OR to_regclass('public.detalle_comandas') IS NULL
       OR to_regclass('public.productos') IS NULL
       OR to_regclass('public.canales_origen') IS NULL
       OR to_regclass('public.insumos') IS NULL
       OR to_regclass('public.recetas') IS NULL
       OR to_regclass('public.movimientos_kardex') IS NULL
       OR to_regclass('public.sedes') IS NULL THEN
        RAISE EXCEPTION
            'Contrato incompleto: se requieren comandas, detalle_comandas, productos, canales_origen, insumos, recetas, movimientos_kardex y sedes';
    END IF;

    SELECT array_agg(
               format('public.%I.%I', required.table_name, required.column_name)
               ORDER BY required.table_name, required.column_name
           )
    INTO v_missing_columns
    FROM (
        VALUES
            ('comandas', 'id'),
            ('comandas', 'numero_ticket'),
            ('comandas', 'fecha'),
            ('comandas', 'cliente'),
            ('comandas', 'nombre_cliente'),
            ('comandas', 'canal_id'),
            ('comandas', 'sede_id'),
            ('comandas', 'metodo_pago'),
            ('comandas', 'subtotal'),
            ('comandas', 'descuento'),
            ('comandas', 'total'),
            ('comandas', 'precio_total'),
            ('comandas', 'estado'),
            ('comandas', 'mesero'),
            ('comandas', 'mesa'),
            ('comandas', 'ronda'),
            ('comandas', 'notas'),
            ('detalle_comandas', 'id'),
            ('detalle_comandas', 'comanda_id'),
            ('detalle_comandas', 'producto_id'),
            ('detalle_comandas', 'categoria_clasificada'),
            ('detalle_comandas', 'cantidad'),
            ('detalle_comandas', 'unidades_descontadas'),
            ('detalle_comandas', 'precio_unitario'),
            ('detalle_comandas', 'total'),
            ('detalle_comandas', 'total_linea'),
            ('productos', 'id'),
            ('productos', 'nombre'),
            ('productos', 'categoria'),
            ('productos', 'precio'),
            ('productos', 'activo'),
            ('productos', 'insumo_id'),
            ('productos', 'factor_unidades'),
            ('canales_origen', 'id'),
            ('canales_origen', 'codigo'),
            ('canales_origen', 'nombre'),
            ('canales_origen', 'es_cuenta_interna'),
            ('canales_origen', 'activo'),
            ('insumos', 'id'),
            ('insumos', 'stock_actual'),
            ('insumos', 'agotado'),
            ('insumos', 'updated_at'),
            ('recetas', 'producto_id'),
            ('recetas', 'insumo_id'),
            ('recetas', 'cantidad_descuento'),
            ('movimientos_kardex', 'insumo_id'),
            ('movimientos_kardex', 'tipo_movimiento'),
            ('movimientos_kardex', 'cantidad'),
            ('movimientos_kardex', 'destino'),
            ('movimientos_kardex', 'motivo'),
            ('movimientos_kardex', 'referencia_id'),
            ('movimientos_kardex', 'fecha'),
            ('sedes', 'id'),
            ('sedes', 'es_principal'),
            ('sedes', 'created_at')
    ) AS required(table_name, column_name)
    WHERE NOT EXISTS (
        SELECT 1
        FROM information_schema.columns AS actual
        WHERE actual.table_schema = 'public'
          AND actual.table_name = required.table_name
          AND actual.column_name = required.column_name
    );

    IF v_missing_columns IS NOT NULL THEN
        RAISE EXCEPTION 'Contrato incompleto; faltan columnas: %',
            array_to_string(v_missing_columns, ', ');
    END IF;

    v_detail_rel := 'public.detalle_comandas'::regclass;
    v_comandas_rel := 'public.comandas'::regclass;

    SELECT attnum
    INTO v_detail_comanda_att
    FROM pg_attribute
    WHERE attrelid = v_detail_rel
      AND attname = 'comanda_id'
      AND NOT attisdropped;

    SELECT attnum
    INTO v_comandas_id_att
    FROM pg_attribute
    WHERE attrelid = v_comandas_rel
      AND attname = 'id'
      AND NOT attisdropped;

    SELECT count(*)
    INTO v_fk_count
    FROM pg_constraint AS constraint_row
    WHERE constraint_row.conrelid = v_detail_rel
      AND constraint_row.contype = 'f'
      AND v_detail_comanda_att = ANY (constraint_row.conkey);

    IF v_fk_count <> 1
       OR NOT EXISTS (
            SELECT 1
            FROM pg_constraint AS constraint_row
            WHERE constraint_row.conrelid = v_detail_rel
              AND constraint_row.confrelid = v_comandas_rel
              AND constraint_row.contype = 'f'
              AND constraint_row.conkey = ARRAY[v_detail_comanda_att]::SMALLINT[]
              AND constraint_row.confkey = ARRAY[v_comandas_id_att]::SMALLINT[]
       ) THEN
        RAISE EXCEPTION
            'Contrato incompatible: detalle_comandas.comanda_id debe tener una única FK a comandas(id); no se modificó ninguna FK';
    END IF;
END;
$preflight$;

-- Extend the existing allowed movement set without replacing its prior values.
DO $movement_check$
DECLARE
    v_check_count INTEGER;
    v_check_name TEXT;
    v_check_expression TEXT;
BEGIN
    SELECT count(*)
    INTO v_check_count
    FROM pg_constraint AS constraint_row
    WHERE constraint_row.conrelid = 'public.movimientos_kardex'::regclass
      AND constraint_row.contype = 'c'
      AND position(
            'tipo_movimiento'
            IN pg_get_expr(constraint_row.conbin, constraint_row.conrelid)
          ) > 0;

    IF v_check_count > 1 THEN
        RAISE EXCEPTION
            'Hay más de un CHECK sobre movimientos_kardex.tipo_movimiento; requiere revisión manual';
    ELSIF v_check_count = 1 THEN
        SELECT constraint_row.conname,
               pg_get_expr(constraint_row.conbin, constraint_row.conrelid)
        INTO v_check_name, v_check_expression
        FROM pg_constraint AS constraint_row
        WHERE constraint_row.conrelid = 'public.movimientos_kardex'::regclass
          AND constraint_row.contype = 'c'
          AND position(
                'tipo_movimiento'
                IN pg_get_expr(constraint_row.conbin, constraint_row.conrelid)
              ) > 0;

        IF v_check_expression !~*
           '^[[:space:]]*\(*[[:space:]]*tipo_movimiento[[:space:]]*=[[:space:]]*ANY[[:space:]]*\(ARRAY\[' THEN
            RAISE EXCEPTION
                'El CHECK % de movimientos_kardex.tipo_movimiento no tiene el formato esperado; no se modificó',
                v_check_name;
        END IF;

        EXECUTE format(
            'ALTER TABLE public.movimientos_kardex DROP CONSTRAINT %I',
            v_check_name
        );
        EXECUTE format(
            'ALTER TABLE public.movimientos_kardex ADD CONSTRAINT %I CHECK ((%s) OR tipo_movimiento = %L)',
            v_check_name,
            v_check_expression,
            'CONSUMO_INTERNO'
        );
    END IF;
END;
$movement_check$;

CREATE OR REPLACE FUNCTION public.fn_descontar_insumos_por_comanda()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, pg_temp
AS $function$
DECLARE
    v_ticket TEXT;
    v_producto_nombre TEXT;
    v_canal_codigo TEXT;
    v_canal_nombre TEXT;
    v_es_cuenta_interna BOOLEAN;
    v_tipo_movimiento TEXT;
    v_motivo TEXT;
    v_descuento NUMERIC;
    v_receta RECORD;
BEGIN
    IF current_setting('kardexbar.skip_triggers', true) = 'true' THEN
        RETURN NEW;
    END IF;

    IF NEW.cantidad IS NULL
       OR NEW.cantidad <= 0
       OR NEW.cantidad::TEXT IN ('NaN', 'Infinity', '-Infinity') THEN
        RAISE EXCEPTION 'La cantidad del detalle debe ser finita y positiva';
    END IF;

    SELECT c.numero_ticket,
           ch.codigo,
           ch.nombre,
           ch.es_cuenta_interna,
           p.nombre
    INTO v_ticket,
         v_canal_codigo,
         v_canal_nombre,
         v_es_cuenta_interna,
         v_producto_nombre
    FROM public.comandas AS c
    LEFT JOIN public.canales_origen AS ch ON ch.id = c.canal_id
    JOIN public.productos AS p ON p.id = NEW.producto_id
    WHERE c.id = NEW.comanda_id;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'No se encontró la comanda o el producto del detalle';
    END IF;

    IF COALESCE(v_es_cuenta_interna, false)
       OR upper(btrim(COALESCE(v_canal_codigo, ''))) IN ('T_PELUCHE', 'T_TRABAJADORES') THEN
        v_tipo_movimiento := 'CONSUMO_INTERNO';
        v_motivo := format(
            'Consumo Interno (%s) - %s',
            COALESCE(NULLIF(btrim(v_canal_codigo), ''), v_canal_nombre),
            v_producto_nombre
        );
    ELSE
        v_tipo_movimiento := 'VENTA';
        v_motivo := format(
            'Despacho Comanda %s (%sx %s)',
            COALESCE(v_ticket, 'S/N'),
            NEW.cantidad,
            v_producto_nombre
        );
    END IF;

    FOR v_receta IN
        SELECT r.insumo_id,
               r.cantidad_descuento,
               i.stock_actual
        FROM public.recetas AS r
        JOIN public.insumos AS i ON i.id = r.insumo_id
        WHERE r.producto_id = NEW.producto_id
        ORDER BY r.insumo_id
        FOR UPDATE OF i
    LOOP
        v_descuento := round(NEW.cantidad * v_receta.cantidad_descuento, 2);

        IF v_descuento IS NULL
           OR v_descuento <= 0
           OR v_descuento::TEXT IN ('NaN', 'Infinity', '-Infinity') THEN
            RAISE EXCEPTION 'Cantidad de descuento inválida para el insumo %',
                v_receta.insumo_id;
        END IF;

        UPDATE public.insumos
        SET stock_actual = stock_actual - v_descuento,
            agotado = stock_actual - v_descuento <= 0,
            updated_at = timezone('utc', now())
        WHERE id = v_receta.insumo_id
          AND stock_actual >= v_descuento;

        IF NOT FOUND THEN
            RAISE EXCEPTION 'Stock insuficiente para el insumo %',
                v_receta.insumo_id;
        END IF;

        INSERT INTO public.movimientos_kardex (
            insumo_id,
            tipo_movimiento,
            cantidad,
            destino,
            motivo,
            referencia_id,
            fecha
        ) VALUES (
            v_receta.insumo_id,
            v_tipo_movimiento,
            v_descuento,
            'Barra Principal',
            v_motivo,
            NEW.comanda_id,
            timezone('utc', now())
        );
    END LOOP;

    RETURN NEW;
END;
$function$;

CREATE OR REPLACE FUNCTION public.fn_trg_procesar_detalle_comanda()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, pg_temp
AS $function$
DECLARE
    v_producto_nombre TEXT;
    v_categoria TEXT;
    v_precio NUMERIC;
    v_factor NUMERIC;
    v_insumo_id UUID;
    v_tiene_receta BOOLEAN;
    v_ticket TEXT;
    v_canal_codigo TEXT;
    v_canal_nombre TEXT;
    v_es_cuenta_interna BOOLEAN;
    v_tipo_movimiento TEXT;
    v_motivo TEXT;
    v_descuento NUMERIC;
BEGIN
    SELECT p.nombre,
           p.categoria::TEXT,
           p.precio,
           p.factor_unidades,
           p.insumo_id
    INTO v_producto_nombre,
         v_categoria,
         v_precio,
         v_factor,
         v_insumo_id
    FROM public.productos AS p
    WHERE p.id = NEW.producto_id;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Producto % no encontrado', NEW.producto_id;
    END IF;

    SELECT EXISTS (
        SELECT 1
        FROM public.recetas AS r
        WHERE r.producto_id = NEW.producto_id
    )
    INTO v_tiene_receta;

    v_factor := COALESCE(v_factor, 1);
    IF v_tiene_receta AND (
        v_factor <= 0
        OR v_factor::TEXT IN ('NaN', 'Infinity', '-Infinity')
    ) THEN
        v_factor := 1;
    END IF;
    IF NEW.precio_unitario IS NULL OR NEW.precio_unitario = 0 THEN
        NEW.precio_unitario := COALESCE(v_precio, 0);
    END IF;
    NEW.unidades_descontadas := round(NEW.cantidad * v_factor, 2);
    IF NEW.total_linea IS NULL OR NEW.total_linea = 0 THEN
        NEW.total_linea := round(NEW.cantidad * NEW.precio_unitario, 2);
    END IF;

    IF NEW.categoria_clasificada IS NULL OR NEW.categoria_clasificada = '' THEN
        NEW.categoria_clasificada := CASE
            WHEN lower(COALESCE(v_categoria, '')) LIKE '%coctel%'
              OR lower(COALESCE(v_categoria, '')) LIKE '%cóctel%' THEN 'Cocteles'
            WHEN lower(COALESCE(v_categoria, '')) LIKE '%jugo%'
              OR lower(COALESCE(v_categoria, '')) LIKE '%no_alcoholica%' THEN 'Jugos'
            WHEN lower(COALESCE(v_categoria, '')) LIKE '%cerv%' THEN 'Cervezas'
            ELSE 'Otros'
        END;
    END IF;
    IF NEW.total IS NULL OR NEW.total = 0 THEN
        NEW.total := NEW.total_linea;
    END IF;

    IF current_setting('kardexbar.skip_triggers', true) = 'true' THEN
        RETURN NEW;
    END IF;

    IF NEW.cantidad IS NULL
       OR NEW.cantidad <= 0
       OR NEW.cantidad::TEXT IN ('NaN', 'Infinity', '-Infinity') THEN
        RAISE EXCEPTION 'La cantidad del detalle debe ser finita y positiva';
    END IF;

    -- Recipe-backed products are consumed only by the AFTER trigger.
    IF v_tiene_receta THEN
        RETURN NEW;
    END IF;

    IF v_insumo_id IS NULL THEN
        RETURN NEW;
    END IF;
    IF v_factor <= 0 OR v_factor::TEXT IN ('NaN', 'Infinity', '-Infinity') THEN
        RAISE EXCEPTION 'El factor de unidades del producto % debe ser finito y positivo',
            NEW.producto_id;
    END IF;

    v_descuento := round(NEW.cantidad * v_factor, 2);
    IF v_descuento <= 0
       OR v_descuento::TEXT IN ('NaN', 'Infinity', '-Infinity') THEN
        RAISE EXCEPTION 'Cantidad de descuento inválida para el producto %',
            NEW.producto_id;
    END IF;

    SELECT c.numero_ticket,
           ch.codigo,
           ch.nombre,
           ch.es_cuenta_interna
    INTO v_ticket,
         v_canal_codigo,
         v_canal_nombre,
         v_es_cuenta_interna
    FROM public.comandas AS c
    LEFT JOIN public.canales_origen AS ch ON ch.id = c.canal_id
    WHERE c.id = NEW.comanda_id;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Comanda % no encontrada', NEW.comanda_id;
    END IF;

    IF COALESCE(v_es_cuenta_interna, false)
       OR upper(btrim(COALESCE(v_canal_codigo, ''))) IN ('T_PELUCHE', 'T_TRABAJADORES') THEN
        v_tipo_movimiento := 'CONSUMO_INTERNO';
        v_motivo := format(
            'Consumo Interno (%s) - %s',
            COALESCE(NULLIF(btrim(v_canal_codigo), ''), v_canal_nombre),
            v_producto_nombre
        );
    ELSE
        v_tipo_movimiento := 'VENTA';
        v_motivo := format(
            'Despacho Comanda %s (%sx %s)',
            COALESCE(v_ticket, 'S/N'),
            NEW.cantidad,
            v_producto_nombre
        );
    END IF;

    UPDATE public.insumos
    SET stock_actual = stock_actual - v_descuento,
        agotado = stock_actual - v_descuento <= 0,
        updated_at = timezone('utc', now())
    WHERE id = v_insumo_id
      AND stock_actual >= v_descuento;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Stock insuficiente para el insumo %',
            v_insumo_id;
    END IF;

    INSERT INTO public.movimientos_kardex (
        insumo_id,
        tipo_movimiento,
        cantidad,
        destino,
        motivo,
        referencia_id,
        fecha
    ) VALUES (
        v_insumo_id,
        v_tipo_movimiento,
        v_descuento,
        'Barra Principal',
        v_motivo,
        NEW.comanda_id,
        timezone('utc', now())
    );

    RETURN NEW;
END;
$function$;

DROP TRIGGER IF EXISTS trg_procesar_detalle_comanda
    ON public.detalle_comandas;
CREATE TRIGGER trg_procesar_detalle_comanda
BEFORE INSERT ON public.detalle_comandas
FOR EACH ROW
EXECUTE FUNCTION public.fn_trg_procesar_detalle_comanda();

DROP TRIGGER IF EXISTS trg_descontar_insumos_por_comanda
    ON public.detalle_comandas;
CREATE TRIGGER trg_descontar_insumos_por_comanda
AFTER INSERT ON public.detalle_comandas
FOR EACH ROW
EXECUTE FUNCTION public.fn_descontar_insumos_por_comanda();

CREATE OR REPLACE FUNCTION public.registrar_consumo_interno(
    p_tipo_consumo TEXT,
    p_responsable TEXT,
    p_producto_id UUID,
    p_cantidad NUMERIC,
    p_fecha DATE DEFAULT CURRENT_DATE,
    p_observaciones TEXT DEFAULT NULL
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, pg_temp
AS $function$
DECLARE
    v_tipo TEXT := upper(btrim(COALESCE(p_tipo_consumo, '')));
    v_canal_codigo TEXT;
    v_canal_id UUID;
    v_responsable TEXT := NULLIF(btrim(COALESCE(p_responsable, '')), '');
    v_observaciones TEXT := NULLIF(btrim(COALESCE(p_observaciones, '')), '');
    v_sede_id UUID;
    v_producto RECORD;
    v_categoria_clasificada TEXT;
    v_tiene_receta BOOLEAN;
    v_factor NUMERIC;
    v_total NUMERIC;
    v_comanda_id UUID;
    v_numero_ticket TEXT;
    v_dia_semana TEXT;
BEGIN
    IF auth.uid() IS NULL
       AND current_user NOT IN ('postgres', 'supabase_admin', 'service_role')
       AND COALESCE(current_setting('request.jwt.claim.role', true), '') <> 'service_role' THEN
        RAISE EXCEPTION 'Sesión autenticada requerida para registrar consumo interno';
    END IF;

    IF v_responsable IS NULL THEN
        RAISE EXCEPTION 'El responsable del consumo es obligatorio';
    END IF;
    IF p_fecha IS NULL THEN
        RAISE EXCEPTION 'La fecha del consumo es obligatoria';
    END IF;
    IF p_cantidad IS NULL
       OR p_cantidad <= 0
       OR p_cantidad::TEXT IN ('NaN', 'Infinity', '-Infinity') THEN
        RAISE EXCEPTION 'La cantidad debe ser finita y mayor a cero';
    END IF;
    IF p_cantidad <> round(p_cantidad, 2) THEN
        RAISE EXCEPTION 'La cantidad debe tener como máximo dos decimales';
    END IF;
    IF p_producto_id IS NULL THEN
        RAISE EXCEPTION 'El producto es obligatorio';
    END IF;

    v_canal_codigo := CASE
        WHEN v_tipo IN ('DUENO', 'CONSUMO_DUENO') THEN 'T_PELUCHE'
        WHEN v_tipo IN ('TRABAJADORES', 'TRABAJADOR', 'CONSUMO_TRABAJADOR', 'CONSUMO_TRABAJADORES')
            THEN 'T_TRABAJADORES'
        ELSE NULL
    END;
    IF v_canal_codigo IS NULL THEN
        RAISE EXCEPTION 'Tipo de consumo no válido. Use DUENO o TRABAJADORES';
    END IF;

    SELECT ch.id
    INTO v_canal_id
    FROM public.canales_origen AS ch
    WHERE upper(btrim(ch.codigo)) = v_canal_codigo
      AND ch.activo = true;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'No existe un canal interno activo con código %',
            v_canal_codigo;
    END IF;

    SELECT p.id,
           p.nombre,
           p.categoria::TEXT AS categoria,
           p.precio,
           p.insumo_id,
           p.factor_unidades
    INTO v_producto
    FROM public.productos AS p
    WHERE p.id = p_producto_id
      AND p.activo = true
    FOR SHARE;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'Producto activo % no encontrado', p_producto_id;
    END IF;
    IF v_producto.precio IS NULL OR v_producto.precio < 0 THEN
        RAISE EXCEPTION 'El precio del producto debe ser válido y no negativo';
    END IF;

    SELECT EXISTS (
        SELECT 1
        FROM public.recetas AS r
        WHERE r.producto_id = v_producto.id
    )
    INTO v_tiene_receta;

    v_factor := COALESCE(v_producto.factor_unidades, 1);
    IF NOT v_tiene_receta
       AND (v_producto.insumo_id IS NULL
            OR v_factor <= 0
            OR v_factor::TEXT IN ('NaN', 'Infinity', '-Infinity')) THEN
        RAISE EXCEPTION
            'El producto debe tener receta o insumo vinculado con factor_unidades positivo';
    END IF;
    IF v_tiene_receta AND (v_factor <= 0 OR v_factor::TEXT IN ('NaN', 'Infinity', '-Infinity')) THEN
        v_factor := 1;
    END IF;

    v_total := round(v_producto.precio * p_cantidad, 2);
    IF v_total::TEXT IN ('NaN', 'Infinity', '-Infinity') THEN
        RAISE EXCEPTION 'El total calculado debe ser finito';
    END IF;

    SELECT s.id
    INTO v_sede_id
    FROM public.sedes AS s
    WHERE s.es_principal = true
    ORDER BY s.created_at
    LIMIT 1;
    IF v_sede_id IS NULL THEN
        RAISE EXCEPTION 'No hay una sede principal configurada';
    END IF;

    v_numero_ticket := 'CI-' || to_char(p_fecha, 'YYYYMMDD') || '-' ||
        replace(gen_random_uuid()::TEXT, '-', '');
    v_dia_semana := CASE extract(ISODOW FROM p_fecha)
        WHEN 1 THEN 'Lunes'
        WHEN 2 THEN 'Martes'
        WHEN 3 THEN 'Miércoles'
        WHEN 4 THEN 'Jueves'
        WHEN 5 THEN 'Viernes'
        WHEN 6 THEN 'Sábado'
        WHEN 7 THEN 'Domingo'
    END;

    INSERT INTO public.comandas (
        numero_ticket,
        fecha,
        dia_semana,
        cliente,
        nombre_cliente,
        mesero,
        sede_id,
        canal_id,
        metodo_pago,
        subtotal,
        descuento,
        total,
        precio_total,
        estado,
        mesa,
        ronda,
        notas
    ) VALUES (
        v_numero_ticket,
        p_fecha,
        v_dia_semana,
        v_responsable,
        v_responsable,
        'CONSUMO INTERNO',
        v_sede_id,
        v_canal_id,
        'OTRO',
        v_total,
        0,
        v_total,
        v_total,
        'CERRADA',
        'BARRA',
        1,
        v_observaciones
    )
    RETURNING id INTO v_comanda_id;

    v_categoria_clasificada := CASE
        WHEN lower(COALESCE(v_producto.categoria, '')) LIKE '%coctel%'
          OR lower(COALESCE(v_producto.categoria, '')) LIKE '%cóctel%' THEN 'Cocteles'
        WHEN lower(COALESCE(v_producto.categoria, '')) LIKE '%jugo%'
          OR lower(COALESCE(v_producto.categoria, '')) LIKE '%no_alcoholica%' THEN 'Jugos'
        WHEN lower(COALESCE(v_producto.categoria, '')) LIKE '%cerv%' THEN 'Cervezas'
        ELSE 'Otros'
    END;

    INSERT INTO public.detalle_comandas (
        comanda_id,
        producto_id,
        categoria_clasificada,
        cantidad,
        unidades_descontadas,
        precio_unitario,
        total,
        total_linea
    ) VALUES (
        v_comanda_id,
        v_producto.id,
        v_categoria_clasificada,
        p_cantidad,
        round(p_cantidad * v_factor, 2),
        v_producto.precio,
        v_total,
        v_total
    );

    RETURN jsonb_build_object(
        'success', true,
        'comanda_id', v_comanda_id,
        'numero_ticket', v_numero_ticket,
        'canal_codigo', v_canal_codigo,
        'producto_id', v_producto.id,
        'cantidad', p_cantidad,
        'total', v_total
    );
END;
$function$;

REVOKE ALL ON FUNCTION public.registrar_consumo_interno(
    TEXT, TEXT, UUID, NUMERIC, DATE, TEXT
) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.registrar_consumo_interno(
    TEXT, TEXT, UUID, NUMERIC, DATE, TEXT
) TO authenticated, service_role;

DROP FUNCTION IF EXISTS public.registrar_consumo_interno(
    UUID, UUID, NUMERIC, TEXT, TEXT, TEXT
);
DROP FUNCTION IF EXISTS public.registrar_consumo_producto_barra(
    UUID, UUID, NUMERIC, TEXT, TEXT, TEXT
);

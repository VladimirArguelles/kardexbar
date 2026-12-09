-- ==============================================================================
-- MIGRACIÓN: IMPORTADOR DE VENTAS DE CAJA Y REGISTRO DE DIFERENCIAS
-- Archivo: supabase/migrations/20261207000003_importador_caja_y_diferencias.sql
-- ==============================================================================

-- ------------------------------------------------------------------------------
-- 1. PRODUCTO FALTANTE EN CATÁLOGO: Agua nevada 1.5L (idempotente)
-- ------------------------------------------------------------------------------
INSERT INTO public.productos (
    codigo,
    nombre,
    categoria,
    unidad_medida,
    costo_unitario,
    es_inventariable,
    stock_actual,
    stock_minimo,
    activo,
    precio,
    factor_unidades
)
SELECT
    'PROD-AGUA-NEVADA-15L',
    'Agua nevada 1.5L',
    'Otros',
    'UND',
    0.0000,
    false,
    0.00,
    0.00,
    true,
    1.80,
    1
WHERE NOT EXISTS (
    SELECT 1
    FROM public.productos
    WHERE LOWER(TRIM(nombre)) = 'agua nevada 1.5l'
       OR codigo = 'PROD-AGUA-NEVADA-15L'
)
ON CONFLICT (nombre) DO NOTHING;

-- ------------------------------------------------------------------------------
-- 2. ÍNDICE ÚNICO PARCIAL PARA PREVENTIR DUPLICADOS DE TICKETS POS
-- ------------------------------------------------------------------------------
CREATE UNIQUE INDEX IF NOT EXISTS uq_comandas_pos_numero_ticket
    ON public.comandas (numero_ticket)
    WHERE numero_ticket LIKE 'POS-%';

-- ------------------------------------------------------------------------------
-- 3. PARCHE TRIGGER HEREDADO EN detalle_comandas: respetar kardexbar.skip_triggers
-- ------------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.fn_descontar_insumos_por_comanda()
RETURNS TRIGGER
LANGUAGE plpgsql
SET search_path = public, pg_temp
AS $function$
DECLARE
    rec RECORD;
    v_descuento NUMERIC(12, 2);
    v_ticket TEXT;
    v_producto_nombre TEXT;
BEGIN
    IF current_setting('kardexbar.skip_triggers', true) = 'true' THEN
        RETURN NEW;
    END IF;

    SELECT numero_ticket_caja INTO v_ticket FROM public.ventas_comandas WHERE id = NEW.comanda_id;
    SELECT nombre INTO v_producto_nombre FROM public.productos WHERE id = NEW.producto_id;

    FOR rec IN
        SELECT insumo_id, cantidad_descuento
        FROM public.recetas
        WHERE producto_id = NEW.producto_id
    LOOP
        v_descuento := ROUND(NEW.cantidad * rec.cantidad_descuento, 2);

        UPDATE public.insumos
        SET stock_actual = GREATEST(stock_actual - v_descuento, 0.00),
            agotado = CASE WHEN (stock_actual - v_descuento) <= 0.00 THEN true ELSE agotado END,
            updated_at = timezone('utc'::text, now())
        WHERE id = rec.insumo_id;

        INSERT INTO public.movimientos_kardex (
            insumo_id,
            tipo_movimiento,
            cantidad,
            motivo,
            destino,
            fecha,
            referencia_comanda_id
        ) VALUES (
            rec.insumo_id,
            'VENTA',
            v_descuento,
            'Despacho Comanda ' || COALESCE(v_ticket, 'S/N') || ' (' || NEW.cantidad || 'x ' || COALESCE(v_producto_nombre, 'Item') || ')',
            'Barra Principal',
            timezone('utc'::text, now()),
            NEW.comanda_id
        );
    END LOOP;

    RETURN NEW;
END;
$function$;

-- ------------------------------------------------------------------------------
-- 4. RPC ATÓMICA: public.importar_ventas_caja
-- ------------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.importar_ventas_caja(
    p_nombre_archivo TEXT DEFAULT NULL,
    p_ventas_json JSONB DEFAULT '[]'::jsonb
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
DECLARE
    v_sede_principal_id UUID;
    v_canal_regular_id UUID;
    v_canal_id UUID;
    v_origen_archivo TEXT := COALESCE(NULLIF(TRIM(COALESCE(p_nombre_archivo, '')), ''), 'IMPORTADOR_CAJA_POS');

    v_total_recibidas INT := 0;
    v_importadas INT := 0;
    v_omitidas_duplicadas INT := 0;
    v_monto_importado NUMERIC(12, 2) := 0.00;
    v_tickets_importados JSONB := '[]'::jsonb;
    v_tickets_omitidos JSONB := '[]'::jsonb;

    v_venta_elem JSONB;
    v_item_elem JSONB;
    v_numero_ticket TEXT;
    v_fecha_raw TEXT;
    v_fecha DATE;
    v_dia_semana TEXT;
    v_created_at_raw TEXT;
    v_created_at TIMESTAMPTZ;
    v_cliente TEXT;
    v_mesero TEXT;
    v_canal_codigo TEXT;
    v_metodo_pago TEXT;
    v_notas TEXT;
    v_subtotal NUMERIC(12, 2);
    v_descuento NUMERIC(12, 2);
    v_total NUMERIC(12, 2);
    v_ya_existe BOOLEAN;
    v_comanda_id UUID;

    v_prod_id UUID;
    v_prod RECORD;
    v_item_cant NUMERIC(10, 2);
    v_item_pu NUMERIC(12, 4);
    v_item_total NUMERIC(12, 2);
    v_unidades_desc NUMERIC(12, 2);
    v_cat_clasificada TEXT;
BEGIN
    -- 1. Validar sesión autenticada (o service_role/postgres)
    IF auth.uid() IS NULL
       AND current_user NOT IN ('postgres', 'supabase_admin', 'service_role')
       AND COALESCE(current_setting('request.jwt.claim.role', true), '') <> 'service_role' THEN
        RAISE EXCEPTION 'Sesión autenticada requerida para importar ventas de caja';
    END IF;

    -- 2. Validar arreglo JSON no vacío
    IF p_ventas_json IS NULL
       OR jsonb_typeof(p_ventas_json) <> 'array'
       OR jsonb_array_length(p_ventas_json) = 0 THEN
        RAISE EXCEPTION 'Debe proporcionar un arreglo JSON no vacío de ventas para importar';
    END IF;

    v_total_recibidas := jsonb_array_length(p_ventas_json);

    -- 3. Serializar importaciones concurrentes y omitir trigger heredado de insumos
    PERFORM pg_advisory_xact_lock(hashtext('importar_ventas_caja'));
    PERFORM set_config('kardexbar.skip_triggers', 'true', true);

    -- 4. Resolver sede principal y canal regular por defecto
    SELECT id
    INTO v_sede_principal_id
    FROM public.sedes
    WHERE es_principal = true
    ORDER BY created_at ASC
    LIMIT 1;

    IF v_sede_principal_id IS NULL THEN
        RAISE EXCEPTION 'No se encontró la sede principal configurada en public.sedes';
    END IF;

    SELECT id
    INTO v_canal_regular_id
    FROM public.canales_origen
    WHERE UPPER(TRIM(codigo)) IN ('VENTA_REGULAR', 'REGULAR')
    ORDER BY
        CASE WHEN UPPER(TRIM(codigo)) = 'VENTA_REGULAR' THEN 0 ELSE 1 END,
        created_at ASC
    LIMIT 1;

    -- 5. Procesar atómicamente cada venta del lote
    FOR v_venta_elem IN SELECT * FROM jsonb_array_elements(p_ventas_json)
    LOOP
        v_numero_ticket := NULLIF(TRIM(COALESCE(v_venta_elem->>'numero_ticket', '')), '');
        IF v_numero_ticket IS NULL THEN
            RAISE EXCEPTION 'Todas las ventas deben incluir numero_ticket no vacío';
        END IF;

        v_fecha_raw := NULLIF(TRIM(COALESCE(v_venta_elem->>'fecha', '')), '');
        IF v_fecha_raw IS NULL THEN
            RAISE EXCEPTION 'La fecha de la venta "%" es obligatoria', v_numero_ticket;
        END IF;

        BEGIN
            v_fecha := v_fecha_raw::DATE;
        EXCEPTION
            WHEN OTHERS THEN
                RAISE EXCEPTION 'Fecha inválida "%" en la venta "%"', v_fecha_raw, v_numero_ticket;
        END;

        IF NULLIF(TRIM(COALESCE(v_venta_elem->>'total', '')), '') IS NULL
           OR (v_venta_elem->>'total') IN ('NaN', 'Infinity', '-Infinity') THEN
            RAISE EXCEPTION 'El monto total de la venta "%" es obligatorio y finito', v_numero_ticket;
        END IF;

        IF COALESCE(v_venta_elem->>'subtotal', '0') IN ('NaN', 'Infinity', '-Infinity')
           OR COALESCE(v_venta_elem->>'descuento', '0') IN ('NaN', 'Infinity', '-Infinity') THEN
            RAISE EXCEPTION 'Subtotal y descuento de la venta "%" deben ser números finitos', v_numero_ticket;
        END IF;

        v_total := ROUND((v_venta_elem->>'total')::NUMERIC, 2);
        v_subtotal := ROUND(COALESCE(NULLIF(TRIM(COALESCE(v_venta_elem->>'subtotal', '')), '')::NUMERIC, v_total), 2);
        v_descuento := ROUND(COALESCE(NULLIF(TRIM(COALESCE(v_venta_elem->>'descuento', '')), '')::NUMERIC, 0.00), 2);

        IF v_total < 0 OR v_subtotal < 0 OR v_descuento < 0 THEN
            RAISE EXCEPTION 'Los montos total, subtotal y descuento de "%" no pueden ser negativos', v_numero_ticket;
        END IF;

        IF v_venta_elem->'items' IS NULL
           OR jsonb_typeof(v_venta_elem->'items') <> 'array'
           OR jsonb_array_length(v_venta_elem->'items') = 0 THEN
            RAISE EXCEPTION 'La venta "%" debe contener al menos un ítem', v_numero_ticket;
        END IF;

        -- Idempotencia por numero_ticket
        SELECT EXISTS (
            SELECT 1
            FROM public.comandas
            WHERE numero_ticket = v_numero_ticket
        )
        INTO v_ya_existe;

        IF v_ya_existe THEN
            v_omitidas_duplicadas := v_omitidas_duplicadas + 1;
            v_tickets_omitidos := v_tickets_omitidos || to_jsonb(v_numero_ticket);
            CONTINUE;
        END IF;

        -- Resolver canal en public.canales_origen
        v_canal_codigo := UPPER(TRIM(COALESCE(v_venta_elem->>'canal_codigo', 'VENTA_REGULAR')));
        SELECT id
        INTO v_canal_id
        FROM public.canales_origen
        WHERE UPPER(TRIM(codigo)) = v_canal_codigo
           OR (v_canal_codigo IN ('VENTA_REGULAR', 'REGULAR') AND UPPER(TRIM(codigo)) IN ('VENTA_REGULAR', 'REGULAR'))
           OR (v_canal_codigo IN ('DESCOLCHE', 'DESCORCHE') AND UPPER(TRIM(codigo)) IN ('DESCOLCHE', 'DESCORCHE'))
           OR (
               v_canal_codigo IN ('CUMPLEANEROS', 'CUMPLEANOS', 'CUMPLEAÑEROS', 'CUMPLEAÑOS')
               AND UPPER(TRIM(codigo)) IN ('CUMPLEANEROS', 'CUMPLEANOS', 'CUMPLEAÑEROS', 'CUMPLEAÑOS')
           )
        ORDER BY
            CASE WHEN UPPER(TRIM(codigo)) = v_canal_codigo THEN 0 ELSE 1 END,
            created_at ASC
        LIMIT 1;

        v_canal_id := COALESCE(v_canal_id, v_canal_regular_id);

        v_cliente := COALESCE(NULLIF(TRIM(COALESCE(v_venta_elem->>'cliente', '')), ''), 'CLIENTE BARRA');
        v_mesero := COALESCE(
            NULLIF(TRIM(COALESCE(v_venta_elem->>'mesero', '')), ''),
            NULLIF(TRIM(COALESCE(v_venta_elem->>'cajero', '')), ''),
            'CAJA'
        );
        v_metodo_pago := COALESCE(NULLIF(TRIM(COALESCE(v_venta_elem->>'metodo_pago', '')), ''), 'OTRO');
        v_notas := NULLIF(TRIM(COALESCE(v_venta_elem->>'notas', '')), '');

        v_dia_semana := COALESCE(
            NULLIF(TRIM(COALESCE(v_venta_elem->>'dia_semana', '')), ''),
            CASE EXTRACT(ISODOW FROM v_fecha)
                WHEN 1 THEN 'Lunes'
                WHEN 2 THEN 'Martes'
                WHEN 3 THEN 'Miércoles'
                WHEN 4 THEN 'Jueves'
                WHEN 5 THEN 'Viernes'
                WHEN 6 THEN 'Sábado'
                WHEN 7 THEN 'Domingo'
            END
        );

        v_created_at_raw := NULLIF(TRIM(COALESCE(v_venta_elem->>'created_at', '')), '');
        IF v_created_at_raw IS NOT NULL THEN
            BEGIN
                v_created_at := v_created_at_raw::TIMESTAMPTZ;
            EXCEPTION
                WHEN OTHERS THEN
                    RAISE EXCEPTION 'created_at inválido "%" en la venta "%"',
                        v_created_at_raw, v_numero_ticket;
            END;
        ELSE
            v_created_at := (v_fecha::timestamp AT TIME ZONE 'America/Caracas');
        END IF;

        INSERT INTO public.comandas (
            numero_ticket,
            fecha,
            dia_semana,
            created_at,
            cliente,
            nombre_cliente,
            mesero,
            sede_id,
            canal_id,
            origen_excel_raw,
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
            v_fecha,
            v_dia_semana,
            v_created_at,
            v_cliente,
            v_cliente,
            v_mesero,
            v_sede_principal_id,
            v_canal_id,
            v_origen_archivo,
            v_metodo_pago,
            v_subtotal,
            v_descuento,
            v_total,
            v_total,
            'CERRADA',
            'BARRA',
            1,
            v_notas
        )
        RETURNING id INTO v_comanda_id;

        -- Insertar cada ítem en public.detalle_comandas
        FOR v_item_elem IN SELECT * FROM jsonb_array_elements(v_venta_elem->'items')
        LOOP
            IF NULLIF(TRIM(COALESCE(v_item_elem->>'producto_id', '')), '') IS NULL THEN
                RAISE EXCEPTION 'Falta producto_id en un ítem del ticket "%"', v_numero_ticket;
            END IF;

            BEGIN
                v_prod_id := (v_item_elem->>'producto_id')::UUID;
            EXCEPTION
                WHEN OTHERS THEN
                    RAISE EXCEPTION 'producto_id inválido "%" en el ticket "%"',
                        v_item_elem->>'producto_id', v_numero_ticket;
            END;

            SELECT id, nombre, categoria, factor_unidades
            INTO v_prod
            FROM public.productos
            WHERE id = v_prod_id;

            IF NOT FOUND THEN
                RAISE EXCEPTION 'El producto % del ticket "%" no existe en public.productos',
                    v_prod_id, v_numero_ticket;
            END IF;

            IF NULLIF(TRIM(COALESCE(v_item_elem->>'cantidad', '')), '') IS NULL
               OR NULLIF(TRIM(COALESCE(v_item_elem->>'precio_unitario', '')), '') IS NULL
               OR NULLIF(TRIM(COALESCE(v_item_elem->>'total_linea', '')), '') IS NULL THEN
                RAISE EXCEPTION 'Cantidad, precio_unitario y total_linea son obligatorios para "%" en "%"',
                    v_prod.nombre, v_numero_ticket;
            END IF;

            IF (v_item_elem->>'cantidad') IN ('NaN', 'Infinity', '-Infinity')
               OR (v_item_elem->>'precio_unitario') IN ('NaN', 'Infinity', '-Infinity')
               OR (v_item_elem->>'total_linea') IN ('NaN', 'Infinity', '-Infinity') THEN
                RAISE EXCEPTION 'Los valores numéricos del ítem "%" en "%" deben ser finitos',
                    v_prod.nombre, v_numero_ticket;
            END IF;

            v_item_cant := ROUND((v_item_elem->>'cantidad')::NUMERIC, 2);
            v_item_pu := ROUND((v_item_elem->>'precio_unitario')::NUMERIC, 4);
            v_item_total := ROUND((v_item_elem->>'total_linea')::NUMERIC, 2);

            IF v_item_cant <= 0 THEN
                RAISE EXCEPTION 'La cantidad del ítem "%" en "%" debe ser mayor a 0',
                    v_prod.nombre, v_numero_ticket;
            END IF;

            IF v_item_pu < 0 OR v_item_total < 0 THEN
                RAISE EXCEPTION 'El precio unitario y total de línea de "%" en "%" no pueden ser negativos',
                    v_prod.nombre, v_numero_ticket;
            END IF;

            v_unidades_desc := ROUND((v_item_cant * COALESCE(v_prod.factor_unidades, 1))::NUMERIC, 2);

            v_cat_clasificada := CASE
                WHEN LOWER(COALESCE(v_prod.categoria, '')) LIKE '%coctel%'
                  OR LOWER(COALESCE(v_prod.categoria, '')) LIKE '%cóctel%' THEN 'Cocteles'
                WHEN LOWER(COALESCE(v_prod.categoria, '')) LIKE '%jugo%'
                  OR LOWER(COALESCE(v_prod.categoria, '')) LIKE '%no_alcoholica%' THEN 'Jugos'
                WHEN LOWER(COALESCE(v_prod.categoria, '')) LIKE '%cerv%' THEN 'Cervezas'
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
                v_prod.id,
                v_cat_clasificada,
                v_item_cant,
                v_unidades_desc,
                v_item_pu,
                v_item_total,
                v_item_total
            );
        END LOOP;

        v_importadas := v_importadas + 1;
        v_monto_importado := v_monto_importado + v_total;
        v_tickets_importados := v_tickets_importados || to_jsonb(v_numero_ticket);
    END LOOP;

    RETURN jsonb_build_object(
        'success', true,
        'mensaje', format(
            'Importación completada: %s importadas, %s duplicadas omitidas',
            v_importadas,
            v_omitidas_duplicadas
        ),
        'total_recibidas', v_total_recibidas,
        'importadas', v_importadas,
        'omitidas_duplicadas', v_omitidas_duplicadas,
        'monto_importado', ROUND(v_monto_importado, 2),
        'tickets_importados', v_tickets_importados,
        'tickets_omitidos', v_tickets_omitidos
    );
END;
$$;

REVOKE ALL ON FUNCTION public.importar_ventas_caja(TEXT, JSONB) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.importar_ventas_caja(TEXT, JSONB) TO authenticated, service_role;

-- ------------------------------------------------------------------------------
-- 5. RPC ATÓMICA: public.registrar_diferencia_caja
-- ------------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.registrar_diferencia_caja(
    p_fecha DATE,
    p_producto_id UUID,
    p_cant_barra NUMERIC,
    p_cant_caja NUMERIC DEFAULT 0,
    p_precio_unitario NUMERIC DEFAULT NULL,
    p_mesero TEXT DEFAULT NULL,
    p_cliente TEXT DEFAULT NULL,
    p_observacion TEXT DEFAULT NULL
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
DECLARE
    v_prod RECORD;
    v_cant_barra NUMERIC(12, 2);
    v_cant_caja NUMERIC(12, 2);
    v_precio NUMERIC(12, 2);
    v_diff NUMERIC(12, 2);
    v_total_dif NUMERIC(12, 2);
    v_tipo public.tipo_diferencia_auditoria;
    v_mesero TEXT;
    v_cliente TEXT;
    v_obs TEXT;
    v_inserted RECORD;
BEGIN
    -- 1. Validar sesión autenticada (o service_role/postgres)
    IF auth.uid() IS NULL
       AND current_user NOT IN ('postgres', 'supabase_admin', 'service_role')
       AND COALESCE(current_setting('request.jwt.claim.role', true), '') <> 'service_role' THEN
        RAISE EXCEPTION 'Sesión autenticada requerida para registrar diferencias de caja';
    END IF;

    -- 2. Validaciones estrictas de entrada
    IF p_fecha IS NULL THEN
        RAISE EXCEPTION 'La fecha de la diferencia es obligatoria';
    END IF;

    IF p_producto_id IS NULL THEN
        RAISE EXCEPTION 'El producto es obligatorio';
    END IF;

    IF p_cant_barra IS NULL THEN
        RAISE EXCEPTION 'La cantidad despachada en barra es obligatoria';
    END IF;

    IF p_cant_barra::text IN ('NaN', 'Infinity', '-Infinity')
       OR COALESCE(p_cant_caja, 0)::text IN ('NaN', 'Infinity', '-Infinity') THEN
        RAISE EXCEPTION 'Las cantidades en barra y caja deben ser números finitos';
    END IF;

    v_cant_barra := ROUND(p_cant_barra::numeric, 2);
    v_cant_caja := ROUND(COALESCE(p_cant_caja, 0)::numeric, 2);

    IF v_cant_barra < 0 OR v_cant_caja < 0 THEN
        RAISE EXCEPTION 'Las cantidades en barra y caja no pueden ser negativas';
    END IF;

    IF v_cant_caja = 0 AND v_cant_barra <= 0 THEN
        RAISE EXCEPTION 'Cuando la cantidad en caja es 0, la cantidad en barra debe ser mayor a 0';
    END IF;

    IF v_cant_barra = v_cant_caja THEN
        RAISE EXCEPTION 'La cantidad en barra (%) debe ser diferente a la cantidad en caja (%)',
            v_cant_barra, v_cant_caja;
    END IF;

    SELECT id, nombre, precio
    INTO v_prod
    FROM public.productos
    WHERE id = p_producto_id;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'El producto con ID % no existe en public.productos', p_producto_id;
    END IF;

    IF p_precio_unitario IS NOT NULL THEN
        IF p_precio_unitario::text IN ('NaN', 'Infinity', '-Infinity') THEN
            RAISE EXCEPTION 'El precio unitario debe ser un número finito';
        END IF;
        v_precio := ROUND(p_precio_unitario::numeric, 2);
    ELSE
        v_precio := ROUND(COALESCE(v_prod.precio, 0)::numeric, 2);
    END IF;

    IF v_precio < 0 THEN
        RAISE EXCEPTION 'El precio unitario no puede ser negativo';
    END IF;

    v_diff := ROUND((v_cant_barra - v_cant_caja)::numeric, 2);
    v_total_dif := ROUND((v_diff * v_precio)::numeric, 2);
    v_tipo := CASE
        WHEN v_diff > 0 THEN 'SOBRANTE'::public.tipo_diferencia_auditoria
        WHEN v_diff < 0 THEN 'FALTANTE'::public.tipo_diferencia_auditoria
        ELSE 'EXACTO'::public.tipo_diferencia_auditoria
    END;

    v_mesero := COALESCE(NULLIF(TRIM(COALESCE(p_mesero, '')), ''), 'MESERO/CAJERO');
    v_cliente := COALESCE(NULLIF(TRIM(COALESCE(p_cliente, '')), ''), 'CLIENTE BARRA');
    v_obs := NULLIF(TRIM(COALESCE(p_observacion, '')), '');

    -- Insertar sin mencionar la columna generada diferencia_unidades
    INSERT INTO public.auditoria_diferencias (
        fecha,
        producto_id,
        cliente,
        mesero,
        precio_unitario,
        cant_caja,
        cant_barra,
        diferencia,
        total_diferencia,
        tipo_diferencia,
        estado,
        observacion,
        motivo_justificacion
    ) VALUES (
        p_fecha,
        v_prod.id,
        v_cliente,
        v_mesero,
        v_precio,
        v_cant_caja,
        v_cant_barra,
        v_diff,
        v_total_dif,
        v_tipo,
        'PENDIENTE_REVISION'::public.estado_auditoria,
        v_obs,
        COALESCE(v_obs, 'Venta no registrada en caja')
    )
    RETURNING *
    INTO v_inserted;

    RETURN jsonb_build_object(
        'success', true,
        'mensaje', 'Diferencia de caja registrada exitosamente',
        'diferencia_id', v_inserted.id,
        'detalle', jsonb_build_object(
            'fecha', to_char(v_inserted.fecha, 'YYYY-MM-DD'),
            'mesero', v_inserted.mesero,
            'cliente', v_inserted.cliente,
            'producto', v_prod.nombre,
            'cant_caja', v_inserted.cant_caja,
            'cant_barra', v_inserted.cant_barra,
            'diferencia_unidades', COALESCE(v_inserted.diferencia_unidades, v_diff),
            'total_diferencia', v_inserted.total_diferencia
        )
    );
END;
$$;

REVOKE ALL ON FUNCTION public.registrar_diferencia_caja(DATE, UUID, NUMERIC, NUMERIC, NUMERIC, TEXT, TEXT, TEXT) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.registrar_diferencia_caja(DATE, UUID, NUMERIC, NUMERIC, NUMERIC, TEXT, TEXT, TEXT) TO authenticated, service_role;

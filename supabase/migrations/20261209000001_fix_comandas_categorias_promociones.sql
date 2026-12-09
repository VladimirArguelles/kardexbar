-- ==============================================================================
-- MIGRACIÓN: CORRECCIÓN DE COMANDAS, CATEGORÍAS, PROMOCIONES Y SELECTORES
-- Archivo: supabase/migrations/20261209000001_fix_comandas_categorias_promociones.sql
-- Propósito:
--   1. Habilitar categoría 'Promociones' en productos_barra y categorias.
--   2. Registrar 'Nestea Limon' y 'Nestea Durazno' en 'Sin Alcohol & Jugos'.
--   3. Renombrar/mover 'Promo Balde' -> 'Promo Balde Feria' y mover
--      'Promo Cocteles' a 'Promociones' preservando UUIDs referenciados.
--   4. Insertar compatibilidad en public.productos ('Promo Balde Feria' y
--      'Promo Cocteles').
--   5. Añadir columna categoria a public.comanda_detalles con backfill.
--   6. Crear RPC public.get_comanda_selector_options().
--   7. Recrear public.despachar_comanda_ronda(...) con p_fecha opcional,
--      actualización de mesa/mesero/cliente/fecha y soporte de categoria.
--   8. Actualizar public.corregir_item_comanda_abierta(...) con soporte de
--      multiplicadores/paréntesis para baldes y sincronización de totales.
-- ==============================================================================

-- ------------------------------------------------------------------------------
-- 1. ACTUALIZAR CHECK CONSTRAINT DE CATEGORÍA EN public.productos_barra
-- ------------------------------------------------------------------------------
ALTER TABLE public.productos_barra
    DROP CONSTRAINT IF EXISTS productos_barra_categoria_check;

ALTER TABLE public.productos_barra
    ADD CONSTRAINT productos_barra_categoria_check
    CHECK (categoria IN (
        'Cocteles',
        'Sin Alcohol & Jugos',
        'Licores & Destilados',
        'Cervezas',
        'Promociones',
        'Ofertas & Servicios',
        'Jugos',
        'Licores',
        'No Alcoholicas'
    ));

-- ------------------------------------------------------------------------------
-- 2. ASEGURAR CATEGORÍA ACTIVA 'Promociones' EN public.categorias
-- ------------------------------------------------------------------------------
INSERT INTO public.categorias (nombre, descripcion, activo)
VALUES ('Promociones', 'Promociones especiales y combos de barra', true)
ON CONFLICT (nombre) DO UPDATE SET activo = true;

-- ------------------------------------------------------------------------------
-- 3. ACTUALIZAR CATÁLOGO EN public.productos_barra (IDEMPOTENTE)
-- ------------------------------------------------------------------------------
DO $$
DECLARE
    v_nestea_limon_id UUID;
    v_nestea_limon_tilde_id UUID;
    v_nestea_durazno_id UUID;
    v_promo_balde_id UUID;
    v_promo_balde_feria_id UUID;
    v_promo_cocteles_id UUID;
BEGIN
    -- 3.1 Consolidar 'Nestea Limón' -> 'Nestea Limon' y asegurar registro
    SELECT id INTO v_nestea_limon_id
    FROM public.productos_barra
    WHERE TRIM(nombre) = 'Nestea Limon'
       OR (LOWER(TRIM(nombre)) = 'nestea limon' AND nombre NOT LIKE '%ó%')
    ORDER BY created_at ASC
    LIMIT 1;

    SELECT id INTO v_nestea_limon_tilde_id
    FROM public.productos_barra
    WHERE LOWER(TRIM(nombre)) = 'nestea limón'
      AND (v_nestea_limon_id IS NULL OR id <> v_nestea_limon_id)
    ORDER BY created_at ASC
    LIMIT 1;

    IF v_nestea_limon_id IS NULL AND v_nestea_limon_tilde_id IS NOT NULL THEN
        UPDATE public.productos_barra
        SET nombre = 'Nestea Limon',
            categoria = 'Sin Alcohol & Jugos',
            precio_venta = 3.00,
            es_receta = false,
            activo = true,
            updated_at = timezone('utc'::text, now())
        WHERE id = v_nestea_limon_tilde_id;
    ELSE
        IF v_nestea_limon_id IS NOT NULL AND v_nestea_limon_tilde_id IS NOT NULL THEN
            UPDATE public.comanda_detalles
            SET producto_barra_id = v_nestea_limon_id
            WHERE producto_barra_id = v_nestea_limon_tilde_id;

            DELETE FROM public.recetas_escandallo r_old
            WHERE r_old.producto_barra_id = v_nestea_limon_tilde_id
              AND EXISTS (
                  SELECT 1
                  FROM public.recetas_escandallo r_new
                  WHERE r_new.producto_barra_id = v_nestea_limon_id
                    AND r_new.insumo_id = r_old.insumo_id
              );

            UPDATE public.recetas_escandallo
            SET producto_barra_id = v_nestea_limon_id
            WHERE producto_barra_id = v_nestea_limon_tilde_id;

            DELETE FROM public.productos_barra
            WHERE id = v_nestea_limon_tilde_id;
        END IF;

        IF v_nestea_limon_id IS NOT NULL THEN
            UPDATE public.productos_barra
            SET nombre = 'Nestea Limon',
                categoria = 'Sin Alcohol & Jugos',
                precio_venta = 3.00,
                es_receta = false,
                activo = true,
                updated_at = timezone('utc'::text, now())
            WHERE id = v_nestea_limon_id;
        ELSE
            INSERT INTO public.productos_barra (nombre, categoria, precio_venta, es_receta, activo)
            VALUES ('Nestea Limon', 'Sin Alcohol & Jugos', 3.00, false, true)
            ON CONFLICT (nombre) DO UPDATE SET
                categoria = EXCLUDED.categoria,
                precio_venta = EXCLUDED.precio_venta,
                es_receta = EXCLUDED.es_receta,
                activo = true,
                updated_at = timezone('utc'::text, now());
        END IF;
    END IF;

    -- 3.2 Asegurar 'Nestea Durazno'
    SELECT id INTO v_nestea_durazno_id
    FROM public.productos_barra
    WHERE LOWER(TRIM(nombre)) = 'nestea durazno'
    ORDER BY created_at ASC
    LIMIT 1;

    IF v_nestea_durazno_id IS NOT NULL THEN
        UPDATE public.productos_barra
        SET nombre = 'Nestea Durazno',
            categoria = 'Sin Alcohol & Jugos',
            precio_venta = 3.00,
            es_receta = false,
            activo = true,
            updated_at = timezone('utc'::text, now())
        WHERE id = v_nestea_durazno_id;
    ELSE
        INSERT INTO public.productos_barra (nombre, categoria, precio_venta, es_receta, activo)
        VALUES ('Nestea Durazno', 'Sin Alcohol & Jugos', 3.00, false, true)
        ON CONFLICT (nombre) DO UPDATE SET
            categoria = EXCLUDED.categoria,
            precio_venta = EXCLUDED.precio_venta,
            es_receta = EXCLUDED.es_receta,
            activo = true,
            updated_at = timezone('utc'::text, now());
    END IF;

    -- 3.3 Renombrar/mover 'Promo Balde' -> 'Promo Balde Feria' preservando UUID
    SELECT id INTO v_promo_balde_feria_id
    FROM public.productos_barra
    WHERE LOWER(TRIM(nombre)) = 'promo balde feria'
    ORDER BY created_at ASC
    LIMIT 1;

    SELECT id INTO v_promo_balde_id
    FROM public.productos_barra
    WHERE LOWER(TRIM(nombre)) = 'promo balde'
    ORDER BY created_at ASC
    LIMIT 1;

    IF v_promo_balde_id IS NOT NULL AND v_promo_balde_feria_id IS NULL THEN
        UPDATE public.productos_barra
        SET nombre = 'Promo Balde Feria',
            categoria = 'Promociones',
            precio_venta = 10.00,
            es_receta = false,
            activo = true,
            updated_at = timezone('utc'::text, now())
        WHERE id = v_promo_balde_id;
    ELSIF v_promo_balde_id IS NOT NULL AND v_promo_balde_feria_id IS NOT NULL THEN
        IF v_promo_balde_id <> v_promo_balde_feria_id THEN
            UPDATE public.comanda_detalles
            SET producto_barra_id = v_promo_balde_feria_id
            WHERE producto_barra_id = v_promo_balde_id;

            DELETE FROM public.recetas_escandallo r_old
            WHERE r_old.producto_barra_id = v_promo_balde_id
              AND EXISTS (
                  SELECT 1
                  FROM public.recetas_escandallo r_new
                  WHERE r_new.producto_barra_id = v_promo_balde_feria_id
                    AND r_new.insumo_id = r_old.insumo_id
              );

            UPDATE public.recetas_escandallo
            SET producto_barra_id = v_promo_balde_feria_id
            WHERE producto_barra_id = v_promo_balde_id;

            DELETE FROM public.productos_barra
            WHERE id = v_promo_balde_id;
        END IF;

        UPDATE public.productos_barra
        SET nombre = 'Promo Balde Feria',
            categoria = 'Promociones',
            precio_venta = 10.00,
            es_receta = false,
            activo = true,
            updated_at = timezone('utc'::text, now())
        WHERE id = v_promo_balde_feria_id;
    ELSIF v_promo_balde_feria_id IS NOT NULL THEN
        UPDATE public.productos_barra
        SET nombre = 'Promo Balde Feria',
            categoria = 'Promociones',
            precio_venta = 10.00,
            es_receta = false,
            activo = true,
            updated_at = timezone('utc'::text, now())
        WHERE id = v_promo_balde_feria_id;
    ELSE
        INSERT INTO public.productos_barra (nombre, categoria, precio_venta, es_receta, activo)
        VALUES ('Promo Balde Feria', 'Promociones', 10.00, false, true);
    END IF;

    -- 3.4 Mover/asegurar 'Promo Cocteles' en 'Promociones'
    SELECT id INTO v_promo_cocteles_id
    FROM public.productos_barra
    WHERE LOWER(TRIM(nombre)) IN ('promo cocteles', 'promo cócteles')
    ORDER BY created_at ASC
    LIMIT 1;

    IF v_promo_cocteles_id IS NOT NULL THEN
        UPDATE public.productos_barra
        SET nombre = 'Promo Cocteles',
            categoria = 'Promociones',
            precio_venta = 0.00,
            es_receta = false,
            activo = true,
            updated_at = timezone('utc'::text, now())
        WHERE id = v_promo_cocteles_id;
    ELSE
        INSERT INTO public.productos_barra (nombre, categoria, precio_venta, es_receta, activo)
        VALUES ('Promo Cocteles', 'Promociones', 0.00, false, true)
        ON CONFLICT (nombre) DO UPDATE SET
            categoria = EXCLUDED.categoria,
            precio_venta = EXCLUDED.precio_venta,
            es_receta = EXCLUDED.es_receta,
            activo = true,
            updated_at = timezone('utc'::text, now());
    END IF;
END $$;

-- ------------------------------------------------------------------------------
-- 4. COMPATIBILIDAD EN public.productos (Dashboard / Importador / Diferencias)
-- ------------------------------------------------------------------------------
INSERT INTO public.productos (
    codigo,
    nombre,
    categoria,
    categoria_id,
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
    'PROD-PROMO-BALDE-FERIA',
    'Promo Balde Feria',
    'Promociones',
    (SELECT id FROM public.categorias WHERE nombre = 'Promociones' LIMIT 1),
    'UND',
    0.0000,
    false,
    0.00,
    0.00,
    true,
    10.00,
    12
WHERE NOT EXISTS (
    SELECT 1
    FROM public.productos
    WHERE LOWER(TRIM(nombre)) = 'promo balde feria'
       OR codigo = 'PROD-PROMO-BALDE-FERIA'
)
ON CONFLICT (nombre) DO NOTHING;

INSERT INTO public.productos (
    codigo,
    nombre,
    categoria,
    categoria_id,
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
    'PROD-PROMO-COCTELES',
    'Promo Cocteles',
    'Promociones',
    (SELECT id FROM public.categorias WHERE nombre = 'Promociones' LIMIT 1),
    'UND',
    0.0000,
    false,
    0.00,
    0.00,
    true,
    0.00,
    1
WHERE NOT EXISTS (
    SELECT 1
    FROM public.productos
    WHERE LOWER(TRIM(nombre)) = 'promo cocteles'
       OR codigo = 'PROD-PROMO-COCTELES'
)
ON CONFLICT (nombre) DO NOTHING;

-- ------------------------------------------------------------------------------
-- 5. COLUMNA categoria EN public.comanda_detalles Y BACKFILL
-- ------------------------------------------------------------------------------
ALTER TABLE public.comanda_detalles
    ADD COLUMN IF NOT EXISTS categoria TEXT;

UPDATE public.comanda_detalles cd
SET categoria = pb.categoria
FROM public.productos_barra pb
WHERE cd.producto_barra_id = pb.id
  AND (cd.categoria IS NULL OR TRIM(cd.categoria) = '');

-- ------------------------------------------------------------------------------
-- 6. RPC: public.get_comanda_selector_options()
-- ------------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.get_comanda_selector_options()
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
DECLARE
    v_clientes JSONB := '[]'::jsonb;
    v_meseros JSONB := '[]'::jsonb;
BEGIN
    IF auth.uid() IS NULL
       AND current_user NOT IN ('postgres', 'supabase_admin', 'service_role')
       AND COALESCE(current_setting('request.jwt.claim.role', true), '') <> 'service_role' THEN
        RAISE EXCEPTION 'Sesión autenticada requerida para consultar opciones de comanda';
    END IF;

    WITH clientes_norm AS (
        SELECT
            regexp_replace(
                TRIM(COALESCE(NULLIF(TRIM(c.nombre_cliente), ''), NULLIF(TRIM(c.cliente), ''), '')),
                '[[:space:]]+',
                ' ',
                'g'
            ) AS nombre_limpio,
            COALESCE(c.created_at, c.fecha::timestamptz) AS fecha_ref
        FROM public.comandas c
    ),
    clientes_filtrados AS (
        SELECT nombre_limpio, fecha_ref
        FROM clientes_norm
        WHERE nombre_limpio <> ''
    ),
    clientes_variantes AS (
        SELECT
            LOWER(nombre_limpio) AS clave,
            nombre_limpio AS variante,
            COUNT(*) AS var_freq,
            MAX(fecha_ref) AS var_reciente
        FROM clientes_filtrados
        GROUP BY LOWER(nombre_limpio), nombre_limpio
    ),
    clientes_totales AS (
        SELECT
            clave,
            SUM(var_freq) AS total_freq
        FROM clientes_variantes
        GROUP BY clave
    ),
    clientes_canon AS (
        SELECT DISTINCT ON (cv.clave)
            cv.clave,
            cv.variante AS nombre_canonico,
            ct.total_freq
        FROM clientes_variantes cv
        JOIN clientes_totales ct ON ct.clave = cv.clave
        ORDER BY
            cv.clave,
            CASE
                WHEN cv.variante <> UPPER(cv.variante) AND cv.variante <> LOWER(cv.variante) THEN 0
                ELSE 1
            END ASC,
            CASE
                WHEN cv.variante ~ '(^|[[:space:]])[[:lower:]]' THEN 1
                ELSE 0
            END ASC,
            cv.var_freq DESC,
            cv.var_reciente DESC,
            cv.variante ASC
    )
    SELECT COALESCE(
        jsonb_agg(
            cc.nombre_canonico
            ORDER BY cc.total_freq DESC, LOWER(cc.nombre_canonico) ASC, cc.nombre_canonico ASC
        ),
        '[]'::jsonb
    )
    INTO v_clientes
    FROM clientes_canon cc;

    WITH meseros_fuentes AS (
        SELECT
            regexp_replace(
                TRIM(COALESCE(p.nombre, '') || ' ' || COALESCE(p.apellido, '')),
                '[[:space:]]+',
                ' ',
                'g'
            ) AS nombre_limpio,
            1 AS es_perfil,
            0 AS peso_uso
        FROM public.perfiles p
        WHERE p.activo = true

        UNION ALL

        SELECT
            regexp_replace(TRIM(COALESCE(c.mesero, '')), '[[:space:]]+', ' ', 'g') AS nombre_limpio,
            0 AS es_perfil,
            1 AS peso_uso
        FROM public.comandas c
        WHERE c.mesero IS NOT NULL

        UNION ALL

        SELECT
            regexp_replace(TRIM(COALESCE(ad.mesero, '')), '[[:space:]]+', ' ', 'g') AS nombre_limpio,
            0 AS es_perfil,
            1 AS peso_uso
        FROM public.auditoria_diferencias ad
        WHERE ad.mesero IS NOT NULL
    ),
    meseros_filtrados AS (
        SELECT nombre_limpio, es_perfil, peso_uso
        FROM meseros_fuentes
        WHERE nombre_limpio <> ''
          AND UPPER(nombre_limpio) NOT IN (
              '',
              'CAJA',
              'MESERO/CAJERO',
              'NO ESPECIFICADO',
              'SIN ASIGNAR',
              'N/A'
          )
    ),
    meseros_variantes AS (
        SELECT
            LOWER(nombre_limpio) AS clave,
            nombre_limpio AS variante,
            MAX(es_perfil) AS var_perfil,
            SUM(peso_uso) AS var_freq
        FROM meseros_filtrados
        GROUP BY LOWER(nombre_limpio), nombre_limpio
    ),
    meseros_totales AS (
        SELECT
            clave,
            MAX(var_perfil) AS es_perfil,
            SUM(var_freq) AS total_freq
        FROM meseros_variantes
        GROUP BY clave
    ),
    meseros_canon AS (
        SELECT DISTINCT ON (mv.clave)
            mv.clave,
            mv.variante AS nombre_canonico,
            mt.es_perfil,
            mt.total_freq
        FROM meseros_variantes mv
        JOIN meseros_totales mt ON mt.clave = mv.clave
        ORDER BY
            mv.clave,
            mv.var_perfil DESC,
            CASE
                WHEN mv.variante <> UPPER(mv.variante) AND mv.variante <> LOWER(mv.variante) THEN 0
                ELSE 1
            END ASC,
            CASE
                WHEN mv.variante ~ '(^|[[:space:]])[[:lower:]]' THEN 1
                ELSE 0
            END ASC,
            mv.var_freq DESC,
            mv.variante ASC
    )
    SELECT COALESCE(
        jsonb_agg(
            mc.nombre_canonico
            ORDER BY mc.es_perfil DESC, mc.total_freq DESC, LOWER(mc.nombre_canonico) ASC, mc.nombre_canonico ASC
        ),
        '[]'::jsonb
    )
    INTO v_meseros
    FROM meseros_canon mc;

    RETURN jsonb_build_object(
        'clientes', v_clientes,
        'meseros', v_meseros
    );
END;
$$;

REVOKE ALL ON FUNCTION public.get_comanda_selector_options() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.get_comanda_selector_options() TO authenticated, service_role;

-- ------------------------------------------------------------------------------
-- 7. RECREAR RPC: public.despachar_comanda_ronda (8 PARÁMETROS, SIN AMBIGÜEDAD)
-- ------------------------------------------------------------------------------
DROP FUNCTION IF EXISTS public.despachar_comanda_ronda(UUID, TEXT, TEXT, TEXT, UUID, JSONB, TEXT);

CREATE OR REPLACE FUNCTION public.despachar_comanda_ronda(
    p_comanda_id UUID DEFAULT NULL,
    p_nombre_cliente TEXT DEFAULT NULL,
    p_mesa TEXT DEFAULT 'BARRA',
    p_mesero TEXT DEFAULT 'ILARIO MEDINA',
    p_sede_id UUID DEFAULT NULL,
    p_items_json JSONB DEFAULT '[]'::jsonb,
    p_notas TEXT DEFAULT NULL,
    p_fecha DATE DEFAULT NULL
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
DECLARE
    v_comanda_id UUID := p_comanda_id;
    v_sede_id UUID := p_sede_id;
    v_sede_comanda UUID;
    v_numero_ticket TEXT;
    v_ronda INT := 1;
    v_item RECORD;
    v_prod RECORD;
    v_receta RECORD;
    v_insumo_id UUID;
    v_cant_item NUMERIC(12, 2);
    v_precio_item NUMERIC(12, 2);
    v_subtotal_item NUMERIC(12, 2);
    v_descuento_cant NUMERIC(12, 2);
    v_multiplicador NUMERIC(12, 2);
    v_nombre_final TEXT;
    v_categoria_final TEXT;
    v_nombre_cerveza_busqueda TEXT;
    v_precio_total_ronda NUMERIC(12, 2) := 0.00;
    v_precio_total_acumulado NUMERIC(12, 2) := 0.00;
    v_fecha_local DATE;
    v_nombre_cliente TEXT;
    v_mesa TEXT;
    v_mesero TEXT;
BEGIN
    IF auth.uid() IS NULL
       AND current_user NOT IN ('postgres', 'supabase_admin', 'service_role')
       AND COALESCE(current_setting('request.jwt.claim.role', true), '') <> 'service_role' THEN
        RAISE EXCEPTION 'Sesión autenticada requerida para despachar comandas';
    END IF;

    v_fecha_local := COALESCE(p_fecha, (timezone('America/Caracas', now()))::date);

    IF (p_nombre_cliente IS NULL OR TRIM(p_nombre_cliente) = '') AND v_comanda_id IS NULL THEN
        RAISE EXCEPTION 'El nombre del cliente no puede estar vacío para una cuenta nueva';
    END IF;

    IF p_items_json IS NULL
       OR jsonb_typeof(p_items_json) <> 'array'
       OR jsonb_array_length(p_items_json) = 0 THEN
        RAISE EXCEPTION 'La ronda debe contener al menos un producto a despachar';
    END IF;

    IF v_comanda_id IS NOT NULL THEN
        SELECT id, sede_id, numero_ticket, (COALESCE(ronda, 1) + 1)
        INTO v_comanda_id, v_sede_comanda, v_numero_ticket, v_ronda
        FROM public.comandas
        WHERE id = v_comanda_id
          AND estado = 'ABIERTA'
        FOR UPDATE;

        IF NOT FOUND THEN
            RAISE EXCEPTION 'No se encontró la comanda abierta con ID %', p_comanda_id;
        END IF;

        v_sede_id := COALESCE(v_sede_comanda, v_sede_id);
        IF v_sede_id IS NULL THEN
            SELECT id INTO v_sede_id FROM public.sedes WHERE es_principal = true LIMIT 1;
        END IF;
        IF v_sede_id IS NULL OR NOT EXISTS (SELECT 1 FROM public.sedes WHERE id = v_sede_id) THEN
            RAISE EXCEPTION 'La sede asociada a la comanda no existe';
        END IF;

        UPDATE public.comandas
        SET ronda = v_ronda,
            fecha = COALESCE(p_fecha, fecha),
            nombre_cliente = COALESCE(NULLIF(TRIM(p_nombre_cliente), ''), nombre_cliente),
            cliente = COALESCE(NULLIF(TRIM(p_nombre_cliente), ''), cliente),
            mesa = COALESCE(NULLIF(TRIM(p_mesa), ''), mesa),
            mesero = COALESCE(NULLIF(TRIM(p_mesero), ''), mesero),
            updated_at = timezone('utc'::text, now()),
            notas = CASE
                WHEN p_notas IS NOT NULL AND TRIM(p_notas) <> '' THEN
                    COALESCE(notas || E'\n', '') || '[Ronda ' || v_ronda || ']: ' || TRIM(p_notas)
                ELSE notas
            END
        WHERE id = v_comanda_id
        RETURNING fecha, nombre_cliente, mesa, mesero
        INTO v_fecha_local, v_nombre_cliente, v_mesa, v_mesero;
    ELSE
        IF v_sede_id IS NULL THEN
            SELECT id INTO v_sede_id FROM public.sedes WHERE es_principal = true LIMIT 1;
        END IF;

        IF v_sede_id IS NULL OR NOT EXISTS (SELECT 1 FROM public.sedes WHERE id = v_sede_id) THEN
            RAISE EXCEPTION 'La sede especificada no existe';
        END IF;

        v_nombre_cliente := TRIM(p_nombre_cliente);
        v_mesa := COALESCE(NULLIF(TRIM(p_mesa), ''), 'BARRA');
        v_mesero := COALESCE(NULLIF(TRIM(p_mesero), ''), 'ILARIO MEDINA');
        v_numero_ticket := 'CMD-' || to_char(v_fecha_local, 'YYYYMMDD') || '-' || UPPER(SUBSTRING(gen_random_uuid()::text FROM 1 FOR 6));

        INSERT INTO public.comandas (
            fecha,
            nombre_cliente,
            cliente,
            sede_id,
            mesa,
            mesero,
            ronda,
            estado,
            precio_total,
            total,
            subtotal,
            notas,
            numero_ticket
        ) VALUES (
            v_fecha_local,
            v_nombre_cliente,
            v_nombre_cliente,
            v_sede_id,
            v_mesa,
            v_mesero,
            1,
            'ABIERTA',
            0.00,
            0.00,
            0.00,
            CASE WHEN p_notas IS NOT NULL AND TRIM(p_notas) <> '' THEN '[Ronda 1]: ' || TRIM(p_notas) ELSE NULL END,
            v_numero_ticket
        ) RETURNING id INTO v_comanda_id;
    END IF;

    -- Procesar ítems de la ronda
    FOR v_item IN SELECT * FROM jsonb_to_recordset(p_items_json) AS (
        producto_barra_id UUID,
        cantidad NUMERIC,
        precio_unitario NUMERIC,
        nombre_producto TEXT,
        categoria TEXT
    )
    LOOP
        IF v_item.cantidad IS NULL
           OR v_item.cantidad::text IN ('NaN', 'Infinity', '-Infinity') THEN
            RAISE EXCEPTION 'La cantidad del producto debe ser un número válido';
        END IF;

        v_cant_item := v_item.cantidad;
        IF v_cant_item <= 0 THEN
            RAISE EXCEPTION 'La cantidad del producto debe ser mayor a 0';
        END IF;

        SELECT * INTO v_prod
        FROM public.productos_barra
        WHERE id = v_item.producto_barra_id;

        IF NOT FOUND THEN
            RAISE EXCEPTION 'Producto con ID % no encontrado en catálogo', v_item.producto_barra_id;
        END IF;

        IF v_item.precio_unitario IS NOT NULL
           AND v_item.precio_unitario::text IN ('NaN', 'Infinity', '-Infinity') THEN
            RAISE EXCEPTION 'El precio unitario del producto "%" debe ser un número válido', v_prod.nombre;
        END IF;

        v_precio_item := COALESCE(v_item.precio_unitario, v_prod.precio_venta);
        IF v_precio_item < 0 THEN
            RAISE EXCEPTION 'El precio unitario del producto "%" no puede ser negativo', v_prod.nombre;
        END IF;

        v_subtotal_item := v_cant_item * v_precio_item;
        v_precio_total_ronda := v_precio_total_ronda + v_subtotal_item;

        v_nombre_final := COALESCE(NULLIF(TRIM(v_item.nombre_producto), ''), v_prod.nombre);
        v_categoria_final := COALESCE(NULLIF(TRIM(v_item.categoria), ''), v_prod.categoria);

        INSERT INTO public.comanda_detalles (
            comanda_id,
            producto_barra_id,
            nombre_producto,
            categoria,
            cantidad,
            precio_unitario,
            ronda
        ) VALUES (
            v_comanda_id,
            v_prod.id,
            v_nombre_final,
            v_categoria_final,
            v_cant_item,
            v_precio_item,
            v_ronda
        );

        -- Descontar inventario y registrar kardex atómicamente
        IF v_prod.es_receta THEN
            FOR v_receta IN
                SELECT re.insumo_id, re.cantidad_requerida, ii.nombre AS insumo_nombre
                FROM public.recetas_escandallo re
                JOIN public.insumos_inventario ii ON ii.id = re.insumo_id
                WHERE re.producto_barra_id = v_prod.id
            LOOP
                SELECT id INTO v_insumo_id
                FROM public.insumos_inventario
                WHERE sede_id = v_sede_id
                  AND (id = v_receta.insumo_id OR LOWER(TRIM(nombre)) = LOWER(TRIM(v_receta.insumo_nombre)))
                LIMIT 1
                FOR UPDATE;

                IF v_insumo_id IS NOT NULL THEN
                    v_descuento_cant := v_cant_item * v_receta.cantidad_requerida;

                    UPDATE public.insumos_inventario
                    SET stock_actual = stock_actual - v_descuento_cant,
                        updated_at = timezone('utc'::text, now())
                    WHERE id = v_insumo_id
                      AND stock_actual >= v_descuento_cant;

                    IF NOT FOUND THEN
                        RAISE EXCEPTION 'Stock insuficiente para el insumo "%" de la receta en la sede', v_receta.insumo_nombre;
                    END IF;

                    INSERT INTO public.kardex_movimientos (
                        fecha,
                        insumo_id,
                        sede_origen_id,
                        tipo_movimiento,
                        cantidad,
                        beneficiario_o_motivo,
                        referencia_id
                    ) VALUES (
                        timezone('utc'::text, now()),
                        v_insumo_id,
                        v_sede_id,
                        'VENTA_COMANDA',
                        v_descuento_cant,
                        'Ronda ' || v_ronda || ' | ' || v_nombre_final || ' (Receta) | Ticket: ' || v_numero_ticket,
                        v_comanda_id
                    );
                END IF;
            END LOOP;
        ELSE
            v_multiplicador := 1.0;
            IF v_nombre_final ILIKE '%Promo Balde%' OR v_nombre_final ILIKE '%Balde%12%' THEN
                v_multiplicador := 12.0;
            ELSIF v_nombre_final ILIKE '%Balde%10%' THEN
                v_multiplicador := 10.0;
            ELSIF v_nombre_final ILIKE '%Caja%Zulia%' OR v_nombre_final ILIKE '%Caja%Polar%' THEN
                v_multiplicador := 36.0;
            ELSIF v_nombre_final ILIKE '%½ Caja%' THEN
                v_multiplicador := 18.0;
            END IF;

            -- Extraer nombre de cerveza si viene dentro de paréntesis (ej. "Promo Balde Feria (12x Cerveza Polar Negra)")
            v_nombre_cerveza_busqueda := v_nombre_final;
            IF v_nombre_final ~ '\((.*?)\)' THEN
                v_nombre_cerveza_busqueda := substring(v_nombre_final FROM '\((.*?)\)');
                v_nombre_cerveza_busqueda := regexp_replace(v_nombre_cerveza_busqueda, '(?i)(12|10)\s*x\s*', '', 'g');
                v_nombre_cerveza_busqueda := TRIM(v_nombre_cerveza_busqueda);
            END IF;

            SELECT id INTO v_insumo_id
            FROM public.insumos_inventario
            WHERE sede_id = v_sede_id
              AND (
                  LOWER(TRIM(nombre)) = LOWER(TRIM(v_nombre_cerveza_busqueda))
                  OR LOWER(TRIM(nombre)) = LOWER(TRIM(v_prod.nombre))
                  OR LOWER(TRIM(nombre)) = LOWER(TRIM(REPLACE(REPLACE(v_nombre_cerveza_busqueda, 'Cerveza ', ''), 'cerveza ', '')))
                  OR LOWER(TRIM(nombre)) = LOWER(TRIM(REPLACE(REPLACE(v_prod.nombre, 'Cerveza ', ''), 'cerveza ', '')))
                  OR LOWER(TRIM(nombre)) = LOWER(TRIM(regexp_replace(REPLACE(REPLACE(v_nombre_cerveza_busqueda, 'Cerveza ', ''), 'cerveza ', ''), 'ligth', 'light', 'gi')))
                  OR LOWER(TRIM(nombre)) = LOWER(TRIM(v_nombre_cerveza_busqueda)) || ' (u)'
                  OR (v_nombre_final ILIKE '%Promo Balde%' AND LOWER(TRIM(nombre)) = 'polar light')
              )
            ORDER BY
              (LOWER(TRIM(nombre)) = LOWER(TRIM(v_nombre_cerveza_busqueda))) DESC,
              (LOWER(TRIM(nombre)) = LOWER(TRIM(v_prod.nombre))) DESC,
              stock_actual DESC
            LIMIT 1
            FOR UPDATE;

            IF v_insumo_id IS NOT NULL THEN
                v_descuento_cant := v_cant_item * v_multiplicador;

                UPDATE public.insumos_inventario
                SET stock_actual = stock_actual - v_descuento_cant,
                    updated_at = timezone('utc'::text, now())
                WHERE id = v_insumo_id
                  AND stock_actual >= v_descuento_cant;

                IF NOT FOUND THEN
                    RAISE EXCEPTION 'Stock insuficiente para "%" (% uds requeridas) en la sede seleccionada', v_nombre_final, v_descuento_cant;
                END IF;

                INSERT INTO public.kardex_movimientos (
                    fecha,
                    insumo_id,
                    sede_origen_id,
                    tipo_movimiento,
                    cantidad,
                    beneficiario_o_motivo,
                    referencia_id
                ) VALUES (
                    timezone('utc'::text, now()),
                    v_insumo_id,
                    v_sede_id,
                    'VENTA_COMANDA',
                    v_descuento_cant,
                    'Ronda ' || v_ronda || ' | ' || v_nombre_final || ' (' || v_descuento_cant || ' uds) | Ticket: ' || v_numero_ticket,
                    v_comanda_id
                );
            END IF;
        END IF;
    END LOOP;

    -- Actualizar totales en comandas
    UPDATE public.comandas
    SET precio_total = COALESCE(precio_total, 0.00) + v_precio_total_ronda,
        total = COALESCE(total, 0.00) + v_precio_total_ronda,
        subtotal = COALESCE(subtotal, 0.00) + v_precio_total_ronda,
        updated_at = timezone('utc'::text, now())
    WHERE id = v_comanda_id
    RETURNING precio_total INTO v_precio_total_acumulado;

    RETURN jsonb_build_object(
        'success', true,
        'comanda_id', v_comanda_id,
        'numero_ticket', v_numero_ticket,
        'fecha', to_char(v_fecha_local, 'YYYY-MM-DD'),
        'nombre_cliente', v_nombre_cliente,
        'mesa', v_mesa,
        'mesero', v_mesero,
        'ronda', v_ronda,
        'total_ronda', v_precio_total_ronda,
        'precio_total_acumulado', v_precio_total_acumulado
    );
END;
$$;

REVOKE ALL ON FUNCTION public.despachar_comanda_ronda(UUID, TEXT, TEXT, TEXT, UUID, JSONB, TEXT, DATE) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.despachar_comanda_ronda(UUID, TEXT, TEXT, TEXT, UUID, JSONB, TEXT, DATE) TO authenticated, service_role;

-- ------------------------------------------------------------------------------
-- 8. ACTUALIZAR RPC: public.corregir_item_comanda_abierta
-- ------------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.corregir_item_comanda_abierta(
    p_detalle_id UUID,
    p_nueva_cantidad NUMERIC,
    p_motivo TEXT DEFAULT NULL
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
DECLARE
    v_detalle RECORD;
    v_comanda RECORD;
    v_receta RECORD;
    v_insumo_id UUID;
    v_diff_cantidad NUMERIC(12, 2);
    v_reponer_cant NUMERIC(12, 2);
    v_multiplicador NUMERIC(12, 2) := 1.0;
    v_nombre_ref TEXT;
    v_nombre_cerveza_busqueda TEXT;
    v_nuevo_total NUMERIC(12, 2) := 0.00;
    v_items_restantes INT := 0;
BEGIN
    IF auth.uid() IS NULL
       AND current_user NOT IN ('postgres', 'supabase_admin', 'service_role')
       AND COALESCE(current_setting('request.jwt.claim.role', true), '') <> 'service_role' THEN
        RAISE EXCEPTION 'Sesión autenticada requerida para corregir ítems de comanda';
    END IF;

    IF p_nueva_cantidad IS NULL
       OR p_nueva_cantidad::text IN ('NaN', 'Infinity', '-Infinity')
       OR p_nueva_cantidad < 0 THEN
        RAISE EXCEPTION 'La cantidad no puede ser nula ni negativa';
    END IF;

    SELECT cd.*, pb.es_receta, pb.nombre AS prod_nombre
    INTO v_detalle
    FROM public.comanda_detalles cd
    JOIN public.productos_barra pb ON pb.id = cd.producto_barra_id
    WHERE cd.id = p_detalle_id
    FOR UPDATE OF cd;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Detalle de comanda no encontrado';
    END IF;

    SELECT *
    INTO v_comanda
    FROM public.comandas
    WHERE id = v_detalle.comanda_id
      AND estado = 'ABIERTA'
    FOR UPDATE;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'La comanda asociada no está abierta o no existe';
    END IF;

    IF p_nueva_cantidad > v_detalle.cantidad THEN
        RAISE EXCEPTION 'No se puede incrementar la cantidad mediante corrección; despache una nueva ronda';
    END IF;

    v_diff_cantidad := v_detalle.cantidad - p_nueva_cantidad;

    -- Si se reduce la cantidad o se cancela el producto (v_diff_cantidad > 0), reponer el stock
    IF v_diff_cantidad > 0 THEN
        IF v_detalle.es_receta THEN
            FOR v_receta IN
                SELECT re.insumo_id, re.cantidad_requerida, ii.nombre AS insumo_nombre
                FROM public.recetas_escandallo re
                JOIN public.insumos_inventario ii ON ii.id = re.insumo_id
                WHERE re.producto_barra_id = v_detalle.producto_barra_id
            LOOP
                SELECT id INTO v_insumo_id
                FROM public.insumos_inventario
                WHERE sede_id = v_comanda.sede_id
                  AND (id = v_receta.insumo_id OR LOWER(TRIM(nombre)) = LOWER(TRIM(v_receta.insumo_nombre)))
                LIMIT 1
                FOR UPDATE;

                IF v_insumo_id IS NOT NULL THEN
                    v_reponer_cant := v_diff_cantidad * v_receta.cantidad_requerida;

                    UPDATE public.insumos_inventario
                    SET stock_actual = stock_actual + v_reponer_cant,
                        updated_at = timezone('utc'::text, now())
                    WHERE id = v_insumo_id;
                END IF;
            END LOOP;
        ELSE
            v_nombre_ref := COALESCE(NULLIF(TRIM(v_detalle.nombre_producto), ''), v_detalle.prod_nombre);

            v_multiplicador := 1.0;
            IF v_nombre_ref ILIKE '%Promo Balde%' OR v_nombre_ref ILIKE '%Balde%12%' THEN
                v_multiplicador := 12.0;
            ELSIF v_nombre_ref ILIKE '%Balde%10%' THEN
                v_multiplicador := 10.0;
            ELSIF v_nombre_ref ILIKE '%Caja%Zulia%' OR v_nombre_ref ILIKE '%Caja%Polar%' THEN
                v_multiplicador := 36.0;
            ELSIF v_nombre_ref ILIKE '%½ Caja%' THEN
                v_multiplicador := 18.0;
            END IF;

            v_nombre_cerveza_busqueda := v_nombre_ref;
            IF v_nombre_ref ~ '\((.*?)\)' THEN
                v_nombre_cerveza_busqueda := substring(v_nombre_ref FROM '\((.*?)\)');
                v_nombre_cerveza_busqueda := regexp_replace(v_nombre_cerveza_busqueda, '(?i)(12|10)\s*x\s*', '', 'g');
                v_nombre_cerveza_busqueda := TRIM(v_nombre_cerveza_busqueda);
            END IF;

            SELECT id INTO v_insumo_id
            FROM public.insumos_inventario
            WHERE sede_id = v_comanda.sede_id
              AND (
                  LOWER(TRIM(nombre)) = LOWER(TRIM(v_nombre_cerveza_busqueda))
                  OR LOWER(TRIM(nombre)) = LOWER(TRIM(v_detalle.prod_nombre))
                  OR LOWER(TRIM(nombre)) = LOWER(TRIM(REPLACE(REPLACE(v_nombre_cerveza_busqueda, 'Cerveza ', ''), 'cerveza ', '')))
                  OR LOWER(TRIM(nombre)) = LOWER(TRIM(REPLACE(REPLACE(v_detalle.prod_nombre, 'Cerveza ', ''), 'cerveza ', '')))
                  OR LOWER(TRIM(nombre)) = LOWER(TRIM(regexp_replace(REPLACE(REPLACE(v_nombre_cerveza_busqueda, 'Cerveza ', ''), 'cerveza ', ''), 'ligth', 'light', 'gi')))
                  OR LOWER(TRIM(nombre)) = LOWER(TRIM(v_nombre_cerveza_busqueda)) || ' (u)'
                  OR LOWER(TRIM(nombre)) = 'cerveza ' || LOWER(TRIM(REPLACE(REPLACE(v_nombre_cerveza_busqueda, 'Cerveza ', ''), 'cerveza ', ''))) || ' (u)'
                  OR (v_nombre_ref ILIKE '%Promo Balde%' AND LOWER(TRIM(nombre)) = 'polar light')
              )
            ORDER BY
              (LOWER(TRIM(nombre)) = LOWER(TRIM(v_nombre_cerveza_busqueda))) DESC,
              (LOWER(TRIM(nombre)) = LOWER(TRIM(v_detalle.prod_nombre))) DESC,
              stock_actual DESC
            LIMIT 1
            FOR UPDATE;

            IF v_insumo_id IS NOT NULL THEN
                v_reponer_cant := v_diff_cantidad * v_multiplicador;

                UPDATE public.insumos_inventario
                SET stock_actual = stock_actual + v_reponer_cant,
                    updated_at = timezone('utc'::text, now())
                WHERE id = v_insumo_id;
            END IF;
        END IF;

        -- Registrar nota de corrección en la comanda
        IF p_motivo IS NOT NULL AND TRIM(p_motivo) <> '' THEN
            UPDATE public.comandas
            SET notas = CASE
                WHEN notas IS NOT NULL AND TRIM(notas) <> '' THEN
                    notas || E'\n[Corrección]: ' || TRIM(p_motivo)
                ELSE
                    '[Corrección]: ' || TRIM(p_motivo)
            END,
            updated_at = timezone('utc'::text, now())
            WHERE id = v_comanda.id;
        END IF;
    END IF;

    -- Actualizar o eliminar el detalle
    IF p_nueva_cantidad <= 0 THEN
        DELETE FROM public.comanda_detalles WHERE id = p_detalle_id;
    ELSE
        UPDATE public.comanda_detalles
        SET cantidad = p_nueva_cantidad
        WHERE id = p_detalle_id;
    END IF;

    -- Recalcular y sincronizar totales de la comanda
    SELECT COALESCE(SUM(subtotal), 0) INTO v_nuevo_total
    FROM public.comanda_detalles
    WHERE comanda_id = v_comanda.id;

    SELECT COUNT(*) INTO v_items_restantes
    FROM public.comanda_detalles
    WHERE comanda_id = v_comanda.id;

    UPDATE public.comandas
    SET precio_total = v_nuevo_total,
        total = v_nuevo_total,
        subtotal = v_nuevo_total,
        updated_at = timezone('utc'::text, now())
    WHERE id = v_comanda.id;

    RETURN jsonb_build_object(
        'success', true,
        'nuevo_total', v_nuevo_total,
        'items_restantes', v_items_restantes,
        'comanda_id', v_comanda.id
    );
END;
$$;

REVOKE ALL ON FUNCTION public.corregir_item_comanda_abierta(UUID, NUMERIC, TEXT) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.corregir_item_comanda_abierta(UUID, NUMERIC, TEXT) TO authenticated, service_role;

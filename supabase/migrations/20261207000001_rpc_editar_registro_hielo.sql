-- ==============================================================================
-- MIGRACIÓN: RPC ATÓMICA PARA EDITAR REGISTRO DIARIO DE HIELO
-- Archivo: supabase/migrations/20261207000001_rpc_editar_registro_hielo.sql
-- ==============================================================================

CREATE OR REPLACE FUNCTION public.editar_registro_hielo(
    p_registro_id UUID,
    p_hielo_sede_1 NUMERIC,
    p_hielo_sede_2 NUMERIC,
    p_bolsas_canceladas NUMERIC DEFAULT NULL,
    p_observaciones TEXT DEFAULT NULL
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
DECLARE
    v_nueva_sede_1 NUMERIC(12, 2);
    v_nueva_sede_2 NUMERIC(12, 2);
    v_canceladas NUMERIC(12, 2);
    v_obs_limpia TEXT := NULLIF(TRIM(COALESCE(p_observaciones, '')), '');

    v_registro RECORD;
    v_registro_actualizado RECORD;
    v_tiene_kardex BOOLEAN := false;

    v_sede_1_id UUID;
    v_sede_2_id UUID;
    v_delta_1 NUMERIC(12, 2) := 0.00;
    v_delta_2 NUMERIC(12, 2) := 0.00;
    v_stock_sede_1 NUMERIC(12, 2) := NULL;
    v_stock_sede_2 NUMERIC(12, 2) := NULL;

    v_sede_step RECORD;
    v_insumo_id UUID;
    v_insumo_stock NUMERIC(12, 2);
    v_stock_actual NUMERIC(12, 2);
    v_kardex_id UUID;
    v_motivo_kardex TEXT;
    v_obs_cambio BOOLEAN := false;
BEGIN
    -- 1. Validaciones estrictas de entrada
    IF p_registro_id IS NULL THEN
        RAISE EXCEPTION 'El identificador del registro de hielo es obligatorio';
    END IF;

    IF p_hielo_sede_1 IS NULL OR p_hielo_sede_2 IS NULL THEN
        RAISE EXCEPTION 'Las cantidades de bolsas de hielo para ambas sedes son obligatorias';
    END IF;

    IF p_hielo_sede_1::text IN ('NaN', 'Infinity', '-Infinity')
       OR p_hielo_sede_2::text IN ('NaN', 'Infinity', '-Infinity') THEN
        RAISE EXCEPTION 'Las cantidades de bolsas de hielo deben ser números finitos';
    END IF;

    v_nueva_sede_1 := ROUND(p_hielo_sede_1::numeric, 2);
    v_nueva_sede_2 := ROUND(p_hielo_sede_2::numeric, 2);

    IF v_nueva_sede_1 < 0 OR v_nueva_sede_2 < 0 THEN
        RAISE EXCEPTION 'Las cantidades de bolsas de hielo no pueden ser negativas';
    END IF;

    IF (v_nueva_sede_1 + v_nueva_sede_2) <= 0 THEN
        RAISE EXCEPTION 'El total de bolsas de hielo del registro debe ser mayor a 0';
    END IF;

    IF p_bolsas_canceladas IS NOT NULL THEN
        IF p_bolsas_canceladas::text IN ('NaN', 'Infinity', '-Infinity') THEN
            RAISE EXCEPTION 'Las bolsas canceladas deben ser un número finito';
        END IF;
        v_canceladas := ROUND(p_bolsas_canceladas::numeric, 2);
        IF v_canceladas < 0 THEN
            RAISE EXCEPTION 'Las bolsas canceladas no pueden ser negativas';
        END IF;
    ELSE
        v_canceladas := NULL;
    END IF;

    -- 2. Bloquear el registro objetivo para serializar ediciones concurrentes
    SELECT *
    INTO v_registro
    FROM public.registro_hielo
    WHERE id = p_registro_id
    FOR UPDATE;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'No se encontró el registro de hielo con ID %', p_registro_id;
    END IF;

    -- Los registros históricos sembrados no tienen kardex; los de registrar_compra_hielo sí
    SELECT EXISTS (
        SELECT 1
        FROM public.kardex_movimientos
        WHERE referencia_id = p_registro_id
    )
    INTO v_tiene_kardex;

    v_delta_1 := v_nueva_sede_1 - COALESCE(v_registro.hielo_sede_1, 0.00);
    v_delta_2 := v_nueva_sede_2 - COALESCE(v_registro.hielo_sede_2, 0.00);
    v_obs_cambio := (v_obs_limpia IS DISTINCT FROM v_registro.observaciones);

    -- 3. Si tiene kardex vivo, ajustar inventario y kardex en orden fijo (SEDE_1 -> SEDE_2)
    IF v_tiene_kardex THEN
        SELECT id
        INTO v_sede_1_id
        FROM public.sedes
        WHERE es_principal = true
        ORDER BY created_at ASC
        LIMIT 1;

        SELECT id
        INTO v_sede_2_id
        FROM public.sedes
        WHERE nombre = 'Sede Secundaria'
        LIMIT 1;

        FOR v_sede_step IN
            SELECT *
            FROM (
                VALUES
                    (1, 'SEDE_1'::text, v_sede_1_id, COALESCE(v_registro.hielo_sede_1, 0.00), v_nueva_sede_1, v_delta_1),
                    (2, 'SEDE_2'::text, v_sede_2_id, COALESCE(v_registro.hielo_sede_2, 0.00), v_nueva_sede_2, v_delta_2)
            ) AS s(orden, codigo, sede_id, anterior, nueva, delta)
            ORDER BY orden ASC
        LOOP
            v_insumo_id := NULL;
            v_insumo_stock := NULL;
            v_stock_actual := NULL;
            v_kardex_id := NULL;
            v_motivo_kardex := COALESCE(
                v_obs_limpia,
                'Compra de hielo (' || v_sede_step.codigo || ' - ' || to_char(v_registro.fecha, 'YYYY-MM-DD') || ')'
            );

            IF v_sede_step.sede_id IS NULL THEN
                IF v_sede_step.delta <> 0 OR v_sede_step.nueva > 0 THEN
                    RAISE EXCEPTION 'No se encontró la sede configurada para %', v_sede_step.codigo;
                END IF;
                CONTINUE;
            END IF;

            IF v_sede_step.delta <> 0 THEN
                -- Bloquear 'Bolsa de Hielo' en la sede correspondiente
                SELECT id, stock_actual
                INTO v_insumo_id, v_insumo_stock
                FROM public.insumos_inventario
                WHERE sede_id = v_sede_step.sede_id
                  AND (LOWER(TRIM(nombre)) = 'bolsa de hielo' OR unidad_medida = 'bolsa_hielo')
                ORDER BY CASE WHEN nombre = 'Bolsa de Hielo' THEN 0 ELSE 1 END
                LIMIT 1
                FOR UPDATE;

                IF v_insumo_id IS NULL THEN
                    IF v_sede_step.delta > 0 THEN
                        INSERT INTO public.insumos_inventario (
                            sede_id,
                            nombre,
                            unidad_medida,
                            stock_actual,
                            stock_minimo,
                            costo_unitario
                        ) VALUES (
                            v_sede_step.sede_id,
                            'Bolsa de Hielo',
                            'bolsa_hielo',
                            0.00,
                            5.00,
                            1.50
                        )
                        ON CONFLICT (sede_id, nombre) DO NOTHING;

                        SELECT id, stock_actual
                        INTO v_insumo_id, v_insumo_stock
                        FROM public.insumos_inventario
                        WHERE sede_id = v_sede_step.sede_id
                          AND (LOWER(TRIM(nombre)) = 'bolsa de hielo' OR unidad_medida = 'bolsa_hielo')
                        ORDER BY CASE WHEN nombre = 'Bolsa de Hielo' THEN 0 ELSE 1 END
                        LIMIT 1
                        FOR UPDATE;

                        IF v_insumo_id IS NULL THEN
                            RAISE EXCEPTION 'No se pudo localizar ni crear el insumo Bolsa de Hielo en %', v_sede_step.codigo;
                        END IF;
                    ELSE
                        RAISE EXCEPTION 'No existe el insumo Bolsa de Hielo en % para aplicar el ajuste de % bolsas (stock actual: 0.00)',
                            v_sede_step.codigo, v_sede_step.delta;
                    END IF;
                END IF;

                -- Validar explícitamente para impedir stock negativo
                IF (v_insumo_stock + v_sede_step.delta) < 0 THEN
                    RAISE EXCEPTION 'Stock insuficiente de Bolsa de Hielo en %. Stock actual: %, ajuste solicitado: %',
                        v_sede_step.codigo, v_insumo_stock, v_sede_step.delta;
                END IF;

                UPDATE public.insumos_inventario
                SET stock_actual = stock_actual + v_sede_step.delta,
                    updated_at = timezone('utc'::text, now())
                WHERE id = v_insumo_id
                  AND (stock_actual + v_sede_step.delta) >= 0
                RETURNING stock_actual INTO v_stock_actual;

                IF NOT FOUND THEN
                    RAISE EXCEPTION 'Stock insuficiente de Bolsa de Hielo en % al aplicar el ajuste solicitado (%)',
                        v_sede_step.codigo, v_sede_step.delta;
                END IF;

                -- Sincronizar kardex_movimientos vinculado al registro y sede
                SELECT id
                INTO v_kardex_id
                FROM public.kardex_movimientos
                WHERE referencia_id = p_registro_id
                  AND sede_origen_id = v_sede_step.sede_id
                  AND tipo_movimiento = 'ENTRADA_COMPRA'
                ORDER BY created_at ASC, id ASC
                LIMIT 1
                FOR UPDATE;

                IF v_sede_step.nueva = 0 THEN
                    IF v_kardex_id IS NOT NULL THEN
                        DELETE FROM public.kardex_movimientos
                        WHERE id = v_kardex_id;
                    END IF;
                ELSIF v_kardex_id IS NOT NULL THEN
                    UPDATE public.kardex_movimientos
                    SET cantidad = v_sede_step.nueva,
                        beneficiario_o_motivo = v_motivo_kardex
                    WHERE id = v_kardex_id;
                ELSE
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
                        v_sede_step.sede_id,
                        'ENTRADA_COMPRA',
                        v_sede_step.nueva,
                        v_motivo_kardex,
                        p_registro_id
                    );
                END IF;
            ELSE
                -- Delta = 0: actualizar motivo en kardex si cambiaron observaciones y registrar stock actual
                IF v_sede_step.nueva > 0 AND v_obs_cambio THEN
                    SELECT id
                    INTO v_kardex_id
                    FROM public.kardex_movimientos
                    WHERE referencia_id = p_registro_id
                      AND sede_origen_id = v_sede_step.sede_id
                      AND tipo_movimiento = 'ENTRADA_COMPRA'
                    ORDER BY created_at ASC, id ASC
                    LIMIT 1
                    FOR UPDATE;

                    IF v_kardex_id IS NOT NULL THEN
                        UPDATE public.kardex_movimientos
                        SET beneficiario_o_motivo = v_motivo_kardex
                        WHERE id = v_kardex_id;
                    END IF;
                END IF;

                SELECT stock_actual
                INTO v_stock_actual
                FROM public.insumos_inventario
                WHERE sede_id = v_sede_step.sede_id
                  AND (LOWER(TRIM(nombre)) = 'bolsa de hielo' OR unidad_medida = 'bolsa_hielo')
                ORDER BY CASE WHEN nombre = 'Bolsa de Hielo' THEN 0 ELSE 1 END
                LIMIT 1;
            END IF;

            IF v_sede_step.codigo = 'SEDE_1' THEN
                v_stock_sede_1 := v_stock_actual;
            ELSE
                v_stock_sede_2 := v_stock_actual;
            END IF;
        END LOOP;
    END IF;

    -- 4. Actualizar public.registro_hielo
    UPDATE public.registro_hielo
    SET hielo_sede_1 = v_nueva_sede_1,
        hielo_sede_2 = v_nueva_sede_2,
        bolsas_canceladas = v_canceladas,
        observaciones = v_obs_limpia,
        updated_at = timezone('utc'::text, now())
    WHERE id = p_registro_id
    RETURNING *
    INTO v_registro_actualizado;

    RETURN jsonb_build_object(
        'success', true,
        'mensaje', 'Registro de hielo actualizado exitosamente',
        'registro_id', v_registro_actualizado.id,
        'fecha', v_registro_actualizado.fecha,
        'orden_registro', v_registro_actualizado.orden_registro,
        'hielo_sede_1', v_registro_actualizado.hielo_sede_1,
        'hielo_sede_2', v_registro_actualizado.hielo_sede_2,
        'total_dia', v_registro_actualizado.total_dia,
        'bolsas_canceladas', v_registro_actualizado.bolsas_canceladas,
        'observaciones', v_registro_actualizado.observaciones,
        'stock_ajustado', (v_tiene_kardex AND (v_delta_1 <> 0 OR v_delta_2 <> 0)),
        'stock_sede_1', v_stock_sede_1,
        'stock_sede_2', v_stock_sede_2
    );
END;
$$;

REVOKE ALL ON FUNCTION public.editar_registro_hielo(UUID, NUMERIC, NUMERIC, NUMERIC, TEXT) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.editar_registro_hielo(UUID, NUMERIC, NUMERIC, NUMERIC, TEXT) TO authenticated, service_role;

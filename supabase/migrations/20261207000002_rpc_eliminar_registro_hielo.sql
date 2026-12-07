-- ==============================================================================
-- MIGRACIÓN: RPC ATÓMICA PARA ELIMINAR REGISTRO DIARIO DE HIELO
-- Archivo: supabase/migrations/20261207000002_rpc_eliminar_registro_hielo.sql
-- ==============================================================================

CREATE OR REPLACE FUNCTION public.eliminar_registro_hielo(
    p_registro_id UUID
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
DECLARE
    v_registro RECORD;
    v_kardex_mov RECORD;
    v_grupo RECORD;
    v_insumo RECORD;
    v_tiene_kardex BOOLEAN := false;
    v_sede_1_id UUID;
    v_sede_2_id UUID;
    v_stock_sede_1 NUMERIC(12, 2) := NULL;
    v_stock_sede_2 NUMERIC(12, 2) := NULL;
BEGIN
    -- 1. Validación de entrada
    IF p_registro_id IS NULL THEN
        RAISE EXCEPTION 'El identificador del registro de hielo es obligatorio';
    END IF;

    -- 2. Bloquear el registro objetivo para serializar mutaciones concurrentes
    SELECT *
    INTO v_registro
    FROM public.registro_hielo
    WHERE id = p_registro_id
    FOR UPDATE;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'No se encontró el registro de hielo con ID %', p_registro_id;
    END IF;

    -- 3. Bloquear movimientos de kardex vinculados y validar integridad de tipo
    FOR v_kardex_mov IN
        SELECT id, insumo_id, sede_origen_id, tipo_movimiento, cantidad
        FROM public.kardex_movimientos
        WHERE referencia_id = p_registro_id
        ORDER BY insumo_id ASC, id ASC
        FOR UPDATE
    LOOP
        v_tiene_kardex := true;

        IF v_kardex_mov.tipo_movimiento <> 'ENTRADA_COMPRA' THEN
            RAISE EXCEPTION 'El registro de hielo % tiene movimientos de kardex de tipo "%" distintos a ENTRADA_COMPRA y no puede eliminarse automáticamente',
                p_registro_id, v_kardex_mov.tipo_movimiento;
        END IF;
    END LOOP;

    -- 4. Si existen movimientos ENTRADA_COMPRA vinculados, revertir stock en orden determinístico
    IF v_tiene_kardex THEN
        FOR v_grupo IN
            SELECT
                insumo_id,
                sede_origen_id,
                SUM(cantidad) AS total_cantidad
            FROM public.kardex_movimientos
            WHERE referencia_id = p_registro_id
              AND tipo_movimiento = 'ENTRADA_COMPRA'
            GROUP BY insumo_id, sede_origen_id
            ORDER BY insumo_id ASC, sede_origen_id ASC
        LOOP
            SELECT *
            INTO v_insumo
            FROM public.insumos_inventario
            WHERE id = v_grupo.insumo_id
              AND sede_id = v_grupo.sede_origen_id
            FOR UPDATE;

            IF NOT FOUND THEN
                RAISE EXCEPTION 'No se encontró el insumo % en la sede % para revertir el stock del registro',
                    v_grupo.insumo_id, v_grupo.sede_origen_id;
            END IF;

            IF v_insumo.stock_actual < v_grupo.total_cantidad THEN
                RAISE EXCEPTION 'No se puede eliminar el registro porque el stock actual de "%" (%) es menor a la cantidad a descontar (%)',
                    v_insumo.nombre, v_insumo.stock_actual, v_grupo.total_cantidad;
            END IF;

            UPDATE public.insumos_inventario
            SET stock_actual = stock_actual - v_grupo.total_cantidad,
                updated_at = timezone('utc'::text, now())
            WHERE id = v_grupo.insumo_id
              AND sede_id = v_grupo.sede_origen_id
              AND stock_actual >= v_grupo.total_cantidad;

            IF NOT FOUND THEN
                RAISE EXCEPTION 'Stock insuficiente o modificado concurrentemente para "%". Cantidad a descontar: %',
                    v_insumo.nombre, v_grupo.total_cantidad;
            END IF;
        END LOOP;

        DELETE FROM public.kardex_movimientos
        WHERE referencia_id = p_registro_id
          AND tipo_movimiento = 'ENTRADA_COMPRA';

        -- Consultar stock actual resultante en Sede 1 y Sede 2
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

        IF v_sede_1_id IS NOT NULL THEN
            SELECT stock_actual
            INTO v_stock_sede_1
            FROM public.insumos_inventario
            WHERE sede_id = v_sede_1_id
              AND (LOWER(TRIM(nombre)) = 'bolsa de hielo' OR unidad_medida = 'bolsa_hielo')
            ORDER BY CASE WHEN nombre = 'Bolsa de Hielo' THEN 0 ELSE 1 END
            LIMIT 1;
        END IF;

        IF v_sede_2_id IS NOT NULL THEN
            SELECT stock_actual
            INTO v_stock_sede_2
            FROM public.insumos_inventario
            WHERE sede_id = v_sede_2_id
              AND (LOWER(TRIM(nombre)) = 'bolsa de hielo' OR unidad_medida = 'bolsa_hielo')
            ORDER BY CASE WHEN nombre = 'Bolsa de Hielo' THEN 0 ELSE 1 END
            LIMIT 1;
        END IF;
    END IF;

    -- 5. Eliminar la fila de public.registro_hielo
    DELETE FROM public.registro_hielo
    WHERE id = p_registro_id;

    RETURN jsonb_build_object(
        'success', true,
        'mensaje', 'Registro de hielo eliminado exitosamente',
        'registro_id', v_registro.id,
        'fecha', v_registro.fecha,
        'orden_registro', v_registro.orden_registro,
        'hielo_sede_1', v_registro.hielo_sede_1,
        'hielo_sede_2', v_registro.hielo_sede_2,
        'total_dia', v_registro.total_dia,
        'stock_ajustado', v_tiene_kardex,
        'stock_sede_1', v_stock_sede_1,
        'stock_sede_2', v_stock_sede_2
    );
END;
$$;

REVOKE ALL ON FUNCTION public.eliminar_registro_hielo(UUID) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.eliminar_registro_hielo(UUID) TO authenticated, service_role;

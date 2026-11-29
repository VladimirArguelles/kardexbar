-- ==============================================================================
-- MIGRACIÓN: MÓDULO REGISTRO HISTÓRICO DE HIELO Y ENDURECIMIENTO DE INVENTARIO
-- Archivo: supabase/migrations/20261129000001_registro_hielo.sql
-- ==============================================================================

-- ------------------------------------------------------------------------------
-- 1. TABLA: public.registro_hielo
-- ------------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS public.registro_hielo (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    fecha DATE NOT NULL,
    orden_registro INT NOT NULL DEFAULT 1,
    hielo_sede_1 NUMERIC(12, 2) NOT NULL DEFAULT 0 CHECK (hielo_sede_1 >= 0),
    hielo_sede_2 NUMERIC(12, 2) NOT NULL DEFAULT 0 CHECK (hielo_sede_2 >= 0),
    agua_sede_2 NUMERIC(12, 2) NOT NULL DEFAULT 0 CHECK (agua_sede_2 >= 0),
    bolsas_canceladas NUMERIC(12, 2) CHECK (bolsas_canceladas IS NULL OR bolsas_canceladas >= 0),
    observaciones TEXT,
    total_dia NUMERIC(12, 2) GENERATED ALWAYS AS (hielo_sede_1 + hielo_sede_2) STORED,
    created_at TIMESTAMPTZ NOT NULL DEFAULT timezone('utc'::text, now()),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT timezone('utc'::text, now()),
    CONSTRAINT uq_registro_hielo_fecha_orden UNIQUE (fecha, orden_registro)
);

CREATE INDEX IF NOT EXISTS idx_registro_hielo_fecha
    ON public.registro_hielo (fecha DESC, orden_registro DESC);

CREATE OR REPLACE TRIGGER trg_registro_hielo_updated_at
    BEFORE UPDATE ON public.registro_hielo
    FOR EACH ROW
    EXECUTE FUNCTION public.actualizar_timestamp_updated_at();

-- ------------------------------------------------------------------------------
-- 2. SEGURIDAD: ROW LEVEL SECURITY (RLS) Y PRIVILEGIOS EN registro_hielo
-- ------------------------------------------------------------------------------
ALTER TABLE public.registro_hielo ENABLE ROW LEVEL SECURITY;

REVOKE ALL ON TABLE public.registro_hielo FROM PUBLIC, anon;
GRANT SELECT, INSERT, UPDATE, DELETE ON TABLE public.registro_hielo TO authenticated, service_role;

DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1
        FROM pg_policies
        WHERE schemaname = 'public'
          AND tablename = 'registro_hielo'
          AND policyname = 'registro_hielo_authenticated_all'
    ) THEN
        CREATE POLICY registro_hielo_authenticated_all
            ON public.registro_hielo
            FOR ALL
            TO authenticated
            USING (true)
            WITH CHECK (true);
    END IF;
END $$;

-- ------------------------------------------------------------------------------
-- 3. CARGA IDEMPOTENTE DEL HISTÓRICO VERIFICADO (146 REGISTROS)
-- ------------------------------------------------------------------------------
INSERT INTO public.registro_hielo (
    fecha,
    orden_registro,
    hielo_sede_1,
    hielo_sede_2,
    agua_sede_2,
    bolsas_canceladas,
    observaciones
)
VALUES
    ('2026-07-01', 1, 5.00, 0.00, 0.00, NULL, 'Inicio de período (16 bolsas saldo anterior excluidas)'),
    ('2026-07-03', 1, 7.00, 0.00, 0.00, NULL, NULL),
    ('2026-07-04', 1, 6.00, 4.00, 0.00, 22.00, 'Cancelado período actual: 22 bolsas (5 + 7 + 6 + 4; excluidas 16 de corte anterior)'),
    ('2026-07-05', 1, 5.00, 0.00, 0.00, NULL, NULL),
    ('2026-07-06', 1, 4.00, 0.00, 0.00, NULL, NULL),
    ('2026-07-07', 1, 8.00, 0.00, 0.00, NULL, NULL),
    ('2026-07-08', 1, 0.00, 4.00, 0.00, NULL, NULL),
    ('2026-07-09', 1, 7.00, 0.00, 0.00, NULL, NULL),
    ('2026-07-11', 1, 8.00, 0.00, 0.00, 36.00, 'Cancelado (5 + 4 + 8 + 4 + 7 + 8 = 36)'),
    ('2026-07-12', 1, 10.00, 3.00, 0.00, NULL, NULL),
    ('2026-07-13', 1, 3.00, 0.00, 0.00, NULL, NULL),
    ('2026-07-14', 1, 5.00, 0.00, 0.00, NULL, NULL),
    ('2026-07-15', 1, 4.00, 0.00, 0.00, NULL, NULL),
    ('2026-07-16', 1, 5.00, 0.00, 0.00, NULL, NULL),
    ('2026-07-17', 1, 4.00, 3.00, 0.00, 37.00, 'Cancelado (10+3+3+5+4+5+4+3 = 37)'),
    ('2026-07-19', 1, 10.00, 5.00, 0.00, NULL, NULL),
    ('2026-07-20', 1, 8.00, 0.00, 0.00, NULL, NULL),
    ('2026-07-23', 1, 4.00, 0.00, 0.00, NULL, NULL),
    ('2026-07-22', 1, 8.00, 0.00, 0.00, NULL, NULL),
    ('2026-07-24', 1, 3.00, 0.00, 0.00, NULL, NULL),
    ('2026-07-25', 1, 6.00, 4.00, 0.00, 40.00, 'Cancelado 40= 48 total'),
    ('2026-07-26', 1, 5.00, 0.00, 0.00, NULL, NULL),
    ('2026-07-27', 1, 5.00, 0.00, 0.00, NULL, NULL),
    ('2026-07-28', 1, 5.00, 0.00, 0.00, NULL, NULL),
    ('2026-07-29', 1, 4.00, 0.00, 0.00, NULL, 'Resumen Julio período actual: 175 bolsas (Sede 1: 147, Sede 2: 28)'),
    ('2026-07-30', 1, 4.00, 5.00, 0.00, NULL, NULL),
    ('2026-07-31', 1, 4.00, 0.00, 0.00, NULL, NULL),
    ('2026-08-01', 1, 8.00, 0.00, 0.00, 40.00, 'Cancelado'),
    ('2026-08-02', 1, 8.00, 0.00, 0.00, NULL, NULL),
    ('2026-08-03', 1, 8.00, 0.00, 0.00, NULL, NULL),
    ('2026-08-04', 1, 2.00, 4.00, 0.00, NULL, NULL),
    ('2026-08-05', 1, 4.00, 0.00, 0.00, NULL, NULL),
    ('2026-08-06', 1, 6.00, 0.00, 0.00, NULL, NULL),
    ('2026-08-07', 1, 4.00, 0.00, 0.00, NULL, NULL),
    ('2026-08-08', 1, 5.00, 4.00, 0.00, 45.00, 'Cancelado'),
    ('2026-08-09', 1, 5.00, 0.00, 0.00, NULL, NULL),
    ('2026-08-10', 1, 6.00, 0.00, 0.00, NULL, NULL),
    ('2026-08-11', 1, 6.00, 4.00, 0.00, NULL, NULL),
    ('2026-08-12', 1, 6.00, 0.00, 0.00, NULL, NULL),
    ('2026-08-13', 1, 5.00, 0.00, 0.00, NULL, NULL),
    ('2026-08-14', 1, 4.00, 0.00, 0.00, NULL, NULL),
    ('2026-08-15', 1, 6.00, 0.00, 0.00, 42.00, 'Corte 42 bolsas'),
    ('2026-08-16', 1, 5.00, 4.00, 0.00, NULL, NULL),
    ('2026-08-17', 1, 5.00, 0.00, 0.00, NULL, NULL),
    ('2026-08-18', 1, 4.00, 0.00, 0.00, NULL, NULL),
    ('2026-08-19', 1, 4.00, 0.00, 0.00, NULL, NULL),
    ('2026-08-20', 1, 4.00, 0.00, 0.00, NULL, NULL),
    ('2026-08-20', 2, 0.00, 3.00, 0.00, NULL, 'Continuación página 3'),
    ('2026-08-22', 1, 6.00, 0.00, 0.00, 35.00, 'Corte 35 bolsas'),
    ('2026-08-23', 1, 3.00, 4.00, 0.00, NULL, 'Nota lateral aplicada: Sede 2 = 4'),
    ('2026-08-25', 1, 8.00, 0.00, 0.00, NULL, NULL),
    ('2026-08-26', 1, 4.00, 0.00, 0.00, NULL, NULL),
    ('2026-08-27', 1, 3.00, 3.00, 0.00, NULL, NULL),
    ('2026-08-28', 1, 10.00, 0.00, 0.00, NULL, NULL),
    ('2026-08-24', 1, 4.00, 0.00, 0.00, NULL, 'Registrado debajo del 28/08'),
    ('2026-08-29', 1, 4.00, 0.00, 0.00, 43.00, 'Corte 43 bolsas'),
    ('2026-08-30', 1, 5.00, 0.00, 0.00, NULL, NULL),
    ('2026-08-31', 1, 3.00, 0.00, 0.00, NULL, NULL),
    ('2026-09-02', 1, 10.00, 0.00, 0.00, NULL, NULL),
    ('2026-09-03', 1, 3.00, 3.00, 0.00, NULL, NULL),
    ('2026-09-05', 1, 6.00, 3.00, 0.00, 33.00, 'Corte 33 bolsas (27 + 6)'),
    ('2026-09-06', 1, 8.00, 0.00, 0.00, NULL, NULL),
    ('2026-09-07', 1, 6.00, 4.00, 0.00, NULL, NULL),
    ('2026-09-08', 1, 3.00, 0.00, 0.00, NULL, NULL),
    ('2026-09-09', 1, 5.00, 0.00, 0.00, NULL, NULL),
    ('2026-09-10', 1, 4.00, 4.00, 0.00, NULL, NULL),
    ('2026-09-11', 1, 4.00, 0.00, 0.00, NULL, NULL),
    ('2026-09-12', 1, 4.00, 0.00, 0.00, 42.00, 'Corte 42 bolsas (34 + 8)'),
    ('2026-09-13', 1, 4.00, 0.00, 0.00, NULL, NULL),
    ('2026-09-14', 1, 6.00, 0.00, 0.00, NULL, NULL),
    ('2026-09-14', 2, 0.00, 4.00, 0.00, NULL, 'Continuación página 4'),
    ('2026-09-15', 1, 4.00, 0.00, 0.00, NULL, NULL),
    ('2026-09-16', 1, 5.00, 0.00, 0.00, NULL, NULL),
    ('2026-09-17', 1, 4.00, 3.00, 0.00, NULL, NULL),
    ('2026-09-18', 1, 4.00, 0.00, 0.00, NULL, NULL),
    ('2026-09-19', 1, 8.00, 0.00, 0.00, 42.00, 'Cancelado (32 + 10)'),
    ('2026-09-20', 1, 3.00, 3.00, 0.00, NULL, NULL),
    ('2026-09-21', 1, 6.00, 0.00, 0.00, NULL, NULL),
    ('2026-09-22', 1, 8.00, 0.00, 0.00, NULL, NULL),
    ('2026-09-23', 1, 4.00, 2.00, 0.00, NULL, NULL),
    ('2026-09-24', 1, 5.00, 0.00, 0.00, NULL, NULL),
    ('2026-09-25', 1, 4.00, 3.00, 0.00, NULL, NULL),
    ('2026-09-26', 1, 4.00, 3.00, 0.00, 45.00, 'Cancelado (34 + 11)'),
    ('2026-09-27', 1, 6.00, 0.00, 0.00, NULL, NULL),
    ('2026-09-28', 1, 5.00, 3.00, 0.00, NULL, NULL),
    ('2026-09-29', 1, 3.00, 0.00, 0.00, NULL, NULL),
    ('2026-09-30', 1, 3.00, 0.00, 0.00, NULL, NULL),
    ('2026-10-01', 1, 7.00, 3.00, 0.00, NULL, NULL),
    ('2026-10-02', 1, 3.00, 0.00, 0.00, NULL, NULL),
    ('2026-10-03', 1, 4.00, 0.00, 0.00, 37.00, 'Cancelado (31 + 6)'),
    ('2026-10-04', 1, 6.00, 4.00, 0.00, NULL, NULL),
    ('2026-10-05', 1, 4.00, 0.00, 0.00, NULL, NULL),
    ('2026-10-06', 1, 6.00, 3.00, 0.00, NULL, NULL),
    ('2026-10-07', 1, 6.00, 0.00, 0.00, NULL, NULL),
    ('2026-10-08', 1, 4.00, 0.00, 0.00, NULL, NULL),
    ('2026-10-09', 1, 3.00, 0.00, 0.00, NULL, NULL),
    ('2026-10-10', 1, 6.00, 0.00, 0.00, 42.00, 'Cancelado (35 + 7)'),
    ('2026-10-11', 1, 7.00, 0.00, 0.00, NULL, NULL),
    ('2026-10-12', 1, 7.00, 0.00, 0.00, NULL, NULL),
    ('2026-10-13', 1, 7.00, 0.00, 0.00, NULL, NULL),
    ('2026-10-14', 1, 3.00, 3.00, 0.00, NULL, NULL),
    ('2026-10-15', 1, 4.00, 0.00, 0.00, NULL, NULL),
    ('2026-10-16', 1, 6.00, 0.00, 0.00, NULL, NULL),
    ('2026-10-17', 1, 6.00, 4.00, 0.00, 47.00, 'Cancelado (40 + 7)'),
    ('2026-10-18', 1, 6.00, 0.00, 0.00, NULL, NULL),
    ('2026-10-19', 1, 6.00, 0.00, 0.00, NULL, NULL),
    ('2026-10-20', 1, 6.00, 0.00, 0.00, NULL, NULL),
    ('2026-10-21', 1, 4.00, 4.00, 0.00, NULL, NULL),
    ('2026-10-22', 1, 4.00, 0.00, 0.00, NULL, NULL),
    ('2026-10-23', 1, 4.00, 0.00, 0.00, NULL, NULL),
    ('2026-10-24', 1, 5.00, 0.00, 0.00, 39.00, 'Cancelado (35 + 4)'),
    ('2026-10-25', 1, 8.00, 0.00, 0.00, NULL, NULL),
    ('2026-10-26', 1, 10.00, 4.00, 0.00, NULL, NULL),
    ('2026-10-27', 1, 5.00, 0.00, 0.00, NULL, NULL),
    ('2026-10-28', 1, 3.00, 0.00, 0.00, NULL, NULL),
    ('2026-10-29', 1, 4.00, 3.00, 0.00, NULL, NULL),
    ('2026-10-30', 1, 3.00, 0.00, 0.00, NULL, NULL),
    ('2026-10-31', 1, 6.00, 0.00, 0.00, 46.00, 'Cancelado (39 + 7)'),
    ('2026-11-01', 1, 6.00, 0.00, 0.00, NULL, NULL),
    ('2026-11-02', 1, 6.00, 2.00, 0.00, NULL, NULL),
    ('2026-11-03', 1, 4.00, 0.00, 0.00, NULL, NULL),
    ('2026-11-04', 1, 4.00, 0.00, 0.00, NULL, NULL),
    ('2026-11-05', 1, 5.00, 3.00, 0.00, NULL, NULL),
    ('2026-11-06', 1, 5.00, 0.00, 0.00, NULL, NULL),
    ('2026-11-07', 1, 4.00, 5.00, 0.00, 44.00, 'Cancelado (37 + 7)'),
    ('2026-11-08', 1, 7.00, 0.00, 0.00, NULL, NULL),
    ('2026-11-09', 1, 4.00, 3.00, 0.00, NULL, NULL),
    ('2026-11-10', 1, 3.00, 0.00, 0.00, NULL, NULL),
    ('2026-11-11', 1, 5.00, 0.00, 0.00, NULL, NULL),
    ('2026-11-12', 1, 5.00, 0.00, 0.00, NULL, NULL),
    ('2026-11-13', 1, 3.00, 3.00, 0.00, NULL, NULL),
    ('2026-11-14', 1, 8.00, 0.00, 0.00, 41.00, 'Cancelado'),
    ('2026-11-15', 1, 8.00, 2.00, 0.00, NULL, NULL),
    ('2026-11-16', 1, 8.00, 0.00, 0.00, NULL, NULL),
    ('2026-11-17', 1, 5.00, 4.00, 0.00, NULL, NULL),
    ('2026-11-18', 1, 5.00, 0.00, 0.00, NULL, NULL),
    ('2026-11-19', 1, 8.00, 0.00, 0.00, NULL, NULL),
    ('2026-11-20', 1, 3.00, 4.00, 0.00, NULL, NULL),
    ('2026-11-21', 1, 10.00, 5.00, 0.00, 57.00, 'Cancelado'),
    ('2026-11-22', 1, 6.00, 0.00, 0.00, NULL, NULL),
    ('2026-11-23', 1, 6.00, 0.00, 0.00, NULL, NULL),
    ('2026-11-24', 1, 5.00, 0.00, 0.00, NULL, NULL),
    ('2026-11-25', 1, 4.00, 0.00, 0.00, NULL, NULL),
    ('2026-11-26', 1, 5.00, 0.00, 0.00, NULL, NULL),
    ('2026-11-27', 1, 6.00, 3.00, 0.00, NULL, NULL),
    ('2026-11-28', 1, 7.00, 2.00, 0.00, 52.00, 'Cancelado (52 bolsas; desglose en corte: Sede 1: 39, Sede 2: 13)')
ON CONFLICT (fecha, orden_registro) DO UPDATE SET
    hielo_sede_1 = EXCLUDED.hielo_sede_1,
    hielo_sede_2 = EXCLUDED.hielo_sede_2,
    agua_sede_2 = EXCLUDED.agua_sede_2,
    bolsas_canceladas = EXCLUDED.bolsas_canceladas,
    observaciones = EXCLUDED.observaciones,
    updated_at = timezone('utc'::text, now());

-- ------------------------------------------------------------------------------
-- 4. ASEGURAR INSUMO 'Bolsa de Hielo' EN AMBAS SEDES (SIN ELIMINAR OTROS)
-- ------------------------------------------------------------------------------
INSERT INTO public.insumos_inventario (
    sede_id,
    nombre,
    unidad_medida,
    stock_actual,
    stock_minimo,
    costo_unitario
)
SELECT
    s.id,
    'Bolsa de Hielo',
    'bolsa_hielo',
    0.00,
    5.00,
    1.50
FROM public.sedes s
WHERE s.nombre IN ('Sede Principal', 'Sede Secundaria')
ON CONFLICT (sede_id, nombre) DO NOTHING;

-- ------------------------------------------------------------------------------
-- 5. RPCs ATÓMICAS DE REGISTRO DE HIELO Y ENDURECIMIENTO DE INVENTARIO
-- ------------------------------------------------------------------------------

-- 5.1. RPC: get_resumen_registro_hielo
CREATE OR REPLACE FUNCTION public.get_resumen_registro_hielo(
    p_fecha_inicio DATE DEFAULT NULL,
    p_fecha_fin DATE DEFAULT NULL
)
RETURNS JSONB
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
DECLARE
    v_result JSONB;
BEGIN
    SELECT jsonb_build_object(
        'fecha_min', MIN(fecha),
        'fecha_max', MAX(fecha),
        'total_sede_1', COALESCE(SUM(hielo_sede_1), 0.00),
        'total_sede_2', COALESCE(SUM(hielo_sede_2), 0.00),
        'total_general', COALESCE(SUM(total_dia), 0.00),
        'total_canceladas', COALESCE(SUM(bolsas_canceladas), 0.00),
        'total_registros', COUNT(*)
    )
    INTO v_result
    FROM public.registro_hielo
    WHERE (p_fecha_inicio IS NULL OR fecha >= p_fecha_inicio)
      AND (p_fecha_fin IS NULL OR fecha <= p_fecha_fin);

    RETURN v_result;
END;
$$;

REVOKE ALL ON FUNCTION public.get_resumen_registro_hielo(DATE, DATE) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.get_resumen_registro_hielo(DATE, DATE) TO authenticated, service_role;

-- 5.2. RPC: registrar_compra_hielo
CREATE OR REPLACE FUNCTION public.registrar_compra_hielo(
    p_fecha DATE DEFAULT NULL,
    p_sede_codigo TEXT DEFAULT 'SEDE_1',
    p_cantidad NUMERIC DEFAULT 0,
    p_bolsas_canceladas NUMERIC DEFAULT NULL,
    p_observaciones TEXT DEFAULT NULL
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
DECLARE
    v_sede_codigo TEXT := UPPER(TRIM(COALESCE(p_sede_codigo, '')));
    v_cantidad NUMERIC(12, 2);
    v_canceladas NUMERIC(12, 2);
    v_fecha DATE;
    v_orden INT;
    v_sede_id UUID;
    v_insumo_id UUID;
    v_registro_id UUID;
    v_stock_actual NUMERIC(12, 2);
    v_hielo_sede_1 NUMERIC(12, 2) := 0.00;
    v_hielo_sede_2 NUMERIC(12, 2) := 0.00;
    v_obs_limpia TEXT := NULLIF(TRIM(COALESCE(p_observaciones, '')), '');
BEGIN
    IF p_cantidad IS NULL THEN
        RAISE EXCEPTION 'La cantidad de bolsas de hielo es obligatoria';
    END IF;

    v_cantidad := ROUND(p_cantidad::numeric, 2);
    IF v_cantidad <= 0 THEN
        RAISE EXCEPTION 'La cantidad de bolsas de hielo debe ser mayor a 0';
    END IF;

    IF v_sede_codigo NOT IN ('SEDE_1', 'SEDE_2') THEN
        RAISE EXCEPTION 'Código de sede inválido: "%". Debe ser SEDE_1 o SEDE_2', p_sede_codigo;
    END IF;

    IF p_bolsas_canceladas IS NOT NULL THEN
        v_canceladas := ROUND(p_bolsas_canceladas::numeric, 2);
        IF v_canceladas < 0 THEN
            RAISE EXCEPTION 'Las bolsas canceladas no pueden ser negativas';
        END IF;
    ELSE
        v_canceladas := NULL;
    END IF;

    v_fecha := COALESCE(p_fecha, (timezone('America/Caracas', now()))::date);

    IF v_sede_codigo = 'SEDE_1' THEN
        SELECT id INTO v_sede_id
        FROM public.sedes
        WHERE es_principal = true
        ORDER BY created_at ASC
        LIMIT 1;
        v_hielo_sede_1 := v_cantidad;
    ELSE
        SELECT id INTO v_sede_id
        FROM public.sedes
        WHERE nombre = 'Sede Secundaria'
        LIMIT 1;
        v_hielo_sede_2 := v_cantidad;
    END IF;

    IF v_sede_id IS NULL THEN
        RAISE EXCEPTION 'No se encontró la sede configurada para %', v_sede_codigo;
    END IF;

    -- Serializar cálculo de orden_registro por fecha para evitar colisiones concurrentes
    PERFORM pg_advisory_xact_lock(hashtext('registro_hielo_' || v_fecha::text));

    v_orden := COALESCE(
        (SELECT MAX(orden_registro) FROM public.registro_hielo WHERE fecha = v_fecha),
        0
    ) + 1;

    INSERT INTO public.registro_hielo (
        fecha,
        orden_registro,
        hielo_sede_1,
        hielo_sede_2,
        agua_sede_2,
        bolsas_canceladas,
        observaciones
    ) VALUES (
        v_fecha,
        v_orden,
        v_hielo_sede_1,
        v_hielo_sede_2,
        0.00,
        v_canceladas,
        v_obs_limpia
    )
    RETURNING id INTO v_registro_id;

    -- Asegurar y bloquear 'Bolsa de Hielo' en la sede correspondiente
    SELECT id INTO v_insumo_id
    FROM public.insumos_inventario
    WHERE sede_id = v_sede_id
      AND (LOWER(TRIM(nombre)) = 'bolsa de hielo' OR unidad_medida = 'bolsa_hielo')
    ORDER BY CASE WHEN nombre = 'Bolsa de Hielo' THEN 0 ELSE 1 END
    LIMIT 1
    FOR UPDATE;

    IF v_insumo_id IS NULL THEN
        INSERT INTO public.insumos_inventario (
            sede_id,
            nombre,
            unidad_medida,
            stock_actual,
            stock_minimo,
            costo_unitario
        ) VALUES (
            v_sede_id,
            'Bolsa de Hielo',
            'bolsa_hielo',
            0.00,
            5.00,
            1.50
        )
        ON CONFLICT (sede_id, nombre) DO NOTHING;

        SELECT id INTO v_insumo_id
        FROM public.insumos_inventario
        WHERE sede_id = v_sede_id
          AND (LOWER(TRIM(nombre)) = 'bolsa de hielo' OR unidad_medida = 'bolsa_hielo')
        ORDER BY CASE WHEN nombre = 'Bolsa de Hielo' THEN 0 ELSE 1 END
        LIMIT 1
        FOR UPDATE;
    END IF;

    IF v_insumo_id IS NULL THEN
        RAISE EXCEPTION 'No se pudo localizar ni crear el insumo Bolsa de Hielo en la sede';
    END IF;

    UPDATE public.insumos_inventario
    SET stock_actual = stock_actual + v_cantidad,
        updated_at = timezone('utc'::text, now())
    WHERE id = v_insumo_id
    RETURNING stock_actual INTO v_stock_actual;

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
        'ENTRADA_COMPRA',
        v_cantidad,
        COALESCE(
            v_obs_limpia,
            'Compra de hielo (' || v_sede_codigo || ' - ' || to_char(v_fecha, 'YYYY-MM-DD') || ')'
        ),
        v_registro_id
    );

    RETURN jsonb_build_object(
        'success', true,
        'mensaje', 'Compra de hielo registrada exitosamente',
        'registro_id', v_registro_id,
        'fecha', v_fecha,
        'orden_registro', v_orden,
        'sede_codigo', v_sede_codigo,
        'sede_id', v_sede_id,
        'insumo_id', v_insumo_id,
        'cantidad', v_cantidad,
        'bolsas_canceladas', v_canceladas,
        'stock_actual', v_stock_actual
    );
END;
$$;

REVOKE ALL ON FUNCTION public.registrar_compra_hielo(DATE, TEXT, NUMERIC, NUMERIC, TEXT) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.registrar_compra_hielo(DATE, TEXT, NUMERIC, NUMERIC, TEXT) TO authenticated, service_role;

-- 5.3. RPC endurecida: registrar_merma (conservando firma exacta)
CREATE OR REPLACE FUNCTION public.registrar_merma(
    p_insumo_id UUID,
    p_sede_id UUID,
    p_cantidad NUMERIC,
    p_motivo TEXT
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
DECLARE
    v_insumo RECORD;
BEGIN
    IF p_cantidad IS NULL OR p_cantidad <= 0 THEN
        RAISE EXCEPTION 'La cantidad de merma debe ser mayor a 0';
    END IF;

    IF p_insumo_id IS NULL OR p_sede_id IS NULL THEN
        RAISE EXCEPTION 'Debe especificar el insumo y la sede';
    END IF;

    SELECT * INTO v_insumo
    FROM public.insumos_inventario
    WHERE id = p_insumo_id
      AND sede_id = p_sede_id
    FOR UPDATE;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Insumo no encontrado en la sede indicada';
    END IF;

    IF v_insumo.stock_actual < p_cantidad THEN
        RAISE EXCEPTION 'Stock insuficiente. Disponible: %, solicitado: %',
            v_insumo.stock_actual, p_cantidad;
    END IF;

    UPDATE public.insumos_inventario
    SET stock_actual = stock_actual - p_cantidad,
        updated_at = timezone('utc'::text, now())
    WHERE id = p_insumo_id
      AND sede_id = p_sede_id
      AND stock_actual >= p_cantidad;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Stock insuficiente o el stock cambió mientras se procesaba la merma';
    END IF;

    INSERT INTO public.kardex_movimientos (
        fecha,
        insumo_id,
        sede_origen_id,
        tipo_movimiento,
        cantidad,
        beneficiario_o_motivo
    ) VALUES (
        timezone('utc'::text, now()),
        p_insumo_id,
        p_sede_id,
        'MERMA',
        p_cantidad,
        COALESCE(NULLIF(TRIM(COALESCE(p_motivo, '')), ''), 'Merma / Rotura')
    );

    RETURN jsonb_build_object('success', true, 'mensaje', 'Merma registrada exitosamente');
END;
$$;

REVOKE ALL ON FUNCTION public.registrar_merma(UUID, UUID, NUMERIC, TEXT) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.registrar_merma(UUID, UUID, NUMERIC, TEXT) TO authenticated, service_role;

-- 5.4. RPC endurecida: registrar_traslado_sedes (conservando firma exacta)
CREATE OR REPLACE FUNCTION public.registrar_traslado_sedes(
    p_insumo_nombre TEXT,
    p_sede_origen_id UUID,
    p_sede_destino_id UUID,
    p_cantidad NUMERIC,
    p_motivo TEXT DEFAULT 'Traslado inter-sede'::text
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
DECLARE
    v_insumo_origen RECORD;
    v_insumo_destino_id UUID;
BEGIN
    IF p_cantidad IS NULL OR p_cantidad <= 0 THEN
        RAISE EXCEPTION 'La cantidad de traslado debe ser mayor a 0';
    END IF;

    IF p_sede_origen_id IS NULL OR p_sede_destino_id IS NULL THEN
        RAISE EXCEPTION 'Debe especificar la sede origen y la sede destino';
    END IF;

    IF p_sede_origen_id = p_sede_destino_id THEN
        RAISE EXCEPTION 'La sede origen y la sede destino no pueden ser iguales';
    END IF;

    IF NULLIF(TRIM(COALESCE(p_insumo_nombre, '')), '') IS NULL THEN
        RAISE EXCEPTION 'Debe especificar el nombre del insumo';
    END IF;

    -- Buscar y bloquear insumo en sede origen
    SELECT * INTO v_insumo_origen
    FROM public.insumos_inventario
    WHERE sede_id = p_sede_origen_id
      AND LOWER(TRIM(nombre)) = LOWER(TRIM(p_insumo_nombre))
    LIMIT 1
    FOR UPDATE;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'El insumo "%" no existe en la sede de origen', p_insumo_nombre;
    END IF;

    IF v_insumo_origen.stock_actual < p_cantidad THEN
        RAISE EXCEPTION 'Stock insuficiente para trasladar "%". Disponible: %, solicitado: %',
            p_insumo_nombre, v_insumo_origen.stock_actual, p_cantidad;
    END IF;

    -- Descontar stock en sede origen de forma atómica
    UPDATE public.insumos_inventario
    SET stock_actual = stock_actual - p_cantidad,
        updated_at = timezone('utc'::text, now())
    WHERE id = v_insumo_origen.id
      AND sede_id = p_sede_origen_id
      AND stock_actual >= p_cantidad;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Stock insuficiente o el stock cambió mientras se procesaba el traslado';
    END IF;

    -- Buscar o crear insumo en sede destino y bloquearlo
    SELECT id INTO v_insumo_destino_id
    FROM public.insumos_inventario
    WHERE sede_id = p_sede_destino_id
      AND LOWER(TRIM(nombre)) = LOWER(TRIM(p_insumo_nombre))
    LIMIT 1
    FOR UPDATE;

    IF v_insumo_destino_id IS NULL THEN
        INSERT INTO public.insumos_inventario (
            sede_id,
            nombre,
            unidad_medida,
            stock_actual,
            stock_minimo,
            costo_unitario
        ) VALUES (
            p_sede_destino_id,
            v_insumo_origen.nombre,
            v_insumo_origen.unidad_medida,
            0.00,
            v_insumo_origen.stock_minimo,
            v_insumo_origen.costo_unitario
        )
        ON CONFLICT (sede_id, nombre) DO NOTHING;

        SELECT id INTO v_insumo_destino_id
        FROM public.insumos_inventario
        WHERE sede_id = p_sede_destino_id
          AND LOWER(TRIM(nombre)) = LOWER(TRIM(p_insumo_nombre))
        LIMIT 1
        FOR UPDATE;
    END IF;

    IF v_insumo_destino_id IS NULL THEN
        RAISE EXCEPTION 'No se pudo resolver el insumo "%" en la sede de destino', p_insumo_nombre;
    END IF;

    UPDATE public.insumos_inventario
    SET stock_actual = stock_actual + p_cantidad,
        updated_at = timezone('utc'::text, now())
    WHERE id = v_insumo_destino_id;

    -- Registrar movimiento en kardex
    INSERT INTO public.kardex_movimientos (
        fecha,
        insumo_id,
        sede_origen_id,
        sede_destino_id,
        tipo_movimiento,
        cantidad,
        beneficiario_o_motivo
    ) VALUES (
        timezone('utc'::text, now()),
        v_insumo_origen.id,
        p_sede_origen_id,
        p_sede_destino_id,
        'TRASLADO',
        p_cantidad,
        COALESCE(NULLIF(TRIM(COALESCE(p_motivo, '')), ''), 'Traslado inter-sede')
    );

    RETURN jsonb_build_object(
        'success', true,
        'mensaje', 'Traslado realizado exitosamente',
        'insumo', v_insumo_origen.nombre,
        'cantidad', p_cantidad
    );
END;
$$;

REVOKE ALL ON FUNCTION public.registrar_traslado_sedes(TEXT, UUID, UUID, NUMERIC, TEXT) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.registrar_traslado_sedes(TEXT, UUID, UUID, NUMERIC, TEXT) TO authenticated, service_role;

-- 5.5. RPC endurecida: registrar_movimiento_hielo (conservando firma exacta)
CREATE OR REPLACE FUNCTION public.registrar_movimiento_hielo(
    p_sede_id UUID,
    p_tipo_movimiento TEXT,
    p_cantidad NUMERIC,
    p_motivo TEXT,
    p_sede_destino_id UUID DEFAULT NULL::uuid
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
DECLARE
    v_insumo RECORD;
    v_insumo_id UUID;
    v_tipo TEXT := UPPER(TRIM(COALESCE(p_tipo_movimiento, '')));
BEGIN
    IF p_cantidad IS NULL OR p_cantidad <= 0 THEN
        RAISE EXCEPTION 'La cantidad debe ser mayor a 0';
    END IF;

    IF p_sede_id IS NULL THEN
        RAISE EXCEPTION 'Debe especificar la sede';
    END IF;

    IF v_tipo NOT IN ('COMPRA', 'ENTRADA_COMPRA', 'MERMA', 'DESHIELO', 'TRASLADO') THEN
        RAISE EXCEPTION 'Tipo de movimiento de hielo no reconocido';
    END IF;

    -- Buscar y bloquear 'Bolsa de Hielo' en la sede indicada
    SELECT * INTO v_insumo
    FROM public.insumos_inventario
    WHERE sede_id = p_sede_id
      AND (LOWER(TRIM(nombre)) = 'bolsa de hielo' OR unidad_medida = 'bolsa_hielo')
    ORDER BY CASE WHEN nombre = 'Bolsa de Hielo' THEN 0 ELSE 1 END
    LIMIT 1
    FOR UPDATE;

    IF NOT FOUND THEN
        IF v_tipo IN ('MERMA', 'DESHIELO', 'TRASLADO') THEN
            RAISE EXCEPTION 'Stock insuficiente de Bolsa de Hielo en la sede indicada (disponible: 0, solicitado: %)', p_cantidad;
        END IF;

        INSERT INTO public.insumos_inventario (
            sede_id,
            nombre,
            unidad_medida,
            stock_actual,
            stock_minimo,
            costo_unitario
        ) VALUES (
            p_sede_id,
            'Bolsa de Hielo',
            'bolsa_hielo',
            0.00,
            5.00,
            1.50
        )
        ON CONFLICT (sede_id, nombre) DO NOTHING;

        SELECT * INTO v_insumo
        FROM public.insumos_inventario
        WHERE sede_id = p_sede_id
          AND (LOWER(TRIM(nombre)) = 'bolsa de hielo' OR unidad_medida = 'bolsa_hielo')
        ORDER BY CASE WHEN nombre = 'Bolsa de Hielo' THEN 0 ELSE 1 END
        LIMIT 1
        FOR UPDATE;
    END IF;

    v_insumo_id := v_insumo.id;

    IF v_tipo IN ('COMPRA', 'ENTRADA_COMPRA') THEN
        UPDATE public.insumos_inventario
        SET stock_actual = stock_actual + p_cantidad,
            costo_unitario = CASE WHEN costo_unitario <= 0 THEN 1.50 ELSE costo_unitario END,
            updated_at = timezone('utc'::text, now())
        WHERE id = v_insumo_id
          AND sede_id = p_sede_id;

        INSERT INTO public.kardex_movimientos (
            fecha,
            insumo_id,
            sede_origen_id,
            tipo_movimiento,
            cantidad,
            beneficiario_o_motivo
        ) VALUES (
            timezone('utc'::text, now()),
            v_insumo_id,
            p_sede_id,
            'ENTRADA_COMPRA',
            p_cantidad,
            COALESCE(NULLIF(TRIM(COALESCE(p_motivo, '')), ''), 'Compra de bolsas de hielo')
        );

        RETURN jsonb_build_object('success', true, 'mensaje', 'Entrada de compra registrada exitosamente');
    ELSIF v_tipo IN ('MERMA', 'DESHIELO') THEN
        RETURN public.registrar_merma(
            v_insumo_id,
            p_sede_id,
            p_cantidad,
            COALESCE(NULLIF(TRIM(COALESCE(p_motivo, '')), ''), 'Deshielo / Merma de hielo')
        );
    ELSE
        IF p_sede_destino_id IS NULL THEN
            RAISE EXCEPTION 'Debe especificar la sede de destino para el traslado de hielo';
        END IF;

        RETURN public.registrar_traslado_sedes(
            v_insumo.nombre,
            p_sede_id,
            p_sede_destino_id,
            p_cantidad,
            p_motivo
        );
    END IF;
END;
$$;

REVOKE ALL ON FUNCTION public.registrar_movimiento_hielo(UUID, TEXT, NUMERIC, TEXT, UUID) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.registrar_movimiento_hielo(UUID, TEXT, NUMERIC, TEXT, UUID) TO authenticated, service_role;

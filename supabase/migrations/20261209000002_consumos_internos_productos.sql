-- Registra consumos internos desde el catálogo de productos y conserva el
-- precio/nombre aplicado en el momento del registro.

CREATE TABLE public.consumos_internos_productos (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    sede_id UUID NOT NULL REFERENCES public.sedes(id) ON DELETE RESTRICT,
    producto_barra_id UUID NOT NULL REFERENCES public.productos_barra(id) ON DELETE RESTRICT,
    nombre_producto TEXT NOT NULL,
    cantidad NUMERIC(12, 2) NOT NULL CHECK (cantidad > 0),
    precio_unitario NUMERIC(12, 2) NOT NULL CHECK (precio_unitario >= 0),
    monto_total NUMERIC(24, 2)
        GENERATED ALWAYS AS (round(cantidad * precio_unitario, 2)) STORED,
    tipo TEXT NOT NULL CHECK (tipo IN ('CONSUMO_DUENO', 'CONSUMO_TRABAJADOR')),
    beneficiario TEXT NOT NULL CHECK (BTRIM(beneficiario) <> ''),
    motivo TEXT,
    fecha TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE INDEX consumos_internos_productos_sede_fecha_idx
    ON public.consumos_internos_productos (sede_id, fecha DESC);

CREATE INDEX consumos_internos_productos_producto_fecha_idx
    ON public.consumos_internos_productos (producto_barra_id, fecha DESC);

CREATE INDEX kardex_movimientos_referencia_id_idx
    ON public.kardex_movimientos (referencia_id)
    WHERE referencia_id IS NOT NULL;

ALTER TABLE public.consumos_internos_productos ENABLE ROW LEVEL SECURITY;

REVOKE ALL ON TABLE public.consumos_internos_productos
    FROM PUBLIC, anon, authenticated;
GRANT SELECT ON TABLE public.consumos_internos_productos TO authenticated, service_role;
GRANT ALL ON TABLE public.consumos_internos_productos TO service_role;

CREATE POLICY consumos_internos_productos_authenticated_select
    ON public.consumos_internos_productos
    FOR SELECT
    TO authenticated
    USING (true);

CREATE OR REPLACE FUNCTION public.registrar_consumo_producto_barra(
    p_producto_barra_id UUID,
    p_sede_id UUID,
    p_cantidad NUMERIC,
    p_tipo TEXT,
    p_beneficiario TEXT,
    p_motivo TEXT
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public, pg_temp
AS $$
DECLARE
    v_producto RECORD;
    v_receta RECORD;
    v_item RECORD;
    v_tipo_norm TEXT;
    v_tiene_receta BOOLEAN := false;
    v_ingredientes JSONB := '[]'::jsonb;
    v_insumo_id UUID;
    v_conteo_receta INTEGER := 0;
    v_conteo_sede INTEGER := 0;
    v_conteo_coincidencias INTEGER := 0;
    v_procesados INTEGER := 0;
    v_consumo_id UUID := gen_random_uuid();
    v_fecha TIMESTAMPTZ := now();
    v_beneficiario TEXT := NULLIF(BTRIM(p_beneficiario), '');
    v_motivo TEXT := NULLIF(BTRIM(p_motivo), '');
BEGIN
    IF v_beneficiario IS NULL THEN
        RAISE EXCEPTION 'Debe indicar el beneficiario del consumo';
    END IF;

    IF p_cantidad IS NULL OR p_cantidad <= 0 THEN
        RAISE EXCEPTION 'La cantidad debe ser mayor a 0';
    END IF;

    IF p_cantidad <> round(p_cantidad, 2) THEN
        RAISE EXCEPTION 'La cantidad debe tener como máximo dos decimales';
    END IF;

    v_tipo_norm := UPPER(BTRIM(p_tipo));
    IF v_tipo_norm IS NULL
       OR v_tipo_norm NOT IN ('CONSUMO_DUENO', 'CONSUMO_TRABAJADOR') THEN
        RAISE EXCEPTION 'Tipo de consumo no válido. Debe ser CONSUMO_DUENO o CONSUMO_TRABAJADOR';
    END IF;

    IF p_sede_id IS NULL OR NOT EXISTS (
        SELECT 1 FROM public.sedes s WHERE s.id = p_sede_id
    ) THEN
        RAISE EXCEPTION 'La sede especificada no existe';
    END IF;

    SELECT p.id, p.nombre, p.categoria, p.precio_venta, p.es_receta, p.activo
    INTO v_producto
    FROM public.productos_barra p
    WHERE p.id = p_producto_barra_id
    FOR UPDATE;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Producto de barra no encontrado';
    END IF;

    IF NOT v_producto.activo THEN
        RAISE EXCEPTION 'El producto de barra no está activo';
    END IF;

    IF v_producto.categoria NOT IN (
        'Cocteles',
        'Sin Alcohol & Jugos',
        'Licores & Destilados',
        'Cervezas',
        'Ofertas & Servicios'
    ) THEN
        RAISE EXCEPTION 'La categoría del producto no permite consumos internos';
    END IF;

    FOR v_receta IN
        SELECT r.insumo_id, r.cantidad_requerida
        FROM public.recetas_escandallo r
        WHERE r.producto_barra_id = v_producto.id
        ORDER BY r.insumo_id
        FOR SHARE OF r
    LOOP
        v_conteo_receta := v_conteo_receta + 1;
        v_ingredientes := v_ingredientes || jsonb_build_array(
            jsonb_build_object(
                'insumo_id', v_receta.insumo_id,
                'cantidad', round(v_receta.cantidad_requerida * p_cantidad, 2)
            )
        );
    END LOOP;

    v_tiene_receta := v_conteo_receta > 0;

    IF v_tiene_receta THEN
        SELECT count(*)
        INTO v_conteo_sede
        FROM jsonb_to_recordset(v_ingredientes)
            AS ingrediente(insumo_id UUID, cantidad NUMERIC)
        JOIN public.insumos_inventario i
          ON i.id = ingrediente.insumo_id
         AND i.sede_id = p_sede_id;

        IF v_conteo_sede <> v_conteo_receta THEN
            RAISE EXCEPTION 'La receta contiene insumos que no pertenecen a la sede indicada';
        END IF;
    ELSE
        IF v_producto.es_receta THEN
            RAISE EXCEPTION 'El producto está marcado como receta, pero no tiene ingredientes configurados';
        END IF;

        SELECT count(*)
        INTO v_conteo_coincidencias
        FROM public.insumos_inventario i
        WHERE i.sede_id = p_sede_id
          AND lower(btrim(i.nombre)) = lower(btrim(v_producto.nombre));

        IF v_conteo_coincidencias = 0 THEN
            RAISE EXCEPTION 'El producto no tiene receta ni un insumo con nombre coincidente en la sede indicada';
        ELSIF v_conteo_coincidencias > 1 THEN
            RAISE EXCEPTION 'Hay más de un insumo con nombre coincidente en la sede indicada';
        END IF;

        SELECT i.id
        INTO v_insumo_id
        FROM public.insumos_inventario i
        WHERE i.sede_id = p_sede_id
          AND lower(btrim(i.nombre)) = lower(btrim(v_producto.nombre));

        v_ingredientes := jsonb_build_array(
            jsonb_build_object('insumo_id', v_insumo_id, 'cantidad', p_cantidad)
        );
    END IF;

    FOR v_item IN
        SELECT i.id, i.stock_actual, ingrediente.cantidad
        FROM jsonb_to_recordset(v_ingredientes)
            AS ingrediente(insumo_id UUID, cantidad NUMERIC)
        JOIN public.insumos_inventario i
          ON i.id = ingrediente.insumo_id
         AND i.sede_id = p_sede_id
         AND (
             v_tiene_receta
             OR lower(btrim(i.nombre)) = lower(btrim(v_producto.nombre))
         )
        ORDER BY i.id
        FOR UPDATE OF i
    LOOP
        v_procesados := v_procesados + 1;

        IF v_item.cantidad <= 0 THEN
            RAISE EXCEPTION 'La cantidad calculada de un insumo es menor que la precisión del inventario';
        END IF;

        IF v_item.stock_actual < v_item.cantidad THEN
            RAISE EXCEPTION 'Stock insuficiente para el insumo %. Disponible: %, solicitado: %',
                v_item.id, v_item.stock_actual, v_item.cantidad;
        END IF;

        UPDATE public.insumos_inventario
        SET stock_actual = stock_actual - v_item.cantidad,
            updated_at = now()
        WHERE id = v_item.id
          AND sede_id = p_sede_id
          AND stock_actual >= v_item.cantidad;

        IF NOT FOUND THEN
            RAISE EXCEPTION 'El stock cambió mientras se procesaba el consumo';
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
            v_fecha,
            v_item.id,
            p_sede_id,
            v_tipo_norm,
            v_item.cantidad,
            'Beneficiario: ' || COALESCE(v_beneficiario, 'No especificado')
                || COALESCE(' | Motivo: ' || v_motivo, ''),
            v_consumo_id
        );
    END LOOP;

    IF v_procesados <> jsonb_array_length(v_ingredientes) THEN
        RAISE EXCEPTION 'No se pudieron bloquear todos los insumos de la receta';
    END IF;

    INSERT INTO public.consumos_internos_productos (
        id,
        sede_id,
        producto_barra_id,
        nombre_producto,
        cantidad,
        precio_unitario,
        tipo,
        beneficiario,
        motivo,
        fecha
    ) VALUES (
        v_consumo_id,
        p_sede_id,
        v_producto.id,
        v_producto.nombre,
        p_cantidad,
        v_producto.precio_venta,
        v_tipo_norm,
        v_beneficiario,
        v_motivo,
        v_fecha
    );

    RETURN jsonb_build_object(
        'success', true,
        'mensaje', 'Consumo interno registrado exitosamente'
    );
END;
$$;

REVOKE ALL ON FUNCTION public.registrar_consumo_producto_barra(UUID, UUID, NUMERIC, TEXT, TEXT, TEXT)
    FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.registrar_consumo_producto_barra(UUID, UUID, NUMERIC, TEXT, TEXT, TEXT)
    TO authenticated, service_role;

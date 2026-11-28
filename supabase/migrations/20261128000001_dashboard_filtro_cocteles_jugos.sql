-- Agrega el filtro 'COCTELES Y JUGOS' a get_dashboard_analytics para ver ingresos
-- exclusivos de cócteles, jugos, nestea y malteadas (sin cervezas ni baldes).

CREATE OR REPLACE FUNCTION public.get_dashboard_analytics(
    p_fecha_inicio date,
    p_fecha_fin date,
    p_categoria_filtro text DEFAULT 'VENTA REAL'::text,
    p_mesero_filtro text DEFAULT 'TODOS'::text
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public'
AS $function$
DECLARE
    v_filtro TEXT := UPPER(TRIM(COALESCE(p_categoria_filtro, 'VENTA REAL')));
    v_mesero TEXT := UPPER(TRIM(COALESCE(p_mesero_filtro, 'TODOS')));
    v_total_ingresos NUMERIC := 0;
    v_top_3_dias JSONB := '[]'::jsonb;
    v_top_5_productos JSONB := '[]'::jsonb;
    v_top_5_clientes JSONB := '[]'::jsonb;
    v_total_diferencias NUMERIC := 0;
    v_meseros_disponibles JSONB := '[]'::jsonb;
    v_diferencias_detalle JSONB := '[]'::jsonb;
BEGIN
    IF p_fecha_inicio IS NULL THEN
        p_fecha_inicio := CURRENT_DATE;
    END IF;
    IF p_fecha_fin IS NULL THEN
        p_fecha_fin := CURRENT_DATE;
    END IF;

    IF v_filtro = 'MERMAS' THEN
        WITH precio_insumo AS (
            SELECT DISTINCT ON (p.insumo_id)
                p.insumo_id,
                p.nombre AS producto_nombre,
                CASE
                    WHEN COALESCE(p.factor_unidades, 1) > 0 THEN COALESCE(p.precio, 0) / p.factor_unidades
                    ELSE COALESCE(p.precio, 0)
                END AS precio_unitario_calc
            FROM public.productos p
            WHERE p.insumo_id IS NOT NULL
              AND p.activo = true
            ORDER BY p.insumo_id, p.factor_unidades ASC, p.precio DESC
        ),
        mermas_filtradas AS (
            SELECT
                mk.fecha::date AS fecha_dia,
                COALESCE(pi.producto_nombre, i.nombre, 'Insumo') AS nombre_item,
                COALESCE(mk.cantidad, 0) AS cantidad,
                COALESCE(mk.cantidad, 0) * COALESCE(pi.precio_unitario_calc, 0) AS monto_valorizado
            FROM public.movimientos_kardex mk
            LEFT JOIN public.insumos i ON i.id = mk.insumo_id
            LEFT JOIN precio_insumo pi ON pi.insumo_id = mk.insumo_id
            WHERE mk.tipo_movimiento = 'MERMA'
              AND mk.fecha::date BETWEEN p_fecha_inicio AND p_fecha_fin
        )
        SELECT
            COALESCE((SELECT SUM(monto_valorizado) FROM mermas_filtradas), 0),
            COALESCE((
                SELECT jsonb_agg(row_to_json(d))
                FROM (
                    SELECT
                        to_char(fecha_dia, 'YYYY-MM-DD') AS fecha,
                        CASE EXTRACT(ISODOW FROM fecha_dia)
                            WHEN 1 THEN 'Lunes'
                            WHEN 2 THEN 'Martes'
                            WHEN 3 THEN 'Miércoles'
                            WHEN 4 THEN 'Jueves'
                            WHEN 5 THEN 'Viernes'
                            WHEN 6 THEN 'Sábado'
                            WHEN 7 THEN 'Domingo'
                        END AS dia_semana,
                        ROUND(SUM(monto_valorizado)::numeric, 2) AS total
                    FROM mermas_filtradas
                    GROUP BY fecha_dia
                    ORDER BY total DESC, fecha_dia DESC
                    LIMIT 3
                ) d
            ), '[]'::jsonb),
            COALESCE((
                SELECT jsonb_agg(row_to_json(p))
                FROM (
                    SELECT
                        nombre_item AS nombre,
                        ROUND(SUM(cantidad)::numeric, 2) AS cantidad_total,
                        ROUND(SUM(monto_valorizado)::numeric, 2) AS total_dinero
                    FROM mermas_filtradas
                    GROUP BY nombre_item
                    ORDER BY cantidad_total DESC, total_dinero DESC
                    LIMIT 5
                ) p
            ), '[]'::jsonb)
        INTO v_total_ingresos, v_top_3_dias, v_top_5_productos;

        v_top_5_clientes := '[]'::jsonb;
    ELSIF v_filtro = 'COCTELES Y JUGOS' THEN
        WITH lineas_filtradas AS (
            SELECT
                c.id AS comanda_id,
                c.fecha,
                COALESCE(
                    NULLIF(TRIM(c.dia_semana), ''),
                    CASE EXTRACT(ISODOW FROM c.fecha)
                        WHEN 1 THEN 'Lunes'
                        WHEN 2 THEN 'Martes'
                        WHEN 3 THEN 'Miércoles'
                        WHEN 4 THEN 'Jueves'
                        WHEN 5 THEN 'Viernes'
                        WHEN 6 THEN 'Sábado'
                        WHEN 7 THEN 'Domingo'
                    END
                ) AS dia_semana,
                COALESCE(NULLIF(TRIM(c.cliente), ''), 'CLIENTE BARRA') AS cliente,
                p.id AS producto_id,
                COALESCE(p.nombre, 'Producto') AS producto_nombre,
                COALESCE(dc.cantidad, 0) AS cantidad,
                COALESCE(dc.total_linea, dc.cantidad * dc.precio_unitario, 0) AS monto_linea
            FROM public.detalle_comandas dc
            JOIN public.comandas c ON c.id = dc.comanda_id
            LEFT JOIN public.canales_origen co ON co.id = c.canal_id
            JOIN public.productos p ON p.id = dc.producto_id
            WHERE c.fecha BETWEEN p_fecha_inicio AND p_fecha_fin
              AND UPPER(COALESCE(co.codigo, '')) IN ('VENTA_REGULAR', 'REGULAR', 'CUMPLEANEROS', 'CUMPLEANOS', 'RESERVACIONES', 'COMBOS')
              AND UPPER(COALESCE(c.cliente, '')) NOT LIKE '%CORTESIA%'
              AND UPPER(COALESCE(co.codigo, '')) <> 'CORTESIA'
              AND UPPER(COALESCE(p.nombre, '')) NOT LIKE '%CERVEZA%'
              AND UPPER(COALESCE(p.nombre, '')) NOT LIKE '%BALDE%'
              AND (
                  p.categoria IN ('Cocteles', 'Cócteles', 'Jugos')
                  OR (
                      p.categoria = 'Sin Alcohol & Jugos'
                      AND (
                          UPPER(COALESCE(p.nombre, '')) LIKE '%JUGO%'
                          OR UPPER(COALESCE(p.nombre, '')) LIKE '%LIMONADA%'
                          OR UPPER(COALESCE(p.nombre, '')) LIKE '%NESTEA%'
                          OR UPPER(COALESCE(p.nombre, '')) LIKE '%MALTEADA%'
                      )
                  )
              )
        )
        SELECT
            COALESCE((SELECT ROUND(SUM(monto_linea)::numeric, 2) FROM lineas_filtradas), 0),
            COALESCE((
                SELECT jsonb_agg(row_to_json(d))
                FROM (
                    SELECT
                        to_char(fecha, 'YYYY-MM-DD') AS fecha,
                        MAX(dia_semana) AS dia_semana,
                        ROUND(SUM(monto_linea)::numeric, 2) AS total
                    FROM lineas_filtradas
                    GROUP BY fecha
                    ORDER BY total DESC, fecha DESC
                    LIMIT 3
                ) d
            ), '[]'::jsonb),
            COALESCE((
                SELECT jsonb_agg(row_to_json(prod))
                FROM (
                    SELECT
                        producto_nombre AS nombre,
                        ROUND(SUM(cantidad)::numeric, 2) AS cantidad_total,
                        ROUND(SUM(monto_linea)::numeric, 2) AS total_dinero
                    FROM lineas_filtradas
                    GROUP BY producto_id, producto_nombre
                    ORDER BY cantidad_total DESC, total_dinero DESC
                    LIMIT 5
                ) prod
            ), '[]'::jsonb),
            COALESCE((
                SELECT jsonb_agg(row_to_json(cli))
                FROM (
                    SELECT
                        cliente,
                        ROUND(SUM(monto_linea)::numeric, 2) AS total_dinero,
                        COUNT(DISTINCT comanda_id)::int AS comandas_count
                    FROM lineas_filtradas
                    GROUP BY cliente
                    ORDER BY total_dinero DESC, comandas_count DESC
                    LIMIT 5
                ) cli
            ), '[]'::jsonb)
        INTO v_total_ingresos, v_top_3_dias, v_top_5_productos, v_top_5_clientes;
    ELSE
        WITH comandas_filtradas AS (
            SELECT
                c.id,
                c.fecha,
                COALESCE(
                    NULLIF(TRIM(c.dia_semana), ''),
                    CASE EXTRACT(ISODOW FROM c.fecha)
                        WHEN 1 THEN 'Lunes'
                        WHEN 2 THEN 'Martes'
                        WHEN 3 THEN 'Miércoles'
                        WHEN 4 THEN 'Jueves'
                        WHEN 5 THEN 'Viernes'
                        WHEN 6 THEN 'Sábado'
                        WHEN 7 THEN 'Domingo'
                    END
                ) AS dia_semana,
                COALESCE(NULLIF(TRIM(c.cliente), ''), 'CLIENTE BARRA') AS cliente,
                COALESCE(c.total, 0) AS total,
                UPPER(COALESCE(co.codigo, '')) AS canal_codigo,
                UPPER(COALESCE(co.nombre, '')) AS canal_nombre
            FROM public.comandas c
            LEFT JOIN public.canales_origen co ON co.id = c.canal_id
            WHERE c.fecha BETWEEN p_fecha_inicio AND p_fecha_fin
              AND (
                  v_filtro = 'VER TODO'
                  OR (
                      v_filtro = 'VENTA REAL'
                      AND UPPER(COALESCE(co.codigo, '')) IN ('VENTA_REGULAR', 'REGULAR', 'CUMPLEANEROS', 'CUMPLEANOS', 'RESERVACIONES', 'COMBOS')
                      AND UPPER(COALESCE(c.cliente, '')) NOT LIKE '%CORTESIA%'
                      AND UPPER(COALESCE(co.codigo, '')) <> 'CORTESIA'
                  )
                  OR (
                      v_filtro = 'CONSUMO INTERNO'
                      AND UPPER(COALESCE(co.codigo, '')) IN ('T_PELUCHE', 'T_TRABAJADORES')
                  )
                  OR (
                      v_filtro = 'DESCOLCHE'
                      AND UPPER(COALESCE(co.codigo, '')) IN ('DESCOLCHE', 'DESCORCHE')
                  )
                  OR (
                      v_filtro = 'CORTESIA'
                      AND (
                          UPPER(COALESCE(c.cliente, '')) LIKE '%CORTESIA%'
                          OR UPPER(COALESCE(co.codigo, '')) = 'CORTESIA'
                          OR UPPER(COALESCE(co.nombre, '')) LIKE '%CORTESIA%'
                      )
                  )
              )
        )
        SELECT
            COALESCE((SELECT ROUND(SUM(total)::numeric, 2) FROM comandas_filtradas), 0),
            COALESCE((
                SELECT jsonb_agg(row_to_json(d))
                FROM (
                    SELECT
                        to_char(fecha, 'YYYY-MM-DD') AS fecha,
                        MAX(dia_semana) AS dia_semana,
                        ROUND(SUM(total)::numeric, 2) AS total
                    FROM comandas_filtradas
                    GROUP BY fecha
                    ORDER BY total DESC, fecha DESC
                    LIMIT 3
                ) d
            ), '[]'::jsonb),
            COALESCE((
                SELECT jsonb_agg(row_to_json(prod))
                FROM (
                    SELECT
                        COALESCE(p.nombre, 'Producto') AS nombre,
                        ROUND(SUM(COALESCE(dc.cantidad, 0))::numeric, 2) AS cantidad_total,
                        ROUND(SUM(COALESCE(dc.total_linea, dc.cantidad * dc.precio_unitario, 0))::numeric, 2) AS total_dinero
                    FROM public.detalle_comandas dc
                    JOIN comandas_filtradas cf ON cf.id = dc.comanda_id
                    JOIN public.productos p ON p.id = dc.producto_id
                    GROUP BY p.id, p.nombre
                    ORDER BY cantidad_total DESC, total_dinero DESC
                    LIMIT 5
                ) prod
            ), '[]'::jsonb),
            COALESCE((
                SELECT jsonb_agg(row_to_json(cli))
                FROM (
                    SELECT
                        cliente,
                        ROUND(SUM(total)::numeric, 2) AS total_dinero,
                        COUNT(*)::int AS comandas_count
                    FROM comandas_filtradas
                    WHERE canal_codigo NOT IN ('T_PELUCHE', 'T_TRABAJADORES')
                    GROUP BY cliente
                    ORDER BY total_dinero DESC, comandas_count DESC
                    LIMIT 5
                ) cli
            ), '[]'::jsonb)
        INTO v_total_ingresos, v_top_3_dias, v_top_5_productos, v_top_5_clientes;
    END IF;

    SELECT
        COALESCE((
            SELECT jsonb_agg(m_name ORDER BY m_name)
            FROM (
                SELECT DISTINCT COALESCE(NULLIF(TRIM(ad.mesero), ''), 'SIN ASIGNAR') AS m_name
                FROM public.auditoria_diferencias ad
                WHERE ad.fecha BETWEEN p_fecha_inicio AND p_fecha_fin
                  AND (
                      COALESCE(ad.cant_barra, 0) <> COALESCE(ad.cant_caja, 0)
                      OR COALESCE(ad.total_diferencia, 0) <> 0
                  )
            ) sub_m
        ), '[]'::jsonb)
    INTO v_meseros_disponibles;

    WITH dif_filtradas AS (
        SELECT
            ad.fecha,
            COALESCE(NULLIF(TRIM(ad.mesero), ''), 'SIN ASIGNAR') AS mesero,
            COALESCE(NULLIF(TRIM(ad.cliente), ''), 'N/A') AS cliente,
            COALESCE(p.nombre, 'Producto') AS producto,
            COALESCE(ad.cant_caja, 0) AS cant_caja,
            COALESCE(ad.cant_barra, 0) AS cant_barra,
            (COALESCE(ad.cant_barra, 0) - COALESCE(ad.cant_caja, 0)) AS diferencia_unidades,
            COALESCE(ad.total_diferencia, 0) AS total_diferencia
        FROM public.auditoria_diferencias ad
        LEFT JOIN public.productos p ON p.id = ad.producto_id
        WHERE ad.fecha BETWEEN p_fecha_inicio AND p_fecha_fin
          AND (
              COALESCE(ad.cant_barra, 0) <> COALESCE(ad.cant_caja, 0)
              OR COALESCE(ad.total_diferencia, 0) <> 0
          )
          AND (
              v_mesero = 'TODOS'
              OR UPPER(COALESCE(NULLIF(TRIM(ad.mesero), ''), 'SIN ASIGNAR')) = v_mesero
          )
        ORDER BY ad.fecha DESC, ad.created_at DESC
    )
    SELECT
        COALESCE((SELECT ROUND(SUM(total_diferencia)::numeric, 2) FROM dif_filtradas), 0),
        COALESCE((
            SELECT jsonb_agg(jsonb_build_object(
                'fecha', to_char(fecha, 'YYYY-MM-DD'),
                'mesero', mesero,
                'cliente', cliente,
                'producto', producto,
                'cant_caja', cant_caja,
                'cant_barra', cant_barra,
                'diferencia_unidades', diferencia_unidades,
                'total_diferencia', total_diferencia
            ))
            FROM dif_filtradas
        ), '[]'::jsonb)
    INTO v_total_diferencias, v_diferencias_detalle;

    RETURN jsonb_build_object(
        'total_ingresos', ROUND(COALESCE(v_total_ingresos, 0)::numeric, 2),
        'top_3_dias', v_top_3_dias,
        'top_5_productos', v_top_5_productos,
        'top_5_clientes', v_top_5_clientes,
        'diferencias', jsonb_build_object(
            'total_diferencias', ROUND(COALESCE(v_total_diferencias, 0)::numeric, 2),
            'meseros_disponibles', v_meseros_disponibles,
            'detalle', v_diferencias_detalle
        )
    );
END;
$function$;

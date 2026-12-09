#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
KardexBar - Script de Asentamiento Consolidado
Ejecuta la migración limpia de los 4 datasets consolidados a Supabase:
1. kardexbar_catalogo_limpio.csv (53 productos)
2. kardexbar_ventas_limpias.csv (2,482 ventas)
3. kardexbar_diferencias_limpias.csv (15 diferencias)
4. kardexbar_mermas_limpias.csv (4 mermas)
"""

import os
import re
import sys
import uuid
import pandas as pd
from dotenv import load_dotenv
from supabase import create_client, Client

# 1. Configuración de entorno y cliente Supabase
BASE_DIR = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
ENV_PATH = os.path.join(BASE_DIR, ".env")
load_dotenv(dotenv_path=ENV_PATH, override=True)

SUPABASE_URL = os.environ.get("SUPABASE_URL")
SUPABASE_KEY = os.environ.get("SUPABASE_KEY")

if not SUPABASE_URL or not SUPABASE_KEY:
    print("ERROR: SUPABASE_URL o SUPABASE_KEY no están definidas en .env")
    sys.exit(1)

supabase: Client = create_client(SUPABASE_URL, SUPABASE_KEY)
print(f"Conectado a Supabase: {SUPABASE_URL}")

# 2. Paso 1: Asegurar Categorías y Canales de Origen
print("\n--- PASO 1: ASEGURAR CATEGORÍAS Y CANALES ---")
TARGET_CATEGORIAS = [
    "Cervezas",
    "Cocteles",
    "Sin Alcohol & Jugos",
    "Licores & Destilados",
    "Servicios & Descorche"
]

cat_res = supabase.table("categorias").select("id, nombre").execute()
existing_cats = {c["nombre"]: c["id"] for c in cat_res.data}
cat_map = {}

# Mapear nombres existentes y normalizados
for name, cid in existing_cats.items():
    cat_map[name] = cid
    cat_map[name.upper()] = cid
    if name == "Cócteles":
        cat_map["COCTELES"] = cid
        cat_map["Cocteles"] = cid

for cat_name in TARGET_CATEGORIAS:
    if cat_name not in cat_map:
        print(f"Insertando categoría faltante: {cat_name}")
        new_cat = {
            "id": str(uuid.uuid4()),
            "nombre": cat_name,
            "activo": True
        }
        res = supabase.table("categorias").insert(new_cat).execute()
        cid = res.data[0]["id"]
        cat_map[cat_name] = cid
        cat_map[cat_name.upper()] = cid
    else:
        print(f"Categoría confirmada: {cat_name} (ID: {cat_map[cat_name]})")

TARGET_CANALES = {
    "VENTA_REGULAR": ("Venta Regular", False),
    "T_PELUCHE": ("Cuenta Interna Peluche", True),
    "CUMPLEANEROS": ("Cumpleañeros", False),
    "T_TRABAJADORES": ("Consumo Trabajadores", True),
    "RESERVACIONES": ("Reservaciones", False),
    "COMBOS": ("Combos", False),
    "DESCOLCHE": ("Servicio de Descorche / Descolche", False),
}

can_res = supabase.table("canales_origen").select("id, codigo, nombre").execute()
existing_canales = {c["codigo"]: c["id"] for c in can_res.data}
canal_map = {k: v for k, v in existing_canales.items()}

for codigo, (nombre, es_interna) in TARGET_CANALES.items():
    if codigo not in canal_map:
        print(f"Insertando canal faltante: {codigo} ({nombre})")
        new_canal = {
            "id": str(uuid.uuid4()),
            "codigo": codigo,
            "nombre": nombre,
            "es_cuenta_interna": es_interna,
            "activo": True
        }
        res = supabase.table("canales_origen").insert(new_canal).execute()
        cid = res.data[0]["id"]
        canal_map[codigo] = cid
    else:
        print(f"Canal confirmado: {codigo} (ID: {canal_map[codigo]})")

# 3. Paso 2: Cargar Catálogo Limpio (53 productos)
print("\n--- PASO 2: CARGAR PRODUCTOS DEL CATÁLOGO LIMPIO (53 PRODUCTOS) ---")
cat_csv_path = os.path.join(BASE_DIR, "migracion", "kardexbar_catalogo_limpio.csv")
df_cat = pd.read_csv(cat_csv_path)
print(f"Leídos {len(df_cat)} registros de {cat_csv_path}")

prod_res = supabase.table("productos").select("id, codigo, nombre, precio, factor_unidades, categoria_id").execute()
existing_prods = {p["nombre"].strip().upper(): p for p in prod_res.data}
prod_map = {}

for _, row in df_cat.iterrows():
    p_name = str(row["producto_clean"]).strip()
    p_key = p_name.upper()
    cat_clean = str(row["categoria_clean"]).strip()
    cid = cat_map.get(cat_clean) or cat_map.get(cat_clean.upper()) or list(cat_map.values())[0]
    factor = float(row["factor"])
    precio_ref = float(row["precio_referencia"])

    if p_key in existing_prods:
        curr = existing_prods[p_key]
        pid = curr["id"]
        prod_map[p_key] = pid
        update_data = {
            "categoria_id": cid,
            "categoria": cat_clean,
            "factor_unidades": factor,
        }
        # Solo actualizar precio si actualmente está en 0 o no tiene precio
        curr_precio = float(curr.get("precio") or 0.0)
        if curr_precio <= 0:
            update_data["precio"] = precio_ref

        supabase.table("productos").update(update_data).eq("id", pid).execute()
        print(f"Producto actualizado: {p_name} (Factor: {factor}, Precio BD: {curr_precio or precio_ref})")
    else:
        pid = str(uuid.uuid4())
        prod_map[p_key] = pid
        slug = re.sub(r"[^A-Z0-9]+", "-", p_key).strip("-")[:18]
        codigo = f"PROD-{slug}-{pid[:4].upper()}"
        new_prod = {
            "id": pid,
            "codigo": codigo,
            "nombre": p_name,
            "descripcion": f"Catálogo consolidado - {cat_clean}",
            "categoria": cat_clean,
            "categoria_id": cid,
            "unidad_medida": "UND",
            "costo_unitario": 0.0,
            "es_inventariable": True,
            "stock_actual": 0.0,
            "stock_minimo": 0.0,
            "activo": True,
            "precio": precio_ref,
            "factor_unidades": factor
        }
        supabase.table("productos").insert(new_prod).execute()
        print(f"Producto creado: {p_name} (Código: {codigo}, Factor: {factor}, Precio: {precio_ref})")

# 4. Paso 3: Limpiar intento histórico anterior y migrar Ventas Limpias (2,482 registros)
print("\n--- PASO 3: LIMPIEZA PREVIA Y MIGRACIÓN EN LOTES DE VENTAS LIMPIAS ---")

# Desactivar triggers de stock para la inserción masiva histórica
print("Desactivando triggers en detalle_comandas...")
supabase.rpc("admin_disable_detalle_triggers").execute()

try:
    # Depurar registros previos importados por Libro1 para garantizar idempotencia
    print("Depurando registros históricos anteriores con origen_excel_raw...")
    while True:
        old_cmds_res = supabase.table("comandas").select("id").not_.is_("origen_excel_raw", "null").limit(500).execute()
        old_cmd_ids = [c["id"] for c in old_cmds_res.data]
        if not old_cmd_ids:
            break
        print(f"  > Eliminando lote de {len(old_cmd_ids)} comandas históricas previas...")
        supabase.table("detalle_comandas").delete().in_("comanda_id", old_cmd_ids).execute()
        supabase.table("movimientos_kardex").delete().in_("referencia_id", old_cmd_ids).execute()
        supabase.table("comandas").delete().in_("id", old_cmd_ids).execute()
    print("Registros de ventas históricas previas eliminados correctamente.")

    # Cargar kardexbar_ventas_limpias.csv
    ventas_csv_path = os.path.join(BASE_DIR, "migracion", "kardexbar_ventas_limpias.csv")
    df_ventas = pd.read_csv(ventas_csv_path)
    total_ventas = len(df_ventas)
    print(f"Leídos {total_ventas} registros de {ventas_csv_path}")

    comandas_to_insert = []
    detalles_to_insert = []

    for idx, row in df_ventas.iterrows():
        comanda_id = str(uuid.uuid4())
        detalle_id = str(uuid.uuid4())

        fecha_val = str(row["fecha"]).strip()
        dia_semana_val = str(row["dia_semana"]).strip()
        cliente_val = str(row["cliente"]).strip() if pd.notna(row["cliente"]) else "CLIENTE BARRA"
        canal_cod = str(row["canal_codigo"]).strip()
        canal_id_val = canal_map.get(canal_cod) or canal_map.get("VENTA_REGULAR")
        origen_raw_val = str(row["origen_excel_raw"]).strip()

        cat_val = str(row["categoria"]).strip()
        p_name = str(row["producto"]).strip()
        p_id = prod_map.get(p_name.upper())

        if not p_id:
            # Fallback búsqueda
            for k, v in prod_map.items():
                if p_name.upper() in k or k in p_name.upper():
                    p_id = v
                    break

        cant_val = float(row["cantidad"])
        unidades_kardex_val = float(row["unidades_kardex"])
        pu_val = float(row["precio_unitario"])
        total_val = float(row["total"])
        ticket_num = f"CMD-HIST-{idx+1:05d}"

        comandas_to_insert.append({
            "id": comanda_id,
            "numero_ticket": ticket_num,
            "fecha": fecha_val,
            "dia_semana": dia_semana_val,
            "cliente": cliente_val,
            "canal_id": canal_id_val,
            "origen_excel_raw": origen_raw_val,
            "metodo_pago": "HISTORICO_EXCEL",
            "subtotal": total_val,
            "descuento": 0.0,
            "total": total_val,
            "precio_total": total_val,
            "estado": "CERRADA",
            "mesa": "BARRA",
            "ronda": 1,
            "notas": f"Migración consolidada - {p_name} x{cant_val}"
        })

        detalles_to_insert.append({
            "id": detalle_id,
            "comanda_id": comanda_id,
            "producto_id": p_id,
            "categoria_clasificada": cat_val,
            "cantidad": cant_val,
            "unidades_descontadas": unidades_kardex_val,
            "precio_unitario": pu_val,
            "total": total_val,
            "total_linea": total_val
        })

    # Inserción en lotes de 500
    BATCH_SIZE = 500
    print(f"Insertando {len(comandas_to_insert)} comandas y detalles en lotes de {BATCH_SIZE}...")

    for i in range(0, total_ventas, BATCH_SIZE):
        batch_end = min(i + BATCH_SIZE, total_ventas)
        cmd_chunk = comandas_to_insert[i:batch_end]
        det_chunk = detalles_to_insert[i:batch_end]

        supabase.table("comandas").insert(cmd_chunk).execute()
        supabase.table("detalle_comandas").insert(det_chunk).execute()
        print(f"  > Lote procesado: registros {i+1} a {batch_end} de {total_ventas}")

    print("✓ Las 2,482 ventas se insertaron exitosamente en comandas y detalle_comandas.")

finally:
    # Reactivar disparadores siempre
    print("Reactivando triggers en detalle_comandas...")
    supabase.rpc("admin_enable_detalle_triggers").execute()
    print("✓ Triggers reactivados.")

# 5. Paso 4: Auditoría de Diferencias (15) y Mermas (4)
print("\n--- PASO 4: AUDITORÍA DE DIFERENCIAS (15) Y MERMAS (4) ---")

# 4.1 Auditoría de diferencias
dif_csv_path = os.path.join(BASE_DIR, "migracion", "kardexbar_diferencias_limpias.csv")
df_dif = pd.read_csv(dif_csv_path)

# Limpiar diferencias anteriores de migración
supabase.table("auditoria_diferencias").delete().like("observacion", "%kardexbar_diferencias_limpias%").execute()
supabase.table("auditoria_diferencias").delete().like("observacion", "%Libro1.csv - DIFERENCIAS_CERVEZAS%").execute()

dif_rows = []
for _, row in df_dif.iterrows():
    p_name = str(row["producto"]).strip().upper()
    p_id = prod_map.get(p_name)
    dif_rows.append({
        "fecha": str(row["fecha"]).strip(),
        "cliente": str(row["cliente"]).strip() if pd.notna(row["cliente"]) else "CLIENTE DIFERENCIA",
        "mesero": str(row["mesero"]).strip() if pd.notna(row["mesero"]) else "MESERO/CAJERO",
        "producto_id": p_id,
        "precio_unitario": float(row["precio_unitario"]),
        "cant_caja": float(row["cant_caja"]),
        "cant_barra": float(row["cant_barra"]),
        "diferencia": float(row["diferencia_u"]),
        "total_diferencia": float(row["total_diferencia"]),
        "observacion": "Migración kardexbar_diferencias_limpias.csv"
    })

if dif_rows:
    supabase.table("auditoria_diferencias").insert(dif_rows).execute()
    print(f"✓ Insertados {len(dif_rows)} registros en auditoria_diferencias.")

# 4.2 Mermas en movimientos_kardex
mer_csv_path = os.path.join(BASE_DIR, "migracion", "kardexbar_mermas_limpias.csv")
df_mer = pd.read_csv(mer_csv_path)

# Limpiar mermas previas de migración
supabase.table("movimientos_kardex").delete().eq("tipo_movimiento", "MERMA").like("motivo", "%Merma registrada%").execute()

# Mapeo de insumos para mermas
insumos_res = supabase.table("insumos").select("id, nombre").execute()
insumos_map = {i["nombre"].strip().upper(): i["id"] for i in insumos_res.data}

merma_rows = []
for _, row in df_mer.iterrows():
    p_name = str(row["producto"]).strip().upper()
    insumo_id = insumos_map.get(p_name)
    if not insumo_id:
        for iname, iid in insumos_map.items():
            if p_name in iname or iname in p_name:
                insumo_id = iid
                break

    if not insumo_id:
        print(f"ADVERTENCIA: No se encontró insumo para {p_name}, usando insumo por defecto")
        insumo_id = list(insumos_map.values())[0]

    cant = float(row["cantidad"])
    resp = str(row["responsable"]).strip()
    fecha_merma = f"{str(row['fecha']).strip()}T12:00:00Z"

    merma_rows.append({
        "insumo_id": insumo_id,
        "tipo_movimiento": "MERMA",
        "cantidad": cant,
        "motivo": f"Merma registrada - {resp} ({p_name})",
        "destino": "Barra Principal",
        "fecha": fecha_merma
    })

if merma_rows:
    supabase.table("movimientos_kardex").insert(merma_rows).execute()
    print(f"✓ Insertados {len(merma_rows)} registros de MERMA en movimientos_kardex.")

print("\n==========================================")
print("¡CONSOLIDACIÓN HISTÓRICA COMPLETADA CON ÉXITO!")
print("==========================================")

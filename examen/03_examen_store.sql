-- =====================================================================
-- KINETIKA STORE · Partes 2, 3 y 4
-- Se ejecuta después de 01_ddl_store.sql y 02_dml_examen.sql, sobre la base kinetika.
-- Secciones: 1. DML · 2. DQL · 3. PL/pgSQL
-- Las sentencias que deben fallar van comentadas, con el mensaje real de PostgreSQL.
-- (En el DETAIL de algunos errores aparecen ids: dependen de los datos de cada base.)
-- =====================================================================

-- Los nombres con tilde (Cañaveral) van en UTF-8: así psql en Windows los lee bien.
SET client_encoding = 'UTF8';


/* =====================================================================
   1. DML · Cambios del 30 de noviembre
   ===================================================================== */

-- ---------------------------------------------------------------------
-- 1.1 Reabastecimiento del 30 de noviembre a las 7:00 a. m. (entrevista 1)
-- ---------------------------------------------------------------------

-- ANTES: lo que hay de los 4 productos que llegaron (las sedes sin renglón salen con NULL)
SELECT b.name AS sede, p.sku, bs.id AS renglon, bs.quantity AS unidades
FROM (VALUES
    ('Kinetika Cabecera',   'SUP-WHEY-1K'),
    ('Kinetika El Poblado', 'BEB-PROT-330'),
    ('Kinetika El Poblado', 'ROP-CAMI-DRY'),
    ('Kinetika Cañaveral',  'SUP-PRE-300')
) AS v (sede, sku)
JOIN org.branches b ON b.name = v.sede
JOIN store.products p ON p.sku = v.sku
LEFT JOIN store.branch_stock bs ON bs.branch_id = b.id AND bs.product_id = p.id
ORDER BY b.name, p.sku;
-- Cabecera SUP-WHEY-1K = 8 · El Poblado BEB-PROT-330 = 12 · El Poblado ROP-CAMI-DRY = NULL · Cañaveral SUP-PRE-300 = NULL

BEGIN;

-- a) Las sedes que ya tenían el producto: se suman las unidades
UPDATE store.branch_stock bs
SET quantity = bs.quantity + v.unidades
FROM (VALUES
    ('Kinetika Cabecera',   'SUP-WHEY-1K',  10),
    ('Kinetika El Poblado', 'BEB-PROT-330', 12),
    ('Kinetika El Poblado', 'ROP-CAMI-DRY',  6),
    ('Kinetika Cañaveral',  'SUP-PRE-300',   4)
) AS v (sede, sku, unidades)
JOIN org.branches b ON b.name = v.sede
JOIN store.products p ON p.sku = v.sku
WHERE bs.branch_id = b.id
  AND bs.product_id = p.id;
-- UPDATE 2

-- b) Las sedes que no lo tenían: se crea el renglón con lo que llegó
INSERT INTO store.branch_stock (quantity, branch_id, product_id)
SELECT v.unidades, b.id, p.id
FROM (VALUES
    ('Kinetika Cabecera',   'SUP-WHEY-1K',  10),
    ('Kinetika El Poblado', 'BEB-PROT-330', 12),
    ('Kinetika El Poblado', 'ROP-CAMI-DRY',  6),
    ('Kinetika Cañaveral',  'SUP-PRE-300',   4)
) AS v (sede, sku, unidades)
JOIN org.branches b ON b.name = v.sede
JOIN store.products p ON p.sku = v.sku
WHERE NOT EXISTS (
    SELECT 1 FROM store.branch_stock bs WHERE bs.branch_id = b.id AND bs.product_id = p.id
);
-- INSERT 0 2

-- c) Kárdex: una entrada REABASTECIMIENTO por cada producto que llegó (sin pedido)
INSERT INTO store.stock_movements (moved_at, movement_type, quantity, reason, branch_stock_id)
SELECT TIMESTAMP '2026-11-30 07:00', 'REABASTECIMIENTO', v.unidades, 'Llegada de mercancía del proveedor', bs.id
FROM (VALUES
    ('Kinetika Cabecera',   'SUP-WHEY-1K',  10),
    ('Kinetika El Poblado', 'BEB-PROT-330', 12),
    ('Kinetika El Poblado', 'ROP-CAMI-DRY',  6),
    ('Kinetika Cañaveral',  'SUP-PRE-300',   4)
) AS v (sede, sku, unidades)
JOIN org.branches b ON b.name = v.sede
JOIN store.products p ON p.sku = v.sku
JOIN store.branch_stock bs ON bs.branch_id = b.id AND bs.product_id = p.id
ORDER BY bs.id;
-- INSERT 0 4

COMMIT;

-- DESPUÉS: inventario y kárdex de los 4 productos
SELECT b.name AS sede, p.sku, bs.id AS renglon, bs.quantity AS unidades
FROM (VALUES
    ('Kinetika Cabecera',   'SUP-WHEY-1K'),
    ('Kinetika El Poblado', 'BEB-PROT-330'),
    ('Kinetika El Poblado', 'ROP-CAMI-DRY'),
    ('Kinetika Cañaveral',  'SUP-PRE-300')
) AS v (sede, sku)
JOIN org.branches b ON b.name = v.sede
JOIN store.products p ON p.sku = v.sku
LEFT JOIN store.branch_stock bs ON bs.branch_id = b.id AND bs.product_id = p.id
ORDER BY b.name, p.sku;
-- Cabecera SUP-WHEY-1K = 18 · El Poblado BEB-PROT-330 = 24 · El Poblado ROP-CAMI-DRY = 6 · Cañaveral SUP-PRE-300 = 4

SELECT sm.id, sm.moved_at, sm.movement_type, sm.quantity, sm.reason, b.name AS sede, p.sku
FROM store.stock_movements sm
JOIN store.branch_stock bs ON bs.id = sm.branch_stock_id
JOIN org.branches b ON b.id = bs.branch_id
JOIN store.products p ON p.id = bs.product_id
WHERE sm.movement_type = 'REABASTECIMIENTO'
ORDER BY sm.id;
-- 4 filas, todas 2026-11-30 07:00:00

-- ---------------------------------------------------------------------
-- 1.2 El socio del pedido KS-1058 pide cancelarlo
-- ---------------------------------------------------------------------
SELECT order_number, ordered_at, status, delivered_at FROM store.orders WHERE order_number = 'KS-1058';
-- ANTES: KS-1058 | 2026-11-28 20:15:00 | PENDIENTE | NULL

UPDATE store.orders
SET status = 'CANCELADO'
WHERE order_number = 'KS-1058'
  AND status = 'PENDIENTE';
-- UPDATE 1

SELECT order_number, ordered_at, status, delivered_at FROM store.orders WHERE order_number = 'KS-1058';
-- DESPUÉS: KS-1058 | 2026-11-28 20:15:00 | CANCELADO | NULL

-- ---------------------------------------------------------------------
-- 1.3 Errores provocados (sección 10 del enunciado). Van comentados.
-- ---------------------------------------------------------------------

-- [CHECK "si y solo si", RT-04] Un pedido ENTREGADO sin fecha de entrega
-- UPDATE store.orders SET status = 'ENTREGADO' WHERE order_number = 'KS-1057';
-- ERROR:  el nuevo registro para la relación «orders» viola la restricción «check» «orders_check»
-- DETAIL:  La fila que falla contiene (57, KS-1057, 2026-11-28 09:05:00, ENTREGADO, null, TARJETA, TRX-771399, web, null, null, 79, 2).

-- [CHECK "si y solo si", RT-04] Un pedido PENDIENTE con fecha de entrega
-- UPDATE store.orders SET delivered_at = '2026-11-30 08:00' WHERE order_number = 'KS-1057';
-- ERROR:  el nuevo registro para la relación «orders» viola la restricción «check» «orders_check»
-- DETAIL:  La fila que falla contiene (57, KS-1057, 2026-11-28 09:05:00, PENDIENTE, 2026-11-30 08:00:00, TARJETA, TRX-771399, web, null, null, 79, 2).

-- [CHECK, RT-04] Entrega anterior al pedido
-- UPDATE store.orders SET status = 'ENTREGADO', delivered_at = '2026-11-01 08:00' WHERE order_number = 'KS-1057';
-- ERROR:  el nuevo registro para la relación «orders» viola la restricción «check» «orders_check1»
-- DETAIL:  La fila que falla contiene (57, KS-1057, 2026-11-28 09:05:00, ENTREGADO, 2026-11-01 08:00:00, TARJETA, TRX-771399, web, null, null, 79, 2).

-- [CHECK "si y solo si", RT-05] Pago con tarjeta sin referencia
-- UPDATE store.orders SET payment_reference = NULL WHERE order_number = 'KS-1057';
-- ERROR:  el nuevo registro para la relación «orders» viola la restricción «check» «orders_check2»
-- DETAIL:  La fila que falla contiene (57, KS-1057, 2026-11-28 09:05:00, PENDIENTE, null, TARJETA, null, web, null, null, 79, 2).

-- [CHECK "si y solo si", RT-05] Pago en efectivo con referencia
-- UPDATE store.orders SET payment_reference = 'EF-0001' WHERE order_number = 'KS-1060';
-- ERROR:  el nuevo registro para la relación «orders» viola la restricción «check» «orders_check2»
-- DETAIL:  La fila que falla contiene (60, KS-1060, 2026-11-29 16:45:00, PENDIENTE, null, EFECTIVO, EF-0001, ios, 3.3.1, null, 41, 3).

-- [UNIQUE, RT-05] Una referencia de pago repetida
-- UPDATE store.orders SET payment_reference = 'TRX-771385' WHERE order_number = 'KS-1056';
-- ERROR:  llave duplicada viola restricción de unicidad «orders_payment_reference_key»
-- DETAIL:  Ya existe la llave (payment_reference)=(TRX-771385).

-- [UNIQUE, RT-01] Un SKU repetido
-- INSERT INTO store.products (sku, name, category, price) VALUES ('SUP-WHEY-1K', 'Proteína repetida', 'SUPLEMENTO', 189900);
-- ERROR:  llave duplicada viola restricción de unicidad «products_sku_key»
-- DETAIL:  Ya existe la llave (sku)=(SUP-WHEY-1K).

-- [UNIQUE, RT-02] Un segundo renglón de inventario para el mismo producto y sede
-- INSERT INTO store.branch_stock (quantity, branch_id, product_id)
-- SELECT 5, b.id, p.id FROM org.branches b, store.products p
-- WHERE b.name = 'Kinetika Cabecera' AND p.sku = 'SUP-WHEY-1K';
-- ERROR:  llave duplicada viola restricción de unicidad «branch_stock_branch_id_product_id_key»
-- DETAIL:  Ya existe la llave (branch_id, product_id)=(1, 1).

-- [ENUM, RT-01] Una categoría que no existe
-- INSERT INTO store.products (sku, name, category, price) VALUES ('SUP-OMEGA-90', 'Omega 3', 'VITAMINA', 49900);
-- ERROR:  la sintaxis de entrada no es válida para el enum store.product_category: «VITAMINA»
-- LINE 1: ...tegory, price) VALUES ('SUP-OMEGA-90', 'Omega 3', 'VITAMINA'...

-- [IDENTITY, RT-12] Escribir el id a mano
-- INSERT INTO store.products (id, sku, name, category, price) VALUES (100, 'SUP-OMEGA-90', 'Omega 3', 'SUPLEMENTO', 49900);
-- ERROR:  no se puede insertar un valor no-predeterminado en la columna «id»
-- DETAIL:  La columna "id" es una columna de identidad definida como GENERATED ALWAYS.
-- HINT:  Use OVERRIDING SYSTEM VALUE para controlar manualmente.

-- [CHECK, RT-08] Un movimiento con 0 unidades
-- INSERT INTO store.stock_movements (moved_at, movement_type, quantity, reason, branch_stock_id)
-- VALUES ('2026-11-30 08:00', 'REABASTECIMIENTO', 0, 'Prueba', 1);
-- ERROR:  el nuevo registro para la relación «stock_movements» viola la restricción «check» «stock_movements_quantity_check»
-- DETAIL:  La fila que falla contiene (58, 2026-11-30 08:00:00, REABASTECIMIENTO, 0, Prueba, 1, null).

-- [CHECK "si y solo si", RT-08] Una VENTA sin pedido
-- INSERT INTO store.stock_movements (moved_at, movement_type, quantity, reason, branch_stock_id)
-- VALUES ('2026-11-30 08:00', 'VENTA', 1, 'Venta sin pedido', 1);
-- ERROR:  el nuevo registro para la relación «stock_movements» viola la restricción «check» «stock_movements_check»
-- DETAIL:  La fila que falla contiene (58, 2026-11-30 08:00:00, VENTA, 1, Venta sin pedido, 1, null).

-- [UNIQUE, RT-07] El mismo producto dos veces en un pedido
-- INSERT INTO store.order_items (quantity, unit_price, order_id, product_id)
-- SELECT 1, 64900, o.id, p.id FROM store.orders o, store.products p
-- WHERE o.order_number = 'KS-1059' AND p.sku = 'ROP-CAMI-DRY';
-- ERROR:  llave duplicada viola restricción de unicidad «order_items_order_id_product_id_key»
-- DETAIL:  Ya existe la llave (order_id, product_id)=(59, 15).

-- ---------------------------------------------------------------------
-- 1.4 Conteo final por tabla
-- ---------------------------------------------------------------------
SELECT 'store.products' AS tabla, COUNT(*) AS filas, NULL AS detalle FROM store.products
UNION ALL
SELECT 'store.branch_stock', COUNT(*), NULL FROM store.branch_stock
UNION ALL
SELECT 'store.orders', COUNT(*),
       COUNT(*) FILTER (WHERE status = 'PENDIENTE') || ' PENDIENTE, '
    || COUNT(*) FILTER (WHERE status = 'ENTREGADO') || ' ENTREGADO, '
    || COUNT(*) FILTER (WHERE status = 'CANCELADO') || ' CANCELADO'
FROM store.orders
UNION ALL
SELECT 'store.order_items', COUNT(*), NULL FROM store.order_items
UNION ALL
SELECT 'store.stock_movements', COUNT(*), NULL FROM store.stock_movements;
-- products 16 · branch_stock 57 · orders 60 (5 PENDIENTE, 51 ENTREGADO, 4 CANCELADO) · order_items 105 · stock_movements 57


/* =====================================================================
   2. DQL · Preguntas del negocio
   "Vendido" = pedido ENTREGADO con delivered_at en el mes.
   Noviembre de 2026 = >= '2026-11-01' AND < '2026-12-01'.
   ===================================================================== */

-- ---------------------------------------------------------------------
-- Consulta 1 · ¿Cuánto vendió cada sede en noviembre?
-- Negocio: comparar las sedes, incluida la que todavía no vende (Provenza).
-- Técnica: CTE que resume cada pedido vendido + LEFT JOIN desde org.branches
--          para que salgan las sedes sin ventas en 0.
-- ---------------------------------------------------------------------
WITH pedidos_vendidos AS (
    SELECT o.id AS order_id,
           o.branch_id,
           SUM(oi.quantity)                AS unidades,
           SUM(oi.quantity * oi.unit_price) AS total
    FROM store.orders o
    JOIN store.order_items oi ON oi.order_id = o.id
    WHERE o.status = 'ENTREGADO'
      AND o.delivered_at >= '2026-11-01'
      AND o.delivered_at <  '2026-12-01'
    GROUP BY o.id, o.branch_id
)
SELECT b.name                                  AS sede,
       COUNT(pv.order_id)                      AS pedidos_entregados,
       COALESCE(SUM(pv.unidades), 0)           AS unidades_vendidas,
       ROUND(COALESCE(SUM(pv.total), 0), 2)    AS total_vendido
FROM org.branches b
LEFT JOIN pedidos_vendidos pv ON pv.branch_id = b.id
GROUP BY b.id, b.name
ORDER BY total_vendido DESC, sede;

-- ---------------------------------------------------------------------
-- Consulta 2 · ¿Qué productos lideran cada categoría?
-- Negocio: ranking de productos vendidos en noviembre dentro de su categoría.
-- Técnica: CTE + funciones de ventana: DENSE_RANK() (empates comparten puesto
--          y no se salta el siguiente) y SUM() OVER (PARTITION BY categoría)
--          para la participación. ORDER BY category respeta el orden del ENUM.
-- ---------------------------------------------------------------------
WITH vendidos AS (
    SELECT p.category,
           p.sku,
           p.name,
           SUM(oi.quantity)                 AS unidades,
           SUM(oi.quantity * oi.unit_price) AS total
    FROM store.orders o
    JOIN store.order_items oi ON oi.order_id = o.id
    JOIN store.products p     ON p.id = oi.product_id
    WHERE o.status = 'ENTREGADO'
      AND o.delivered_at >= '2026-11-01'
      AND o.delivered_at <  '2026-12-01'
    GROUP BY p.id, p.category, p.sku, p.name
)
SELECT category                                                        AS categoria,
       DENSE_RANK() OVER (PARTITION BY category ORDER BY unidades DESC) AS puesto,
       sku,
       name                                                            AS producto,
       unidades,
       ROUND(total, 2)                                                 AS total_vendido,
       ROUND(100 * total / SUM(total) OVER (PARTITION BY category), 2) AS participacion_pct
FROM vendidos
ORDER BY categoria, puesto, sku;

-- ---------------------------------------------------------------------
-- Consulta 3 · ¿Qué se nos va a acabar?
-- Negocio: qué pedir al proveedor; renglones de productos activos con menos de 3 disponibles.
-- Técnica: subconsulta correlacionada que suma lo comprometido en pedidos PENDIENTE
--          de la misma sede y producto (cualquier fecha); se filtra sobre el cálculo
--          con una tabla derivada.
-- ---------------------------------------------------------------------
SELECT sede, sku, producto, stock_actual, comprometido, stock_actual - comprometido AS disponible
FROM (
    SELECT b.name     AS sede,
           p.sku,
           p.name     AS producto,
           bs.quantity AS stock_actual,
           (SELECT COALESCE(SUM(oi.quantity), 0)
            FROM store.order_items oi
            JOIN store.orders o ON o.id = oi.order_id
            WHERE o.status = 'PENDIENTE'
              AND o.branch_id = bs.branch_id
              AND oi.product_id = bs.product_id) AS comprometido
    FROM store.branch_stock bs
    JOIN store.products p ON p.id = bs.product_id
    JOIN org.branches b   ON b.id = bs.branch_id
    WHERE p.is_active
) AS inventario
WHERE stock_actual - comprometido < 3
ORDER BY disponible, sede, sku;

-- ---------------------------------------------------------------------
-- Consulta 4 · ¿Desde dónde compran los socios?
-- Negocio: decidir si se sigue soportando la versión vieja de la app.
--          Pedidos hechos en noviembre (ordered_at), no cancelados, por sistema y versión.
-- Técnica: CTE con el valor de cada pedido (LEFT JOIN por si un pedido no tuviera
--          renglones) y luego GROUP BY con COUNT(columna) para contar cupones.
--          Los pedidos web quedan en su propio grupo con versión NULL.
-- ---------------------------------------------------------------------
WITH pedidos_mes AS (
    SELECT o.id,
           o.app_os,
           o.app_version,
           o.coupon_code,
           COALESCE(SUM(oi.quantity * oi.unit_price), 0) AS valor
    FROM store.orders o
    LEFT JOIN store.order_items oi ON oi.order_id = o.id
    WHERE o.status <> 'CANCELADO'
      AND o.ordered_at >= '2026-11-01'
      AND o.ordered_at <  '2026-12-01'
    GROUP BY o.id, o.app_os, o.app_version, o.coupon_code
)
SELECT app_os              AS sistema,
       app_version         AS version_app,
       COUNT(*)            AS pedidos,
       COUNT(coupon_code)  AS con_cupon,
       ROUND(SUM(valor), 2) AS valor_pedidos
FROM pedidos_mes
GROUP BY app_os, app_version
ORDER BY sistema, version_app;

-- ---------------------------------------------------------------------
-- Consulta 5 · ¿Qué productos nadie pidió en noviembre?
-- Negocio: productos activos sin ningún pedido no cancelado hecho en noviembre,
--          con sus unidades sumando todas las sedes.
-- Técnica: NOT EXISTS correlacionado + LEFT JOIN a branch_stock para sumar el inventario.
-- ---------------------------------------------------------------------
SELECT p.sku,
       p.name                          AS producto,
       p.category                      AS categoria,
       COALESCE(SUM(bs.quantity), 0)   AS unidades_inventario
FROM store.products p
LEFT JOIN store.branch_stock bs ON bs.product_id = p.id
WHERE p.is_active
  AND NOT EXISTS (
        SELECT 1
        FROM store.order_items oi
        JOIN store.orders o ON o.id = oi.order_id
        WHERE oi.product_id = p.id
          AND o.status <> 'CANCELADO'
          AND o.ordered_at >= '2026-11-01'
          AND o.ordered_at <  '2026-12-01'
      )
GROUP BY p.id, p.sku, p.name, p.category
ORDER BY p.sku;

-- ---------------------------------------------------------------------
-- Consulta 6 · ⭐ Bonificación · ¿Los que entrenan compran suplementos?
-- Negocio: para los socios con rutina que compraron suplementos (pedidos ENTREGADO,
--          cualquier fecha): objetivo de su rutina más reciente, último suplemento
--          recibido, fecha de esa entrega y gasto total en suplementos.
-- Técnica: tres CTE con funciones de ventana:
--          ROW_NUMBER() para la rutina más reciente (desempate por id),
--          ROW_NUMBER() para el último suplemento (entrega más reciente, luego mayor
--          valor del renglón, luego menor SKU) y SUM() OVER para el gasto total.
-- ---------------------------------------------------------------------
WITH rutina_reciente AS (
    SELECT r.member_id,
           r.goal,
           ROW_NUMBER() OVER (PARTITION BY r.member_id ORDER BY r.assigned_on DESC, r.id DESC) AS rn
    FROM training.routines r
),
compras_suplementos AS (
    SELECT o.member_id,
           p.sku,
           p.name,
           o.delivered_at,
           oi.quantity * oi.unit_price AS valor,
           SUM(oi.quantity * oi.unit_price) OVER (PARTITION BY o.member_id) AS total_member,
           ROW_NUMBER() OVER (
               PARTITION BY o.member_id
               ORDER BY o.delivered_at DESC, oi.quantity * oi.unit_price DESC, p.sku
           ) AS rn
    FROM store.orders o
    JOIN store.order_items oi ON oi.order_id = o.id
    JOIN store.products p     ON p.id = oi.product_id
    WHERE o.status = 'ENTREGADO'
      AND p.category = 'SUPLEMENTO'
)
SELECT m.document_number                    AS documento,
       m.first_name || ' ' || m.last_name   AS socio,
       rr.goal                              AS objetivo,
       cs.name                              AS ultimo_suplemento,
       cs.delivered_at                      AS fecha_ultima_compra,
       ROUND(cs.total_member, 2)            AS total_suplementos
FROM compras_suplementos cs
JOIN rutina_reciente rr ON rr.member_id = cs.member_id AND rr.rn = 1
JOIN commerce.members m ON m.id = cs.member_id
WHERE cs.rn = 1
ORDER BY total_suplementos DESC, documento;


/* =====================================================================
   3. PL/pgSQL · Función, procedimiento y trigger
   (Van después de las consultas: las pruebas cambian inventario y pedidos.)
   ===================================================================== */

-- ---------------------------------------------------------------------
-- 8.1 Función · store.fn_stock_disponible
-- Disponible = inventario de la sede (0 si no maneja el producto)
--              - lo comprometido en pedidos PENDIENTE de esa sede.
-- NULL si la sede o el producto no existen. Puede dar negativo (sobreventa).
-- STABLE: solo lee tablas y no cambia nada (justificación en el README).
-- ---------------------------------------------------------------------
CREATE OR REPLACE FUNCTION store.fn_stock_disponible(p_branch_id BIGINT, p_product_id BIGINT)
RETURNS INT
LANGUAGE plpgsql
STABLE
AS $$
DECLARE
    v_stock        INT;
    v_comprometido INT;
BEGIN
    IF NOT EXISTS (SELECT 1 FROM org.branches WHERE id = p_branch_id)
       OR NOT EXISTS (SELECT 1 FROM store.products WHERE id = p_product_id) THEN
        RETURN NULL;
    END IF;

    SELECT COALESCE(MAX(bs.quantity), 0)
    INTO v_stock
    FROM store.branch_stock bs
    WHERE bs.branch_id = p_branch_id
      AND bs.product_id = p_product_id;

    SELECT COALESCE(SUM(oi.quantity), 0)
    INTO v_comprometido
    FROM store.order_items oi
    JOIN store.orders o ON o.id = oi.order_id
    WHERE o.status = 'PENDIENTE'
      AND o.branch_id = p_branch_id
      AND oi.product_id = p_product_id;

    RETURN v_stock - v_comprometido;
END;
$$;

-- Pruebas de la función
SELECT 'SUP-WHEY-1K en Cabecera' AS caso,
       store.fn_stock_disponible(
           (SELECT id FROM org.branches WHERE name = 'Kinetika Cabecera'),
           (SELECT id FROM store.products WHERE sku = 'SUP-WHEY-1K')) AS disponible
UNION ALL
SELECT 'SUP-PRE-300 en Chapinero',
       store.fn_stock_disponible(
           (SELECT id FROM org.branches WHERE name = 'Kinetika Chapinero'),
           (SELECT id FROM store.products WHERE sku = 'SUP-PRE-300'))
UNION ALL
SELECT 'ACC-SHAKER en Chapinero',
       store.fn_stock_disponible(
           (SELECT id FROM org.branches WHERE name = 'Kinetika Chapinero'),
           (SELECT id FROM store.products WHERE sku = 'ACC-SHAKER'))
UNION ALL
SELECT 'SUP-CREA-300 en Provenza',
       store.fn_stock_disponible(
           (SELECT id FROM org.branches WHERE name = 'Kinetika Provenza'),
           (SELECT id FROM store.products WHERE sku = 'SUP-CREA-300'))
UNION ALL
SELECT 'Sede que no existe (id 9999)',
       store.fn_stock_disponible(9999, (SELECT id FROM store.products WHERE sku = 'SUP-WHEY-1K'));
-- Resultado obtenido:
--              caso             | disponible
-- ------------------------------+------------
--  SUP-WHEY-1K en Cabecera      |         17
--  SUP-PRE-300 en Chapinero     |         -1
--  ACC-SHAKER en Chapinero      |         12
--  SUP-CREA-300 en Provenza     |          0
--  Sede que no existe (id 9999) |
-- (5 rows)

-- ---------------------------------------------------------------------
-- 8.2 Procedimiento · store.sp_entregar_pedido
-- Valida todo antes de tocar nada; luego, en bloque (sin recorrer renglón por renglón):
--   UPDATE ... FROM descuenta el inventario de todos los renglones,
--   INSERT ... SELECT deja una VENTA por producto en el kárdex,
--   UPDATE marca el pedido ENTREGADO.
-- CALL corre en una sola transacción: si algo falla, no queda nada a medias.
-- "Unidades suficientes" = inventario físico de la sede >= cantidad del renglón
-- (el propio pedido es lo que está comprometido, así que no se descuenta dos veces).
-- ---------------------------------------------------------------------
CREATE OR REPLACE PROCEDURE store.sp_entregar_pedido(p_order_number VARCHAR, p_delivered_at TIMESTAMP)
LANGUAGE plpgsql
AS $$
DECLARE
    v_order    store.orders%ROWTYPE;
    v_sku      VARCHAR;
    v_stock    INT;
    v_pedido   INT;
BEGIN
    -- 1) El pedido existe (y se bloquea para que nadie lo entregue al mismo tiempo)
    SELECT * INTO v_order
    FROM store.orders
    WHERE order_number = p_order_number
    FOR UPDATE;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'El pedido % no existe', p_order_number;
    END IF;

    -- 2) Está PENDIENTE
    IF v_order.status <> 'PENDIENTE' THEN
        RAISE EXCEPTION 'El pedido % no se puede entregar: está %, no PENDIENTE', p_order_number, v_order.status;
    END IF;

    -- 3) Fecha de entrega válida
    IF p_delivered_at IS NULL THEN
        RAISE EXCEPTION 'La fecha de entrega del pedido % es obligatoria', p_order_number;
    END IF;

    IF p_delivered_at < v_order.ordered_at THEN
        RAISE EXCEPTION 'La fecha de entrega (%) del pedido % es anterior a la fecha del pedido (%)',
            p_delivered_at, p_order_number, v_order.ordered_at;
    END IF;

    -- 4) Tiene productos
    IF NOT EXISTS (SELECT 1 FROM store.order_items WHERE order_id = v_order.id) THEN
        RAISE EXCEPTION 'El pedido % no tiene productos', p_order_number;
    END IF;

    -- Bloquea los renglones de inventario que se van a descontar
    PERFORM 1
    FROM store.branch_stock bs
    JOIN store.order_items oi ON oi.product_id = bs.product_id
    WHERE oi.order_id = v_order.id
      AND bs.branch_id = v_order.branch_id
    FOR UPDATE OF bs;

    -- 5) Cada producto alcanza en la sede del pedido (si la sede no lo maneja, hay 0)
    SELECT p.sku, COALESCE(bs.quantity, 0), oi.quantity
    INTO v_sku, v_stock, v_pedido
    FROM store.order_items oi
    JOIN store.products p ON p.id = oi.product_id
    LEFT JOIN store.branch_stock bs ON bs.branch_id = v_order.branch_id AND bs.product_id = oi.product_id
    WHERE oi.order_id = v_order.id
      AND COALESCE(bs.quantity, 0) < oi.quantity
    ORDER BY p.sku
    LIMIT 1;

    IF FOUND THEN
        RAISE EXCEPTION 'No se puede entregar el pedido %: el producto % no alcanza en la sede (hay %, el pedido lleva %)',
            p_order_number, v_sku, v_stock, v_pedido;
    END IF;

    -- Descuenta el inventario de todos los renglones a la vez
    UPDATE store.branch_stock bs
    SET quantity = bs.quantity - oi.quantity
    FROM store.order_items oi
    WHERE oi.order_id = v_order.id
      AND bs.branch_id = v_order.branch_id
      AND bs.product_id = oi.product_id;

    -- Kárdex: una VENTA por producto, con el pedido y la fecha de entrega
    INSERT INTO store.stock_movements (moved_at, movement_type, quantity, reason, branch_stock_id, order_id)
    SELECT p_delivered_at, 'VENTA', oi.quantity, 'Entrega del pedido ' || v_order.order_number, bs.id, v_order.id
    FROM store.order_items oi
    JOIN store.branch_stock bs ON bs.branch_id = v_order.branch_id AND bs.product_id = oi.product_id
    WHERE oi.order_id = v_order.id
    ORDER BY bs.id;

    -- Marca el pedido
    UPDATE store.orders
    SET status = 'ENTREGADO',
        delivered_at = p_delivered_at
    WHERE id = v_order.id;
END;
$$;

-- Pruebas del procedimiento

-- KS-1055: debe entregarse. ANTES:
SELECT o.order_number, b.name AS sede, p.sku, oi.quantity AS pedido, bs.quantity AS inventario
FROM store.orders o
JOIN org.branches b ON b.id = o.branch_id
JOIN store.order_items oi ON oi.order_id = o.id
JOIN store.products p ON p.id = oi.product_id
JOIN store.branch_stock bs ON bs.branch_id = o.branch_id AND bs.product_id = oi.product_id
WHERE o.order_number = 'KS-1055'
ORDER BY p.sku;
-- Resultado obtenido:
--  order_number |       sede        |     sku     | pedido | inventario
-- --------------+-------------------+-------------+--------+------------
--  KS-1055      | Kinetika Cabecera | ACC-SHAKER  |      1 |         15
--  KS-1055      | Kinetika Cabecera | SUP-WHEY-1K |      1 |         18
-- (2 rows)

SELECT order_number, status, delivered_at FROM store.orders WHERE order_number = 'KS-1055';
-- Resultado obtenido:
--  order_number |  status   | delivered_at
-- --------------+-----------+--------------
--  KS-1055      | PENDIENTE |
-- (1 row)

SELECT COUNT(*) AS ventas_kardex_ks1055
FROM store.stock_movements sm JOIN store.orders o ON o.id = sm.order_id
WHERE o.order_number = 'KS-1055';
-- Resultado obtenido:
--  ventas_kardex_ks1055
-- ----------------------
--                     0
-- (1 row)

CALL store.sp_entregar_pedido('KS-1055', '2026-11-30 10:00');

-- DESPUÉS:
SELECT o.order_number, b.name AS sede, p.sku, oi.quantity AS pedido, bs.quantity AS inventario
FROM store.orders o
JOIN org.branches b ON b.id = o.branch_id
JOIN store.order_items oi ON oi.order_id = o.id
JOIN store.products p ON p.id = oi.product_id
JOIN store.branch_stock bs ON bs.branch_id = o.branch_id AND bs.product_id = oi.product_id
WHERE o.order_number = 'KS-1055'
ORDER BY p.sku;
-- Resultado obtenido:
--  order_number |       sede        |     sku     | pedido | inventario
-- --------------+-------------------+-------------+--------+------------
--  KS-1055      | Kinetika Cabecera | ACC-SHAKER  |      1 |         14
--  KS-1055      | Kinetika Cabecera | SUP-WHEY-1K |      1 |         17
-- (2 rows)

SELECT order_number, status, delivered_at FROM store.orders WHERE order_number = 'KS-1055';
-- Resultado obtenido:
--  order_number |  status   |    delivered_at
-- --------------+-----------+---------------------
--  KS-1055      | ENTREGADO | 2026-11-30 10:00:00
-- (1 row)

SELECT sm.id, sm.moved_at, sm.movement_type, sm.quantity, sm.reason, p.sku, o.order_number
FROM store.stock_movements sm
JOIN store.branch_stock bs ON bs.id = sm.branch_stock_id
JOIN store.products p ON p.id = bs.product_id
JOIN store.orders o ON o.id = sm.order_id
WHERE o.order_number = 'KS-1055'
ORDER BY sm.id;
-- Resultado obtenido:
--  id |      moved_at       | movement_type | quantity |           reason           |     sku     | order_number
-- ----+---------------------+---------------+----------+----------------------------+-------------+--------------
--  58 | 2026-11-30 10:00:00 | VENTA         |        1 | Entrega del pedido KS-1055 | SUP-WHEY-1K | KS-1055
--  59 | 2026-11-30 10:00:00 | VENTA         |        1 | Entrega del pedido KS-1055 | ACC-SHAKER  | KS-1055
-- (2 rows)

-- KS-9999: no existe
-- CALL store.sp_entregar_pedido('KS-9999', '2026-11-30 10:00');
-- ERROR:  El pedido KS-9999 no existe
-- CONTEXT:  función PL/pgSQL store.sp_entregar_pedido(character varying,timestamp without time zone) en la línea 15 en RAISE

-- KS-1001: ya está ENTREGADO
-- CALL store.sp_entregar_pedido('KS-1001', '2026-11-30 10:00');
-- ERROR:  El pedido KS-1001 no se puede entregar: está ENTREGADO, no PENDIENTE
-- CONTEXT:  función PL/pgSQL store.sp_entregar_pedido(character varying,timestamp without time zone) en la línea 20 en RAISE

-- KS-1059: la entrega (1 de noviembre) es anterior al pedido (29 de noviembre)
-- CALL store.sp_entregar_pedido('KS-1059', '2026-11-01 12:00');
-- ERROR:  La fecha de entrega (2026-11-01 12:00:00) del pedido KS-1059 es anterior a la fecha del pedido (2026-11-29 10:00:00)
-- CONTEXT:  función PL/pgSQL store.sp_entregar_pedido(character varying,timestamp without time zone) en la línea 29 en RAISE

-- KS-1056: SUP-PRE-300 no alcanza en Chapinero; SUP-CREA-300 sí alcanza, pero tampoco se descuenta.
-- Inventario ANTES:
SELECT o.order_number, b.name AS sede, p.sku, oi.quantity AS pedido, bs.quantity AS inventario
FROM store.orders o
JOIN org.branches b ON b.id = o.branch_id
JOIN store.order_items oi ON oi.order_id = o.id
JOIN store.products p ON p.id = oi.product_id
JOIN store.branch_stock bs ON bs.branch_id = o.branch_id AND bs.product_id = oi.product_id
WHERE o.order_number = 'KS-1056'
ORDER BY p.sku;
-- Resultado obtenido:
--  order_number |        sede        |     sku      | pedido | inventario
-- --------------+--------------------+--------------+--------+------------
--  KS-1056      | Kinetika Chapinero | SUP-CREA-300 |      1 |          5
--  KS-1056      | Kinetika Chapinero | SUP-PRE-300  |      3 |          2
-- (2 rows)

-- CALL store.sp_entregar_pedido('KS-1056', '2026-11-30 10:00');
-- ERROR:  No se puede entregar el pedido KS-1056: el producto SUP-PRE-300 no alcanza en la sede (hay 2, el pedido lleva 3)
-- CONTEXT:  función PL/pgSQL store.sp_entregar_pedido(character varying,timestamp without time zone) en la línea 58 en RAISE

-- La misma llamada, atrapando el error para que el script siga y se vea que no quedó nada a medias:
DO $$
BEGIN
    CALL store.sp_entregar_pedido('KS-1056', '2026-11-30 10:00');
EXCEPTION
    WHEN OTHERS THEN
        RAISE NOTICE 'Rechazado: %', SQLERRM;
END;
$$;
-- NOTICE:  el esquema «store» no existe, omitiendo

-- Inventario DESPUÉS (igual al de antes), pedido todavía PENDIENTE y sin VENTA en el kárdex:
SELECT o.order_number, o.status, b.name AS sede, p.sku, oi.quantity AS pedido, bs.quantity AS inventario,
       (SELECT COUNT(*) FROM store.stock_movements sm WHERE sm.order_id = o.id) AS ventas_kardex
FROM store.orders o
JOIN org.branches b ON b.id = o.branch_id
JOIN store.order_items oi ON oi.order_id = o.id
JOIN store.products p ON p.id = oi.product_id
JOIN store.branch_stock bs ON bs.branch_id = o.branch_id AND bs.product_id = oi.product_id
WHERE o.order_number = 'KS-1056'
ORDER BY p.sku;
-- Resultado obtenido:
--  order_number |  status   |        sede        |     sku      | pedido | inventario | ventas_kardex
-- --------------+-----------+--------------------+--------------+--------+------------+---------------
--  KS-1056      | PENDIENTE | Kinetika Chapinero | SUP-CREA-300 |      1 |          5 |             0
--  KS-1056      | PENDIENTE | Kinetika Chapinero | SUP-PRE-300  |      3 |          2 |             0
-- (2 rows)

-- ---------------------------------------------------------------------
-- 8.3 Trigger · trg_order_items_before_insert
-- Antes de insertar cada renglón: el pedido debe estar PENDIENTE, el producto activo,
-- sin precio se pone el de catálogo y la cantidad no puede superar lo disponible
-- (store.fn_stock_disponible) en la sede del pedido.
-- Es BEFORE porque tiene que cambiar NEW (el precio) y rechazar antes de escribir.
-- ---------------------------------------------------------------------
CREATE OR REPLACE FUNCTION store.fn_order_items_before_insert()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
DECLARE
    v_order_number VARCHAR;
    v_status       store.order_status;
    v_branch_id    BIGINT;
    v_sku          VARCHAR;
    v_price        NUMERIC(12,2);
    v_is_active    BOOLEAN;
    v_disponible   INT;
BEGIN
    SELECT order_number, status, branch_id
    INTO v_order_number, v_status, v_branch_id
    FROM store.orders
    WHERE id = NEW.order_id;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'El pedido con id % no existe', NEW.order_id;
    END IF;

    IF v_status <> 'PENDIENTE' THEN
        RAISE EXCEPTION 'No se pueden agregar productos al pedido %: está %', v_order_number, v_status;
    END IF;

    SELECT sku, price, is_active
    INTO v_sku, v_price, v_is_active
    FROM store.products
    WHERE id = NEW.product_id;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'El producto con id % no existe', NEW.product_id;
    END IF;

    IF NOT v_is_active THEN
        RAISE EXCEPTION 'El producto % está descontinuado y no se puede vender', v_sku;
    END IF;

    IF NEW.unit_price IS NULL THEN
        NEW.unit_price := v_price;
    END IF;

    v_disponible := store.fn_stock_disponible(v_branch_id, NEW.product_id);

    IF NEW.quantity > v_disponible THEN
        RAISE EXCEPTION 'No hay unidades suficientes de % en la sede del pedido %: disponibles %, pedidas %',
            v_sku, v_order_number, v_disponible, NEW.quantity;
    END IF;

    RETURN NEW;
END;
$$;

CREATE OR REPLACE TRIGGER trg_order_items_before_insert
BEFORE INSERT ON store.order_items
FOR EACH ROW
EXECUTE FUNCTION store.fn_order_items_before_insert();

-- Pruebas del trigger

-- Pedido de mostrador KS-CAJA-0001: Cabecera, socio 72928699, 2026-11-30 09:00, efectivo,
-- sin sistema, versión ni cupón (nace PENDIENTE por el DEFAULT).
INSERT INTO store.orders (order_number, ordered_at, payment_method, member_id, branch_id)
SELECT 'KS-CAJA-0001', TIMESTAMP '2026-11-30 09:00', 'EFECTIVO', m.id, b.id
FROM commerce.members m, org.branches b
WHERE m.document_number = '72928699'
  AND b.name = 'Kinetika Cabecera';
-- INSERT 0 1

-- 1 SUP-CREA-300 sin precio (el trigger pone el de catálogo)
INSERT INTO store.order_items (quantity, order_id, product_id)
SELECT 1, o.id, p.id
FROM store.orders o, store.products p
WHERE o.order_number = 'KS-CAJA-0001' AND p.sku = 'SUP-CREA-300';
-- INSERT 0 1

-- 2 BEB-ISO-600 a 6.900
INSERT INTO store.order_items (quantity, unit_price, order_id, product_id)
SELECT 2, 6900, o.id, p.id
FROM store.orders o, store.products p
WHERE o.order_number = 'KS-CAJA-0001' AND p.sku = 'BEB-ISO-600';
-- INSERT 0 1

SELECT o.order_number, o.status, o.payment_method, o.app_os, p.sku, oi.quantity,
       p.price AS precio_catalogo, oi.unit_price AS precio_cobrado
FROM store.orders o
JOIN store.order_items oi ON oi.order_id = o.id
JOIN store.products p ON p.id = oi.product_id
WHERE o.order_number = 'KS-CAJA-0001'
ORDER BY p.sku;
-- Resultado obtenido:
--  order_number |  status   | payment_method | app_os |     sku      | quantity | precio_catalogo | precio_cobrado
-- --------------+-----------+----------------+--------+--------------+----------+-----------------+----------------
--  KS-CAJA-0001 | PENDIENTE | EFECTIVO       |        | BEB-ISO-600  |        2 |         6900.00 |        6900.00
--  KS-CAJA-0001 | PENDIENTE | EFECTIVO       |        | SUP-CREA-300 |        1 |       119900.00 |      119900.00
-- (2 rows)

-- Rechazo 1: ACC-TOALLA en KS-1001 (pedido ENTREGADO)
-- INSERT INTO store.order_items (quantity, order_id, product_id)
-- SELECT 1, o.id, p.id FROM store.orders o, store.products p
-- WHERE o.order_number = 'KS-1001' AND p.sku = 'ACC-TOALLA';
-- ERROR:  No se pueden agregar productos al pedido KS-1001: está ENTREGADO
-- CONTEXT:  función PL/pgSQL store.fn_order_items_before_insert() en la línea 21 en RAISE

-- Rechazo 2: ACC-CINTURON en KS-1059 (producto descontinuado)
-- INSERT INTO store.order_items (quantity, order_id, product_id)
-- SELECT 1, o.id, p.id FROM store.orders o, store.products p
-- WHERE o.order_number = 'KS-1059' AND p.sku = 'ACC-CINTURON';
-- ERROR:  El producto ACC-CINTURON está descontinuado y no se puede vender
-- CONTEXT:  función PL/pgSQL store.fn_order_items_before_insert() en la línea 34 en RAISE

-- Rechazo 3: 5 SUP-WHEY-2K en KS-1059 (Cabecera solo tiene 3 disponibles)
-- INSERT INTO store.order_items (quantity, order_id, product_id)
-- SELECT 5, o.id, p.id FROM store.orders o, store.products p
-- WHERE o.order_number = 'KS-1059' AND p.sku = 'SUP-WHEY-2K';
-- ERROR:  No hay unidades suficientes de SUP-WHEY-2K en la sede del pedido KS-1059: disponibles 3, pedidas 5
-- CONTEXT:  función PL/pgSQL store.fn_order_items_before_insert() en la línea 44 en RAISE

-- Conteo final después de las pruebas de la parte 4
SELECT 'store.products' AS tabla, COUNT(*) AS filas FROM store.products
UNION ALL SELECT 'store.branch_stock', COUNT(*) FROM store.branch_stock
UNION ALL SELECT 'store.orders', COUNT(*) FROM store.orders
UNION ALL SELECT 'store.order_items', COUNT(*) FROM store.order_items
UNION ALL SELECT 'store.stock_movements', COUNT(*) FROM store.stock_movements;
-- Resultado obtenido:
--          tabla         | filas
-- -----------------------+-------
--  store.products        |    16
--  store.branch_stock    |    57
--  store.orders          |    61
--  store.order_items     |   107
--  store.stock_movements |    59
-- (5 rows)

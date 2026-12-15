# Kinetika Store · La tienda de las sedes

## Qué resuelve

La tienda de las sedes (suplementos, bebidas, accesorios y ropa) dejó de vivir en una hoja de cálculo y pasó al esquema `store` de la base `kinetika`. El módulo guarda el catálogo, el inventario de cada sede, los pedidos de la app y el kárdex. La base impide vender lo que no hay y deja trazado cada movimiento de mercancía. Entregar un pedido es una sola operación de todo o nada.

## Orden de ejecución

Sobre la base `kinetika`, que ya tiene los esquemas `org`, `commerce` y `training` del DDL de clase:

| # | Archivo | Qué hace |
|---|---------|----------|
| 1 | `01_ddl_store.sql` | Borra y crea el esquema `store`: 3 tipos ENUM y 5 tablas con sus restricciones. |
| 2 | `02_dml_examen.sql` | Archivo entregado, sin cambios: datos base y datos de la tienda. La tabla de control debe mostrar 8 OK. |
| 3 | `03_examen_store.sql` | 1. DML (reabastecimiento, cancelación de KS-1058, errores provocados y conteo) · 2. DQL (consultas 1 a 6) · 3. PL/pgSQL (función, procedimiento, trigger y pruebas). |

Los tres archivos corren de principio a fin sin errores, y se pueden ejecutar otra vez en el mismo orden. Las sentencias que deben fallar van comentadas, cada una con el mensaje real de PostgreSQL.

## Diagrama E-R del esquema `store`

```mermaid
erDiagram
    ORG_BRANCHES ||--o{ BRANCH_STOCK : "tiene inventario"
    ORG_BRANCHES ||--o{ ORDERS : "sede de entrega"
    COMMERCE_MEMBERS ||--o{ ORDERS : "hace"
    PRODUCTS ||--o{ BRANCH_STOCK : "se almacena en"
    PRODUCTS ||--o{ ORDER_ITEMS : "se pide en"
    ORDERS ||--|{ ORDER_ITEMS : "contiene"
    BRANCH_STOCK ||--o{ STOCK_MOVEMENTS : "registra"
    ORDERS |o--o{ STOCK_MOVEMENTS : "origina (solo VENTA)"

    PRODUCTS {
        bigint id PK
        varchar sku UK
        varchar name
        product_category category
        numeric price "mayor que 0"
        boolean is_active
    }
    BRANCH_STOCK {
        bigint id PK
        int quantity "mayor o igual a 0"
        bigint branch_id FK "UK con product_id"
        bigint product_id FK
    }
    ORDERS {
        bigint id PK
        varchar order_number UK
        timestamp ordered_at
        order_status status "DEFAULT PENDIENTE"
        timestamp delivered_at "nullable"
        payment_method payment_method "commerce"
        varchar payment_reference UK "nullable"
        varchar app_os "nullable"
        varchar app_version "nullable"
        varchar coupon_code "nullable"
        bigint member_id FK
        bigint branch_id FK
    }
    ORDER_ITEMS {
        bigint id PK
        int quantity "mayor que 0"
        numeric unit_price "precio cobrado"
        bigint order_id FK "UK con product_id"
        bigint product_id FK
    }
    STOCK_MOVEMENTS {
        bigint id PK
        timestamp moved_at
        movement_type movement_type
        int quantity "mayor que 0"
        varchar reason
        bigint branch_stock_id FK
        bigint order_id FK "nullable"
    }
    ORG_BRANCHES {
        bigint id PK
    }
    COMMERCE_MEMBERS {
        bigint id PK
    }
```

**FK que salen del esquema `store`:**

| Tabla de `store` | Columna | Apunta a |
|------------------|---------|----------|
| `store.branch_stock` | `branch_id` | `org.branches (id)` |
| `store.orders` | `branch_id` | `org.branches (id)` |
| `store.orders` | `member_id` | `commerce.members (id)` |

Además, `store.orders.payment_method` reutiliza el tipo `commerce.payment_method`. Es un tipo y no una FK; no se creó otro.

## Por qué el precio cobrado va en el renglón del pedido

El precio de catálogo cambia con el tiempo y los cupones lo rebajan (KINETIKA10, BLACKFIT). Si las ventas se calcularan siempre con `products.price`, un cambio de precio reescribiría el pasado: los totales de octubre y noviembre cambiarían y no cuadrarían con lo que pagó el socio. `order_items.unit_price` es el precio de ese momento, el que realmente se cobró. Por eso todas las consultas de ventas usan `quantity * unit_price`. Si el renglón llega sin precio, el trigger pone el de catálogo de ese momento.

## Qué protege la estructura y qué la lógica PL/pgSQL

| Regla | Dónde se protege | Cómo |
|-------|------------------|------|
| RT-01 | Estructura | `sku UNIQUE`, `category store.product_category`, `CHECK (price > 0)`, `is_active NOT NULL DEFAULT TRUE` |
| RT-02 | Estructura | `UNIQUE (branch_id, product_id)`, `CHECK (quantity >= 0)` |
| RT-03 | Estructura | `order_number UNIQUE`, FK a socio y sede, `status store.order_status DEFAULT 'PENDIENTE'`, `payment_method commerce.payment_method` |
| RT-04 | Estructura | `CHECK ((status = 'ENTREGADO') = (delivered_at IS NOT NULL))` y `CHECK (delivered_at >= ordered_at)` |
| RT-05 | Estructura | `CHECK ((payment_method = 'EFECTIVO') = (payment_reference IS NULL))` y `payment_reference UNIQUE` |
| RT-06 | Estructura | Columnas opcionales. Para que sean coherentes: `app_os IN ('android','ios','web')`, la web y el mostrador no llevan versión, y el mostrador no lleva cupón |
| RT-07 | Estructura | `UNIQUE (order_id, product_id)`, `CHECK (quantity > 0)`, `CHECK (unit_price > 0)` |
| RT-08 | Estructura | `movement_type store.movement_type`, `CHECK (quantity > 0)`, `CHECK ((movement_type = 'VENTA') = (order_id IS NOT NULL))` |
| RT-09 | Trigger `trg_order_items_before_insert` + `fn_stock_disponible` | Rechaza pedidos que no están PENDIENTE, productos descontinuados y cantidades mayores que lo disponible; pone el precio de catálogo si falta |
| RT-10 | Procedimiento `sp_entregar_pedido` | Valida todo y luego, en bloque: descuenta el inventario, registra una VENTA por producto y marca el pedido ENTREGADO, en una sola transacción |
| RT-11 | Consultas | "Vendido" = `status = 'ENTREGADO'` con `delivered_at` en el mes; los CANCELADO se excluyen de todo |
| RT-12 | Estructura | `id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY` en las 5 tablas |

**Por qué RT-09 y RT-10 no pueden ser un CHECK:** un CHECK solo ve la fila que se está escribiendo. "Lo disponible" depende de otras tablas (el inventario y los renglones de otros pedidos pendientes), y "todo o nada" abarca varias tablas a la vez.

**Una decisión de diseño:** para entregar, el procedimiento verifica que el inventario físico de la sede alcance para cada renglón (`branch_stock.quantity >= order_items.quantity`). No usa `fn_stock_disponible`, porque esa función ya resta las unidades del propio pedido pendiente: el pedido se contaría dos veces contra sí mismo.

## `fn_stock_disponible` es STABLE

- **No es IMMUTABLE**, porque su resultado depende del contenido de `branch_stock`, `orders` y `order_items`. Con los mismos argumentos puede devolver otro valor después de un reabastecimiento, una entrega o un pedido nuevo. Marcarla IMMUTABLE permitiría que PostgreSQL guardara o precalculara resultados que ya no son ciertos.
- **No necesita ser VOLATILE**, porque no modifica nada, no usa `random()` ni `now()`, y dentro de una misma sentencia, con los mismos argumentos, siempre devuelve lo mismo, ya que todas sus lecturas ven la misma foto de la base.
- **STABLE** describe justo eso: solo lee la base y es constante durante una sentencia. Así el planificador puede optimizar mejor que con VOLATILE, sin asumir lo que no es cierto.

## Por qué el trigger es BEFORE y no AFTER

1. **Tiene que cambiar la fila:** si `unit_price` llega vacío, le pone el precio de catálogo (`NEW.unit_price := ...`). Solo en un trigger BEFORE ROW lo que se asigna a `NEW` es lo que se guarda. En AFTER la fila ya está escrita y cambiar `NEW` no hace nada. Además, como `unit_price` es `NOT NULL`, la fila sin precio ni siquiera llegaría al AFTER: el NOT NULL se revisa después de los BEFORE y antes de escribir.
2. **Tiene que rechazar antes de escribir:** si el pedido no está pendiente, el producto está descontinuado o no hay unidades, la fila nunca se inserta. Un AFTER también podría abortar con RAISE, pero solo después de escribir la fila, y habría que deshacerla.
3. **La disponibilidad sale bien:** en BEFORE el renglón nuevo todavía no existe, así que `fn_stock_disponible` no lo cuenta como comprometido y se compara limpio contra `NEW.quantity`. En AFTER la función ya lo incluiría y habría que restarlo a mano.

## Casos que la solución rechaza (sección 10)

| Caso | Mecanismo | Restricción o mensaje |
|------|-----------|-----------------------|
| Segundo renglón de inventario para el mismo producto y sede | UNIQUE | `branch_stock_branch_id_product_id_key` |
| Categoría que no existe | ENUM | `la sintaxis de entrada no es válida para el enum store.product_category` |
| Escribir el id a mano | IDENTITY | `no se puede insertar un valor no-predeterminado en la columna «id»` |
| Pedido ENTREGADO sin fecha o pendiente con fecha | CHECK | `orders_check` |
| Entrega anterior al pedido | CHECK | `orders_check1` |
| Tarjeta sin referencia o efectivo con referencia | CHECK | `orders_check2` |
| Referencia de pago repetida | UNIQUE | `orders_payment_reference_key` |
| Movimiento con 0 unidades | CHECK | `stock_movements_quantity_check` |
| VENTA sin pedido | CHECK | `stock_movements_check` |
| El mismo producto dos veces en un pedido | UNIQUE | `order_items_order_id_product_id_key` |
| Entregar un pedido que no existe, que no está pendiente o con fecha anterior | Procedimiento | `El pedido ... no existe` · `... no PENDIENTE` · `La fecha de entrega ... es anterior ...` |
| Entregar cuando un producto no alcanza | Procedimiento | `... el producto SUP-PRE-300 no alcanza en la sede ...` (no se descuenta nada) |
| Agregar a un pedido entregado, un producto descontinuado o más de lo disponible | Trigger | `No se pueden agregar productos ...` · `... está descontinuado ...` · `No hay unidades suficientes ...` |

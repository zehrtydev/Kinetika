-- =====================================================================
-- KINETIKA STORE · Parte 1 · DDL del esquema store
-- PostgreSQL 18 · se ejecuta sobre la base kinetika (esquemas org, commerce y training ya creados)
-- =====================================================================

-- Los nombres con tilde (Cañaveral) van en UTF-8: así psql en Windows los lee bien.
SET client_encoding = 'UTF8';

DROP SCHEMA IF EXISTS store CASCADE;
CREATE SCHEMA store;

-- ---------------------------------------------------------------------
-- Tipos
-- ---------------------------------------------------------------------
CREATE TYPE store.product_category AS ENUM ('SUPLEMENTO', 'BEBIDA', 'ACCESORIO', 'ROPA');
CREATE TYPE store.order_status     AS ENUM ('PENDIENTE', 'ENTREGADO', 'CANCELADO');
CREATE TYPE store.movement_type    AS ENUM ('INVENTARIO_INICIAL', 'REABASTECIMIENTO', 'VENTA');

-- ---------------------------------------------------------------------
-- Catálogo de productos
-- RT-01: SKU único, categoría ENUM, precio > 0, marca de activo. RT-12: id lo pone la base.
-- ---------------------------------------------------------------------
CREATE TABLE store.products (
    id        BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    sku       VARCHAR(20)            NOT NULL UNIQUE,
    name      VARCHAR(100)           NOT NULL,
    category  store.product_category NOT NULL,
    price     NUMERIC(12,2)          NOT NULL CHECK (price > 0),
    is_active BOOLEAN                NOT NULL DEFAULT TRUE
);

-- ---------------------------------------------------------------------
-- Inventario por sede
-- RT-02: un solo renglón por (sede, producto) y unidades >= 0.
-- ---------------------------------------------------------------------
CREATE TABLE store.branch_stock (
    id         BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    quantity   INT    NOT NULL DEFAULT 0 CHECK (quantity >= 0),
    branch_id  BIGINT NOT NULL,
    product_id BIGINT NOT NULL,
    UNIQUE (branch_id, product_id),
    FOREIGN KEY (branch_id)  REFERENCES org.branches (id),
    FOREIGN KEY (product_id) REFERENCES store.products (id)
);

-- ---------------------------------------------------------------------
-- Pedidos
-- RT-03: número único, socio, sede, estado ENUM (nace PENDIENTE), método de pago de commerce.
-- RT-04: fecha de entrega si y solo si ENTREGADO, y no anterior al pedido.
-- RT-05: efectivo sin referencia, los demás con referencia; la referencia no se repite.
-- RT-06: sistema, versión y cupón opcionales (con coherencia: la web y el mostrador no tienen versión;
--        el mostrador tampoco trae cupón).
-- ---------------------------------------------------------------------
CREATE TABLE store.orders (
    id                BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    order_number      VARCHAR(20)             NOT NULL UNIQUE,
    ordered_at        TIMESTAMP               NOT NULL,
    status            store.order_status      NOT NULL DEFAULT 'PENDIENTE',
    delivered_at      TIMESTAMP,
    payment_method    commerce.payment_method NOT NULL,
    payment_reference VARCHAR(40)             UNIQUE,
    app_os            VARCHAR(10)             CHECK (app_os IN ('android', 'ios', 'web')),
    app_version       VARCHAR(20),
    coupon_code       VARCHAR(30),
    member_id         BIGINT                  NOT NULL,
    branch_id         BIGINT                  NOT NULL,
    CHECK ((status = 'ENTREGADO') = (delivered_at IS NOT NULL)),
    CHECK (delivered_at >= ordered_at),
    CHECK ((payment_method = 'EFECTIVO') = (payment_reference IS NULL)),
    CHECK (app_os IN ('android', 'ios') OR app_version IS NULL),
    CHECK (app_os IS NOT NULL OR coupon_code IS NULL),
    FOREIGN KEY (member_id) REFERENCES commerce.members (id),
    FOREIGN KEY (branch_id) REFERENCES org.branches (id)
);

-- ---------------------------------------------------------------------
-- Renglones del pedido
-- RT-07: un pedido no repite producto; cantidad > 0 y precio cobrado > 0.
-- unit_price es el precio COBRADO (puede venir con descuento por cupón).
-- ---------------------------------------------------------------------
CREATE TABLE store.order_items (
    id         BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    quantity   INT           NOT NULL CHECK (quantity > 0),
    unit_price NUMERIC(12,2) NOT NULL CHECK (unit_price > 0),
    order_id   BIGINT        NOT NULL,
    product_id BIGINT        NOT NULL,
    UNIQUE (order_id, product_id),
    FOREIGN KEY (order_id)   REFERENCES store.orders (id),
    FOREIGN KEY (product_id) REFERENCES store.products (id)
);

-- ---------------------------------------------------------------------
-- Kárdex
-- RT-08: tipo ENUM, unidades > 0, pedido si y solo si es VENTA.
-- Las unidades siempre son positivas: el tipo dice si es entrada o salida.
-- ---------------------------------------------------------------------
CREATE TABLE store.stock_movements (
    id              BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    moved_at        TIMESTAMP           NOT NULL,
    movement_type   store.movement_type NOT NULL,
    quantity        INT                 NOT NULL CHECK (quantity > 0),
    reason          VARCHAR(200)        NOT NULL,
    branch_stock_id BIGINT              NOT NULL,
    order_id        BIGINT,
    CHECK ((movement_type = 'VENTA') = (order_id IS NOT NULL)),
    FOREIGN KEY (branch_stock_id) REFERENCES store.branch_stock (id),
    FOREIGN KEY (order_id)        REFERENCES store.orders (id)
);

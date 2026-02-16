-- ============================================
-- СХЕМА 4: Платёжная система / E-commerce
-- Мерчанты, заказы, платежи, возвраты
-- ============================================

CREATE TABLE payment_providers (
    provider_id      SERIAL PRIMARY KEY,
    name             VARCHAR(100) NOT NULL,
    api_endpoint     VARCHAR(255),
    is_active        BOOLEAN DEFAULT TRUE
);

CREATE TABLE merchants (
    merchant_id      SERIAL PRIMARY KEY,
    provider_id      INTEGER REFERENCES payment_providers(provider_id),
    external_id      VARCHAR(50) UNIQUE,
    name             VARCHAR(255) NOT NULL,
    mcc              VARCHAR(4),
    country_code     CHAR(2),
    settlement_currency CHAR(3) DEFAULT 'RUR',
    created_at       TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    status           VARCHAR(20) DEFAULT 'ACTIVE'
);

COMMENT ON COLUMN merchants.mcc IS 'Merchant Category Code';

CREATE TABLE customers (
    customer_id      SERIAL PRIMARY KEY,
    email            VARCHAR(255),
    phone_hash       VARCHAR(64),
    created_at       TIMESTAMP DEFAULT CURRENT_TIMESTAMP
);

CREATE TABLE payment_methods (
    method_id        SERIAL PRIMARY KEY,
    customer_id      INTEGER NOT NULL REFERENCES customers(customer_id),
    type             VARCHAR(20) NOT NULL, -- CARD, WALLET, BANK_ACCOUNT
    token            VARCHAR(100),
    last_four        VARCHAR(4),
    expiry_month     SMALLINT,
    expiry_year      SMALLINT,
    is_default       BOOLEAN DEFAULT FALSE,
    created_at       TIMESTAMP DEFAULT CURRENT_TIMESTAMP
);

CREATE TABLE orders (
    order_id         VARCHAR(36) PRIMARY KEY,
    merchant_id      INTEGER NOT NULL REFERENCES merchants(merchant_id),
    customer_id      INTEGER REFERENCES customers(customer_id),
    amount           DECIMAL(18, 2) NOT NULL,
    currency         CHAR(3) NOT NULL,
    status           VARCHAR(20) DEFAULT 'CREATED',
    created_at       TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    metadata         JSONB
);

CREATE INDEX idx_orders_merchant ON orders(merchant_id);
CREATE INDEX idx_orders_created ON orders(created_at);

CREATE TABLE payments (
    payment_id       VARCHAR(36) PRIMARY KEY,
    order_id         VARCHAR(36) NOT NULL REFERENCES orders(order_id),
    method_id        INTEGER REFERENCES payment_methods(method_id),
    amount           DECIMAL(18, 2) NOT NULL,
    currency         CHAR(3) NOT NULL,
    status           VARCHAR(30), -- PENDING, AUTHORIZED, CAPTURED, FAILED, REFUNDED
    provider_ref     VARCHAR(100),
    created_at       TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    updated_at       TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    failure_code     VARCHAR(20),
    failure_message  TEXT
);

CREATE TABLE refunds (
    refund_id        SERIAL PRIMARY KEY,
    payment_id       VARCHAR(36) NOT NULL REFERENCES payments(payment_id),
    amount           DECIMAL(18, 2) NOT NULL,
    reason           VARCHAR(50),
    status           VARCHAR(20) DEFAULT 'PENDING',
    created_at       TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    processed_at     TIMESTAMP
);

CREATE TABLE settlements (
    settlement_id    SERIAL PRIMARY KEY,
    merchant_id      INTEGER NOT NULL REFERENCES merchants(merchant_id),
    period_start     DATE NOT NULL,
    period_end       DATE NOT NULL,
    gross_amount     DECIMAL(18, 2) NOT NULL,
    fees             DECIMAL(18, 2) DEFAULT 0,
    refunds          DECIMAL(18, 2) DEFAULT 0,
    net_amount       DECIMAL(18, 2) NOT NULL,
    currency         CHAR(3) NOT NULL,
    status           VARCHAR(20) DEFAULT 'PENDING',
    paid_at          TIMESTAMP
);

CREATE INDEX idx_settlements_merchant ON settlements(merchant_id);
CREATE INDEX idx_settlements_period ON settlements(period_start, period_end);
CREATE UNIQUE INDEX idx_settlements_merchant_period ON settlements(merchant_id, period_start, period_end);

-- Споры по платежам (chargeback, оспаривание)
CREATE TABLE disputes (
    dispute_id       SERIAL PRIMARY KEY,
    payment_id       VARCHAR(36) NOT NULL REFERENCES payments(payment_id),
    reason_code      VARCHAR(20),
    amount_disputed  DECIMAL(18, 2) NOT NULL,
    status           VARCHAR(30) DEFAULT 'OPEN', -- OPEN, WON, LOST, ACCEPTED
    opened_at        TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    closed_at        TIMESTAMP,
    evidence_ref     VARCHAR(255)
);

CREATE INDEX idx_disputes_payment ON disputes(payment_id);
CREATE INDEX idx_disputes_status ON disputes(status);

-- События вебхуков для интеграций
CREATE TABLE webhook_events (
    event_id         BIGSERIAL PRIMARY KEY,
    merchant_id      INTEGER NOT NULL REFERENCES merchants(merchant_id),
    event_type       VARCHAR(50) NOT NULL,
    payload          JSONB,
    delivered_at     TIMESTAMP,
    response_code    SMALLINT,
    created_at       TIMESTAMP DEFAULT CURRENT_TIMESTAMP
);

CREATE INDEX idx_webhook_events_merchant ON webhook_events(merchant_id);
CREATE INDEX idx_webhook_events_created ON webhook_events(created_at);
CREATE INDEX idx_webhook_events_type ON webhook_events(event_type);

-- ============================================
-- СХЕМА 2: Инвестиционный портфель
-- Брокерские счета, инструменты, сделки
-- ============================================

CREATE TABLE brokers (
    broker_id        SERIAL PRIMARY KEY,
    name             VARCHAR(255) NOT NULL,
    license_number   VARCHAR(50),
    country_code     CHAR(2),
    created_at       TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    is_active        BOOLEAN DEFAULT TRUE
);

-- Классы активов для группировки инструментов
CREATE TABLE asset_classes (
    class_id         SERIAL PRIMARY KEY,
    code             VARCHAR(10) NOT NULL UNIQUE,
    name             VARCHAR(100) NOT NULL,
    parent_class_id  INTEGER REFERENCES asset_classes(class_id)
);

CREATE TABLE clients (
    client_id        SERIAL PRIMARY KEY,
    broker_id        INTEGER NOT NULL REFERENCES brokers(broker_id),
    name             VARCHAR(255) NOT NULL,
    tax_id           VARCHAR(20),
    risk_profile     VARCHAR(20) CHECK (risk_profile IN ('CONSERVATIVE', 'MODERATE', 'AGGRESSIVE')),
    created_at       TIMESTAMP DEFAULT CURRENT_TIMESTAMP
);

CREATE TABLE brokerage_accounts (
    account_id       SERIAL PRIMARY KEY,
    client_id        INTEGER NOT NULL REFERENCES clients(client_id),
    account_number   VARCHAR(30) NOT NULL UNIQUE,
    currency         CHAR(3) DEFAULT 'RUB',
    cash_balance     DECIMAL(18, 2) DEFAULT 0,
    margin_enabled   BOOLEAN DEFAULT FALSE,
    opened_at        DATE NOT NULL,
    status           VARCHAR(20) DEFAULT 'ACTIVE'
);

CREATE TABLE instruments (
    instrument_id    SERIAL PRIMARY KEY,
    asset_class_id   INTEGER REFERENCES asset_classes(class_id),
    isin             VARCHAR(12) UNIQUE,
    ticker           VARCHAR(20) NOT NULL,
    name             VARCHAR(255),
    type             VARCHAR(30) NOT NULL, -- STOCK, BOND, ETF, etc.
    currency         CHAR(3),
    lot_size         INTEGER DEFAULT 1,
    min_step         DECIMAL(18, 8),
    is_tradeable     BOOLEAN DEFAULT TRUE,
    created_at       TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    UNIQUE(ticker)
);

CREATE INDEX idx_instruments_asset_class ON instruments(asset_class_id);
CREATE INDEX idx_instruments_type ON instruments(type);

COMMENT ON COLUMN instruments.isin IS 'International Securities Identification Number';

CREATE TABLE positions (
    position_id      SERIAL PRIMARY KEY,
    account_id      INTEGER NOT NULL REFERENCES brokerage_accounts(account_id),
    instrument_id   INTEGER NOT NULL REFERENCES instruments(instrument_id),
    quantity        DECIMAL(18, 4) NOT NULL,
    avg_price       DECIMAL(18, 4),
    last_updated    TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    UNIQUE(account_id, instrument_id)
);

CREATE TABLE trades (
    trade_id        BIGSERIAL PRIMARY KEY,
    account_id      INTEGER NOT NULL REFERENCES brokerage_accounts(account_id),
    instrument_id   INTEGER NOT NULL REFERENCES instruments(instrument_id),
    side            CHAR(1) NOT NULL CHECK (side IN ('B', 'S')),
    quantity        DECIMAL(18, 4) NOT NULL,
    price           DECIMAL(18, 4) NOT NULL,
    commission      DECIMAL(18, 2) DEFAULT 0,
    trade_date      TIMESTAMP NOT NULL,
    settlement_date  DATE,
    order_id        VARCHAR(50)
);

CREATE INDEX idx_trades_account ON trades(account_id);
CREATE INDEX idx_trades_instrument ON trades(instrument_id);
CREATE INDEX idx_trades_date ON trades(trade_date);

COMMENT ON COLUMN trades.side IS 'B = Buy, S = Sell';

CREATE TABLE dividends (
    dividend_id     SERIAL PRIMARY KEY,
    instrument_id   INTEGER NOT NULL REFERENCES instruments(instrument_id),
    amount_per_share DECIMAL(18, 4) NOT NULL,
    currency        CHAR(3),
    ex_date         DATE NOT NULL,
    pay_date        DATE,
    record_date     DATE
);

-- Корпоративные действия (сплиты, консолидация, выкуп)
CREATE TABLE corporate_actions (
    action_id       SERIAL PRIMARY KEY,
    instrument_id   INTEGER NOT NULL REFERENCES instruments(instrument_id),
    type            VARCHAR(30) NOT NULL, -- SPLIT, REVERSE_SPLIT, TENDER, etc.
    ex_date         DATE NOT NULL,
    ratio           DECIMAL(18, 8), -- например 1:2 для сплита
    description     TEXT,
    created_at      TIMESTAMP DEFAULT CURRENT_TIMESTAMP
);

CREATE INDEX idx_corporate_actions_instrument ON corporate_actions(instrument_id);
CREATE INDEX idx_corporate_actions_ex_date ON corporate_actions(ex_date);

-- Заявки (ордера) до исполнения
CREATE TABLE orders (
    order_id         BIGSERIAL PRIMARY KEY,
    account_id       INTEGER NOT NULL REFERENCES brokerage_accounts(account_id) ON DELETE CASCADE,
    instrument_id    INTEGER NOT NULL REFERENCES instruments(instrument_id),
    side             CHAR(1) NOT NULL CHECK (side IN ('B', 'S')),
    quantity         DECIMAL(18, 4) NOT NULL,
    price_limit      DECIMAL(18, 4),
    order_type       VARCHAR(20) NOT NULL DEFAULT 'LIMIT', -- MARKET, LIMIT, STOP
    status           VARCHAR(20) DEFAULT 'NEW', -- NEW, PARTIAL, FILLED, CANCELLED
    created_at       TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    expires_at       TIMESTAMP
);

CREATE INDEX idx_orders_account ON orders(account_id);
CREATE INDEX idx_orders_instrument ON orders(instrument_id);
CREATE INDEX idx_orders_status ON orders(status);

-- Связь исполнений заявки со сделками
CREATE TABLE order_executions (
    execution_id     BIGSERIAL PRIMARY KEY,
    order_id         BIGINT NOT NULL REFERENCES orders(order_id) ON DELETE CASCADE,
    trade_id         BIGINT NOT NULL REFERENCES trades(trade_id) ON DELETE CASCADE,
    executed_quantity DECIMAL(18, 4) NOT NULL,
    executed_price   DECIMAL(18, 4) NOT NULL,
    executed_at      TIMESTAMP DEFAULT CURRENT_TIMESTAMP
);

CREATE INDEX idx_order_executions_order ON order_executions(order_id);
CREATE INDEX idx_order_executions_trade ON order_executions(trade_id);

-- Маржинальные займы по счёту
CREATE TABLE margin_loans (
    loan_id          SERIAL PRIMARY KEY,
    account_id       INTEGER NOT NULL REFERENCES brokerage_accounts(account_id) ON DELETE CASCADE,
    instrument_id    INTEGER REFERENCES instruments(instrument_id),
    loan_amount      DECIMAL(18, 2) NOT NULL,
    currency         CHAR(3) NOT NULL,
    interest_rate    DECIMAL(8, 4),
    opened_at        TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    closed_at        TIMESTAMP,
    collateral_value DECIMAL(18, 2)
);

CREATE INDEX idx_margin_loans_account ON margin_loans(account_id);
CREATE INDEX idx_margin_loans_instrument ON margin_loans(instrument_id);

-- Налоговые лоты (для FIFO/LIFO) — привязка к позиции и сделкам
CREATE TABLE tax_lots (
    lot_id           BIGSERIAL PRIMARY KEY,
    account_id       INTEGER NOT NULL REFERENCES brokerage_accounts(account_id) ON DELETE CASCADE,
    instrument_id    INTEGER NOT NULL REFERENCES instruments(instrument_id) ON DELETE CASCADE,
    buy_trade_id     BIGINT REFERENCES trades(trade_id),
    quantity         DECIMAL(18, 4) NOT NULL,
    cost_basis       DECIMAL(18, 4) NOT NULL,
    acquired_at      DATE NOT NULL,
    is_closed        BOOLEAN DEFAULT FALSE,
    closed_by_trade_id BIGINT REFERENCES trades(trade_id)
);

CREATE INDEX idx_tax_lots_account ON tax_lots(account_id);
CREATE INDEX idx_tax_lots_instrument ON tax_lots(instrument_id);
CREATE INDEX idx_tax_lots_open ON tax_lots(account_id, instrument_id) WHERE is_closed = FALSE;

-- Документы клиента (договоры, анкеты)
CREATE TABLE client_documents (
    doc_id           SERIAL PRIMARY KEY,
    client_id        INTEGER NOT NULL REFERENCES clients(client_id) ON DELETE CASCADE,
    document_type    VARCHAR(30) NOT NULL,
    document_ref     VARCHAR(255),
    signed_at        TIMESTAMP,
    expires_at       DATE,
    created_at       TIMESTAMP DEFAULT CURRENT_TIMESTAMP
);

CREATE INDEX idx_client_documents_client ON client_documents(client_id);

-- Тарифы комиссий брокера
CREATE TABLE broker_fees (
    fee_id           SERIAL PRIMARY KEY,
    broker_id        INTEGER NOT NULL REFERENCES brokers(broker_id) ON DELETE CASCADE,
    fee_type         VARCHAR(30) NOT NULL, -- TRADE_PCT, CUSTODY, etc.
    rate_value       DECIMAL(10, 4) NOT NULL,
    min_fee          DECIMAL(18, 2),
    effective_from   DATE NOT NULL,
    effective_to     DATE
);

CREATE INDEX idx_broker_fees_broker ON broker_fees(broker_id);

-- Списки наблюдения клиента
CREATE TABLE watchlists (
    watchlist_id     SERIAL PRIMARY KEY,
    client_id        INTEGER NOT NULL REFERENCES clients(client_id) ON DELETE CASCADE,
    name             VARCHAR(100) NOT NULL,
    created_at       TIMESTAMP DEFAULT CURRENT_TIMESTAMP
);

CREATE INDEX idx_watchlists_client ON watchlists(client_id);

-- Инструменты в списке наблюдения
CREATE TABLE watchlist_items (
    item_id          SERIAL PRIMARY KEY,
    watchlist_id     INTEGER NOT NULL REFERENCES watchlists(watchlist_id) ON DELETE CASCADE,
    instrument_id    INTEGER NOT NULL REFERENCES instruments(instrument_id) ON DELETE CASCADE,
    added_at         TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    target_price     DECIMAL(18, 4),
    UNIQUE(watchlist_id, instrument_id)
);

CREATE INDEX idx_watchlist_items_watchlist ON watchlist_items(watchlist_id);
CREATE INDEX idx_watchlist_items_instrument ON watchlist_items(instrument_id);

-- Права на корпоративное действие по позиции/счёту
CREATE TABLE corporate_action_entitlements (
    entitlement_id   SERIAL PRIMARY KEY,
    action_id        INTEGER NOT NULL REFERENCES corporate_actions(action_id) ON DELETE CASCADE,
    account_id       INTEGER NOT NULL REFERENCES brokerage_accounts(account_id) ON DELETE CASCADE,
    position_id      INTEGER REFERENCES positions(position_id) ON DELETE SET NULL,
    entitled_quantity DECIMAL(18, 4) NOT NULL,
    received_quantity DECIMAL(18, 4),
    status           VARCHAR(20) DEFAULT 'PENDING'
);

CREATE INDEX idx_ca_entitlements_action ON corporate_action_entitlements(action_id);
CREATE INDEX idx_ca_entitlements_account ON corporate_action_entitlements(account_id);

-- Представление: позиции с данными инструмента и класса актива
CREATE VIEW v_positions_detail AS
SELECT p.position_id, p.account_id, p.instrument_id, p.quantity, p.avg_price, p.last_updated,
       i.ticker, i.name AS instrument_name, i.type AS instrument_type, i.currency,
       ac.code AS asset_class_code, ac.name AS asset_class_name,
       p.quantity * COALESCE(p.avg_price, 0) AS market_value
FROM positions p
JOIN instruments i ON i.instrument_id = p.instrument_id
LEFT JOIN asset_classes ac ON ac.class_id = i.asset_class_id;

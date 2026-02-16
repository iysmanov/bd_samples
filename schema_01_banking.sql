-- ============================================
-- СХЕМА 1: Банковская система
-- Банки, клиенты, счета, транзакции
-- ============================================

CREATE TABLE banks (
    bank_id          SERIAL PRIMARY KEY,
    bik              VARCHAR(9) NOT NULL UNIQUE,
    name             VARCHAR(255) NOT NULL,
    legal_address    TEXT,
    created_at       TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    is_active        BOOLEAN DEFAULT TRUE
);

COMMENT ON TABLE banks IS 'Справочник банков (БИК, наименование)';
COMMENT ON COLUMN banks.bik IS 'Банковский идентификационный код';

CREATE TABLE customers (
    customer_id      SERIAL PRIMARY KEY,
    bank_id          INTEGER NOT NULL REFERENCES banks(bank_id),
    full_name        VARCHAR(255) NOT NULL,
    inn              VARCHAR(12) UNIQUE,
    passport_series  VARCHAR(4),
    passport_number  VARCHAR(6),
    birth_date       DATE,
    phone            VARCHAR(20),
    email            VARCHAR(255),
    segment          VARCHAR(20), -- RETAIL, PREMIUM, CORPORATE
    created_at       TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    updated_at       TIMESTAMP DEFAULT CURRENT_TIMESTAMP
);

CREATE INDEX idx_customers_bank ON customers(bank_id);
CREATE INDEX idx_customers_inn ON customers(inn) WHERE inn IS NOT NULL;

COMMENT ON TABLE customers IS 'Клиенты банка (физлица и юрлица по полям ИНН/паспорт)';

CREATE TABLE account_types (
    type_id          SERIAL PRIMARY KEY,
    code             VARCHAR(10) NOT NULL UNIQUE,
    name             VARCHAR(100) NOT NULL,
    description      TEXT
);

CREATE TABLE accounts (
    account_id       SERIAL PRIMARY KEY,
    customer_id      INTEGER NOT NULL REFERENCES customers(customer_id),
    bank_id          INTEGER NOT NULL REFERENCES banks(bank_id),
    type_id          INTEGER NOT NULL REFERENCES account_types(type_id),
    account_number   VARCHAR(20) NOT NULL UNIQUE,
    currency_code    CHAR(3) NOT NULL DEFAULT 'RUB',
    balance          DECIMAL(18, 2) NOT NULL DEFAULT 0,
    opened_at        TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    closed_at        TIMESTAMP,
    status           VARCHAR(20) DEFAULT 'ACTIVE'
);

CREATE INDEX idx_accounts_customer ON accounts(customer_id);
CREATE INDEX idx_accounts_bank ON accounts(bank_id);
CREATE INDEX idx_accounts_status ON accounts(status);

COMMENT ON COLUMN accounts.balance IS 'Текущий остаток в валюте счета';

CREATE TABLE transactions (
    transaction_id   BIGSERIAL PRIMARY KEY,
    debit_account_id  INTEGER NOT NULL REFERENCES accounts(account_id),
    credit_account_id INTEGER NOT NULL REFERENCES accounts(account_id),
    amount           DECIMAL(18, 2) NOT NULL CHECK (amount > 0),
    currency_code    CHAR(3) NOT NULL,
    purpose          VARCHAR(500),
    executed_at      TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    status           VARCHAR(20) DEFAULT 'COMPLETED',
    external_ref     VARCHAR(100)
);

CREATE INDEX idx_transactions_debit ON transactions(debit_account_id);
CREATE INDEX idx_transactions_credit ON transactions(credit_account_id);
CREATE INDEX idx_transactions_executed ON transactions(executed_at);
CREATE INDEX idx_transactions_status ON transactions(status);
CREATE INDEX idx_transactions_external_ref ON transactions(external_ref) WHERE external_ref IS NOT NULL;

COMMENT ON TABLE transactions IS 'Проводки между счетами (дебет/кредит)';

-- Филиалы банка
CREATE TABLE bank_branches (
    branch_id        SERIAL PRIMARY KEY,
    bank_id          INTEGER NOT NULL REFERENCES banks(bank_id) ON DELETE CASCADE,
    code             VARCHAR(20) NOT NULL,
    address          TEXT,
    phone            VARCHAR(20),
    is_main          BOOLEAN DEFAULT FALSE,
    created_at       TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    UNIQUE(bank_id, code)
);

CREATE INDEX idx_branches_bank ON bank_branches(bank_id);

-- Блокировки по счёту (арест, оспаривание)
CREATE TABLE account_blocks (
    block_id         SERIAL PRIMARY KEY,
    account_id       INTEGER NOT NULL REFERENCES accounts(account_id) ON DELETE CASCADE,
    reason           VARCHAR(50) NOT NULL, -- COURT_ORDER, DISPUTE, etc.
    blocked_amount   DECIMAL(18, 2),
    blocked_at       TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    unblocked_at     TIMESTAMP,
    authority_ref    VARCHAR(100),
    CHECK (unblocked_at IS NULL OR unblocked_at > blocked_at)
);

CREATE INDEX idx_account_blocks_account ON account_blocks(account_id);
CREATE INDEX idx_account_blocks_active ON account_blocks(account_id) WHERE unblocked_at IS NULL;

COMMENT ON TABLE account_blocks IS 'Блокировки и аресты средств на счёте';

-- Карты, привязанные к счёту и клиенту
CREATE TABLE cards (
    card_id          SERIAL PRIMARY KEY,
    account_id       INTEGER NOT NULL REFERENCES accounts(account_id) ON DELETE CASCADE,
    customer_id      INTEGER NOT NULL REFERENCES customers(customer_id) ON DELETE CASCADE,
    card_number_masked VARCHAR(19) NOT NULL,
    card_type        VARCHAR(20) NOT NULL, -- DEBIT, CREDIT
    expiry_date      DATE NOT NULL,
    status           VARCHAR(20) DEFAULT 'ACTIVE',
    issued_at        TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    issued_branch_id INTEGER REFERENCES bank_branches(branch_id)
);

CREATE INDEX idx_cards_account ON cards(account_id);
CREATE INDEX idx_cards_customer ON cards(customer_id);

-- Операции по карте (связь с транзакцией при наличии)
CREATE TABLE card_transactions (
    card_txn_id      BIGSERIAL PRIMARY KEY,
    card_id          INTEGER NOT NULL REFERENCES cards(card_id) ON DELETE CASCADE,
    transaction_id   BIGINT REFERENCES transactions(transaction_id),
    amount           DECIMAL(18, 2) NOT NULL,
    currency_code    CHAR(3) NOT NULL,
    merchant_name    VARCHAR(255),
    mcc              VARCHAR(4),
    txn_at           TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    auth_code        VARCHAR(20)
);

CREATE INDEX idx_card_txn_card ON card_transactions(card_id);
CREATE INDEX idx_card_txn_txn ON card_transactions(transaction_id) WHERE transaction_id IS NOT NULL;

-- Лимиты овердрафта по счёту
CREATE TABLE overdraft_limits (
    limit_id         SERIAL PRIMARY KEY,
    account_id       INTEGER NOT NULL REFERENCES accounts(account_id) ON DELETE CASCADE,
    limit_amount     DECIMAL(18, 2) NOT NULL CHECK (limit_amount >= 0),
    used_amount      DECIMAL(18, 2) NOT NULL DEFAULT 0,
    valid_from       DATE NOT NULL,
    valid_to         DATE,
    approved_by_branch_id INTEGER REFERENCES bank_branches(branch_id),
    UNIQUE(account_id)
);

CREATE INDEX idx_overdraft_account ON overdraft_limits(account_id);

-- Тарифы по типу счёта и банку
CREATE TABLE rate_schedules (
    schedule_id      SERIAL PRIMARY KEY,
    bank_id          INTEGER NOT NULL REFERENCES banks(bank_id) ON DELETE CASCADE,
    account_type_id  INTEGER REFERENCES account_types(type_id),
    rate_code        VARCHAR(20) NOT NULL,
    rate_value       DECIMAL(10, 4) NOT NULL,
    effective_from   DATE NOT NULL,
    effective_to     DATE,
    UNIQUE(bank_id, account_type_id, rate_code, effective_from)
);

CREATE INDEX idx_rate_schedules_bank ON rate_schedules(bank_id);
CREATE INDEX idx_rate_schedules_type ON rate_schedules(account_type_id);

-- Документы KYC по клиенту
CREATE TABLE kyc_documents (
    document_id      SERIAL PRIMARY KEY,
    customer_id      INTEGER NOT NULL REFERENCES customers(customer_id) ON DELETE CASCADE,
    document_type    VARCHAR(30) NOT NULL, -- PASSPORT, INN_CERT, etc.
    document_number  VARCHAR(50),
    issued_at        DATE,
    expires_at       DATE,
    verified_at      TIMESTAMP,
    verified_by_branch_id INTEGER REFERENCES bank_branches(branch_id),
    file_ref         VARCHAR(255)
);

CREATE INDEX idx_kyc_customer ON kyc_documents(customer_id);
CREATE INDEX idx_kyc_type ON kyc_documents(document_type);

-- Дополнительные контакты клиента
CREATE TABLE customer_contacts (
    contact_id       SERIAL PRIMARY KEY,
    customer_id      INTEGER NOT NULL REFERENCES customers(customer_id) ON DELETE CASCADE,
    contact_type     VARCHAR(20) NOT NULL, -- PHONE, EMAIL, ADDRESS
    contact_value    VARCHAR(255) NOT NULL,
    is_primary       BOOLEAN DEFAULT FALSE,
    created_at       TIMESTAMP DEFAULT CURRENT_TIMESTAMP
);

CREATE INDEX idx_customer_contacts_customer ON customer_contacts(customer_id);

-- Услуги, оказываемые в филиале
CREATE TABLE branch_services (
    branch_service_id SERIAL PRIMARY KEY,
    branch_id        INTEGER NOT NULL REFERENCES bank_branches(branch_id) ON DELETE CASCADE,
    service_code     VARCHAR(20) NOT NULL,
    is_available     BOOLEAN DEFAULT TRUE,
    UNIQUE(branch_id, service_code)
);

CREATE INDEX idx_branch_services_branch ON branch_services(branch_id);

-- Представление: счета с текущим балансом и признаком блокировки
CREATE VIEW v_accounts_with_blocks AS
SELECT a.account_id, a.customer_id, a.bank_id, a.account_number, a.currency_code, a.balance, a.status,
       COALESCE(SUM(b.blocked_amount), 0) AS blocked_total,
       (a.balance - COALESCE(SUM(b.blocked_amount), 0)) AS available_balance
FROM accounts a
LEFT JOIN account_blocks b ON b.account_id = a.account_id AND b.unblocked_at IS NULL
WHERE a.closed_at IS NULL
GROUP BY a.account_id, a.customer_id, a.bank_id, a.account_number, a.currency_code, a.balance, a.status;

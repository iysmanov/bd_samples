-- ============================================
-- СХЕМА 3: Страховая компания
-- Полисы, премии, выплаты, риски
-- ============================================

CREATE TABLE insurers (
    insurer_id       SERIAL PRIMARY KEY,
    name             VARCHAR(255) NOT NULL,
    license          VARCHAR(50),
    registration_no  VARCHAR(30)
);

CREATE TABLE policy_holders (
    holder_id        SERIAL PRIMARY KEY,
    insurer_id       INTEGER NOT NULL REFERENCES insurers(insurer_id),
    type             VARCHAR(10) NOT NULL CHECK (type IN ('INDIVIDUAL', 'LEGAL')),
    name             VARCHAR(255) NOT NULL,
    inn              VARCHAR(12),
    passport         VARCHAR(20),
    address          TEXT,
    phone            VARCHAR(20),
    email            VARCHAR(255),
    created_at       TIMESTAMP DEFAULT CURRENT_TIMESTAMP
);

CREATE TABLE product_types (
    product_type_id  SERIAL PRIMARY KEY,
    code             VARCHAR(20) NOT NULL UNIQUE,
    name             VARCHAR(100) NOT NULL,
    category         VARCHAR(50) -- AUTO, PROPERTY, LIFE, HEALTH, etc.
);

CREATE TABLE policies (
    policy_id        SERIAL PRIMARY KEY,
    policy_number    VARCHAR(30) NOT NULL UNIQUE,
    holder_id        INTEGER NOT NULL REFERENCES policy_holders(holder_id),
    product_type_id  INTEGER NOT NULL REFERENCES product_types(product_type_id),
    start_date       DATE NOT NULL,
    end_date         DATE NOT NULL,
    sum_insured      DECIMAL(18, 2) NOT NULL,
    currency         CHAR(3) DEFAULT 'RUB',
    status           VARCHAR(20) DEFAULT 'ACTIVE',
    issued_at        TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    CHECK (end_date > start_date)
);

CREATE INDEX idx_policies_holder ON policies(holder_id);
CREATE INDEX idx_policies_dates ON policies(start_date, end_date);

COMMENT ON COLUMN policies.sum_insured IS 'Страховая сумма по полису';

CREATE TABLE premiums (
    premium_id       SERIAL PRIMARY KEY,
    policy_id        INTEGER NOT NULL REFERENCES policy(policy_id),
    amount           DECIMAL(18, 2) NOT NULL CHECK (amount > 0),
    due_date         DATE NOT NULL,
    paid_date        DATE,
    payment_ref      VARCHAR(100),
    status           VARCHAR(20) DEFAULT 'PENDING',
    installment_no   SMALLINT
);

CREATE INDEX idx_premiums_policy ON premiums(policy_id);
CREATE INDEX idx_premiums_due_date ON premiums(due_date);

CREATE TABLE claims (
    claim_id         SERIAL PRIMARY KEY,
    policy_id        INTEGER NOT NULL REFERENCES policies(policy_id),
    claim_number     VARCHAR(30) NOT NULL UNIQUE,
    event_date       DATE NOT NULL,
    reported_at      TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    claimed_amount   DECIMAL(18, 2),
    approved_amount  DECIMAL(18, 2),
    status           VARCHAR(30), -- FILED, UNDER_REVIEW, APPROVED, PAID, REJECTED
    decision_date    DATE,
    notes            TEXT
);

CREATE TABLE claim_payments (
    payment_id       SERIAL PRIMARY KEY,
    claim_id         INTEGER NOT NULL REFERENCES claims(claim_id),
    amount           DECIMAL(18, 2) NOT NULL,
    paid_at          TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    payment_method   VARCHAR(30),
    reference        VARCHAR(100)
);

CREATE TABLE insured_objects (
    object_id        SERIAL PRIMARY KEY,
    policy_id        INTEGER NOT NULL REFERENCES policies(policy_id),
    object_type      VARCHAR(50), -- VEHICLE, PROPERTY, etc.
    description      TEXT,
    value            DECIMAL(18, 2),
    vin              VARCHAR(30),
    registration_no  VARCHAR(30)
);

CREATE INDEX idx_insured_objects_policy ON insured_objects(policy_id);

-- Перестраховочные договоры (цессия)
CREATE TABLE reinsurance_contracts (
    contract_id      SERIAL PRIMARY KEY,
    insurer_id       INTEGER NOT NULL REFERENCES insurers(insurer_id),
    cedant_name      VARCHAR(255) NOT NULL,
    type             VARCHAR(30), -- QUOTA_SHARE, SURPLUS, etc.
    share_pct        DECIMAL(5, 2),
    start_date       DATE NOT NULL,
    end_date         DATE NOT NULL,
    status           VARCHAR(20) DEFAULT 'ACTIVE',
    CHECK (end_date > start_date)
);

CREATE INDEX idx_reinsurance_insurer ON reinsurance_contracts(insurer_id);

-- График комиссий по типам продукта
CREATE TABLE commission_schedules (
    schedule_id      SERIAL PRIMARY KEY,
    product_type_id  INTEGER NOT NULL REFERENCES product_types(product_type_id),
    rate_pct         DECIMAL(5, 2) NOT NULL,
    effective_from   DATE NOT NULL,
    effective_to     DATE,
    UNIQUE(product_type_id, effective_from)
);

COMMENT ON TABLE reinsurance_contracts IS 'Договоры перестрахования';

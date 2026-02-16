-- ============================================
-- СХЕМА 5: Бухгалтерский учёт (план счетов, проводки)
-- Организации, счета, журнал операций
-- ============================================

CREATE TABLE organizations (
    org_id           SERIAL PRIMARY KEY,
    name             VARCHAR(255) NOT NULL,
    inn              VARCHAR(12) UNIQUE NOT NULL,
    kpp              VARCHAR(9),
    accounting_method VARCHAR(20) DEFAULT 'ACCRUAL', -- ACCRUAL, CASH
    fiscal_year_start INTEGER DEFAULT 1,
    created_at       TIMESTAMP DEFAULT CURRENT_TIMESTAMP
);

COMMENT ON COLUMN organizations.accounting_method IS 'Метод учёта: начислений или кассовый';

CREATE TABLE chart_of_accounts (
    account_code     VARCHAR(20) PRIMARY KEY,
    name             VARCHAR(255) NOT NULL,
    type             CHAR(1) NOT NULL CHECK (type IN ('A', 'L', 'E', 'I')), -- Asset, Liability, Equity, Income/Expense
    parent_code      VARCHAR(20) REFERENCES chart_of_accounts(account_code),
    level            SMALLINT NOT NULL,
    is_active        BOOLEAN DEFAULT TRUE
);

COMMENT ON TABLE chart_of_accounts IS 'План счетов (например, российский или упрощённый)';
COMMENT ON COLUMN chart_of_accounts.type IS 'A=Актив, L=Пассив, E=Капитал, I=Доходы/Расходы';

CREATE TABLE cost_centers (
    cost_center_id   SERIAL PRIMARY KEY,
    org_id           INTEGER NOT NULL REFERENCES organizations(org_id),
    code             VARCHAR(20) NOT NULL,
    name             VARCHAR(100) NOT NULL,
    UNIQUE(org_id, code)
);

CREATE TABLE contracts (
    contract_id      SERIAL PRIMARY KEY,
    org_id           INTEGER NOT NULL REFERENCES organizations(org_id),
    number           VARCHAR(50) NOT NULL,
    counterparty_inn VARCHAR(12),
    counterparty_name VARCHAR(255),
    start_date       DATE,
    end_date         DATE,
    currency         CHAR(3) DEFAULT 'RUB',
    UNIQUE(org_id, number)
);

CREATE TABLE journal_entries (
    entry_id         BIGSERIAL PRIMARY KEY,
    org_id           INTEGER NOT NULL REFERENCES organizations(org_id),
    entry_date       DATE NOT NULL,
    document_number  VARCHAR(50),
    document_date    DATE,
    description      TEXT,
    posted_at        TIMESTAMP,
    created_by       VARCHAR(100),
    created_at       TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    status           VARCHAR(20) DEFAULT 'DRAFT'
);

CREATE INDEX idx_journal_org_date ON journal_entries(org_id, entry_date);

CREATE TABLE journal_lines (
    line_id          BIGSERIAL PRIMARY KEY,
    entry_id         BIGINT NOT NULL REFERENCES journal_entries(entry_id) ON DELETE CASCADE,
    account_code     VARCHAR(20) NOT NULL REFERENCES chart_of_accounts(account_code),
    debit            DECIMAL(18, 2) NOT NULL DEFAULT 0,
    credit           DECIMAL(18, 2) NOT NULL DEFAULT 0,
    cost_center_id   INTEGER REFERENCES cost_centers(cost_center_id),
    contract_id      INTEGER REFERENCES contracts(contract_id),
    line_description TEXT,
    CHECK (debit >= 0 AND credit >= 0),
    CHECK (debit = 0 AND credit = 0)
);

CREATE INDEX idx_lines_entry ON journal_lines(entry_id);
CREATE INDEX idx_lines_account ON journal_lines(account_code);

COMMENT ON TABLE journal_lines IS 'Строки проводки: дебет/кредит по счёту плана счетов';

CREATE TABLE fiscal_periods (
    period_id        SERIAL PRIMARY KEY,
    org_id           INTEGER NOT NULL REFERENCES organizations(org_id),
    year             SMALLINT NOT NULL,
    month            SMALLINT NOT NULL,
    status           VARCHAR(20) DEFAULT 'OPEN', -- OPEN, CLOSED, LOCKED
    closed_at        TIMESTAMP,
    UNIQUE(org_id, year, month)
);

CREATE TABLE account_balances (
    balance_id       BIGSERIAL PRIMARY KEY,
    org_id           INTEGER NOT NULL REFERENCES organizations(org_id),
    account_code     VARCHAR(20) NOT NULL REFERENCES chart_of_accounts(account_code),
    period_id        INTEGER NOT NULL REFERENCES fiscal_periods(period_id),
    debit_balance    DECIMAL(18, 2) NOT NULL DEFAULT 0,
    credit_balance   DECIMAL(18, 2) NOT NULL DEFAULT 0,
    UNIQUE(org_id, account_code, period_id)
);

COMMENT ON TABLE account_balances IS 'Оборотно-сальдовая ведомость по периодам';

-- Согласование проводок (многоуровневое утверждение)
CREATE TABLE entry_approvals (
    approval_id      SERIAL PRIMARY KEY,
    entry_id         BIGINT NOT NULL REFERENCES journal_entries(entry_id) ON DELETE CASCADE,
    approver_role    VARCHAR(50) NOT NULL,
    approver_name    VARCHAR(100),
    approved_at      TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    level            SMALLINT NOT NULL,
    UNIQUE(entry_id, level)
);

CREATE INDEX idx_entry_approvals_entry ON entry_approvals(entry_id);

-- Представление: обороты по счетам за период
CREATE VIEW v_account_turnovers AS
SELECT jl.account_code, je.org_id, je.entry_date,
       SUM(jl.debit) AS total_debit,
       SUM(jl.credit) AS total_credit
FROM journal_lines jl
JOIN journal_entries je ON je.entry_id = jl.entry_id
WHERE je.status = 'POSTED'
GROUP BY jl.account_code, je.org_id, je.entry_date;
